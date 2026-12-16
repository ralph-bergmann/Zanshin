// SPDX-License-Identifier: MIT

/// How an operation the leave sheet watches failed: the `reason`, git's or jj's words or the app's own, and whether jj
/// `recorded` what it did (a push that reached some remotes).
typedef SyncFailure = ({String reason, bool recorded});

/// Something that runs while the user leaves (a push, a fetch, a clone or a creation), which the leave sheet waits for
/// or stops. It runs until [ended]; it failed when [failure] is set. A stop or a cancel is no failure.
abstract class LeaveOperation {
  /// Whether the leave sheet watches it: a failure of the Push window's push then shows in the project's notifications
  /// too.
  var watched = false;

  /// Its completion in `[0, 1]` while it runs, null while unknown.
  double? get progress;

  /// How it failed; null while it runs and after a success, a stop or a cancel.
  SyncFailure? get failure;

  /// Whether it ended.
  bool get ended;

  /// Whether the leave sheet can stop it: a creation cannot be stopped.
  bool get canStop;
}
