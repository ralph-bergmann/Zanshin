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
import '../graph/graph_layout.dart' show shownRefName;
import '../graph/graph_view_model.dart';
import '../shell/shell_ref.dart';
import '../shell/shell_toasts.dart';
import '../window/leave_operation.dart';
import 'push_outcome.dart';
import 'push_sheet.dart' show pushStoppedText;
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

/// Why git could not check a remote: git's own lines without the bridge's line above them, then jj's hints.
String _gitReason(ZanshinFfiException error) {
  const wrapper = 'External git program failed:'; // l10n-ignore: jj's text
  final String text = (error.context ?? error.code).trim();
  final String said = (text.startsWith(wrapper) ? text.substring(wrapper.length) : text).trim();
  return <String>[if (said.isEmpty) text else said, ...error.hints].join('\n');
}

/// What Reload's own reads found: the `text` to show, whether a read `failed`, and whether everything was read and is
/// as before (`unchanged`).
typedef _ReloadReads = ({LocalizedText? text, bool failed, bool unchanged});

/// One read-only check of the default fetch remotes, which the background and a Reload share while it runs.
class _RemoteCheck {
  _RemoteCheck(this.fetches, this.cause);

  /// [SyncModel._fetches] when it began: a fetch since then makes its answers out of date.
  final int fetches;

  /// What started it, for the log.
  final String cause;

  /// The answer per remote.
  final changes = <String, List<RemoteRefChange>>{};

  /// The failure per remote that could not be checked.
  final failures = <String, ZanshinFfiException>{};

  /// The remotes a push went to before they answered or failed: what they say now is out of date, so it asks them no
  /// more and drops an answer on its way.
  final _pushed = <String>{};

  /// The remotes it last set out to ask, in jj's order.
  var remotes = const <String>[];

  /// The background's part; null for a check that a Reload began.
  Future<void>? background;

  /// The call that waits for a remote.
  NetworkOperation<List<RemoteRefChange>>? running;

  /// Whether a Reload waits for it.
  var reload = false;

  /// Whether the user stopped it.
  var stopped = false;

  /// Whether something else ended it early: the project is about to close, a fetch that waited behind it was stopped, or
  /// a push made it out of date.
  var cancelled = false;

  /// Whether each of [remotes] answered; one a push went to before did not.
  bool get answered => remotes.every(changes.containsKey);

  /// Whether it was [cancelled] before each of [remotes] was [settled], without the user's stop.
  bool get cutShort => cancelled && !stopped && !remotes.every(settled);

  /// What changed, per remote that answered with a change.
  List<LocalizedText> get changedTexts => <LocalizedText>[
    for (final String remote in remotes)
      if (changes[remote] case final List<RemoteRefChange> found when found.isNotEmpty)
        (strings) => _remoteChangedText(strings, remote, found),
  ];

  /// jj's line per ref that changed, by remote as [changedTexts] names them, bookmarks before tags; without jj's
  /// tracked part, which a check does not read.
  List<InlineSpan> get changedLines => <InlineSpan>[
    for (final String remote in remotes)
      for (final RemoteRefKind kind in RemoteRefKind.values)
        for (final RemoteRefChange change in changes[remote] ?? const <RemoteRefChange>[])
          if (change.kind == kind) _checkedLine(change, remote),
  ];

  /// Why remotes could not be checked, each on a line of its own since git's text has several; null when none failed.
  LocalizedText? get failedText {
    final failed = <(String, String)>[
      for (final String remote in remotes)
        if (failures[remote] case final ZanshinFfiException error) (remote, _gitReason(error)),
    ];
    return failed.isEmpty
        ? null
        : (strings) => <String>[
            for (final (String remote, String reason) in failed) strings.syncReloadCheckFailed(remote, reason),
          ].join('\n');
  }

  /// Whether [remote] answered, failed or was pushed to: there is nothing more to learn from it.
  bool settled(String remote) =>
      changes.containsKey(remote) || failures.containsKey(remote) || _pushed.contains(remote);

  /// [remote] answered with [found]; dropped when a push went to it meanwhile.
  void answer(String remote, List<RemoteRefChange> found) {
    if (!settled(remote)) {
      changes[remote] = found;
    }
  }

  /// [remote] could not be checked because of [error]; dropped when a push went to it meanwhile.
  void fail(String remote, ZanshinFfiException error) {
    if (!settled(remote)) {
      failures[remote] = error;
    }
  }

  /// A push went to [remotes].
  void pushedTo(List<String> remotes) {
    for (final remote in remotes) {
      if (!settled(remote)) {
        _pushed.add(remote);
      }
    }
  }
}

/// One open repository's sync: Fetch, the Push sheet's open state, the check for remote changes and its badge, over
/// [RemoteSync].
///
/// - **Fetch** runs `jj git fetch` with the CLI's default remotes (no remote passed; 9.30). While it runs it is
///   [fetching] with its [fetchProgress] and the project's dot reads syncing ([SyncRun]); its result shows in the
///   toast — "Nothing changed." when it changed nothing — and clears the badge; a failure shows jj's text with Retry
///   and changes nothing else. A stale working copy's refusal shows no toast (the stale notice is that surface).
///   [stopFetch] stops it, which is no failure. The Push window's stop note fetches from the remotes it names instead,
///   with no default fetch remote needed; its Retry fetches from them again.
/// - **Enable rules:** Fetch while the default fetch remotes are not empty, Push while the repository has a remote;
///   both never while the working copy is stale ([GraphViewModel.stale]) or a fetch runs. The remotes are read again
///   when the graph's layout lands at a new operation, so a remote the CLI adds or removes shows without a reload, and
///   when the graph loads again after a failure or a stale working copy. [fetchMissing] and [pushMissing] say why there
///   is no remote to use; a read jj refused is not a project without a remote.
/// - **Poll** (the automatic check; read-only): once when the project opens, every [remotePollInterval] of its setting,
///   and on [poll] (the app turned active), each default fetch remote's `remoteChanges`. The [badge] counts the bookmark
///   changes (tags excluded); a remote that fails shows no message and keeps its number; checks never overlap; none
///   starts while Zanshin is not in front or shows no window (one that runs goes on), while the working copy is stale
///   (no badge shows either) or the setting is Off. Turning it Off clears the badge. A push that is sent ends it: the
///   push changes the remote it asks. The log names what started a check, and the error code of a failure.
/// - **Push:** [openPush] opens the sheet ([pushSheet]); its result shows in the toast, each ref with the remotes it went
///   to, and with Undo while recorded, through [GraphViewModel.undoOperation] (the undo's own toast carries jj's warning
///   and Redo). Undo takes back every push of the click, or nothing when another operation lies among them. While
///   [pushNow]'s push without the sheet runs ([pushing]), [stopPush] stops it; the neutral toast names the remotes it
///   reached, or that nothing was sent. A stop that comes too late changes nothing.
/// - **Reload:** [reload] reads the project (`refresh`), the graph and the remotes' settings again and asks the remotes
///   what changed there, also while the poll is Off; one run at a time ([reloading]). It joins a check that already
///   runs, so no remote is asked twice; the log says whether it joined or started one. Its toast names what its reads
///   found, then per remote what changed there or, as a warning, why it could not be checked; "Up to date" only when
///   every read worked and every remote answered without a change. A graph that ends in an error shows that error
///   itself. While it [waitsForRemotes], [stopReload] stops the check. A fetch that runs or starts meanwhile reports the
///   remotes instead. A push meanwhile leaves the check running without the remotes it goes to: one that had not
///   answered yet is neither counted nor named. It fetches nothing.
/// - **Leaving** (the project is about to close or switch) cancels the checks. It does nothing to the open sheet's dry
///   runs: their plans arrive as usual. A fetch or push runs on, and the leave sheet asks about it ([operations]: it
///   waits for them, stops them through [stopOperation] or runs a failed one again through [retryOperation]). After
///   leaving the model stays usable.
///   **Dispose** (it closed or switched) cancels the fetch, checks and pushes still in flight; the sheet's dry runs
///   answer their plans, which the disposed sheet drops.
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
    _leaving?.addListener(_cancelChecks);
    _schedule();
    unawaited(_open());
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

  /// The fetch, checks and pushes in flight, which [dispose] cancels; leaving cancels only the checks.
  final _running = <NetworkOperation<Object?>>{};

  /// [_check] and those it replaced, cancelled but still without jj's answer.
  final _checks = <_RemoteCheck>{};

  var _reloading = false;

  /// Whether the running [reload] still reads the project, the graph or the remotes' settings.
  var _reloadReading = false;

  /// jj's last answer about the default fetch remotes, the default push remotes and every remote, set at once; null
  /// before the first answer. A read jj refused is null.
  ({List<String>? fetch, List<String>? push, List<String>? names})? _remotes;
  var _fetching = false;
  NetworkOperation<GitFetchResult>? _fetch;

  /// Whether the user stopped the running fetch.
  var _fetchStopped = false;
  var _pushing = false;

  /// The push without the window that runs.
  NetworkOperation<GitPushResult>? _windowlessPush;

  /// Whether the user stopped the push without the window.
  var _pushStopped = false;

  /// The running fetch, the push without the window and the window's push, as [operations] shows them.
  SyncOperation? _fetchOperation;
  SyncOperation? _pushOperation;
  SyncOperation? _sheetOperation;
  double? _fetchProgress;
  var _changes = const <String, List<String>>{};

  /// The check that runs, the background's or a Reload's.
  _RemoteCheck? _check;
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

  /// Bumped by each fetch: a check that began before it drops its result.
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
  bool get canFetch => _canFetch(null);

  /// Whether a push without the Push window runs ([pushNow]); [stopPush] stops it.
  bool get pushing => _pushing;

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

  /// Whether the running [reload] waits for the remotes: its own reads are done. [stopReload] stops it.
  bool get waitsForRemotes => _reloading && (_check?.reload ?? false) && !_reloadReading;

  /// The bookmark changes the last checks found, per remote; empty while stale.
  Map<String, List<String>> get remoteChanges => _stale ? const <String, List<String>>{} : _changes;

  /// The badge: the number of changed bookmarks, null for none.
  int? get badge {
    final int count = remoteChanges.values.fold(0, (sum, names) => sum + names.length);
    return count == 0 ? null : count;
  }

  /// The open Push sheet's model.
  PushSheetModel? get pushSheet => _push;

  /// The pushes and the fetch the user started that still run, pushes first: what leaving the project asks about.
  List<SyncOperation> get operations => <SyncOperation>[?_sheetOperation, ?_pushOperation, ?_fetchOperation];

  String? get _layoutOp => _graph.layout?.operationId;

  List<String> get _remoteNames => _remotes?.names ?? const <String>[];

  /// Whether jj refused one of the last reads of the remotes (its list reads empty).
  bool get _remotesFailed => switch (_remotes) {
    null || (fetch: _?, push: _?, names: _?) => false,
    _ => true,
  };

  /// Reads the remotes again (a Settings remote verb, a written default remote, a saved config file), and so does an
  /// open Push sheet. A new operation re-reads this model's remotes and only re-plans the sheet: the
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
    _reloadReading = true;
    // Taken now, not after the reads: a check that fails in between would be followed by a second login dialog.
    final _RemoteCheck? check = _fetching ? null : _checkForReload();
    _notify();
    final _ReloadReads reads;
    try {
      final Future<bool>? project = _refresh?.call();
      final Future<void> graph = _graph.reloaded();
      final Future<void> remotes = _loadRemotes();
      final Future<_ReloadReads> reading = _readForReload(project, graph, remotes);
      await Future.wait(<Future<void>>[reading, if (check != null) _askForReload(check, graph, remotes)]);
      reads = await reading;
    } finally {
      _reloading = false;
      _reloadReading = false;
      _notify();
    }
    if (!_disposed) {
      // Not among the reads: the sheet's dry runs would hold up every read sent after them.
      unawaited(_push?.reloadRemotes());
      _reportReload(reads, check);
    }
  }

  /// Stops the check that the running [reload] waits for; its toast says so. Nothing while it does not wait.
  void stopReload() {
    if (!waitsForRemotes) {
      return;
    }
    _check?.stopped = true;
    unawaited(_check?.running?.cancel());
  }

  /// `jj git fetch` with the default remotes, or with [remotes] when given (the Push window's stop note), which need no
  /// default fetch remote.
  @override
  Future<void> fetch({List<String>? remotes}) async {
    if (_disposed || !_canFetch(remotes)) {
      return;
    }
    _fetches++;
    _fetching = true;
    _fetchStopped = false;
    _fetchProgress = null;
    final SyncOperation running = _fetchOperation = SyncOperation(
      kind: SyncOperationKind.fetch,
      remotes: remotes ?? fetchRemotes,
    ).._fetchRemotes = remotes;
    SyncFailure? failed;
    _push?.fetching = true;
    _notify();
    StreamSubscription<ProgressEvent>? progress;
    try {
      final NetworkOperation<GitFetchResult> operation = _fetch = _inFlight(_sync.fetch(remotes: remotes));
      progress = operation.progress.listen((event) {
        _fetchProgress = running._progress = event.progress;
        _notify();
      });
      final SyncRun? syncing = _syncing;
      final GitFetchResult result = await (syncing == null ? operation.result : syncing(() => operation.result));
      _changes = _changesBesides(remotes);
      _show(_fetchedEntry(result));
    } on ZanshinFfiException catch (error) {
      failed = _fetchFailed(error, remotes);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to report.
    } finally {
      unawaited(progress?.cancel());
      running._end(failed);
      _fetchOperation = null;
      _fetch = null;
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

  /// Stops the running fetch; the toast says so, unless it is too late to stop. Nothing while none runs.
  void stopFetch() {
    if (!_fetching) {
      return;
    }
    _fetchStopped = true;
    unawaited(_fetch?.cancel());
    // jj answers a fetch that waits behind a check only once that check ends, which a login dialog can hold up for long.
    // This fetch made the check's answers out of date, so nothing is lost with it.
    unawaited(_check?.running?.cancel());
  }

  /// The app turned active: one automatic check of the default fetch remotes, under [_startAutomatic]'s rules.
  Future<void> poll() => _startAutomatic('the app turned active');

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
      onPush: _pushSent,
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
    _pushStopped = false;
    final SyncOperation running = _pushOperation = SyncOperation(
      kind: SyncOperationKind.push,
      remotes: request.remotes ?? pushRemotes,
    ).._request = request;
    SyncFailure? failed;
    _notify();
    StreamSubscription<ProgressEvent>? progress;
    try {
      final NetworkOperation<GitPushResult> operation = _windowlessPush = _inFlight(_sync.push(request.asPush));
      _pushSent(running.remotes);
      progress = operation.progress.listen((event) {
        running._progress = event.progress;
        _notify();
      });
      final SyncRun? syncing = _syncing;
      final GitPushResult result = await (syncing == null ? operation.result : syncing(() => operation.result));
      failed = _pushNowEnded(result);
      return result.failure == null;
    } on ZanshinFfiException catch (error) {
      _log.warning('the push failed: ${error.code}');
      failed = _failureOf(error);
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
      failed = (reason: '$error', recorded: false);
      _show(_pushFailedEntry((_) => '$error'));
      return false;
    } finally {
      unawaited(progress?.cancel());
      running._end(failed);
      _pushOperation = null;
      _windowlessPush = null;
      _pushing = false;
      _notify();
    }
  }

  /// Stops the push without the window; the toast says what it reached, unless it is too late to stop. Nothing while
  /// none runs.
  void stopPush() {
    if (!_pushing) {
      return;
    }
    _pushStopped = true;
    unawaited(_windowlessPush?.cancel());
  }

  /// Stops [operation] as its own Stop does ([stopFetch], [stopPush], the Push window's Stop); the project's
  /// notifications show the stop of the window's push as well. A Retry of the window's push that has not pushed yet
  /// pushes nothing. Nothing once it ended.
  void stopOperation(SyncOperation operation) {
    if (operation.ended) {
      return;
    }
    if (identical(operation, _fetchOperation)) {
      stopFetch();
    } else if (identical(operation, _pushOperation)) {
      stopPush();
    } else if (identical(operation, _sheetOperation)) {
      operation._stopping = true;
      if (operation._started) {
        _push?.cancel();
      } else {
        _sheetOperation = null;
        operation._end(null);
        _notify();
      }
    }
  }

  /// Runs the failed [operation] again as it ran: the fetch from the same remotes, the push without the window with the
  /// same request, the window's push as its sheet shows it once it planned again ([PushSheetModel.replanFailed]). The
  /// new run, or null when it cannot run now; a Retry of the window's push that cannot push ends with [operation]'s
  /// failure.
  SyncOperation? retryOperation(SyncOperation operation) {
    if (operation._request case final PushRequest request) {
      unawaited(pushNow(request));
      return _pushOperation;
    }
    if (operation.kind == SyncOperationKind.fetch) {
      unawaited(fetch(remotes: operation._fetchRemotes));
      return _fetchOperation;
    }
    final PushSheetModel? sheet = _push;
    if (sheet == null || _sheetOperation != null) {
      return null;
    }
    final SyncOperation again = _sheetOperation = SyncOperation(
      kind: SyncOperationKind.push,
      remotes: sheet.destinations,
    );
    unawaited(_pushAgain(sheet, again, operation.failure));
    return again;
  }

  /// The sheet's window went: the sheet is gone. Nothing once this model is disposed (it disposed the sheet then).
  void pushSheetClosed() {
    if (_disposed) {
      return;
    }
    if (_sheetOperation case final SyncOperation operation) {
      // Its push is cancelled with the sheet.
      _sheetOperation = null;
      operation._end(null);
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
    _leaving?.removeListener(_cancelChecks);
    _push
      ?..removeListener(_sheetChanged)
      ..dispose();
    _push = null;
    // The project closes or switches: its handle closes only after its running fetch, poll or push, so the call stops
    // here.
    _cancelRunning();
    super.dispose();
  }

  /// The project opened: reads its remotes and asks them once, so the badge does not wait for the first tick.
  Future<void> _open() async {
    await _loadRemotes();
    if (fetchRemotes.isNotEmpty) {
      await _startAutomatic('the project opened');
    }
  }

  /// One automatic check of the default fetch remotes, which [cause] starts: skipped while Zanshin is not in front or
  /// shows no window, Off, stale, a fetch runs or another check runs; a failure shows no message and leaves that
  /// remote's number.
  Future<void> _startAutomatic(String cause) async {
    final AppLifecycleState? lifecycle = WidgetsBinding.instance.lifecycleState;
    // 1Password suppresses its login dialog for an app in the background, and the check then waits until it gives up.
    final bool inFront = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!inFront || _disposed || _stale || _fetching || _check != null || remotePollInterval(_pollSetting()) == null) {
      return;
    }
    final check = _RemoteCheck(_fetches, cause);
    _check = check;
    _checks.add(check);
    await (check.background = _askInBackground(check));
  }

  /// The automatic part of [check]. A Reload that joined it goes on with it.
  Future<void> _askInBackground(_RemoteCheck check) async {
    try {
      if (fetchRemotes.isEmpty || _remotesFailed) {
        // jj may read them by now (a config file repaired outside the app), which enables Fetch and Push too.
        await _loadRemotes();
      }
      if (_remotes?.fetch case final List<String> remotes) {
        await _ask(check, remotes);
      }
    } finally {
      if (!check.reload) {
        _endCheck(check);
      }
    }
  }

  /// The check a Reload reports: the one that runs, unless its answers no longer count, else a new one.
  _RemoteCheck _checkForReload() {
    final _RemoteCheck? running = _check;
    final _RemoteCheck check;
    if (running != null && !running.cancelled && running.fetches == _fetches) {
      _log.info('Reload joins the check of the remotes that runs');
      check = running;
    } else {
      check = _RemoteCheck(_fetches, 'Reload');
    }
    _check = check..reload = true;
    _checks.add(check);
    // What it found after the setting was turned Off counts again.
    _apply(check);
    return check;
  }

  /// Reload's part of [check]: asks the remotes that jj names now and the background did not ask.
  Future<void> _askForReload(_RemoteCheck check, Future<void> graph, Future<void> remotes) async {
    try {
      await Future.wait(<Future<void>>[?check.background, remotes]);
      if (_stale) {
        // Only the graph tells whether the working copy was repaired.
        await graph;
      }
      if (_remotes?.fetch case final List<String> fresh) {
        await _ask(check, fresh);
      }
    } finally {
      _endCheck(check);
    }
  }

  void _endCheck(_RemoteCheck check) {
    _checks.remove(check);
    if (identical(_check, check)) {
      _check = null;
    }
  }

  /// Whether [check]'s answers still count: no fetch since it began, and a Reload or the setting wants them.
  bool _counts(_RemoteCheck check) =>
      !_disposed &&
      !_stale &&
      check.fetches == _fetches &&
      (check.reload || remotePollInterval(_pollSetting()) != null);

  /// Logs the start of [check] before its first remote only: one that asks no remote leaves no record.
  void _logStart(_RemoteCheck check) {
    if (check.changes.isEmpty && check.failures.isEmpty) {
      _log.info('a check of the remotes starts: ${check.cause}');
    }
  }

  /// Asks each of [remotes] that is not settled for [check], one after the other; a failure does not keep the next one
  /// from being asked.
  Future<void> _ask(_RemoteCheck check, List<String> remotes) async {
    check.remotes = remotes;
    for (final remote in remotes) {
      if (check.stopped || check.cancelled || !_counts(check)) {
        return;
      }
      if (check.settled(remote)) {
        continue;
      }
      _logStart(check);
      try {
        final NetworkOperation<List<RemoteRefChange>> call = check.running = _inFlight(_sync.remoteChanges(remote));
        check.answer(remote, await call.result);
      } on ZanshinFfiException catch (error) {
        if (error.code == 'jj.cancelled') {
          check.cancelled = true;
        } else {
          // Only a Reload shows it: the background tries again at its next check. The log gets the code alone, since
          // git's text can hold a URL.
          _log.warning('checking a remote failed: ${error.code}');
          check.fail(remote, error);
        }
        // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
      } on RepoHandleClosedError {
        check.cancelled = true;
      } finally {
        check.running = null;
      }
      _apply(check);
    }
  }

  /// Puts [check]'s answers on the badge; a remote without one keeps its number.
  void _apply(_RemoteCheck check) {
    if (_counts(check)) {
      _changes = _ofFetchRemotes(<String, List<String>>{
        ..._changes,
        for (final MapEntry<String, List<RemoteRefChange>> entry in check.changes.entries)
          entry.key: _bookmarkNames(entry.value),
      });
      _notify();
    }
  }

  /// The entries of [changes] that name a bookmark, of the default fetch remotes and in their order; a refused read does
  /// not say which those are.
  Map<String, List<String>> _ofFetchRemotes(Map<String, List<String>> changes) => <String, List<String>>{
    for (final String remote in _remotes?.fetch ?? changes.keys)
      if (changes[remote] case final List<String> names when names.isNotEmpty) remote: names,
  };

  /// What Reload's reads of the [project], the [graph] and the [remotes] found, fixed when they are done: what changes
  /// while the check still waits is not this Reload's.
  Future<_ReloadReads> _readForReload(Future<bool>? project, Future<void> graph, Future<void> remotes) async {
    final String? op = _layoutOp;
    final (List<String> fetch, List<String> push, List<String> names) = (fetchRemotes, pushRemotes, _remoteNames);
    await Future.wait(<Future<void>>[?project, graph, remotes]);
    final bool projectFailed = project != null && !await project;
    _reloadReading = false;
    _notify();
    if (_graph.error != null) {
      return (text: null, failed: false, unchanged: false);
    }
    final bool remotesFailed = _remotesFailed;
    if (projectFailed || remotesFailed) {
      // A failed read leaves its state as it was (the project) or empty (the remotes): no comparison holds.
      return (
        text: (AppLocalizations strings) => switch ((projectFailed, remotesFailed)) {
          (true, true) => strings.syncReloadReadFailedBoth,
          (true, false) => strings.syncReloadReadFailedProject,
          _ => strings.syncReloadReadFailedRemotes,
        },
        failed: true,
        unchanged: false,
      );
    }
    // Before the first layout there is no operation to compare with.
    final bool newOp = op != null && _layoutOp != op;
    final bool remotesChanged =
        !listEquals(fetch, fetchRemotes) || !listEquals(push, pushRemotes) || !listEquals(names, _remoteNames);
    if (!newOp && !remotesChanged) {
      return (text: null, failed: false, unchanged: !_stale);
    }
    return (
      text: (AppLocalizations strings) => switch ((newOp, remotesChanged)) {
        (true, true) => strings.syncReloadBoth,
        (true, false) => strings.syncReloadNewOperation,
        _ => strings.syncReloadRemotesChanged,
      },
      failed: false,
      unchanged: false,
    );
  }

  /// Shows what Reload's [reads] and its [check] found, if there is anything to say.
  void _reportReload(_ReloadReads reads, _RemoteCheck? check) {
    if (check == null || check.fetches != _fetches) {
      // The fetch shows its own message about the remotes.
      _showReload(<LocalizedText>[
        ?reads.text,
        if (check != null && check.stopped) (strings) => strings.syncReloadStopped,
      ], warned: reads.failed);
      return;
    }
    // A stop that came too late for the last answer stopped nothing.
    final bool stopped = (check.stopped && !check.answered) || check.cutShort;
    final LocalizedText? failed = stopped ? null : check.failedText;
    final parts = <LocalizedText>[
      ?reads.text,
      ...check.changedTexts,
      if (stopped) (strings) => strings.syncReloadStopped,
    ];
    if (parts.isEmpty && failed == null && reads.unchanged && check.answered) {
      parts.add((strings) => strings.syncReloadUpToDate);
    }
    _showReload(
      parts,
      reasons: failed,
      names: check.changedLines,
      warned: reads.failed || failed != null,
      cutShort: check.cutShort,
    );
  }

  /// Shows Reload's message of [parts] and then the [reasons] why remotes could not be checked, if any; the list names
  /// the changed refs' [names] between the two. [cutShort] when leaving may have stopped it.
  void _showReload(
    List<LocalizedText> parts, {
    required bool warned,
    LocalizedText? reasons,
    List<InlineSpan> names = const <InlineSpan>[],
    bool cutShort = false,
  }) {
    if (parts.isEmpty && reasons == null) {
      return;
    }
    final ShellToastEntry entry = _reloadedEntry(parts, reasons: reasons, names: names, warned: warned);
    if (cutShort) {
      unawaited(_cancelled(entry));
    } else {
      _show(entry);
    }
  }

  /// Cancels the fetch, checks and pushes in flight, and the open sheet's.
  void _cancelRunning() {
    _check?.cancelled = true;
    for (final NetworkOperation<Object?> operation in _running.toList()) {
      unawaited(operation.cancel());
    }
    _push?.cancelRunning();
  }

  /// Stops the check in flight: the project is about to be left (a fetch or push runs on, the leave sheet asks about it),
  /// or a push made a check in the background out of date.
  void _cancelChecks() {
    _check?.cancelled = true;
    unawaited(_check?.running?.cancel());
  }

  /// Reports the fetch from [remotes] (null: the default ones) that [error] ended: the user's stop, the cancel of
  /// [dispose] once the project closed or switched, or jj's refusal (a stale working copy's has its own notice). How it
  /// failed; null for a cancel.
  SyncFailure? _fetchFailed(ZanshinFfiException error, List<String>? remotes) {
    _log.warning('the fetch failed: ${error.code}');
    if (error.code == 'jj.cancelled') {
      if (_fetchStopped) {
        _show(_fetchStoppedEntry());
      } else {
        unawaited(_cancelled(_fetchFailedEntry(error, remotes)));
      }
    } else if (error.code != 'jj.stale_working_copy') {
      _show(_fetchFailedEntry(error, remotes));
    }
    return _failureOf(error);
  }

  /// Reports the [result] of [pushNow]'s push: the push toast while recorded, the user's stop, the cancel of [dispose]
  /// once the project closed or switched, or jj's refusal. How it failed; null for a success, a stop or a cancel.
  SyncFailure? _pushNowEnded(GitPushResult result) {
    final PushFailure? failure = result.failure;
    if (failure == null || result.recorded) {
      _pushed(<GitPushResult>[result]);
    } else if (failure.kind == PushFailureKind.cancelled && _pushStopped) {
      _show(_pushStoppedEntry(reachedRemotes(result)));
    } else if (failure.kind == PushFailureKind.cancelled) {
      unawaited(_cancelled(_pushRefusedEntry(failure)));
    } else {
      _show(_pushRefusedEntry(failure));
    }
    return failure == null || failure.kind == PushFailureKind.cancelled
        ? null
        : (reason: _pushFailureText(failure), recorded: result.recorded);
  }

  /// The Retry of the window's push in [sheet] as [operation]: plans again, then pushes, unless the leave stopped it
  /// meanwhile; one that cannot push ends with the earlier [failure].
  Future<void> _pushAgain(PushSheetModel sheet, SyncOperation operation, SyncFailure? failure) async {
    if (await sheet.replanFailed() && !operation.ended) {
      await sheet.push();
    }
    if (!operation._started && !operation.ended) {
      if (identical(_sheetOperation, operation)) {
        _sheetOperation = null;
      }
      operation._end(failure);
      _notify();
    }
  }

  /// Follows the window's push in [operations] from its start until the sheet leaves the pushing state or closes; true
  /// while it runs or as it ends, so listeners hear its progress and its end.
  bool _followSheetPush() {
    final PushSheetModel? sheet = _push;
    if (sheet == null) {
      return false;
    }
    if (sheet.phase == PushSheetPhase.pushing && !sheet.closing) {
      final List<String> remotes = sheet.destinations;
      (_sheetOperation ??= SyncOperation(kind: SyncOperationKind.push, remotes: remotes))
        // A Retry can have waited until the sheet had read other remotes, or send only what is left.
        .._remotes = remotes
        .._started = true
        .._progress = sheet.progress;
      return true;
    }
    final SyncOperation? operation = _sheetOperation;
    if (operation == null || !operation._started) {
      return false;
    }
    _sheetOperation = null;
    final SyncFailure? failed = _sheetFailure(sheet);
    operation._end(failed);
    if (failed != null && operation.watched) {
      // The project may be left once the user answers, and the window with it.
      _show(_pushFailedEntry((_) => failed.reason));
    }
    if (sheet.stopped case final List<String> reached when operation._stopping) {
      _show(_pushStoppedEntry(reached, later: sheet.outcome?.later ?? false));
    }
    return true;
  }

  /// How the push that [sheet] just ended failed: in part, refused, or with nothing sent because jj would have pushed to
  /// other remotes than shown. Null for a full success, which closes the sheet, for an early push that found nothing to
  /// send, and for a stop or a cancel.
  SyncFailure? _sheetFailure(PushSheetModel sheet) {
    if (sheet.closing || sheet.stopped != null) {
      return null;
    }
    if (sheet.outcome case PushOutcome(:final PushFailure failure, :final int recorded)) {
      return (reason: _pushFailureText(failure), recorded: recorded > 0);
    }
    if (sheet.pushError case final ZanshinFfiException refused) {
      return _failureOf(refused);
    }
    return sheet.wentElsewhere ? (reason: platformStrings().pushRemotesChanged, recorded: false) : null;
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

  /// The remote changes a fetch from [fetched] leaves: those of the other remotes; none after a default fetch.
  Map<String, List<String>> _changesBesides(List<String>? fetched) => <String, List<String>>{
    if (fetched != null)
      for (final MapEntry<String, List<String>> entry in _changes.entries)
        if (!fetched.contains(entry.key)) entry.key: entry.value,
  };

  /// Whether a fetch may run, from [remotes] or, when null, from the default fetch remotes.
  bool _canFetch(List<String>? remotes) =>
      !_stale && !_fetching && !_pushing && !_sheetPushing && (remotes ?? fetchRemotes).isNotEmpty;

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
    try {
      _remotes = (
        fetch: await _read('git fetch remotes', _sync.fetchRemotes),
        push: await _read('git push remotes', _sync.pushRemotes),
        names: await _read('remotes', _sync.remoteNames),
      );
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: the last answer stays.
      return;
    }
    // A remote no longer fetched keeps no findings.
    _changes = _ofFetchRemotes(_changes);
    _notify();
  }

  /// Reload's message of [parts], then the [reasons] why remotes could not be checked; [warned] when a read or the check
  /// of a remote failed. The list names the refs' [names] between the two.
  ShellToastEntry _reloadedEntry(
    List<LocalizedText> parts, {
    required LocalizedText? reasons,
    required List<InlineSpan> names,
    required bool warned,
  }) {
    final ZsToastTone tone = warned ? ZsToastTone.warn : ZsToastTone.success;
    String said(BuildContext context, List<LocalizedText> texts) =>
        texts.map((part) => part(context.l10n)).join(' · '); // l10n-ignore: separator
    return ShellToastEntry(
      tone: tone,
      warned: warned,
      // A Reload that names refs is a result, as a fetch is: a later one keeps its row.
      kind: warned && names.isEmpty ? ShellToastKind.syncReloadReadFailed : null,
      listText: names.isEmpty
          ? null
          : (context) => (
              message: TextSpan(text: said(context, parts)),
              names: names,
              // git's lines, in mono as the toast's tooltip shows them.
              after: reasons == null ? null : TextSpan(text: reasons(context.l10n), style: ZsType.id),
            ),
      build: (context, dismiss) {
        final String text = said(context, <LocalizedText>[...parts, ?reasons]);
        return ZsToast(
          tone: tone,
          message: TextSpan(text: text),
          maxLines: toastMostLines,
          // The toast cuts what comes after its last line.
          tooltip: warned ? text : null,
          tooltipMono: true,
          onDismiss: dismiss,
          identifier: 'sync-toast',
        );
      },
    );
  }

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
    final List<GitRefUpdate> changedBookmarks = result.changedBookmarks;
    final names = <InlineSpan>[
      for (final GitRefUpdate ref in changedBookmarks) _fetchedLine(RefKind.bookmark, ref),
      for (final GitRefUpdate ref in result.changedTags) _fetchedLine(RefKind.tag, ref),
    ];
    final bool nothing = names.isEmpty && result.mutation.abandonedChangeIds.isEmpty && result.numRewritten == 0;
    InlineSpan said(BuildContext context) => TextSpan(
      text: nothing
          ? 'Nothing changed.' // l10n-ignore: jj's text
          : context.l10n.toastFetched(changedBookmarks.length, result.remotes.join(', ')),
    );
    return ShellToastEntry(
      tone: warned ? ZsToastTone.warn : ZsToastTone.success,
      warned: warned,
      listText: names.isEmpty
          ? null
          : (context) => (
              message: said(context),
              names: names,
              after: warned ? toastWithWarnings(ZsColors.of(context), null, result.warnings, warn: true) : null,
            ),
      build: (context, dismiss) {
        final InlineSpan text = said(context);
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

  ShellToastEntry _fetchStoppedEntry() => ShellToastEntry(
    tone: ZsToastTone.success,
    build: (context, dismiss) => ZsToast(
      message: TextSpan(text: context.l10n.syncFetchStopped),
      onDismiss: dismiss,
      identifier: 'sync-toast',
    ),
  );

  /// The neutral message of a push the user stopped, naming the remotes it [reached]; [later] after an earlier push of the
  /// same click.
  ShellToastEntry _pushStoppedEntry(List<String> reached, {bool later = false}) => ShellToastEntry(
    tone: ZsToastTone.success,
    build: (context, dismiss) => ZsToast(
      message: TextSpan(text: pushStoppedText(context.l10n, reached, later: later)),
      maxLines: toastMostLines,
      onDismiss: dismiss,
      identifier: 'sync-toast',
    ),
  );

  /// A failed fetch's message; its Retry fetches from [remotes] again, else from the default fetch remotes.
  ShellToastEntry _fetchFailedEntry(ZanshinFfiException error, List<String>? remotes) => ShellToastEntry(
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
          if (_canFetch(remotes))
            ZsToastAction(
              label: strings.toastRetry,
              tooltip: strings.tipRetryFetch,
              cmd: fetchCommand(remotes),
              identifier: 'sync-toast-retry',
              onPressed: () {
                dismiss();
                unawaited(fetch(remotes: remotes));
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
    _timer = interval == null ? null : Timer.periodic(interval, (_) => unawaited(_startAutomatic('the timer')));
    if (interval == null) {
      // Nothing would keep the badge up to date.
      _changes = const <String, List<String>>{};
      _notify();
    }
  }

  void _sheetChanged() {
    final bool followed = _followSheetPush();
    final pushing = _push?.phase == PushSheetPhase.pushing;
    if (pushing != _sheetPushing || followed) {
      _sheetPushing = pushing;
      _notify();
    }
  }

  /// A push to [remotes] was sent: the checks that run no longer count what those remotes say, and the one in the
  /// background ends. A Reload's goes on, as the user waits for its message.
  void _pushSent(List<String> remotes) {
    for (final _RemoteCheck check in _checks) {
      check.pushedTo(remotes);
    }
    if (_check?.reload == false) {
      _cancelChecks();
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

  ShellToastEntry _pushRefusedEntry(PushFailure failure) => _pushFailedEntry((_) => _pushFailureText(failure));

  /// Reports the pushes of one click that ran, with what they answered in order; none when jj refused the first one.
  void _pushed(List<GitPushResult> results) {
    final List<GitPushResult> told = results.where((result) => result.failure == null || result.recorded).toList();
    if (told.isNotEmpty) {
      _show(_pushedEntry(told, head: results.last.newOpId));
    }
    // The sheet that shows its push's failure went with the project; a cancel is no failure then.
    final PushFailure? failure = results.lastOrNull?.failure;
    if (_disposed && failure != null && failure.kind != PushFailureKind.cancelled) {
      _show(_pushRefusedEntry(failure));
    }
  }

  /// The message of [results], which left the op-log head at [head].
  ShellToastEntry _pushedEntry(List<GitPushResult> results, {required String head}) {
    final List<GitPushResult> recorded = results.where((result) => result.recorded).toList();
    final List<ZanshinWarning> all = results.expand((result) => result.warnings).toList();
    final bool warned = all.isNotEmpty;
    // Before the graph reloads, its layout still shows the operation it saw when the push came back.
    final String? seen = _layoutOp;
    return ShellToastEntry(
      tone: warned ? ZsToastTone.warn : ZsToastTone.success,
      warned: warned,
      listenable: _graph,
      listText: warned
          ? (context) => (
              message: toastWithWarnings(ZsColors.of(context), _pushedText(context, results), all),
              names: const <InlineSpan>[],
              after: null,
            )
          : null,
      build: (context, dismiss) {
        final AppLocalizations strings = context.l10n;
        final String? op = _layoutOp;
        // Undo only while the push is still the current operation (DS components/overlays/Toast.prompt.md:23).
        final bool undo = recorded.isNotEmpty && (op == head || op == seen);
        final InlineSpan text = _pushedText(context, results);
        final List<ZanshinWarning> warnings = _summedUpWarnings(strings, results, all);
        final (:int maxLines, :InlineSpan? lead) = toastLines(text, warnings);
        return ZsToast(
          tone: warned ? ZsToastTone.warn : ZsToastTone.success,
          message: toastWithWarnings(ZsColors.of(context), text, warnings),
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
                  unawaited(_undo(recorded, head: head));
                },
              ),
          ],
          onDismiss: dismiss,
          identifier: 'sync-toast',
        );
      },
    );
  }

  /// `jj undo` of each of the recorded [pushes] of one click, which left the op-log head at [head], while that is still
  /// the head and nothing but them and their signing came since the first one; else the warn toast says nothing happened.
  Future<void> _undo(List<GitPushResult> pushes, {required String head}) async {
    if (_disposed) {
      return;
    }
    final ids = <String>[for (final push in pushes) push.newOpId];
    int? steps = 1;
    // Of a single push that is still the head, the graph's own comparison says enough.
    if (ids.length > 1 || ids.single != head) {
      // Each push can have signed before it, and the one that failed after them too.
      final List<Operation>? log = await _newestOperations(ids.length * 2);
      if (log == null) {
        return;
      }
      // The signing of another program's push looks like this click's own: only the head tells them apart.
      steps = log.first.id == head ? undoSteps(log, ids) : null;
    }
    final GraphActionResult undone = steps == null
        ? const GraphActionDisabled(GraphDisabledReason.foreignOperation)
        : await _graph.undoOperation(
            head,
            GraphLoggedOperation(head, pushes.map((push) => push.description).nonNulls.join('; ')),
            steps: steps,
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

  /// The newest [limit] operations; null when jj refused to read them, which a toast says (a stale working copy has its
  /// own notice), or when the project closed.
  Future<List<Operation>?> _newestOperations(int limit) async {
    try {
      return await _sync.operations(limit: limit);
    } on ZanshinFfiException catch (error) {
      _log.warning('reading the operations to undo failed: ${error.code}');
      if (error.code != 'jj.stale_working_copy' && !_disposed) {
        _show(
          ShellToastEntry(
            tone: ZsToastTone.error,
            build: (context, dismiss) => ZsToast(
              tone: ZsToastTone.error,
              message: TextSpan(text: <String>[error.context ?? error.code, ...error.hints].join('\n')),
              maxLines: toastMostLines,
              onDismiss: dismiss,
              identifier: 'sync-toast',
            ),
          ),
        );
      }
      return null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  /// Shows [entry], of a check that leaving stopped, only if the project stays open after all: the path was no project,
  /// or the user kept this one. The project's next read waits its turn behind that switch, so it tells. A fetch or push
  /// that [dispose] cancelled shows nothing: this model is disposed by then.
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

/// A push or a fetch.
enum SyncOperationKind {
  /// `jj git push`.
  push,

  /// `jj git fetch`.
  fetch,
}

/// A push or fetch the user started, which leaving the project waits for or stops ([SyncModel.operations]). It runs
/// until [ended]; it failed when [failure] is set. A stop or a cancel is no failure.
class SyncOperation extends LeaveOperation {
  /// A [kind] to or from [remotes] that runs at [progress], or that failed with [failure]; [SyncModel] makes the real
  /// ones, the catalogue such states.
  SyncOperation({required this.kind, required this._remotes, this._progress, SyncFailure? failure})
    : _failure = failure,
      _ended = failure != null;

  /// A push or a fetch.
  final SyncOperationKind kind;

  List<String> _remotes;
  double? _progress;
  SyncFailure? _failure;
  bool _ended;

  /// A fetch's remotes as asked for; null for the default fetch remotes.
  List<String>? _fetchRemotes;

  /// The request of a push without the window; null for the others.
  PushRequest? _request;

  /// Whether the window's push started, which a Retry waits for.
  var _started = false;

  /// Whether the leave stopped the window's push.
  var _stopping = false;

  /// The remotes it pushes to or fetches from.
  List<String> get remotes => _remotes;

  @override
  double? get progress => _progress;

  @override
  SyncFailure? get failure => _failure;

  @override
  bool get ended => _ended;

  @override
  bool get canStop => true;

  void _end(SyncFailure? failure) {
    _ended = true;
    _failure = failure;
  }
}

/// How [error] failed a fetch or push: jj's text, nothing recorded; null for a cancel, which is no failure.
SyncFailure? _failureOf(ZanshinFfiException error) => error.code == 'jj.cancelled'
    ? null
    : (reason: <String>[error.context ?? error.code, ...error.hints].join('\n'), recorded: false);

/// jj's text of a push's [failure]: its message, then its hint.
String _pushFailureText(PushFailure failure) => <String>[failure.message, ?failure.hint].join('\n');

/// jj's line for a ref (`print_imported_changes` and `RefStatus::output`, cli/src/git_util.rs @ v0.48.0):
/// `<kind>: <symbol> <status>`, with one space where jj pads the symbols to one width: the list is too narrow for columns.
/// The name shows without jj's quotes, as everywhere in the interface.
InlineSpan _refLine(RefKind kind, String name, String remote, String status) => TextSpan(
  children: <InlineSpan>[
    TextSpan(text: '${kind.name}: '), // l10n-ignore: jj's text
    ShellRefSpan(ShellRef(kind, name, remote: remote), text: shownRefName(name, remote)),
    TextSpan(text: ' $status'), // l10n-ignore: jj's text
  ],
);

/// jj's line of a fetch for [ref], with the status `[new] untracked`.
InlineSpan _fetchedLine(RefKind kind, GitRefUpdate ref) => _refLine(
  kind,
  ref.name,
  ref.remote,
  // l10n-ignore: jj's text
  '[${switch (ref.kind) {
    GitRefUpdateKind.created => 'new',
    GitRefUpdateKind.updated => 'updated',
    GitRefUpdateKind.deleted => 'deleted',
  }}] ${ref.tracked ? 'tracked' : 'untracked'}',
);

/// jj's line of a check for [change] on [remote], with the status `[updated]`.
InlineSpan _checkedLine(RemoteRefChange change, String remote) => _refLine(
  switch (change.kind) {
    RemoteRefKind.bookmark => RefKind.bookmark,
    RemoteRefKind.tag => RefKind.tag,
  },
  change.name,
  remote,
  switch (change.change) {
    RemoteRefChangeKind.created => '[new]', // l10n-ignore: jj's text
    RemoteRefChangeKind.moved => '[updated]', // l10n-ignore: jj's text
    RemoteRefChangeKind.deleted => '[deleted]', // l10n-ignore: jj's text
  },
);

/// What [changes] on [remote] say in Reload's message; there is at least one.
String _remoteChangedText(AppLocalizations strings, String remote, List<RemoteRefChange> changes) {
  final int bookmarks = _bookmarkNames(changes).length;
  final int tags = changes.length - bookmarks;
  return switch ((bookmarks, tags)) {
    (_, 0) => strings.syncReloadBookmarksChanged(bookmarks, remote),
    (0, _) => strings.syncReloadTagsChanged(tags, remote),
    _ => strings.syncReloadBookmarksAndTagsChanged(bookmarks, tags, remote),
  };
}

/// The names of the refs [results] pushed, with their kind, by the remotes they went to ("origin, upstream"), in the
/// order of the results. A bookmark and a tag of one name that went to the same remotes are named once, as the first of
/// them.
Map<String, Map<String, RefKind>> _pushedNamesByRemotes(List<GitPushResult> results) {
  final went = <({PushRefKind kind, String name}), List<String>>{};
  for (final PushRemote remote in results.expand((result) => result.remotes)) {
    for (final PushRef ref in remote.refs.where((ref) => ref.status == PushRefStatus.pushed)) {
      (went[(kind: ref.kind, name: ref.name)] ??= <String>[]).add(remote.name);
    }
  }
  final names = <String, Map<String, RefKind>>{};
  for (final MapEntry<({PushRefKind kind, String name}), List<String>>(key: (:kind, :name), value: remotes)
      in went.entries) {
    (names[remotes.join(', ')] ??= <String, RefKind>{}).putIfAbsent(
      name,
      () => switch (kind) {
        PushRefKind.bookmark => RefKind.bookmark,
        PushRefKind.tag => RefKind.tag,
      },
    );
  }
  return names;
}

/// What the toast and the list's row say of [results] before jj's warnings: each ref with the remotes it went to.
InlineSpan _pushedText(BuildContext context, List<GitPushResult> results) {
  final Map<String, Map<String, RefKind>> pushed = _pushedNamesByRemotes(results);
  if (pushed.isEmpty) {
    return const TextSpan(text: 'Nothing changed.'); // l10n-ignore: jj's text
  }
  final AppLocalizations strings = context.l10n;
  final ZsColors colors = ZsColors.of(context);
  final List<String> remotes = pushed.keys.toList();
  final String message = <String>[
    strings.toastPushed(toastSlot(0), remotes.first),
    for (var i = 1; i < remotes.length; i++) strings.toastPushedMore(toastSlot(i), remotes[i]),
  ].join();
  return toastSpan(message, <InlineSpan>[
    for (final Map<String, RefKind> names in pushed.values)
      toastList(strings, <InlineSpan>[
        for (final MapEntry<String, RefKind>(key: name, value: kind) in names.entries)
          toastMono(colors, name, ref: ShellRef(kind, name)),
      ]),
  ]);
}

/// From this many refs of one kind skipped for the same reasons, on one remote where they name it, the push toast says
/// their number.
const _summedUpFrom = 3;

/// A group of skipped refs: their kind, why jj refused them (null: a commit of each is not ready), and the remote that
/// the refusal names or the reasons why the commits are not ready.
typedef _SkippedGroup = (PushRefKind kind, PushRefusalKind? refusal, String detail);

/// The [warnings] of [results] as the push toast says them: the warnings about [_summedUpFrom] or more skipped refs of
/// one group all become the same clause, which [toastWithWarnings] shows once; the others keep jj's text.
List<ZanshinWarning> _summedUpWarnings(
  AppLocalizations strings,
  List<GitPushResult> results,
  List<ZanshinWarning> warnings,
) {
  // The names are counted, not the messages: for one ref jj can name another commit on another remote.
  final groups = <_SkippedGroup, ({Set<String> names, Set<String> messages})>{};
  for (final PushRemote remote in results.expand((result) => result.remotes)) {
    for (final PushRef ref in remote.refs) {
      if (_skipOf(strings, ref, remote.name) case (final _SkippedGroup group, final String message)) {
        groups.putIfAbsent(group, () => (names: <String>{}, messages: <String>{}))
          ..names.add(ref.name)
          ..messages.add(message);
      }
    }
  }
  final clauses = <String, String>{
    for (final MapEntry(key: _SkippedGroup group, value: (:Set<String> names, :Set<String> messages)) in groups.entries)
      if (names.length >= _summedUpFrom)
        for (final String message in messages) message: _skippedText(strings, group, names.length),
  };
  return <ZanshinWarning>[
    for (final warning in warnings)
      ZanshinWarning(code: warning.code, message: clauses[warning.message] ?? warning.message),
  ];
}

/// The group of [ref] on [remote] and jj's message about it; null for a ref that was not skipped.
(_SkippedGroup, String message)? _skipOf(AppLocalizations strings, PushRef ref, String remote) => switch (ref) {
  PushRef(refusal: PushRefusal(:final PushRefusalKind kind, :final String message)) => (
    (ref.kind, kind, _remoteIn(kind, remote)),
    message,
  ),
  PushRef(rejection: PushCommitRejection(:final List<PushRejectReason> reasonKinds, :final String message)) => (
    (ref.kind, null, _reasonsText(strings, reasonKinds)),
    message,
  ),
  _ => null,
};

/// [remote] where [reason] names it, else empty: such a reason is the same on every remote, so its refs count once.
String _remoteIn(PushRefusalKind reason, String remote) => switch (reason) {
  PushRefusalKind.localConflicted || PushRefusalKind.deleted => '',
  PushRefusalKind.newRemote || PushRefusalKind.remoteUntracked || PushRefusalKind.remoteConflicted => remote,
};

/// Why a commit is not ready: its [reasons], at least one, joined as jj joins them.
String _reasonsText(AppLocalizations strings, List<PushRejectReason> reasons) => <String>[
  for (final PushRejectReason reason in reasons)
    switch (reason) {
      PushRejectReason.noDescription => strings.toastPushReasonNoDescription,
      PushRejectReason.noAuthor => strings.toastPushReasonNoAuthor,
      PushRejectReason.conflicts => strings.toastPushReasonConflicts,
      PushRejectReason.private => strings.toastPushReasonPrivate,
    },
].reduce(strings.toastListAnd);

/// What the push toast says of the [count] refs of [group].
String _skippedText(AppLocalizations strings, _SkippedGroup group, int count) {
  final (PushRefKind kind, PushRefusalKind? refusal, String detail) = group;
  return switch (refusal) {
    null => strings.toastPushSkippedNotReady(count, kind.name, detail),
    PushRefusalKind.newRemote => strings.toastPushSkippedNew(count, kind.name, detail),
    PushRefusalKind.remoteUntracked => strings.toastPushSkippedUntracked(count, kind.name, detail),
    PushRefusalKind.localConflicted => strings.toastPushSkippedConflicted(count, kind.name),
    PushRefusalKind.remoteConflicted => strings.toastPushSkippedRemoteConflicted(count, kind.name, detail),
    PushRefusalKind.deleted => strings.toastPushSkippedDeleted(count, kind.name),
  };
}
