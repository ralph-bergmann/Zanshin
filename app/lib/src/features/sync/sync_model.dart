// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart' show AsyncValueGetter, listEquals;
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/active_graph.dart' show GraphMenuSync;
import '../graph/graph_actions.dart';
import '../graph/graph_view_model.dart';
import '../shell/shell_toasts.dart';
import 'push_sheet_model.dart';
import 'remote_sync.dart';

final _log = Logger('zanshin.sync');

/// The project's read that Reload awaits (`ProjectSession.refreshed`); true when it succeeded.
typedef ProjectRefresh = AsyncValueGetter<bool>;

/// The poll's interval for [setting]; null for Off.
Duration? remotePollInterval(RemotePollSetting setting) => switch (setting) {
  RemotePollSetting.off => null,
  RemotePollSetting.fiveMinutes => const Duration(minutes: 5),
  RemotePollSetting.fifteenMinutes => const Duration(minutes: 15),
};

/// The names of the bookmarks among [changes]; the badge counts no tags.
List<String> _bookmarkNames(List<RemoteRefChange> changes) => <String>[
  for (final RemoteRefChange change in changes)
    if (change.kind == RemoteRefKind.bookmark) change.name,
];

/// One open repository's sync (Story 11.8): Fetch, the Push sheet's open state, the remote-change poll and its badge,
/// over [RemoteSync].
///
/// - **Fetch** runs `jj git fetch` with the CLI's default remotes (no remote passed; 9.30). While it runs it is
///   [fetching] with its [fetchProgress] and the project's dot reads syncing ([SyncRun]); its result shows in the
///   toast — "Nothing changed." when it changed nothing — and clears the badge; a failure shows jj's text with Retry
///   and changes nothing else. A stale working copy's refusal shows no toast (the stale notice is that surface).
/// - **Enable rules:** Fetch while the default fetch remotes are not empty, Push while the repository has a remote;
///   both never while the working copy is stale ([GraphViewModel.stale]) or a fetch runs. The remotes are read again
///   when the graph's layout lands at a new operation, so a remote the CLI adds or removes shows without a reload, and
///   when the graph loads again after a failure or a stale working copy. [fetchMissing] and [pushMissing] say why there
///   is no remote to use; a read jj refused is not a project without a remote.
/// - **Poll** (read-only; 9.24): every [remotePollInterval] of the project's setting, and on [poll] (the app turned
///   active), each default fetch remote's `remoteChanges`. The [badge] counts the bookmark changes (tags excluded); a
///   failed tick is silent and leaves it; ticks never overlap; nothing polls and no badge shows while the working copy
///   is stale or the setting is Off.
/// - **Push:** [openPush] opens the sheet ([pushSheet]); its result shows in the toast with Undo while recorded, through
///   [GraphViewModel.undoOperation] (the undo's own toast carries jj's warning and Redo).
/// - **Reload** (Story 10.51): [reload] awaits the project read (`refresh`), the graph's layout and the remotes, one run
///   at a time ([reloading]), then toasts "Up to date" or what changed: the graph's operation, the remotes, or both. A
///   graph that ends in an error shows that error and no toast; a failed project or remote read shows a warning that
///   names it instead. It fetches nothing.
/// - **Leaving** (the project is about to close or switch) and **Dispose** (it closed or switched) cancel the fetch,
///   polls and push still in flight, and the sheet's; after leaving the model stays usable.
class SyncModel extends ChangeNotifier implements GraphMenuSync {
  /// The sync of [_sync] beside [_graph]'s view model, toasting into [_toasts]; `pollSetting` reads the project's
  /// interval and `pollChanged` says when it may have changed; `changeTarget` is the Push sheet's change row; `refresh`
  /// is the project's read that Reload awaits; `leaving` fires before the project closes or switches.
  SyncModel({
    required this._sync,
    required this._graph,
    required this._toasts,
    required this._pollSetting,
    this._pollChanged,
    this._changeTarget,
    this._syncing,
    this._refresh,
    this._leaving,
  }) {
    _stale = _graph.stale != null;
    _graphRefused = _stale || _graph.error != null;
    _op = _graph.layout?.operationId;
    _graph.addListener(_graphChanged);
    _pollChanged?.addListener(_schedule);
    _leaving?.addListener(_cancelRunning);
    _schedule();
    unawaited(_loadRemotes());
  }

  final RemoteSync _sync;
  final GraphViewModel _graph;
  final ShellToasts _toasts;
  final ValueGetter<RemotePollSetting> _pollSetting;
  final Listenable? _pollChanged;
  final ValueGetter<PushChangeTarget?>? _changeTarget;
  final SyncRun? _syncing;

  final ProjectRefresh? _refresh;

  final Listenable? _leaving;

  /// The fetch, polls and pushes in flight, which leaving and [dispose] cancel.
  final _running = <NetworkOperation<Object?>>{};

  var _reloading = false;

  /// jj's last answer about the default fetch remotes, the default push remotes and every remote, set at once; null
  /// before the first answer. A read jj refused is null.
  ({List<String>? fetch, List<String>? push, List<String>? names})? _remotes;
  var _fetching = false;
  var _pushing = false;
  double? _fetchProgress;
  var _changes = const <String, List<String>>{};
  var _polling = false;
  Timer? _timer;
  Duration? _interval;
  var _stale = false;

  /// Whether jj refused the graph's last load (a stale working copy or a failed load), as last seen.
  var _graphRefused = false;

  /// The operation the graph's layout was last at; null before its first layout.
  String? _op;
  PushSheetModel? _push;

  /// Whether the open sheet's push runs, as last seen; the enable rules change with it.
  var _sheetPushing = false;
  var _pushRequests = 0;
  var _disposed = false;

  /// Bumped by each fetch: a poll that began before it drops its result.
  var _fetches = 0;

  /// The default fetch remotes, in remote-name order; empty while unread.
  List<String> get fetchRemotes => _remotes?.fetch ?? const <String>[];

  /// The default push remotes; empty while unread.
  List<String> get pushRemotes => _remotes?.push ?? const <String>[];

  /// Why Fetch has no remote; null while it has one and before the first answer.
  MissingRemote? get fetchMissing => switch (_remotes) {
    null || (fetch: [_, ...], push: _, names: _) => null,
    (fetch: _, push: _, names: []) => MissingRemote.none,
    (fetch: [], push: _, names: [_, ...]) => MissingRemote.noDefault,
    _ => MissingRemote.unreadable,
  };

  /// Why Push has no remote; null while it has one and before the first answer. It needs no default: its sheet offers
  /// every remote.
  MissingRemote? get pushMissing => switch (_remotes) {
    null || (fetch: _, push: _, names: [_, ...]) => null,
    (fetch: _, push: _, names: []) => MissingRemote.none,
    _ => MissingRemote.unreadable,
  };

  /// Whether the working copy is stale.
  bool get stale => _stale;

  /// Whether a fetch runs.
  bool get fetching => _fetching;

  /// The running fetch's completion in `[0, 1]`, null while unknown.
  double? get fetchProgress => _fetchProgress;

  /// Whether Fetch may run: also while the Push window is open, whose Push waits for it, but not while that push runs.
  @override
  bool get canFetch => !_stale && !_fetching && !_pushing && !_sheetPushing && fetchRemotes.isNotEmpty;

  /// Whether Push may open its sheet, or bring the open one's window to the front.
  @override
  bool get canPush => !_stale && !_fetching && !_pushing && !_sheetPushing && hasRemote;

  /// Counts [openPush]'s requests while a sheet is open, so the window that shows it can tell a new request (bring it
  /// to the front) from any other change.
  int get pushRequests => _pushRequests;

  /// Whether jj named a remote of the repository.
  bool get hasRemote => _remoteNames.isNotEmpty;

  /// Whether a [reload] runs.
  bool get reloading => _reloading;

  /// The bookmark changes the last poll found, per remote; empty while stale or while the poll is Off.
  Map<String, List<String>> get remoteChanges =>
      _stale || remotePollInterval(_pollSetting()) == null ? const <String, List<String>>{} : _changes;

  /// The badge: the number of changed bookmarks, null for none.
  int? get badge {
    final int count = remoteChanges.values.fold(0, (sum, names) => sum + names.length);
    return count == 0 ? null : count;
  }

  /// The open Push sheet's model.
  PushSheetModel? get pushSheet => _push;

  String? get _layoutOp => _graph.layout?.operationId;

  List<String> get _remoteNames => _remotes?.names ?? const <String>[];

  /// Whether jj refused one of the last reads of the remotes (its list reads empty).
  bool get _remotesFailed => switch (_remotes) {
    null || (fetch: _?, push: _?, names: _?) => false,
    _ => true,
  };

  /// Reads the remotes again (View › Reload, a Settings remote verb, a written default remote, a saved config file), and
  /// so does an open, idle Push sheet. A new operation re-reads this model's remotes and only re-plans the sheet: the
  /// sheet's reload resets the remotes chosen in it when the remotes or the default push remotes changed.
  @override
  Future<void> reloadRemotes() async {
    await _loadRemotes();
    await _push?.reloadRemotes();
  }

  @override
  Future<void> reload() async {
    if (_disposed || _reloading) {
      return;
    }
    _reloading = true;
    _notify();
    final String? op = _layoutOp;
    final (List<String> fetch, List<String> push, List<String> names) = (fetchRemotes, pushRemotes, _remoteNames);
    var projectFailed = false;
    try {
      final Future<bool>? project = _refresh?.call();
      await Future.wait(<Future<void>>[?project, _graph.reloaded(), reloadRemotes()]);
      projectFailed = project != null && !await project;
    } finally {
      _reloading = false;
      _notify();
    }
    if (_disposed || _graph.error != null) {
      return;
    }
    if (projectFailed || _remotesFailed) {
      // A failed read leaves its state as it was (the project) or empty (the remotes): no comparison holds.
      _show(_reloadReadFailedEntry(project: projectFailed, remotes: _remotesFailed));
      return;
    }
    // Before the first layout there is no operation to compare with.
    final bool newOp = op != null && _layoutOp != op;
    final bool remotesChanged =
        !listEquals(fetch, fetchRemotes) || !listEquals(push, pushRemotes) || !listEquals(names, _remoteNames);
    _show(
      ShellToastEntry(
        tone: ZsToastTone.success,
        build: (context, dismiss) {
          final AppLocalizations strings = context.l10n;
          return ZsToast(
            message: TextSpan(
              text: switch ((newOp, remotesChanged)) {
                (true, true) => strings.syncReloadBoth,
                (true, false) => strings.syncReloadNewOperation,
                (false, true) => strings.syncReloadRemotesChanged,
                (false, false) => strings.syncReloadUpToDate,
              },
            ),
            onDismiss: dismiss,
            identifier: 'sync-toast',
          );
        },
      ),
    );
  }

  /// `jj git fetch` with the default remotes.
  @override
  Future<void> fetch() async {
    if (_disposed || !canFetch) {
      return;
    }
    _fetches++;
    _fetching = true;
    _fetchProgress = null;
    _push?.fetching = true;
    _notify();
    StreamSubscription<ProgressEvent>? progress;
    try {
      final NetworkOperation<GitFetchResult> operation = _inFlight(_sync.fetch());
      progress = operation.progress.listen((event) {
        _fetchProgress = event.progress;
        _notify();
      });
      final SyncRun? syncing = _syncing;
      final GitFetchResult result = await (syncing == null ? operation.result : syncing(() => operation.result));
      _changes = const <String, List<String>>{};
      _show(_fetchedEntry(result));
    } on ZanshinFfiException catch (error) {
      _log.warning('the fetch failed: ${error.code}');
      if (error.code == 'jj.cancelled') {
        unawaited(_cancelled(_fetchFailedEntry(error)));
      } else if (error.code != 'jj.stale_working_copy') {
        _show(_fetchFailedEntry(error));
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to report.
    } finally {
      unawaited(progress?.cancel());
      _fetching = false;
      _fetchProgress = null;
      // The open Push window checks its preview again: the fetch may have moved remote bookmarks without an operation
      // the graph would re-plan on.
      if (_push case final PushSheetModel sheet) {
        sheet.fetching = false;
        unawaited(sheet.replan());
      }
      _notify();
    }
  }

  /// One read-only poll of the default fetch remotes (a tick, or the app turned active): skipped while Off, stale, a
  /// fetch runs or another poll runs; a failure is silent and leaves the badge.
  Future<void> poll() async {
    if (_disposed || _stale || _fetching || _polling || remotePollInterval(_pollSetting()) == null) {
      return;
    }
    _polling = true;
    final int fetches = _fetches;
    try {
      if (fetchRemotes.isEmpty || _remotesFailed) {
        // jj may read them by now (a config file repaired outside the app), which enables Fetch and Push too.
        await _loadRemotes();
      }
      final List<String>? remotes = _remotes?.fetch;
      if (remotes == null) {
        return;
      }
      final found = <String, List<String>>{};
      for (final String remote in remotes) {
        // Disposed while the remotes were read or the last remote answered: nobody would cancel this call.
        if (_disposed) {
          return;
        }
        final List<String> names = _bookmarkNames(await _inFlight(_sync.remoteChanges(remote)).result);
        if (names.isNotEmpty) {
          found[remote] = names;
        }
      }
      // A fetch since the poll began made its findings stale.
      if (!_disposed && fetches == _fetches) {
        _changes = found;
        _notify();
      }
    } on ZanshinFfiException catch (error) {
      // Silent (Ralph, 2026-10-21): an unconfirmed credential prompt fails the tick; the next one tries again.
      _log.fine('the remote poll failed: ${error.code}');
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: the findings stay.
    } finally {
      _polling = false;
    }
  }

  /// Opens the Push sheet; nothing pushes before its Push. With a sheet open it keeps that sheet and counts the request
  /// ([pushRequests]), so its window comes to the front.
  @override
  void openPush() {
    if (_disposed) {
      return;
    }
    if (_push != null) {
      _pushRequests++;
      _notify();
      return;
    }
    if (!canPush) {
      return;
    }
    final model = PushSheetModel(
      sync: _sync,
      change: _changeTarget?.call(),
      syncing: _syncing,
      onPushed: _pushed,
      fetch: fetch,
    )..addListener(_sheetChanged);
    _push = model;
    _pushRequests++;
    unawaited(model.load());
    _notify();
  }

  /// Runs [request] at once, without the sheet (Story 10.44: the delete sheet's "now" choice): the project's dot reads
  /// syncing while it runs; its result shows in the push toast (Undo while recorded), a failure shows jj's text. With
  /// the Push window open it pushes nothing there: the window comes to the front and its preview reads again, so the
  /// push happens in it. Skipped while stale or a fetch or another push runs — the error toast says why, since the
  /// caller's verbs before it already ran. True when it pushed without a failure.
  Future<bool> pushNow(PushRequest request) async {
    if (_disposed || _pushNowDeclined()) {
      return false;
    }
    _pushing = true;
    _notify();
    try {
      final NetworkOperation<GitPushResult> operation = _inFlight(_sync.push(request.asPush));
      final SyncRun? syncing = _syncing;
      final GitPushResult result = await (syncing == null ? operation.result : syncing(() => operation.result));
      final PushFailure? failure = result.failure;
      if (failure == null || result.recorded) {
        _pushed(result);
      } else if (failure.kind == PushFailureKind.cancelled) {
        unawaited(_cancelled(_pushRefusedEntry(failure)));
      } else {
        _show(_pushRefusedEntry(failure));
      }
      return failure == null;
    } on ZanshinFfiException catch (error) {
      _log.warning('the push failed: ${error.code}');
      if (error.code != 'jj.stale_working_copy') {
        _show(_pushFailedEntry((_) => <String>[error.context ?? error.code, ...error.hints].join('\n')));
      }
      return false;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return false;
    } on Object catch (error, stack) {
      // Not jj's refusal: the caller does not await it, so it is reported here.
      _log.warning('the push failed: ${error.runtimeType}', error, stack);
      _show(_pushFailedEntry((_) => '$error'));
      return false;
    } finally {
      _pushing = false;
      _notify();
    }
  }

  /// The sheet's window went: the sheet is gone. Nothing once this model is disposed (it disposed the sheet then).
  void pushSheetClosed() {
    if (_disposed) {
      return;
    }
    _push
      ?..removeListener(_sheetChanged)
      ..dispose();
    _push = null;
    _sheetPushing = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _graph.removeListener(_graphChanged);
    _pollChanged?.removeListener(_schedule);
    _leaving?.removeListener(_cancelRunning);
    _push
      ?..removeListener(_sheetChanged)
      ..dispose();
    _push = null;
    // The project closes or switches: its handle closes only after its running fetch, poll or push, so the call stops
    // here.
    _cancelRunning();
    super.dispose();
  }

  /// Cancels the fetch, polls and pushes in flight, and the open sheet's.
  void _cancelRunning() {
    for (final NetworkOperation<Object?> operation in _running.toList()) {
      unawaited(operation.cancel());
    }
    _push?.cancelRunning();
  }

  /// Keeps [operation] in [_running] until it ends.
  NetworkOperation<T> _inFlight<T>(NetworkOperation<T> operation) {
    _running.add(operation);
    operation.result.whenComplete(() => _running.remove(operation)).ignore();
    return operation;
  }

  void _graphChanged() {
    final stale = _graph.stale != null;
    if (stale != _stale) {
      _stale = stale;
      _notify();
    }
    // jj refused the remotes' reads too: without a read once it accepts them, Fetch and Push stay disabled until the
    // next operation.
    final bool refused = stale || _graph.error != null;
    final bool cleared = _graphRefused && !refused;
    _graphRefused = refused;
    // An operation can add or remove a remote (`jj git remote add`); the first layout follows the constructor's read.
    // The open sheet stays open beside the graph, so its preview reads again at the new operation, keeping its ticks.
    final String? op = _graph.layout?.operationId;
    final String? was = _op;
    final bool moved = was != null && op != null && op != was;
    _op = op ?? was;
    if (cleared || moved) {
      unawaited(_loadRemotes());
      unawaited(_push?.replan());
    }
  }

  /// True when [pushNow] must not push: with the Push window open and free, the window comes to the front and its
  /// preview reads again; while stale, a fetch or another push runs, or the window pushes, the error toast says why.
  bool _pushNowDeclined() {
    final PushSheetModel? sheet = _push;
    if (sheet != null && !_stale && !_fetching && !_pushing && !_sheetPushing) {
      _pushRequests++;
      _notify();
      unawaited(sheet.replan());
      return true;
    }
    if (_stale || _fetching || _pushing || sheet != null) {
      final bool stale = _stale;
      _show(_pushFailedEntry((strings) => stale ? strings.staleTitle : strings.toastPushBusy));
      return true;
    }
    return false;
  }

  Future<void> _loadRemotes() async {
    final List<String>? fetch;
    try {
      fetch = await _read('git fetch remotes', _sync.fetchRemotes);
      _remotes = (
        fetch: fetch,
        push: await _read('git push remotes', _sync.pushRemotes),
        names: await _read('remotes', _sync.remoteNames),
      );
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: the last answer stays.
      return;
    }
    // A remote no longer fetched keeps no poll findings; a refused read does not say which those are.
    if (fetch != null) {
      _changes = <String, List<String>>{
        for (final MapEntry<String, List<String>> entry in _changes.entries)
          if (fetch.contains(entry.key)) entry.key: entry.value,
      };
    }
    _notify();
  }

  /// Reload's warning that the [project] read or the [remotes] read failed.
  ShellToastEntry _reloadReadFailedEntry({required bool project, required bool remotes}) => ShellToastEntry(
    tone: ZsToastTone.warn,
    warned: true,
    kind: ShellToastKind.syncReloadReadFailed,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      return ZsToast(
        tone: ZsToastTone.warn,
        message: TextSpan(
          text: switch ((project, remotes)) {
            (true, true) => strings.syncReloadReadFailedBoth,
            (true, false) => strings.syncReloadReadFailedProject,
            _ => strings.syncReloadReadFailedRemotes,
          },
        ),
        onDismiss: dismiss,
        identifier: 'sync-toast',
      );
    },
  );

  /// [read]'s names, null when jj refuses; a project without a Git backend (`jj.not_a_git_repo`) has none. A closed
  /// handle's error passes through.
  Future<List<String>?> _read(String what, AsyncValueGetter<List<String>> read) async {
    try {
      return await read();
    } on ZanshinFfiException catch (error) {
      _log.fine('reading the $what failed: ${error.code}');
      return error.code == 'jj.not_a_git_repo' ? const <String>[] : null;
    }
  }

  ShellToastEntry _fetchedEntry(GitFetchResult result) {
    final bool warned = result.warnings.isNotEmpty;
    return ShellToastEntry(
      tone: warned ? ZsToastTone.warn : ZsToastTone.success,
      warned: warned,
      build: (context, dismiss) {
        final List<GitRefUpdate> changedBookmarks = result.changedBookmarks;
        final bool nothing =
            changedBookmarks.isEmpty &&
            result.changedTags.isEmpty &&
            result.mutation.abandonedChangeIds.isEmpty &&
            result.numRewritten == 0;
        final InlineSpan text = TextSpan(
          text: nothing
              ? 'Nothing changed.' // l10n-ignore: jj's text
              : context.l10n.toastFetched(changedBookmarks.length, result.remotes.join(', ')),
        );
        final (:int maxLines, :InlineSpan? lead) = toastLines(text, result.warnings);
        return ZsToast(
          tone: warned ? ZsToastTone.warn : ZsToastTone.success,
          message: toastWithWarnings(ZsColors.of(context), text, result.warnings),
          maxLines: maxLines,
          lead: lead,
          onDismiss: dismiss,
          identifier: 'sync-toast',
        );
      },
    );
  }

  ShellToastEntry _fetchFailedEntry(ZanshinFfiException error) => ShellToastEntry(
    tone: ZsToastTone.error,
    kind: ShellToastKind.syncFetchFailed,
    // The list keeps the message: its Retry shows only while [fetch] would run.
    listenable: this,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      return ZsToast(
        tone: ZsToastTone.error,
        message: TextSpan(text: <String>[error.context ?? error.code, ...error.hints].join('\n')),
        // The toast draws one line: jj's further lines (a `Caused by:` diagram, the hints) show in its tooltip, in
        // mono.
        tooltip: error.hints.isEmpty && !(error.context ?? '').contains('\n')
            ? null
            : <String>[error.context ?? error.code, ...error.hints].join('\n'),
        tooltipMono: true,
        actions: <ZsToastAction>[
          if (canFetch)
            ZsToastAction(
              label: strings.toastRetry,
              tooltip: strings.tipRetryFetch,
              cmd: 'jj git fetch', // l10n-ignore: jj command
              identifier: 'sync-toast-retry',
              onPressed: () {
                dismiss();
                unawaited(fetch());
              },
            ),
        ],
        onDismiss: dismiss,
        identifier: 'sync-toast',
      );
    },
  );

  void _schedule() {
    final Duration? interval = remotePollInterval(_pollSetting());
    if (interval == _interval && (interval == null || _timer != null)) {
      return;
    }
    _interval = interval;
    _timer?.cancel();
    _timer = interval == null ? null : Timer.periodic(interval, (_) => unawaited(poll()));
  }

  void _sheetChanged() {
    final pushing = _push?.phase == PushSheetPhase.pushing;
    if (pushing != _sheetPushing) {
      _sheetPushing = pushing;
      _notify();
    }
  }

  ShellToastEntry _pushFailedEntry(LocalizedText detail) => ShellToastEntry(
    tone: ZsToastTone.error,
    kind: ShellToastKind.syncPushFailed,
    build: (context, dismiss) {
      final String text = context.l10n.toastPushFailed(detail(context.l10n));
      return ZsToast(
        tone: ZsToastTone.error,
        message: TextSpan(text: text),
        // The toast draws one line: jj's further lines show in its tooltip, in mono.
        tooltip: text.contains('\n') ? text : null,
        tooltipMono: true,
        onDismiss: dismiss,
        identifier: 'sync-toast',
      );
    },
  );

  ShellToastEntry _pushRefusedEntry(PushFailure failure) =>
      _pushFailedEntry((_) => <String>[failure.message, ?failure.hint].join('\n'));

  void _pushed(GitPushResult result) {
    final PushFailure? failure = result.failure;
    if (failure == null || result.recorded) {
      _show(_pushedEntry(result));
    }
    // The sheet that shows its push's failure went with the project; a cancel is no failure then.
    if (_disposed && failure != null && failure.kind != PushFailureKind.cancelled) {
      _show(_pushRefusedEntry(failure));
    }
  }

  ShellToastEntry _pushedEntry(GitPushResult result) {
    final (:List<String> names, :List<String> remotes) = _pushedNamesAndRemotes(result);
    final bool warned = result.warnings.isNotEmpty;
    // Before the graph reloads, its layout still shows the operation it saw when the push came back.
    final String? seen = _layoutOp;
    return ShellToastEntry(
      tone: warned ? ZsToastTone.warn : ZsToastTone.success,
      warned: warned,
      listenable: _graph,
      build: (context, dismiss) {
        final AppLocalizations strings = context.l10n;
        final ZsColors colors = ZsColors.of(context);
        final String? op = _layoutOp;
        // Undo only while the push is still the current operation (DS components/overlays/Toast.prompt.md:23).
        final bool undo = result.recorded && (op == result.newOpId || op == seen);
        final InlineSpan text = result.nothingChanged || names.isEmpty
            ? const TextSpan(text: 'Nothing changed.') // l10n-ignore: jj's text
            : toastSpan(strings.toastPushed(toastSlot(0), remotes.join(', ')), <InlineSpan>[
                toastList(strings, <InlineSpan>[for (final String name in names) toastMono(colors, name)]),
              ]);
        final (:int maxLines, :InlineSpan? lead) = toastLines(text, result.warnings);
        return ZsToast(
          tone: warned ? ZsToastTone.warn : ZsToastTone.success,
          message: toastWithWarnings(colors, text, result.warnings),
          maxLines: maxLines,
          lead: lead,
          actions: <ZsToastAction>[
            if (undo)
              ZsToastAction(
                label: strings.toastUndo,
                tooltip: strings.tipUndo,
                cmd: 'jj undo', // l10n-ignore: jj command
                identifier: 'sync-toast-undo',
                onPressed: () {
                  dismiss();
                  unawaited(_undo(result));
                },
              ),
          ],
          onDismiss: dismiss,
          identifier: 'sync-toast',
        );
      },
    );
  }

  /// `jj undo` of the push while it is still the op-log head; else the warn toast says nothing happened.
  Future<void> _undo(GitPushResult result) async {
    if (_disposed) {
      return;
    }
    final GraphActionResult undone = await _graph.undoOperation(
      result.newOpId,
      GraphLoggedOperation(result.newOpId, result.description ?? ''),
    );
    if (undone is GraphActionDisabled && undone.reason == GraphDisabledReason.foreignOperation && !_disposed) {
      _show(
        ShellToastEntry(
          tone: ZsToastTone.warn,
          build: (context, dismiss) => ZsToast(
            tone: ZsToastTone.warn,
            message: TextSpan(text: context.l10n.toastNothingUndone),
            onDismiss: dismiss,
            identifier: 'sync-toast',
          ),
        ),
      );
    }
  }

  /// Shows [entry], a fetch or push that leaving stopped, only if the project stays open after all: the path was no
  /// project, or the user kept this one. The project's next read waits its turn behind that switch, so it tells.
  Future<void> _cancelled(ShellToastEntry entry) async {
    await _refresh?.call();
    if (!_disposed) {
      _show(entry);
    }
  }

  // A call the cancel no longer stopped still reports: its message belongs in this project's list.
  void _show(ShellToastEntry entry) => _toasts.show(entry, live: !_disposed);

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

/// Why Fetch or Push has no remote to use.
enum MissingRemote {
  /// The project has no remote.
  none,

  /// The project has remotes, but none that jj fetches from by default.
  noDefault,

  /// jj refused to read the remotes.
  unreadable,
}

/// The names of the refs [result] pushed and the remotes it pushed them to, each once, in the order of the result.
({List<String> names, List<String> remotes}) _pushedNamesAndRemotes(GitPushResult result) {
  final names = <String>[];
  final remotes = <String>[];
  for (final PushRemote remote in result.remotes) {
    for (final PushRef ref in remote.refs) {
      if (ref.status == PushRefStatus.pushed) {
        if (!names.contains(ref.name)) {
          names.add(ref.name);
        }
        if (!remotes.contains(remote.name)) {
          remotes.add(remote.name);
        }
      }
    }
  }
  return (names: names, remotes: remotes);
}
