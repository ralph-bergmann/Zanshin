// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart' show UndoTimelineActions;
import 'package:zanshin/src/features/projects/projects_environment.dart' show ConfigWrites, DiffContext;
import 'package:zanshin/src/features/undo_timeline/operation_changes_model.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show SettingsStore;

/// Show changes over [source], the diff layout in [settings].
OperationChangesOf operationChangesOver(OperationChangesSource source, SettingsStore settings) =>
    ({required operation}) => OperationChangesModel(source, operation: operation, settings: settings);

/// The root operation's id.
final String rootOpId = '0' * 128;

/// The id of operation [i] of a test log: `1a2b3c4d5e6f` plus [i], padded to 128 hex digits.
String opId(int i) => (0x1a2b3c4d5e6f + i).toRadixString(16).padRight(128, '0');

/// Operation [i] of a test log, newest first, its parent operation `i + 1` (or [parent]).
Operation testOperation(
  int i, {
  required DateTime now,
  String? parent,
  String? description,
  String? args,
  bool snapshot = false,
  String? workspace = 'default',
}) => Operation(
  id: opId(i),
  parentIds: <String>[parent ?? opId(i + 1)],
  timestampMillis: now.subtract(Duration(hours: i)).millisecondsSinceEpoch,
  tzOffsetMinutes: 0,
  user: 'ralph',
  host: 'mac',
  description: description ?? 'operation $i',
  rootOp: false,
  isSnapshot: snapshot,
  workspaceName: workspace,
  tags: <OperationTag>[if (args != null) OperationTag(key: 'args', value: args)],
);

/// The root operation.
Operation testRoot() => Operation(
  id: rootOpId,
  parentIds: const <String>[],
  timestampMillis: 0,
  tzOffsetMinutes: 0,
  user: '',
  host: '',
  description: '',
  rootOp: true,
  isSnapshot: false,
);

/// An [UndoTimelineSource] over [operations]: the limits asked in [limits], a refusal while [refuse] is set, a wait on
/// [gate], events through [emit].
class FakeTimelineSource implements UndoTimelineSource {
  /// A source over [operations].
  FakeTimelineSource(this.operations);

  /// Every limit asked for, in order.
  final limits = <int>[];

  /// Every operation read by id, in order.
  final reads = <String>[];

  final _events = StreamController<RepoEvent>.broadcast(sync: true);

  /// The log, newest first.
  List<Operation> operations;

  /// While set, a read throws it.
  ZanshinFfiException? refuse;

  /// While set, a read waits for it.
  Completer<void>? gate;

  /// Whether anyone listens to [events].
  bool get listened => _events.hasListener;

  @override
  Stream<RepoEvent> get events => _events.stream;

  /// Emits [event].
  void emit(RepoEvent event) => _events.add(event);

  @override
  Future<List<Operation>> opLog({required int limit}) async {
    limits.add(limit);
    await gate?.future;
    if (refuse case final error?) {
      throw error;
    }
    return operations.take(limit).toList();
  }

  /// Any operation of the whole log, as `jj op show <id>` finds it beyond a page; an id not in the log is refused as
  /// jj refuses it.
  @override
  Future<Operation> operation(String id) async {
    reads.add(id);
    await gate?.future;
    if (refuse case final error?) {
      throw error;
    }
    for (final Operation operation in operations) {
      if (operation.id == id) {
        return operation;
      }
    }
    throw ZanshinFfiException('jj.operation_not_found', 'No operation ID matching "$id"');
  }
}

/// One [FakeOperationChangesSource.diff] call.
typedef DiffCall = ({
  String? revision,
  String? from,
  String? to,
  bool interdiff,
  bool summary,
  List<String> paths,
  DiffWhitespace whitespace,
});

/// The `diff` reply to [call].
typedef DiffReply = Diff Function(DiffCall call);

/// An [OperationChangesSource] answering [opShowReply], [entries], [foundNames] and [diffReply], recording every call; a
/// set [refuseOpShow] / [refuseShow] / [refuseNames] / [refuseDiff] is thrown instead.
class FakeOperationChangesSource implements OperationChangesSource {
  /// A source answering [opShowReply].
  FakeOperationChangesSource(this.opShowReply, {this.entries = const <ShowEntry>[], DiffReply? diff})
    : diffReply = diff ?? ((_) => testDiff(const <String>[]));

  /// Every `opShow` operation asked for.
  final opShows = <String>[];

  /// Every `show` revset asked for.
  final shows = <String>[];

  /// Every `names` call.
  final nameReads = <({String operation, Set<String> commitIds})>[];

  /// Every `diff` call.
  final diffs = <DiffCall>[];

  final _configWrites = ConfigWrites();

  /// Every `setDiffContext` value.
  final contextWrites = <int>[];

  /// Every `diffLines` call: the revision form, the path, the range and the whitespace mode.
  final lineReads = <LineReadCall>[];

  /// The `opShow` reply.
  OpShow opShowReply;

  @override
  String? root;

  /// The `show` reply.
  List<ShowEntry> entries;

  /// The `names` reply; null: the commits of [entries] as [entries] names them, the operation shown being the head.
  List<FoundChange>? foundNames;

  /// The `diff` reply per call.
  DiffReply diffReply;

  /// Thrown by `opShow` while set.
  Object? refuseOpShow;

  /// Thrown by `show` while set.
  Object? refuseShow;

  /// Thrown by `names` while set.
  Object? refuseNames;

  /// Thrown by `diff` while set.
  Object? refuseDiff;

  /// While set, a `diff` (recorded first) waits for it.
  Completer<void>? diffGate;

  /// What `diffContext` answers; `setDiffContext` records in [contextWrites], sets it and fires [configWrites].
  int? context = 3;

  /// Whether `diffContext` says the repo config sets [context].
  var contextFromRepo = false;

  /// What `diffLines` answers.
  var lines = const <HunkLine>[];

  /// Fire it to stand for a jj config write.
  @override
  ConfigWrites get configWrites => _configWrites;

  @override
  Future<DiffContext> diffContext() async => (lines: context, fromRepo: contextFromRepo);

  @override
  Future<void> setDiffContext(int lines) async {
    contextWrites.add(lines);
    context = lines;
    _configWrites.fire();
  }

  @override
  Future<OpShow> opShow(String operation) async {
    opShows.add(operation);
    if (refuseOpShow case final error?) {
      throw error;
    }
    return opShowReply;
  }

  @override
  Future<List<ShowEntry>> show(String revset) async {
    shows.add(revset);
    if (refuseShow case final error?) {
      throw error;
    }
    return entries;
  }

  @override
  Future<List<FoundChange>> names(String operation, Set<String> commitIds) async {
    nameReads.add((operation: operation, commitIds: commitIds));
    if (refuseNames case final error?) {
      throw error;
    }
    return <FoundChange>[
      for (final FoundChange found
          in foundNames ??
              <FoundChange>[
                for (final ShowEntry(:Change change) in entries)
                  FoundChange(
                    commitId: change.commitId,
                    changeId: change.id,
                    commitPrefixLen: 1,
                    changePrefixLen: change.changePrefixLen,
                    changeOffset: change.changeOffset,
                  ),
              ])
        if (commitIds.contains(found.commitId)) found,
    ];
  }

  @override
  Future<Diff> diff({
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    bool summary = false,
    List<String> paths = const <String>[],
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    final DiffCall call = (
      revision: revision,
      from: from,
      to: to,
      interdiff: interdiff,
      summary: summary,
      paths: paths,
      whitespace: whitespace,
    );
    diffs.add(call);
    await diffGate?.future;
    if (refuseDiff case final error?) {
      throw error;
    }
    return diffReply(call);
  }

  @override
  Future<List<HunkLine>> diffLines({
    required String path,
    required int start,
    required int end,
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    lineReads.add((
      revision: revision,
      from: from,
      to: to,
      interdiff: interdiff,
      path: path,
      start: start,
      end: end,
      whitespace: whitespace,
    ));
    return lines;
  }
}

/// One `diffLines` call to [FakeOperationChangesSource]: the revision form, the path, the range and the whitespace mode.
typedef LineReadCall = ({
  String? revision,
  String? from,
  String? to,
  bool interdiff,
  String path,
  int start,
  int end,
  DiffWhitespace whitespace,
});

/// A one-hunk file diff of [path]: `-old` / `+new`.
FileDiff testFileDiff(String path, {FileChangeKind kind = FileChangeKind.modified, int leftLineCount = 0}) => FileDiff(
  path: path,
  kind: kind,
  fromPath: null,
  binary: false,
  modeChange: false,
  sections: const <HunkKey>[],
  hunks: const <Hunk>[
    Hunk(
      before: (start: 0, end: 1),
      after: (start: 0, end: 1),
      symbol: null,
      sections: <HunkKey>[],
      removed: 1,
      added: 1,
      lines: <HunkLine>[
        // Story 5.10: one inlined color-words line.
        HunkLine(
          kind: HunkLineKind.changed,
          text: 'oldnew\n',
          left: 1,
          right: 1,
          segments: <Segment>[
            Segment(kind: SegmentKind.removed, text: 'old'),
            Segment(kind: SegmentKind.added, text: 'new'),
            Segment(kind: SegmentKind.equal, text: '\n'),
          ],
        ),
      ],
    ),
  ],
  removed: 1,
  added: 1,
  fingerprint: 'f-$path',
  leftLineCount: leftLineCount,
);

/// A diff of [paths]; with [description], an inter-diff's `JJ-COMMIT-DESCRIPTION` block.
Diff testDiff(List<String> paths, {bool description = false}) => Diff(
  files: <FileDiff>[for (final path in paths) testFileDiff(path)],
  operationId: 'op',
  commitIds: const <String>[],
  description: description ? testFileDiff('JJ-COMMIT-DESCRIPTION') : null,
);

/// A `jj op show` reply for [operation] with [changes] (no ref changes).
OpShow testOpShow(
  Operation operation,
  List<OpChangedCommit> changes, {
  List<OpWorkingCopyChange> workingCopies = const [],
}) => OpShow(
  operation: operation,
  diff: OpDiff(
    commits: OpCommitsDiff(
      changes: changes,
      elidedNewlyVisible: const RefDistance(lower: 0, upper: 0),
      elidedNewlyHidden: const RefDistance(lower: 0, upper: 0),
    ),
    workingCopies: workingCopies,
    localBookmarks: const <OpRefChange>[],
    localTags: const <OpRefChange>[],
    remoteBookmarks: const <OpRemoteRefChange>[],
    remoteTags: const <OpRemoteRefChange>[],
  ),
);

/// The `show` entry of commit [commitId] of change [changeId], described [description]; with an [offset] it is hidden.
ShowEntry testShowEntry(String changeId, String commitId, String description, {int prefix = 0, int? offset}) {
  const signature = Signature(name: 'r', email: 'r@example.com', timestampMillis: 0, tzOffsetMinutes: 0);
  return ShowEntry(
    change: Change(
      id: changeId,
      changePrefixLen: prefix,
      changeOffset: offset,
      commitId: commitId,
      parents: const <String>[],
      parentCommitIds: const <String>[],
      description: description,
      author: signature,
      committer: signature,
      isSigned: false,
      conflict: ConflictState.clean,
      conflictedPaths: const <String>[],
      isAnonymous: false,
      divergent: false,
    ),
    fileChanges: const <FileChange>[],
  );
}

/// A runner recording its calls, in the graph runner's order: a verb it accepts makes it busy (notifying) while [gate]
/// holds, then lands an operation on top of [source]'s log with an op-heads event, goes idle (notifying) and is done.
/// While busy, or while [enabled] is false, a verb is refused as busy, while [error] is set as failed. [redoable] as set.
class FakeTimelineActions extends ChangeNotifier implements UndoTimelineActions {
  /// A runner that lands its operations in [source].
  FakeTimelineActions({required this.source});

  /// The log the landed operations go to.
  final FakeTimelineSource source;

  /// Each undoOperation's expected head and named operation.
  final undone = <(String, GraphLoggedOperation)>[];

  /// Each redoOperation's expected head and named operation.
  final redone = <(String, GraphLoggedOperation)>[];

  /// The restored operations, by their short ids.
  final restored = <String>[];

  /// While set, an accepted verb runs until it completes.
  Completer<void>? gate;

  var _running = false;
  var _landed = 0;
  ZanshinFfiException? _error;

  /// How often redoLast ran.
  var redos = 0;

  /// Whether triggers may run.
  var enabled = true;

  @override
  GraphOutcome? redoable;

  /// Whether an accepted verb runs.
  bool get running => _running;

  @override
  ZanshinFfiException? get error => _error;

  /// The graph's load failed with [value], or succeeded again.
  set error(ZanshinFfiException? value) {
    _error = value;
    notifyListeners();
  }

  @override
  bool get actionsEnabled => enabled && !_running && _error == null;

  @override
  Future<GraphActionResult> undoOperation(String head, GraphLoggedOperation of) async {
    undone.add((head, of));
    final String? parent = _byId(of.id)?.parentIds.firstOrNull;
    return _run(GraphUndo(of), 'undo: restore to operation ${parent ?? of.id}', 'jj undo');
  }

  @override
  Future<GraphActionResult> redoOperation(String head, GraphLoggedOperation of) async {
    redone.add((head, of));
    return _run(GraphRedo(of), 'redo: restore to operation ${of.id}', 'jj redo');
  }

  @override
  Future<GraphActionResult> redoLast() async {
    redos++;
    final GraphOutcome? own = redoable;
    final GraphAction undone = own?.action is GraphUndo
        ? (own!.action as GraphUndo).of
        : const GraphLoggedOperation('', '');
    // jj's redo restores the operation the head undo started from.
    final String? before = source.operations.firstOrNull?.parentIds.firstOrNull;
    return _run(GraphRedo(undone), 'redo: restore to operation ${before ?? ''}', 'jj redo');
  }

  @override
  Future<GraphActionResult> restoreOperation(Operation operation) async {
    restored.add(shortOperationId(operation.id));
    return _run(GraphOpRestore(operation), 'restore to operation ${operation.id}', GraphOpRestore(operation).command);
  }

  Operation? _byId(String id) => source.operations.where((operation) => operation.id == id).firstOrNull;

  /// [action] as the graph's runner runs it: busy, the operation [description] (its `args` [args]) lands, idle.
  Future<GraphActionResult> _run(GraphAction action, String description, String args) async {
    if (!actionsEnabled) {
      return GraphActionDisabled(_error == null ? GraphDisabledReason.busy : GraphDisabledReason.failed);
    }
    _running = true;
    notifyListeners();
    await gate?.future;
    final Operation? head = source.operations.firstOrNull;
    source
      ..operations = <Operation>[
        Operation(
          id: opId(-1 - _landed++),
          parentIds: <String>[?head?.id],
          timestampMillis: (head?.timestampMillis ?? 0) + 1000,
          tzOffsetMinutes: 0,
          user: 'ralph',
          host: 'mac',
          description: description,
          rootOp: false,
          isSnapshot: false,
          workspaceName: 'default',
          tags: <OperationTag>[OperationTag(key: 'args', value: args)],
        ),
        ...source.operations,
      ]
      ..emit(const OpHeadsChangedEvent(0, <String>[]));
    _running = false;
    notifyListeners();
    return GraphActionDone(GraphOutcome(action));
  }
}
