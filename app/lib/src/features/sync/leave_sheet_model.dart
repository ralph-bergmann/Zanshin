// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../projects/projects_work.dart';
import '../window/active_window_tracker.dart';
import '../window/app_windows.dart';
import '../window/leave_operation.dart';
import 'sync_model.dart';

/// The app's leave sheet: before the project window closes, the app switches to another project or quits while a push
/// or fetch the user started runs, and before the Projects window closes, opens a project or the app quits while a
/// clone or creation runs, it asks whether to wait for them or stop them.
///
/// - **Sources:** the open project's push and fetch ([attach], by the project's scope) and the Projects window's clone
///   or creation ([startWork], [workChanged], [endWork]).
/// - **Asking:** [ask], the leave guard ([AppWindows.addLeaveGuard]), asks about the push and fetch on the project
///   window; a quit also about the clone or creation, on the Projects window when only they run, else on the key
///   window of the two (the project window when neither is key). [askProjectsClose] asks about the clone or creation
///   on the Projects window; [askProjectsOpen], before that window opens a project while its clone or creation runs,
///   asks there about them and the push and fetch, and while it shows ([opening]) a clone or creation that ends is only
///   listed, as it is while the sheet of a quit or of the project window's close shows ([closesProject]).
///   With none of its operations running an ask lets the leave go at once. Else a second ask
///   while the sheet shows is refused and brings the sheet's [window] to the front. Only the Projects window's close
///   sheet gives way: a quit takes it over, since quitting closes that window too, and a switch of the project asks in
///   its place, on the same window. The close is held meanwhile and comes back after the switch's answer, as it was; it
///   leaves then when its clone or creation is through.
/// - **Answers:** [cancel] keeps everything open; [wait] waits for the operations; [stop] stops them as their own Stop
///   does ([SyncModel.stopOperation], [ProjectsOperation.stop]), then leaves. Once every operation ended without a
///   failure it leaves; a failure turns the sheet to [LeavePhase.failed]: [cancel] keeps everything open, [retry] runs
///   the failed ones again and waits ([SyncModel.retryOperation], [ProjectsOperation.retry]), [leaveAnyway] leaves.
///   An operation that starts while the sheet shows a failure does not replace the failure; [leaveAnyway] asks about it
///   first while it runs.
/// - **For the Projects window,** which shows its failures in dialogs of its own: [onProjectsWindow] and [covers] tell
///   it to wait, [ProjectsOperation.seen] and [ProjectsOperation.answered] what the user learned and decided here.
/// - **A project that goes** (its scope detaches) takes its push and fetch off the sheet; with none left a pending
///   leave goes. **The Projects window going** ([projectsWindowGone]) keeps its clone or creation watched until it
///   ends, so a later quit still asks; a sheet shown on it moves to the project window, and a close held under a switch
///   goes. [dispose] lets every pending leave go.
class LeaveSheetModel extends ChangeNotifier implements ProjectsWork {
  /// Registers the leave guard in [windows] and follows [sync]'s operations at once, when given; the tracker tells the
  /// key window.
  LeaveSheetModel({required AppWindows windows, SyncModel? sync, this._tracker}) : _windows = windows {
    _removeGuard = windows.addLeaveGuard(ask, window: _windowOf);
    if (sync != null) {
      attach(sync);
    }
  }

  /// Whether an ask about the push and fetch ([sync]) and the clone or creation ([work]) is about [operation].
  static bool _covers(LeaveOperation operation, {required bool sync, required bool work}) =>
      operation is ProjectsOperation ? work : sync;

  final AppWindows _windows;
  final ActiveWindowTracker? _tracker;
  late final VoidCallback _removeGuard;

  /// The Projects window's running clone or creation.
  final _work = <ProjectsOperation>[];

  /// The open project's push and fetch.
  SyncModel? _sync;

  /// The pending answer while the sheet asks, waits or shows a failure.
  Completer<bool>? _answer;
  LeaveKind _kind = LeaveKind.close;
  String _window = mainWindowKey;

  /// Whether the shown ask is about the push and fetch, and about the clone or creation.
  var _coversSync = true;
  var _coversWork = false;
  LeavePhase _phase = LeavePhase.asking;
  var _operations = const <LeaveOperation>[];

  /// The clones and creations whose failure this ask made known, until the user answers it.
  var _failed = <ProjectsOperation>[];

  /// Whether the user stopped the operations: their end leaves, whatever it was.
  var _stopping = false;
  var _closing = false;

  /// The Projects window's close ask while a switch asks in its place.
  _HeldClose? _held;

  /// Whether the Projects window went since its last report: a sheet about its work then shows on the project window.
  var _projectsGone = false;

  /// Whether the sheet shows: it asks, waits or shows a failure, or it plays its exit ([closing]).
  bool get shown => _answer != null || _closing;

  /// Whether the sheet plays its exit after an answer; [closed] ends it.
  bool get closing => _closing;

  /// The leave the sheet asks about.
  LeaveKind get kind => _kind;

  /// The window the sheet shows on: [mainWindowKey] or [projectsWindowKey].
  String get window => _window;

  /// What the sheet shows.
  LeavePhase get phase => _phase;

  /// The operations the sheet asks or waits about, pushes first, then the fetch, then the clone or creation; the
  /// failed ones in [LeavePhase.failed].
  List<LeaveOperation> get operations => _operations;

  @override
  bool get opening => _answer != null && _kind == LeaveKind.open;

  @override
  bool get closesProject =>
      // The Projects window's own close does not cover the project's push and fetch.
      _answer != null && _coversSync && (_kind == LeaveKind.close || _kind == LeaveKind.quit);

  @override
  bool get working => workingBesides(null);

  @override
  bool get onProjectsWindow => shown && _window == projectsWindowKey;

  @override
  bool workingBesides(ProjectsOperation? operation) =>
      _running(sync: false, work: true).any((running) => !identical(running, operation));

  @override
  bool covers(ProjectsOperation operation) =>
      _answer != null &&
      (_operations.contains(operation) ||
          _failed.contains(operation) ||
          (_held?.operations.contains(operation) ?? false) ||
          (_held?.failed.contains(operation) ?? false));

  /// Follows [sync]'s push and fetch from now on, instead of another project's; the returned callback stops it again
  /// and takes them off the sheet, unless another project's came since.
  VoidCallback attach(SyncModel sync) {
    if (!identical(_sync, sync)) {
      _detachSync();
      _sync = sync..addListener(_changed);
    }
    return () {
      if (identical(_sync, sync)) {
        _detachSync();
      }
    };
  }

  /// The leave guard: true lets the [kind] of leave go. With nothing running, true at once; else the sheet asks. A quit
  /// asks about the Projects window's clone or creation too.
  Future<bool> ask(LeaveKind kind) => _ask(kind, sync: true, work: kind == LeaveKind.quit);

  @override
  Future<bool> askProjectsClose() {
    _projectsGone = false;
    return _ask(LeaveKind.close, sync: false, work: true);
  }

  @override
  Future<bool> askProjectsOpen() {
    _projectsGone = false;
    if (!working) {
      return Future<bool>.value(true);
    }
    return _ask(LeaveKind.open, sync: true, work: true, window: projectsWindowKey);
  }

  @override
  void startWork(ProjectsOperation operation) {
    _projectsGone = false;
    _work.add(operation);
    _changed();
  }

  @override
  void workChanged() => _changed();

  @override
  void endWork(ProjectsOperation operation, {SyncFailure? failure}) {
    operation.end(failure: failure);
    _work.remove(operation);
    _changed();
  }

  @override
  void projectsWindowGone() {
    _projectsGone = true;
    _held?.answer.complete(true);
    _held = null;
    // The window's widgets are being taken down in this frame: the sheet moves once the frame is through.
    scheduleMicrotask(() {
      if (_answer == null || _window != projectsWindowKey || _operations.isEmpty) {
        return;
      }
      _window = mainWindowKey;
      _windows.raise(_window);
      notifyListeners();
    });
  }

  /// Cancel, Keep Open and Esc: everything stays open; a running operation runs on.
  void cancel() => _settle(false);

  /// Wait: waits for the operations, then leaves. Nothing more while it already waits.
  void wait() {
    if (_answer == null || _phase != LeavePhase.asking) {
      return;
    }
    _phase = LeavePhase.waiting;
    notifyListeners();
  }

  /// Stop: stops the operations, then leaves once they ended.
  void stop() {
    if (_answer == null || _phase == LeavePhase.failed) {
      return;
    }
    _stopping = true;
    _phase = LeavePhase.waiting;
    _operations.forEach(_stopOne);
    _changed();
  }

  /// Retry: runs the failed operations again and waits for them. Stays failed when none can run.
  void retry() {
    if (_answer == null || _phase != LeavePhase.failed) {
      return;
    }
    final again = <LeaveOperation>[for (final LeaveOperation operation in _operations) ?_retryOne(operation)];
    if (again.isEmpty) {
      return;
    }
    for (final operation in again) {
      operation.watched = true;
    }
    _answerFailed();
    _operations = again;
    _phase = LeavePhase.waiting;
    _changed();
  }

  /// Close Anyway, Switch Anyway, Quit Anyway: leaves although an operation failed. An operation the ask covers that
  /// started meanwhile and still runs is asked about first.
  void leaveAnyway() {
    if (_answer == null) {
      return;
    }
    final List<LeaveOperation> running = _running(sync: _coversSync, work: _coversWork);
    if (running.isEmpty) {
      _settle(true);
      return;
    }
    for (final operation in running) {
      operation.watched = true;
    }
    _operations = running;
    _phase = LeavePhase.asking;
    notifyListeners();
  }

  /// The sheet's exit ended.
  void closed() {
    if (!_closing) {
      return;
    }
    _closing = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _removeGuard();
    _sync?.removeListener(_changed);
    // Nothing is left to ask about: no pending leave waits any longer.
    _answer?.complete(true);
    _answer = null;
    _held?.answer.complete(true);
    _held = null;
    super.dispose();
  }

  /// Asks about the operations of the sources [sync] and [work] cover, on [window] when given.
  Future<bool> _ask(LeaveKind kind, {required bool sync, required bool work, String? window}) {
    final List<LeaveOperation> running = _running(sync: sync, work: work);
    if (_answer case final Completer<bool> shown) {
      if (kind == LeaveKind.quit && !_coversSync && running.isNotEmpty) {
        // The Projects window's close sheet: the quit asks instead, as quitting closes that window too.
        _answer = null;
        _unwatch();
        shown.complete(false);
      } else if (kind == LeaveKind.switchProject && !_coversSync && running.isNotEmpty) {
        // The Projects window's close sheet: refusing would read as the user's Cancel of a question nobody saw.
        _held = (answer: shown, phase: _phase, operations: _operations, failed: _failed, stopping: _stopping);
      } else if (_held == null &&
          running.isEmpty &&
          !_operations.any((operation) => operation.failure != null && _covers(operation, sync: sync, work: work))) {
        // Nothing it asks about runs or failed: a clone's own switch after Wait goes, say.
        return Future<bool>.value(true);
      } else {
        _windows.raise(_window);
        return Future<bool>.value(false);
      }
    }
    if (running.isEmpty) {
      return Future<bool>.value(true);
    }
    for (final operation in running) {
      operation.watched = true;
    }
    final Completer<bool> answer = _answer = Completer<bool>();
    _kind = kind;
    _coversSync = sync;
    _coversWork = work;
    if (_held == null) {
      _window = window ?? _windowFor(running);
    }
    _phase = LeavePhase.asking;
    _operations = running;
    _failed = <ProjectsOperation>[];
    _stopping = false;
    _closing = false;
    _windows.raise(_window);
    notifyListeners();
    return answer.future;
  }

  /// The operations of the sources an ask covers that have not ended, pushes first, then the fetch, then the clone or
  /// creation.
  List<LeaveOperation> _running({required bool sync, required bool work}) => <LeaveOperation>[
    for (final LeaveOperation operation in <LeaveOperation>[if (sync) ...?_sync?.operations, if (work) ..._work])
      if (!operation.ended) operation,
  ];

  /// The window [ask] for [kind] shows the sheet on, or brings to the front while the sheet shows already.
  String _windowOf(LeaveKind kind) =>
      _answer != null ? _window : _windowFor(_running(sync: true, work: kind == LeaveKind.quit));

  /// The window the sheet about [running] shows on.
  String _windowFor(List<LeaveOperation> running) {
    // A Projects window opened again shows the sheet about the clone of the one that went.
    final bool gone = _projectsGone && !_windows.isOpen(projectsWindowKey);
    if (gone || !running.any((operation) => operation is ProjectsOperation)) {
      return mainWindowKey;
    }
    if (running.every((operation) => operation is ProjectsOperation)) {
      return projectsWindowKey;
    }
    final int? keyView = _tracker?.keyView;
    return keyView != null && _windows.keyOfView(keyView) == projectsWindowKey ? projectsWindowKey : mainWindowKey;
  }

  void _stopOne(LeaveOperation operation) {
    switch (operation) {
      case SyncOperation():
        _sync?.stopOperation(operation);
      case ProjectsOperation(:final VoidCallback? stop) when !operation.ended:
        stop?.call();
    }
  }

  LeaveOperation? _retryOne(LeaveOperation operation) => switch (operation) {
    SyncOperation() => _sync?.retryOperation(operation),
    ProjectsOperation(:final ValueGetter<ProjectsOperation?>? retry) => retry?.call(),
    _ => null,
  };

  void _detachSync() {
    _sync?.removeListener(_changed);
    _sync = null;
    _drop<SyncOperation>();
  }

  /// Takes the operations of type [T], a source that went, off a shown sheet; with none left the pending leave goes.
  void _drop<T extends LeaveOperation>() {
    if (_answer == null || !_operations.any((operation) => operation is T)) {
      return;
    }
    _operations = <LeaveOperation>[
      for (final LeaveOperation operation in _operations)
        if (operation is! T) operation,
    ];
    if (_operations.isEmpty) {
      _settle(true);
      return;
    }
    _changed();
  }

  /// Follows the operations: once all ended it leaves, unless one failed without the user's stop.
  void _changed() {
    if (_answer == null) {
      return;
    }
    _takeInStarted();
    if (_phase != LeavePhase.failed && _operations.every((operation) => operation.ended)) {
      _noteFailed();
      final failed = <LeaveOperation>[
        if (!_stopping)
          for (final LeaveOperation operation in _operations)
            if (operation.failure != null) operation,
      ];
      if (failed.isEmpty) {
        _settle(true);
        return;
      }
      _operations = failed;
      _phase = LeavePhase.failed;
    }
    // A running operation's progress.
    notifyListeners();
  }

  /// Watches an operation the shown ask covers that started while the sheet asks or waits (the Push window, the
  /// Projects window are not behind it), so the leave does not cut it off unasked; after Stop it stops too. A failure
  /// stays until the user answers it: [leaveAnyway] asks about what started meanwhile.
  void _takeInStarted() {
    if (_phase == LeavePhase.failed) {
      return;
    }
    final started = <LeaveOperation>[
      for (final LeaveOperation operation in _running(sync: _coversSync, work: _coversWork))
        if (!_operations.contains(operation)) operation..watched = true,
    ];
    if (started.isEmpty) {
      return;
    }
    _operations = <LeaveOperation>[..._operations, ...started];
    if (_stopping) {
      started.forEach(_stopOne);
    }
  }

  /// What stays open shows a later failure of the Push window's push in that window alone.
  void _unwatch() {
    for (final LeaveOperation operation in _operations) {
      operation.watched = false;
    }
  }

  /// Every operation ended: the sheet now shows the clones and creations that failed, or the user stopped them.
  void _noteFailed() {
    for (final ProjectsOperation operation in _operations.whereType<ProjectsOperation>()) {
      if (operation.failure != null) {
        _failed.add(operation..seen = true);
      }
    }
  }

  /// The user goes on after the failures this ask made known: by leaving, or by running them again.
  void _answerFailed() {
    for (final ProjectsOperation operation in _failed) {
      operation.answered = true;
    }
    _failed = <ProjectsOperation>[];
  }

  void _settle(bool leave) {
    final Completer<bool>? answer = _answer;
    if (answer == null) {
      return;
    }
    _unwatch();
    if (leave) {
      _answerFailed();
    }
    answer.complete(leave);
    if (_held case final _HeldClose close) {
      // The close sheet is back in the question's place, without an exit and an entrance between them.
      _held = null;
      _answer = close.answer;
      _kind = LeaveKind.close;
      _coversSync = false;
      _coversWork = true;
      _phase = close.phase;
      _operations = close.operations;
      _failed = close.failed;
      _stopping = close.stopping;
      _changed();
      return;
    }
    _answer = null;
    _closing = true;
    notifyListeners();
  }
}

/// A close of the Projects window that waits under a switch's question: its `answer`, and its sheet's state to go on
/// with. `operations` are followed by their own state, so an end meanwhile counts when the sheet is back; `failed` are
/// the ones whose failure that sheet made known.
typedef _HeldClose = ({
  Completer<bool> answer,
  LeavePhase phase,
  List<LeaveOperation> operations,
  List<ProjectsOperation> failed,
  bool stopping,
});

/// What the leave sheet shows.
enum LeavePhase {
  /// It asks whether to wait for the operations or stop them.
  asking,

  /// It waits for them, after Wait, Stop or Retry.
  waiting,

  /// One of them failed: it asks whether to leave anyway.
  failed,
}
