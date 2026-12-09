// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../window/app_windows.dart';
import 'sync_model.dart';

/// The leave sheet of one open project: before its window closes, the app switches to another project or quits while
/// a push or fetch the user started runs, it asks whether to wait for it or stop it.
///
/// - **Asking** ([ask], the project's leave guard, [AppWindows.addLeaveGuard]): with nothing running it lets the leave
///   go at once; else it shows the sheet with what runs, the project window in front. A second ask while it shows is
///   refused and leaves the shown sheet alone.
/// - **Answers:** [cancel] keeps the project open; [wait] waits for the operations; [stop] stops them as their own Stop
///   does ([SyncModel.stopOperation]), then leaves. Once every operation ended without a failure it leaves; a failure
///   turns the sheet to [LeavePhase.failed]: [cancel] keeps the project open, [retry] runs the failed ones again and
///   waits ([SyncModel.retryOperation]), [leaveAnyway] leaves.
/// - **Dispose** (the project closed or switched) lets a pending leave go.
class LeaveSheetModel extends ChangeNotifier {
  /// Registers the leave guard in [windows] and follows the operations of [sync].
  LeaveSheetModel({required SyncModel sync, required AppWindows windows}) : _sync = sync, _windows = windows {
    _removeGuard = windows.addLeaveGuard(ask);
    sync.addListener(_changed);
  }

  final SyncModel _sync;
  final AppWindows _windows;
  late final VoidCallback _removeGuard;

  /// The pending answer while the sheet asks, waits or shows a failure.
  Completer<bool>? _answer;
  LeaveKind _kind = LeaveKind.close;
  LeavePhase _phase = LeavePhase.asking;
  var _operations = const <SyncOperation>[];

  /// Whether the user stopped the operations: their end leaves, whatever it was.
  var _stopping = false;
  var _closing = false;

  /// Whether the sheet shows: it asks, waits or shows a failure, or it plays its exit ([closing]).
  bool get shown => _answer != null || _closing;

  /// Whether the sheet plays its exit after an answer; [closed] ends it.
  bool get closing => _closing;

  /// The leave the sheet asks about.
  LeaveKind get kind => _kind;

  /// What the sheet shows.
  LeavePhase get phase => _phase;

  /// The operations the sheet asks or waits about; the failed ones in [LeavePhase.failed].
  List<SyncOperation> get operations => _operations;

  /// The leave guard: true lets the [kind] of leave go. With nothing running, true at once; else the sheet asks. False
  /// while the sheet already shows for an earlier ask; the project window comes to the front, so the user sees why.
  Future<bool> ask(LeaveKind kind) {
    final List<SyncOperation> running = _sync.operations;
    if (_answer != null) {
      _windows.raise(mainWindowKey);
      return Future<bool>.value(false);
    }
    if (running.isEmpty) {
      return Future<bool>.value(true);
    }
    for (final operation in running) {
      operation.watched = true;
    }
    final Completer<bool> answer = _answer = Completer<bool>();
    _kind = kind;
    _phase = LeavePhase.asking;
    _operations = running;
    _stopping = false;
    _closing = false;
    _windows.raise(mainWindowKey);
    notifyListeners();
    return answer.future;
  }

  /// Cancel, Keep Open and Esc: the project stays open; a running operation runs on.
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
    _operations.forEach(_sync.stopOperation);
    _changed();
  }

  /// Retry: runs the failed operations again and waits for them. Stays failed when none can run.
  void retry() {
    if (_answer == null || _phase != LeavePhase.failed) {
      return;
    }
    final again = <SyncOperation>[
      for (final SyncOperation operation in _operations) ?_sync.retryOperation(operation),
    ];
    if (again.isEmpty) {
      return;
    }
    for (final operation in again) {
      operation.watched = true;
    }
    _operations = again;
    _phase = LeavePhase.waiting;
    _changed();
  }

  /// Close Anyway, Switch Anyway, Quit Anyway: leaves although an operation failed.
  void leaveAnyway() => _settle(true);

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
    _sync.removeListener(_changed);
    // The project goes anyway: a pending leave is not held.
    _answer?.complete(true);
    _answer = null;
    super.dispose();
  }

  /// Follows the operations: once all ended it leaves, unless one failed without the user's stop.
  void _changed() {
    if (_answer == null) {
      return;
    }
    _takeInStarted();
    if (_phase != LeavePhase.failed && _operations.every((operation) => operation.ended)) {
      final failed = <SyncOperation>[
        if (!_stopping)
          for (final SyncOperation operation in _operations)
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

  /// Watches an operation started while the sheet shows (the Push window is not behind it), so the leave does not cancel
  /// it unasked: after a failure the sheet asks about it again; after Stop it stops too.
  void _takeInStarted() {
    final started = <SyncOperation>[
      for (final SyncOperation operation in _sync.operations)
        if (!operation.ended && !_operations.contains(operation)) operation..watched = true,
    ];
    if (started.isEmpty) {
      return;
    }
    if (_phase == LeavePhase.failed) {
      _operations = started;
      _phase = LeavePhase.asking;
    } else {
      _operations = <SyncOperation>[..._operations, ...started];
    }
    if (_stopping) {
      started.forEach(_sync.stopOperation);
    }
  }

  void _settle(bool leave) {
    final Completer<bool>? answer = _answer;
    if (answer == null) {
      return;
    }
    _answer = null;
    _closing = true;
    // A project that stays open shows a later failure in the Push window alone.
    for (final SyncOperation operation in _operations) {
      operation.watched = false;
    }
    answer.complete(leave);
    notifyListeners();
  }
}

/// What the leave sheet shows.
enum LeavePhase {
  /// It asks whether to wait for the operations or stop them.
  asking,

  /// It waits for them, after Wait, Stop or Retry.
  waiting,

  /// One of them failed: it asks whether to leave anyway.
  failed,
}
