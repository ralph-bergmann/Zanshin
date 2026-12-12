// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';

import '../window/leave_operation.dart';

/// Where the Projects window reports its running clone or creation, and asks before it closes or opens a project: the
/// app's leave sheet, which also asks about that work when the app quits.
abstract interface class ProjectsWork {
  /// Whether the sheet of [askProjectsOpen] asks, waits or shows a failure: a clone or creation that ends then is only
  /// listed, so the project the user chose opens instead.
  bool get opening;

  /// Whether the sheet asks, waits or shows a failure for closing the open project, also by a quit: the project's other
  /// questions were answered before it, so a clone or creation that ends then does not ask them again by switching away.
  bool get closesProject;

  /// Whether a clone or creation of the Projects window runs, so [askProjectsOpen] would ask.
  bool get working;

  /// [operation] started.
  void startWork(ProjectsOperation operation);

  /// A running operation's progress changed.
  void workChanged();

  /// [operation] ended; it failed when [failure] is set.
  void endWork(ProjectsOperation operation, {SyncFailure? failure});

  /// The Projects window is gone. Its running operations stay watched until they end; a sheet shown on it moves to
  /// the project window.
  void projectsWindowGone();

  /// The Projects window's red button and ⌘W: true lets the window close. With no clone or creation running, true at
  /// once; else the leave sheet asks on the Projects window.
  Future<bool> askProjectsClose();

  /// Before the Projects window opens a project: true lets it open. With no clone or creation running, true at once;
  /// else the leave sheet asks on the Projects window, about them and the open project's push and fetch.
  Future<bool> askProjectsOpen();
}

/// A clone or a creation (init, convert).
enum ProjectsOperationKind {
  /// `jj git clone`.
  clone,

  /// `jj git init`, into a plain folder or a Git repository.
  creation,
}

/// A clone or creation the Projects window runs, which leaving waits for or stops.
class ProjectsOperation extends LeaveOperation {
  /// A [kind] into [folder] (as shown, `~` for the home folder) from [url] (a clone's); [stop] stops it (null for a
  /// creation, which cannot stop), [retry] runs it again with the same input and answers the new run, or null when it
  /// cannot run now. The catalogue passes [progress] and [failure] to show such states.
  ProjectsOperation({
    required this.kind,
    required this.folder,
    this.url,
    this.stop,
    this.retry,
    this.progress,
    SyncFailure? failure,
  }) : _failure = failure,
       _ended = failure != null;

  /// A clone or a creation.
  final ProjectsOperationKind kind;

  /// The folder it clones or creates into, as shown.
  final String folder;

  /// The URL a clone clones; null for a creation.
  final String? url;

  /// Stops it; null when it cannot stop.
  final VoidCallback? stop;

  /// Runs it again with the same input; answers the new run, or null when it cannot run now.
  final ValueGetter<ProjectsOperation?>? retry;

  @override
  double? progress;

  SyncFailure? _failure;
  bool _ended;

  @override
  SyncFailure? get failure => _failure;

  @override
  bool get ended => _ended;

  @override
  bool get canStop => stop != null;

  /// It ended; it failed when [failure] is set.
  void end({SyncFailure? failure}) {
    _ended = true;
    _failure = failure;
  }
}
