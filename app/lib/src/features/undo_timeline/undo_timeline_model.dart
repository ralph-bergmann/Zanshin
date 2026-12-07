// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../../clock.dart';
import '../graph/graph_view_model.dart' show UndoTimelineActions;
import '../projects/project_repos.dart';

final _log = Logger('zanshin.undo_timeline');

/// The Undo Timeline's state (Story 11.9): the newest [operations] of the op log, read in pages of [pageSize] — the
/// bridge has no offset, so [loadMore] re-reads from the head with a larger limit — and reloaded with the current limit
/// on every `OpHeadsChangedEvent` (and, while [stale], every `WorkingCopyHeartbeatEvent`), and once when the graph
/// loads again after a failure. At most one read runs; a read asked for meanwhile runs once after it. A failed read
/// keeps the rows shown; jj's refusal of a stale working copy sets [stale]. [now] is fresh on every read and ticks each
/// minute, for the relative times.
class UndoTimelineModel extends ChangeNotifier {
  /// A model over [_source] beside [_graph], whose failed load tells when jj refuses every read; [clock] gives "now".
  UndoTimelineModel(this._source, {this._graph, Clock? clock}) : _clock = clock ?? DateTime.now {
    _now = _clock();
    _events = _source.events.listen(_event);
    _graphFailed = _graph?.error != null;
    _graph?.addListener(_graphChanged);
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      _now = _clock();
      notifyListeners();
    });
    _load();
  }

  /// The rows one page adds.
  static const pageSize = 50;

  final UndoTimelineSource _source;
  final UndoTimelineActions? _graph;
  final Clock _clock;
  late final StreamSubscription<RepoEvent> _events;
  late final Timer _tick;

  var _operations = const <Operation>[];
  late DateTime _now;
  var _loading = true;
  var _stale = false;
  ZanshinFfiException? _error;

  /// Whether the graph's last load failed, as last seen.
  var _graphFailed = false;

  /// The limit of the rows shown.
  int _limit = pageSize;

  /// The limit the next read asks for.
  int _wanted = pageSize;
  var _inFlight = false;
  var _queued = false;
  var _disposed = false;

  /// The head whose undo and redo targets beyond the page were read, and what that read found.
  String? _beyondHead;
  var _beyond = const <String, Operation>{};

  /// The newest operations, newest first; the first is the current operation.
  List<Operation> get operations => _operations;

  /// Whether a read runs.
  bool get loading => _loading;

  /// Whether jj refused the last read for a stale working copy.
  bool get stale => _stale;

  /// The last read's error other than [stale]; null after a read succeeded.
  ZanshinFfiException? get error => _error;

  /// "Now", for the relative times.
  DateTime get now => _now;

  /// Whether the newest operation cannot be undone: what `jj undo` would take back ([undoTarget]) is the root
  /// operation, or its parent is (9.21 item 2).
  bool get headOnRoot {
    final Operation? head = _operations.firstOrNull;
    if (head == null) {
      return true;
    }
    final Operation target = undoTarget(head);
    return target.rootOp || target.parentIds.any((id) => _byId(id)?.rootOp ?? false);
  }

  /// The operation `jj undo` takes back while [head] is current (`cli/src/commands/undo.rs:106-118` @ v0.46.0): an
  /// undo-operation's own target, else [head]. A target beyond [operations] is read once by id; [head] stands in until
  /// that read lands, and when it fails.
  Operation undoTarget(Operation head) => _restoredBy(head, _undoPrefix) ?? head;

  /// The operation `jj redo` brings back while [head] is current (`cli/src/commands/redo.rs:108-129` @ v0.46.0), or
  /// null when jj has nothing to redo: a redo-operation is followed to its target, which must be an undo-operation;
  /// its parent is restored — or, when that parent is a redo-operation, the operation it restored. One of them beyond
  /// [operations] is read once by id; until that read lands, and when it fails, the missing one's stand-in is taken:
  /// nothing to redo for the redo target, [head] for its parent, the redo parent itself for the operation it restored.
  Operation? redoTarget(Operation head) {
    final Operation target = head.description.startsWith(_redoPrefix) ? _restoredBy(head, _redoPrefix) ?? head : head;
    if (!target.description.startsWith(_undoPrefix)) {
      return null;
    }
    final Operation? parent = _byId(target.parentIds.firstOrNull);
    return parent == null ? head : _restoredBy(parent, _redoPrefix) ?? parent;
  }

  /// Reads one more page, unless every operation is shown, a larger page is already asked for, or the last read
  /// failed (the next event retries).
  void loadMore() {
    if (_disposed || _error != null || _operations.length < _limit || _wanted > _limit) {
      return;
    }
    _wanted = _limit + pageSize;
    _load();
  }

  @override
  void dispose() {
    _disposed = true;
    _tick.cancel();
    _graph?.removeListener(_graphChanged);
    unawaited(_events.cancel());
    super.dispose();
  }

  /// The operation [operation]'s description after [prefix] names.
  Operation? _restoredBy(Operation operation, String prefix) => _byId(_restoredId(operation, prefix));

  Operation? _byId(String? id) {
    for (final Operation operation in _operations) {
      if (operation.id == id) {
        return operation;
      }
    }
    return _beyond[id];
  }

  /// Reads what [undoTarget] and [redoTarget] follow from the head [head] when [operations] lacks it, once per head: the
  /// undo target and its parent; the redo target, its parent and the operation a redo parent restored. A failed read
  /// keeps nothing (the head stays the fallback) and is tried again at the next read of the log.
  Future<void> _readBeyondPage(Operation head) async {
    if (head.id == _beyondHead) {
      return;
    }
    _beyondHead = head.id;
    _beyond = const <String, Operation>{};
    final read = <String, Operation>{};
    Future<Operation> look(String id) async => _byId(id) ?? read[id] ?? (read[id] = await _source.operation(id));
    try {
      await _followTargets(head, look);
    } on Object catch (error) {
      // A partial read would hide a root parent from the guard.
      read.clear();
      if (_beyondHead == head.id) {
        _beyondHead = null;
      }
      // The read is unawaited, so it is logged here: jj's refusal by its code, anything else (a closed handle) by type.
      _log.warning(
        'reading the undo or redo target failed:${error is ZanshinFfiException ? error.code : error.runtimeType}',
      );
    }
    if (_disposed || read.isEmpty || _beyondHead != head.id) {
      return;
    }
    _beyond = read;
    notifyListeners();
  }

  void _event(RepoEvent event) {
    if (event is OpHeadsChangedEvent || (event is WorkingCopyHeartbeatEvent && _stale)) {
      _load();
    }
  }

  /// Reads again once when the graph's failed load is over: a repaired config writes no operation, so no event comes.
  void _graphChanged() {
    final failed = _graph!.error != null;
    if (_graphFailed && !failed) {
      _load();
    }
    _graphFailed = failed;
  }

  void _load() {
    if (_inFlight) {
      _queued = true;
      return;
    }
    unawaited(_read());
  }

  Future<void> _read() async {
    _inFlight = true;
    if (!_loading) {
      _loading = true;
      notifyListeners();
    }
    final int limit = _wanted;
    try {
      final List<Operation> operations = await _source.opLog(limit: limit);
      _operations = List<Operation>.unmodifiable(operations);
      _limit = limit;
      _stale = false;
      _error = null;
      if (operations.firstOrNull case final Operation head) {
        unawaited(_readBeyondPage(head));
      }
    } on ZanshinFfiException catch (error) {
      _wanted = _limit;
      _stale = isStale(error);
      _error = _stale ? null : error;
    } catch (error) {
      // Not jj's refusal (a closed handle): the read is unawaited, so it is logged here and the rows stay.
      _wanted = _limit;
      _stale = false;
      _error = ZanshinFfiException('ffi.unknown', '$error');
      _log.warning('reading the op log failed: ${error.runtimeType}');
    } finally {
      _inFlight = false;
    }
    if (_disposed) {
      return;
    }
    _now = _clock();
    if (_queued) {
      _queued = false;
      _load();
    } else {
      _loading = false;
    }
    notifyListeners();
  }
}

/// What the Undo Timeline reads (Story 11.9). A failed call throws [ZanshinFfiException].
abstract interface class UndoTimelineSource {
  /// The repository's watcher events.
  Stream<RepoEvent> get events;

  /// The [limit] newest operations, newest first (`jj op log -n <limit>`, which snapshots first).
  Future<List<Operation>> opLog({required int limit});

  /// The operation [id] (`jj op show <id>`), at any depth of the log.
  Future<Operation> operation(String id);
}

/// [UndoTimelineSource] over an open [ProjectRepo].
class RepoUndoTimelineSource implements UndoTimelineSource {
  /// The op log of [_repo].
  RepoUndoTimelineSource(this._repo);

  final ProjectRepo _repo;

  @override
  Stream<RepoEvent> get events => _repo.events;

  @override
  Future<List<Operation>> opLog({required int limit}) => _repo.handle.opLog(limit: limit);

  @override
  Future<Operation> operation(String id) async =>
      // `none()` keeps the operation's commit diff empty: only the operation is wanted.
      (await _repo.handle.opShow(operation: id, showChangesIn: 'none()')).operation; // l10n-ignore: jj revset
}

/// The id [operation]'s description names after [prefix], or null.
String? _restoredId(Operation operation, String prefix) {
  final String description = operation.description;
  return description.startsWith(prefix) ? description.substring(prefix.length).trim() : null;
}

/// The operation with an id, from the page or read by id.
typedef _Look = Future<Operation> Function(String id);

/// Looks up, through [look], each operation `jj undo` and `jj redo` follow from [head]: the undo target and its
/// parent; the redo target and, when it is an undo-operation, its parent and the operation a redo parent restored.
Future<void> _followTargets(Operation head, _Look look) async {
  if (_restoredId(head, _undoPrefix) case final String id) {
    if ((await look(id)).parentIds.firstOrNull case final String parent) {
      await look(parent);
    }
  }
  final Operation redo = switch (_restoredId(head, _redoPrefix)) {
    final String id => await look(id),
    null => head,
  };
  if (!redo.description.startsWith(_undoPrefix)) {
    return;
  }
  if (redo.parentIds.firstOrNull case final String parent) {
    if (_restoredId(await look(parent), _redoPrefix) case final String id) {
      await look(id);
    }
  }
}

// `UNDO_OP_DESC_PREFIX` / `REDO_OP_DESC_PREFIX`, `../jj` v0.46.0 cli/src/commands/{undo,redo}.rs.
const _undoPrefix = 'undo: restore to operation '; // l10n-ignore: jj's description
const _redoPrefix = 'redo: restore to operation '; // l10n-ignore: jj's description
