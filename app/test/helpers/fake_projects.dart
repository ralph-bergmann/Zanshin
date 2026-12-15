// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

/// [ProjectRepos] for the project tests: scripted detect results and failures, a log of every call in order
/// (`detect <path>`, `open <path>`, `convert <path>`, `init <path>`, `clone <url> <destination>`, `read <path>`,
/// `close <path>`), per creation its warnings or failure, and per repository its readings and a
/// [FakeProjectRepo.changes] the test drives.
class FakeProjectRepos implements ProjectRepos {
  /// What detect answers per path; a path not listed is a jj workspace.
  final detections = <String, RepoDetectResult>{};

  /// Paths whose detect throws.
  final detectFailures = <String, ZanshinFfiException>{};

  /// Paths whose open throws.
  final openFailures = <String, ZanshinFfiException>{};

  /// What a reading answers per path; a path not listed reads clean without a bookmark.
  final readings = <String, ProjectReading>{};

  /// Paths whose readings throw.
  final readFailures = <String, ZanshinFfiException>{};

  /// The warnings a successful creation at a path (a clone: at its destination) reports.
  final creationWarnings = <String, List<ZanshinWarning>>{};

  /// The trackable remote bookmarks a successful creation at a path reports (Story 11.22).
  final creationTrackable = <String, List<String>>{};

  /// The remote bookmarks per path that are tracked or gone: [FakeProjectRepo.trackBookmarks] adds its symbols, a test
  /// those another program tracked or deleted.
  final settledBookmarks = <String, Set<String>>{};

  /// Paths whose [FakeProjectRepo.stillUntracked] throws.
  final untrackedFailures = <String, ZanshinFfiException>{};

  /// Paths (a clone: destinations) whose creation throws.
  final creationFailures = <String, ZanshinFfiException>{};

  /// Every call in order.
  final log = <String>[];

  /// The repositories opened, in order.
  final opened = <FakeProjectRepo>[];

  /// While set, a clone waits for it before it answers (a test sees the busy form).
  Completer<void>? cloneGate;

  /// While set, a conversion or an init waits for it before it answers (a test acts while it runs).
  Completer<void>? creationGate;

  /// While set, a detect waits for it before it answers (a test acts while a folder is being checked).
  Completer<void>? detectGate;

  /// The last conversion or init, complete once its [creationGate] opened.
  Future<void>? _creation;

  /// While set, a clone's cancel waits for it before the clone ends (a test sees the cancelled form).
  Completer<void>? cancelGate;

  /// While set, an open waits for it before it answers (a test acts while a reopen is pending).
  Completer<void>? openGate;

  /// Runs during each reading, before it answers (a test emits a change from inside one).
  ValueChanged<FakeProjectRepo>? onRead;

  /// While set, a reading waits for it before it starts: what the worker queues the read behind on that path's handle
  /// (a running fetch or push).
  AsyncValueSetter<String>? readBehind;

  /// While set, a reading waits for it before it answers.
  Completer<void>? readGate;

  /// While set, a close waits for it before it answers, as the worker's close waits for the handle's running call.
  Completer<void>? closeGate;

  /// A running clone's progress, which the test drives ([CloneTicket.attach] listens to it).
  StreamController<ProgressEvent>? cloneProgress;

  /// The latest repository opened at [path].
  FakeProjectRepo repoAt(String path) => opened.lastWhere((repo) => repo.path == path);

  @override
  Future<RepoDetectResult> detect(String path) async {
    log.add('detect $path');
    // Init and convert run on the worker's own isolate and hold a detect back; a clone runs on a helper and does not.
    await _creation;
    await detectGate?.future;
    final ZanshinFfiException? failure = detectFailures[path];
    if (failure != null) {
      throw failure;
    }
    return detections[path] ?? const RepoDetectResult(kind: RepoKind.jj);
  }

  @override
  Future<ProjectRepo> open(String path) async {
    log.add('open $path');
    await openGate?.future;
    final ZanshinFfiException? failure = openFailures[path];
    if (failure != null) {
      throw failure;
    }
    final repo = FakeProjectRepo._(this, path);
    opened.add(repo);
    return repo;
  }

  @override
  Future<ProjectCreation> convert(String path) async {
    log.add('convert $path');
    await _creating();
    return _created(path);
  }

  @override
  Future<ProjectCreation> init(String path) async {
    log.add('init $path');
    await _creating();
    return _created(path);
  }

  @override
  Future<ProjectCreation> clone({required String url, required String destination, CloneTicket? ticket}) async {
    log.add('clone $url $destination');
    cloneProgress = StreamController<ProgressEvent>();
    var cancelled = false;
    ticket?.attach(
      progress: cloneProgress!.stream,
      cancel: () async {
        log.add('cancel clone');
        cancelled = true;
        await cancelGate?.future;
        final Completer<void>? gate = cloneGate;
        if (gate != null && !gate.isCompleted) {
          gate.complete();
        }
      },
    );
    try {
      await cloneGate?.future;
    } finally {
      unawaited(cloneProgress!.close());
    }
    if (cancelled) {
      throw const ZanshinFfiException('jj.cancelled');
    }
    final ProjectCreation created = _created(destination);
    // As the verb does: a missing destination exists after a clone.
    try {
      Directory(destination).createSync(recursive: true);
    } on FileSystemException {
      // A made-up path (`/r/…`): there is no folder to create.
    }
    return created;
  }

  /// Waits for [creationGate] while it is set.
  Future<void> _creating() => _creation = creationGate?.future ?? Future<void>.value();

  ProjectCreation _created(String path) {
    final ZanshinFfiException? failure = creationFailures[path];
    if (failure != null) {
      throw failure;
    }
    // The folder holds a jj workspace now, whatever it was before.
    detections.remove(path);
    final repo = FakeProjectRepo._(this, path);
    opened.add(repo);
    return ProjectCreation(
      repo: repo,
      warnings: creationWarnings[path] ?? const <ZanshinWarning>[],
      trackableRemoteBookmarks: creationTrackable[path] ?? const <String>[],
    );
  }
}

/// One repository a [FakeProjectRepos] opened.
class FakeProjectRepo implements ProjectRepo {
  FakeProjectRepo._(this._repos, this.path);

  final FakeProjectRepos _repos;

  /// Where it was opened.
  final String path;

  /// Stays open after [close], as the worker's event stream does, so a test can emit on a closed repository and see
  /// that the session no longer listens.
  final _changes = StreamController<void>.broadcast(sync: true);

  /// How many readings it answered.
  var reads = 0;

  /// Whether it was closed.
  var closed = false;

  /// Whether its close was asked for; calls after it fail.
  var _closeRequested = false;

  /// How often its [handle] was asked for (the Undo Timeline reads its op log through it, the graph its
  /// `logDefaults` once per layout request).
  var handleReads = 0;

  /// While set, [trackBookmarks] fails with it.
  ZanshinFfiException? trackError;

  /// Throws `ffi.invalid_handle`, as a call the worker no longer finds a handle for does: the readers keep their error
  /// state and stay alive. Once the close was asked for, throws what a closed handle's verb throws.
  @override
  RepoHandle get handle {
    handleReads++;
    _throwIfClosed();
    throw const ZanshinFfiException('ffi.invalid_handle', 'a fake repository has no worker handle');
  }

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Stream<RepoEvent> get events => const Stream<RepoEvent>.empty();

  /// Whether anyone listens to [changes].
  bool get listened => _changes.hasListener;

  /// Reports a jj operation in this repository.
  void emitChange() => _changes.add(null);

  @override
  Future<ProjectReading> read() async {
    _throwIfClosed();
    await _repos.readBehind?.call(path);
    _repos.log.add('read $path');
    reads++;
    _repos.onRead?.call(this);
    // The real read is several handle calls: those after a close asked meanwhile are refused.
    _throwIfClosed();
    await _repos.readGate?.future;
    final ZanshinFfiException? failure = _repos.readFailures[path];
    if (failure != null) {
      throw failure;
    }
    return _repos.readings[path] ?? const ProjectReading(status: ProjectStatus.clean);
  }

  @override
  Future<void> trackBookmarks(List<String> symbols) async {
    _throwIfClosed();
    _repos.log.add('track $path ${symbols.join(' ')}');
    final ZanshinFfiException? error = trackError;
    if (error != null) {
      throw error;
    }
    _repos.settledBookmarks.putIfAbsent(path, () => <String>{}).addAll(symbols);
  }

  @override
  Future<List<String>> stillUntracked(List<String> symbols) async {
    _throwIfClosed();
    final ZanshinFfiException? failure = _repos.untrackedFailures[path];
    if (failure != null) {
      throw failure;
    }
    final Set<String> settled = _repos.settledBookmarks[path] ?? const <String>{};
    return symbols.where((symbol) => !settled.contains(symbol)).toList();
  }

  @override
  Future<void> close() async {
    _repos.log.add('close $path');
    _closeRequested = true;
    final Completer<void>? gate = _repos.closeGate;
    if (gate != null) {
      await gate.future;
    }
    closed = true;
  }

  /// As a [RepoHandle] refuses a call that comes after its close was asked for.
  void _throwIfClosed() {
    if (_closeRequested) {
      throw RepoHandleClosedError();
    }
  }
}
