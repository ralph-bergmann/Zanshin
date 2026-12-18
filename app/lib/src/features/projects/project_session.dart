// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../../clock.dart';
import '../window/app_window_actions.dart' show AppWindowActions;
import '../window/app_windows.dart' show CloseGuard;
import 'project_registry.dart';
import 'project_repos.dart';

final _log = Logger('zanshin.projects');

/// Creates a repository at [path].
typedef _ProjectCreate = Future<ProjectCreation> Function(String path);

/// The project the project window shows (Story 11.5 item 2; Story 11.6): opens, switches, creates and closes
/// repositories through [ProjectRepos] and keeps the registry's last known state of the open project current.
///
/// - **Paths** are registered canonical ([canonicalPath]: symlinks resolved); a path whose canonical form a registry
///   entry already has is that entry — never registered twice.
/// - **Open** detects first: a jj workspace opens; a missing path marks its entry `missing`; a Git repository, a
///   plain folder and a folder inside a repository are reported, never opened. A path the registry does not hold yet
///   is added when it opens — at the given group and index, else last at the top level (Claude's proposal).
/// - **Create** — [convert], [initRepo], [clone] — runs the creation without detecting again (the caller detected)
///   and without a question. Once it is through, it asks [mayLeave] and switches to the new repository as an open does;
///   refused, the new project is only listed ([ProjectAdded]). Either outcome carries the creation's warnings. The
///   remote bookmarks a conversion left untracked are for the project window's toast ([openReport]): a project that is
///   only listed keeps them, in memory, for its first opening, which reports those still untracked.
/// - **Switch** (Claude's proposal): the new handle opens and is read first, then [current] and [repo] switch to it
///   and listeners hear it, then the old handle closes. A failed open or creation changes nothing about the current
///   project.
/// - Opens, creations, closes and readings run one at a time, in call order; a clone's network part runs beside them.
///   A switch or a close asks for the old handle's close and does not wait for it. It signals [leaving], so the
///   project's checks of the remotes stop: an open and a close before they wait their turn, a creation or clone once it
///   is through and about to switch. No reading goes to the worker while a fetch or push runs ([syncing]), so none
///   holds a switch behind it.
/// - **Reading** the open project on opening and after every jj operation in it ([ProjectRepo.changes]); operations
///   during a reading coalesce into one more. Every reading records the status and the bookmark label in the
///   project's registry entry — the one [current] returns — so the open project and a stored one are the same
///   [ProjectEntry], and a switch or a close leaves the last reading in the entry. A stale reading keeps the bookmark
///   label; any other failed reading keeps the last state.
///
/// Paths, names and change ids are logged at FINE only; a WARNING carries the error code.
class ProjectSession extends ChangeNotifier {
  /// A session over a [ProjectRegistry] and [ProjectRepos] that asks [mayLeave] before leaving the open project;
  /// [clock] stamps `lastOpened` (UTC is stored).
  ProjectSession({required this._registry, required this._repos, this.mayLeave, Clock? clock})
    : _clock = clock ?? DateTime.now {
    _registry.addListener(notifyListeners);
  }

  /// The jj CLI's refusal of a clone into a folder that is not empty (`clone.rs:190-192` @ v0.46.0).
  static const cloneDestinationNotEmpty =
      'Destination path exists and is not an empty directory'; // l10n-ignore: jj's text

  final ProjectRegistry _registry;
  final ProjectRepos _repos;
  final Clock _clock;

  /// Asked before an open, or a creation or clone that is through, would switch away from an open project (the window
  /// close guards): false cancels an open with [ProjectSwitchCancelled] and only lists a new project ([ProjectAdded]).
  /// Null asks nothing.
  final CloseGuard? mayLeave;

  final _openReport = ValueNotifier<ProjectOpenReport?>(null);

  final _listedReports = ValueNotifier<List<ProjectOpenReport>>(const <ProjectOpenReport>[]);

  final _failedOpens = ValueNotifier<List<ProjectFailedOpen>>(const <ProjectFailedOpen>[]);

  final _repair = ValueNotifier<ProjectRepair?>(null);

  /// Bumped by each [repaired] signal.
  final _repaired = ValueNotifier<int>(0);

  /// Bumped by each [leaving] signal.
  final _leaving = ValueNotifier<int>(0);

  /// The running syncs per project path.
  final _syncing = <String, int>{};

  /// The remote bookmarks a conversion left untracked, per project path that was only listed, until it opens.
  final _untracked = <String, List<String>>{};

  ProjectRepo? _repo;
  String? _path;
  StreamSubscription<void>? _changes;

  /// The changes of a repository being opened, until it becomes the open one.
  StreamSubscription<void>? _incoming;
  ProjectOpenFailed? _lastFailure;
  var _refreshQueued = false;

  /// Whether the last [refresh] reading failed (its state stayed).
  var _refreshFailed = false;
  var _queue = Future<void>.value();

  /// The [closeProject] calls that wait their turn.
  var _closesWaiting = 0;
  var _disposed = false;

  /// The registry entry of the open project, or null when none is open.
  ProjectEntry? get current {
    final String? path = _path;
    return path == null ? null : _registry.entry(path);
  }

  /// The open repository, whose `handle` 10.5's graph reads through; null when none is open.
  ProjectRepo? get repo => _repo;

  /// The registry the session records into.
  ProjectRegistry get registry => _registry;

  /// The Project menu's Recent: the open project first, then the others by last opened.
  List<ProjectEntry> get recent => _registry.recent(open: _path);

  /// The last failed open, until a project opens.
  ProjectOpenFailed? get lastFailure => _lastFailure;

  /// What the project window reports about an opened project, until [takeOpenReport]: a creation's warnings, and the
  /// remote bookmarks a conversion left untracked. Set when the project opens with some.
  ValueListenable<ProjectOpenReport?> get openReport => _openReport;

  /// The creations that were only listed and warned, for the window of the open project, until [takeListedReports].
  /// Apart from [openReport], as several can wait and an open must not replace them.
  ValueListenable<List<ProjectOpenReport>> get listedReports => _listedReports;

  /// The failed opens made outside Projects — reopen-last, the Project menu's Recent — in the order they ended, each for
  /// a dialog over the Projects window (Ralph, 2026-11-01), until [takeFailedOpens]. Several can wait for that window to
  /// come up.
  ValueListenable<List<ProjectFailedOpen>> get failedOpens => _failedOpens;

  /// The config file the user repairs because of a failed project, from "Open config file" in the failure's dialog
  /// ([startRepair]) until a save settles it ([configFileSaved]; one after which the project still does not open keeps
  /// it), a project opens, or the user gives it up ([dropRepair]).
  ValueListenable<ProjectRepair?> get repair => _repair;

  /// Fires when saving the repaired file opened its project, so Projects can close as after any open.
  Listenable get repaired => _repaired;

  /// Fires when the open project may be left: when an open of another path or [closeProject] is asked for, before it
  /// waits its turn, and when a creation or clone is through and about to switch. The project's read-only checks of the
  /// remotes stop here; a fetch or push runs on, and [mayLeave] asks about it. It fires even when the call then leaves
  /// nothing ([mayLeave] refuses, the path is no workspace). It does not fire without an open project, nor for a
  /// creation or clone that fails or is only listed without asking.
  Listenable get leaving => _leaving;

  /// The pending [openReport], cleared: it is reported once.
  ProjectOpenReport? takeOpenReport() {
    final ProjectOpenReport? report = _openReport.value;
    _openReport.value = null;
    return report;
  }

  /// Hands [report] of a project that was only listed to the window of the open project.
  void reportListed(ProjectOpenReport report) {
    if (!_disposed) {
      _listedReports.value = <ProjectOpenReport>[..._listedReports.value, report];
    }
  }

  /// The pending [listedReports], cleared: each is reported once.
  List<ProjectOpenReport> takeListedReports() {
    final List<ProjectOpenReport> reports = _listedReports.value;
    _listedReports.value = const <ProjectOpenReport>[];
    return reports;
  }

  /// Hands the open of [path] that ended in [outcome] to the Projects window, which shows its dialog or offer.
  void reportFailedOpen(String path, ProjectOpenOutcome outcome) {
    if (!_disposed) {
      _failedOpens.value = <ProjectFailedOpen>[..._failedOpens.value, (path: path, outcome: outcome)];
    }
  }

  /// The pending [failedOpens], cleared: each is shown once.
  List<ProjectFailedOpen> takeFailedOpens() {
    final List<ProjectFailedOpen> failed = _failedOpens.value;
    _failedOpens.value = const <ProjectFailedOpen>[];
    return failed;
  }

  /// The user opens [repair]'s file from a failure's dialog.
  void startRepair(ProjectRepair repair) {
    if (!_disposed) {
      _repair.value = repair;
    }
  }

  /// The pending [repair] ends: a save of its file no longer opens the project.
  void dropRepair() {
    if (!_disposed) {
      _repair.value = null;
    }
  }

  /// Settings saved the config file at [file]. When it is the pending [repair]'s, its project opens if its open failed
  /// and no project is open; a creation is never repeated, and an open project is never left. When the project still
  /// does not open, the reason goes to [failedOpens] and the repair stays, so the next save of the file tries again.
  Future<void> configFileSaved(String file) => _serial(() async {
    final ProjectRepair? repair = _repair.value;
    if (repair == null || repair.file != file) {
      return;
    }
    if (!repair.opens || _repo != null) {
      dropRepair();
      return;
    }
    final ProjectOpenOutcome outcome = await _open(repair.path, group: repair.group, index: repair.index);
    if (outcome is ProjectOpened) {
      if (!_disposed) {
        _repaired.value++;
      }
    } else if (_repair.value == repair) {
      // A repair that ended while the open ran has nothing more to say.
      reportFailedOpen(repair.path, outcome);
    }
  });

  /// The registry's key for [path]: the entry it already has, else its canonical form.
  String projectKey(String path) => _registry.registered(path)?.path ?? canonicalPath(path);

  /// Opens the project at [path], switching from the open one; a path the registry does not hold yet is added at
  /// [index] in [group] (see [ProjectRegistry.add]). [opens] is asked in this call's turn, and again after the user
  /// agreed to leave the open project: when it answers false, or a [closeProject] waits its turn then, nothing opens
  /// ([ProjectSwitchCancelled]).
  Future<ProjectOpenOutcome> open(String path, {String? group, int? index, ValueGetter<bool>? opens}) {
    if (opens == null) {
      if (projectKey(path) != _path) {
        _leave();
      }
      return _serial(() => _open(path, group: group, index: index));
    }
    // A close whose question just ended hears its answer after this call, so it gets a turn of the event loop to ask
    // for its own turn.
    Future<bool> mayOpen() => Future<bool>(() => _closesWaiting == 0 && opens());
    return _serial(() async {
      if (!await mayOpen()) {
        return const ProjectSwitchCancelled();
      }
      if (projectKey(path) != _path) {
        _leave();
      }
      return _open(path, group: group, index: index, mayOpen: mayOpen);
    });
  }

  /// How [open] would end for [path], without opening anything: null when it would open, else the outcome. As [open]
  /// does, it marks a listed folder that is gone as missing. It does not wait its turn: a creation, or a clone's switch
  /// that waits for the user's answer, can hold the calls before it. [open] checks again, so a folder that changed
  /// meanwhile still ends as it is then.
  Future<ProjectOpenOutcome?> check(String path) async {
    final String target = projectKey(path);
    return target == _path && _repo != null ? null : await _detect(target);
  }

  /// Registers the jj workspace at [path] at [index] in [group] without opening it (several folders dropped at once):
  /// [ProjectAdded] for a workspace, or one listed already; any other path ends as [open] reports it.
  Future<ProjectOpenOutcome> add(String path, {String? group, int? index}) =>
      _serial(() => _add(path, group: group, index: index));

  /// Converts the Git repository at [path] to a colocated jj workspace (the CLI's `jj git init --colocate <path>`),
  /// registers it at [index] in [group] and opens it. When [opens] answers false once it is converted, or the user then
  /// refuses to leave the open project, it is only listed ([ProjectAdded]).
  Future<ProjectOpenOutcome> convert(String path, {String? group, int? index, ValueGetter<bool>? opens}) =>
      _serial(() => _create('converting', path, _repos.convert, group: group, index: index, opens: opens));

  /// Creates a jj repository in the folder [path] (the CLI's `jj git init --no-colocate <path>`), registers it at
  /// [index] in [group] and opens it, or only lists it as [convert] does.
  Future<ProjectOpenOutcome> initRepo(String path, {String? group, int? index, ValueGetter<bool>? opens}) =>
      _serial(() => _create('creating', path, _repos.init, group: group, index: index, opens: opens));

  /// Clones [url] into [destination] (the CLI's `jj git clone --no-colocate <url> <destination>`), registers the
  /// clone at [index] in [group] and opens it. The verb applies the CLI's destination rules (`clone.rs:186-196`,
  /// `:259-270` @ v0.46.0; Story 11.8, I3): a folder that is not empty is refused with jj's text ([ProjectRefused]),
  /// and the session creates or removes no folder itself. [ticket] carries the clone's progress and its Cancel; a
  /// cancelled clone ends as [ProjectSwitchCancelled], with no failure. The clone itself runs outside the call order,
  /// so opens and closes go on while it runs; its switch takes its turn when it ends. When [opens] answers false then
  /// (another project is about to open), or the user refuses to leave the open project, the clone is only listed
  /// ([ProjectAdded]).
  Future<ProjectOpenOutcome> clone({
    required String url,
    required String destination,
    String? group,
    int? index,
    CloneTicket? ticket,
    ValueGetter<bool>? opens,
  }) => _clone(url, destination, group: group, index: index, ticket: ticket, opens: opens);

  /// Closes the open project (11.13 binds ⌘W to it; 11.12's close intercept runs it): the handle closes and no
  /// project is open.
  Future<void> closeProject() {
    _leave();
    _closesWaiting++;
    return _serial(() {
      _closesWaiting--;
      return _close();
    });
  }

  /// Reopens the project the registry says was open (the launch, item 2); nothing stored opens nothing. A stored
  /// path that holds no jj workspace (gone, Git, a folder, inside a repository) is no longer the open project, and one
  /// that is gone goes to [failedOpens]; one whose open failed goes there too, but stays stored, so the next launch
  /// tries again.
  Future<void> reopenLast() => _serial(() async {
    final String? stored = _registry.value.openProject;
    if (stored == null) {
      return;
    }
    switch (await _open(stored)) {
      case final ProjectNotARepo gone when gone.kind == RepoKind.pathNotFound:
        await _registry.setOpen(null);
        reportFailedOpen(stored, gone);
      case ProjectNotARepo() || ProjectInsideRepo():
        await _registry.setOpen(null);
      case final ProjectOpenFailed failed:
        reportFailedOpen(stored, failed);
      case ProjectOpened() || ProjectAdded() || ProjectRefused() || ProjectSwitchCancelled():
        break;
    }
  });

  /// Runs the fetch or push [run] of the open project with its dot on [ProjectStatus.syncing]: a reading asked for
  /// while it runs is not sent to the worker, and one reading after it writes the real state back. A project switched
  /// away from meanwhile, also by a switch that waited for the sync to end, gets its last state back.
  Future<T> syncing<T>(AsyncValueGetter<T> run) async {
    final String? path = _path;
    if (path == null) {
      return run();
    }
    final ProjectEntry? before = _registry.entry(path);
    try {
      _syncing.update(path, (count) => count + 1, ifAbsent: () => 1);
      await _registry.recordState(path, ProjectStatus.syncing, before?.bookmark);
      return await run();
    } finally {
      final int left = _syncing.update(path, (count) => count - 1);
      if (left == 0) {
        _syncing.remove(path);
        Future<void> restore() => _registry.recordState(path, before?.status, _registry.entry(path)?.bookmark);
        if (path != _path) {
          await restore();
        } else {
          // Bound to this project: a switch whose question waited for the sync to end holds the turn before it.
          unawaited(_serial(() => path == _path ? _readOpen() : restore()));
        }
      }
    }
  }

  /// A jj operation landed in the open project, or its window turned active again: one more reading, unless one is
  /// already waiting its turn. Without an open project it reads nothing.
  void refresh() {
    if (_refreshQueued) {
      return;
    }
    _refreshQueued = true;
    unawaited(
      _serial(() {
        _refreshQueued = false;
        return _readOpen();
      }),
    );
  }

  /// [refresh], completing once the reads queued so far have run (Story 10.51: Reload waits for them) with whether
  /// the last of them succeeded.
  Future<bool> refreshed() async {
    refresh();
    await _queue;
    return !_refreshFailed;
  }

  @override
  void dispose() {
    _disposed = true;
    _openReport.dispose();
    _listedReports.dispose();
    _failedOpens.dispose();
    _repair.dispose();
    _repaired.dispose();
    _leaving.dispose();
    _registry.removeListener(notifyListeners);
    unawaited(_changes?.cancel());
    unawaited(_incoming?.cancel());
    final ProjectRepo? repo = _repo;
    if (repo != null) {
      unawaited(_closeRepo(repo));
    }
    super.dispose();
  }

  /// Whether a switch to [target] may leave the open project: nothing to leave, the same project, or [mayLeave].
  Future<bool> _mayLeaveFor(String? target) async {
    final CloseGuard? ask = mayLeave;
    return _repo == null || (target != null && target == _path) || ask == null || await ask();
  }

  Future<ProjectOpenOutcome> _open(
    String path, {
    String? group,
    int? index,
    AsyncValueGetter<bool>? mayOpen,
  }) async {
    final String target = projectKey(path);
    if (_path == target && _repo != null) {
      return const ProjectOpened();
    }
    _log.fine('opening $target');
    final ProjectOpenOutcome? notOpened = await _detect(target);
    if (notOpened != null) {
      return notOpened;
    }
    // Asked only for a workspace that opens: a Discard is not spent on a path that is no repository.
    // The question can wait for long, for a push say: what holds the open back may have come meanwhile.
    if (!await _mayLeaveFor(target) || !(await mayOpen?.call() ?? true)) {
      return const ProjectSwitchCancelled();
    }
    final ProjectRepo repo;
    try {
      repo = await _repos.open(target);
    } on ZanshinFfiException catch (error, stack) {
      return _failed('opening', error, stack);
    }
    return _switchTo(repo, target, group: group, index: index, trackable: await _takeUntracked(repo, target));
  }

  /// The remote bookmarks a conversion that only listed [path] left untracked, now that [path] opens in [repo]: those
  /// still untracked, answered once. When they cannot be read there are none, and the next opening asks again.
  Future<List<String>> _takeUntracked(ProjectRepo repo, String path) async {
    final List<String>? kept = _untracked[path];
    if (kept == null) {
      return const <String>[];
    }
    try {
      final List<String> left = await repo.stillUntracked(kept);
      _untracked.remove(path);
      return left;
    } on ZanshinFfiException catch (error, stack) {
      _log
        ..warning('reading the untracked bookmarks failed: ${error.code}')
        ..fine('untracked bookmarks failure', error, stack);
      return const <String>[];
    }
  }

  Future<ProjectOpenOutcome> _add(String path, {String? group, int? index}) async {
    final ProjectEntry? listed = _registry.registered(path);
    if (listed != null) {
      return ProjectAdded(listed.path);
    }
    final String target = canonicalPath(path);
    _log.fine('adding $target');
    final ProjectOpenOutcome? notAdded = await _detect(target);
    if (notAdded != null) {
      return notAdded;
    }
    await _registry.add(target, group: group, index: index);
    return ProjectAdded(target);
  }

  /// Classifies [path]: null for a jj workspace, else how the call ends — a missing path marks its entry missing.
  Future<ProjectOpenOutcome?> _detect(String path) async {
    final RepoDetectResult detected;
    try {
      detected = await _repos.detect(path);
    } on ZanshinFfiException catch (error, stack) {
      return _failed('opening', error, stack);
    }
    switch (detected) {
      case RepoDetectResult(kind: RepoKind.jj):
        return null;
      case RepoDetectResult(kind: RepoKind.pathNotFound):
        _log.fine('$path is missing');
        await _registry.recordState(path, ProjectStatus.missing, _registry.entry(path)?.bookmark);
        return const ProjectNotARepo(RepoKind.pathNotFound);
      case RepoDetectResult(
        kind: RepoKind.neither,
        suggestedRoot: final String root,
        suggestedKind: final RepoKind kind,
      ):
        _log.fine('$path lies inside $root');
        return ProjectInsideRepo(root, kind);
      case RepoDetectResult(:final RepoKind kind):
        _log.fine('$path is no jj workspace (${kind.name})');
        return ProjectNotARepo(kind);
    }
  }

  /// Runs the creation [create] ([doing] names it in the log) on [path] and ends it ([_finish]).
  Future<ProjectOpenOutcome> _create(
    String doing,
    String path,
    _ProjectCreate create, {
    String? group,
    int? index,
    ValueGetter<bool>? opens,
  }) async {
    final String target = projectKey(path);
    _log.fine('$doing a project at $target');
    final ProjectCreation creation;
    try {
      creation = await create(target);
    } on ZanshinFfiException catch (error, stack) {
      return _failed(doing, error, stack);
    }
    return _finish(creation, target, group: group, index: index, opens: opens);
  }

  Future<ProjectOpenOutcome> _clone(
    String url,
    String destination, {
    String? group,
    int? index,
    CloneTicket? ticket,
    ValueGetter<bool>? opens,
  }) async {
    final String spelled = projectKey(canonicalPath(destination));
    _log.fine('cloning $url into $spelled');
    final ProjectCreation creation;
    try {
      creation = await _repos.clone(url: url, destination: spelled, ticket: ticket);
    } on ZanshinFfiException catch (error, stack) {
      switch (error.code) {
        case 'jj.destination_not_empty':
          _log.fine('$spelled is not an empty folder');
          return const ProjectRefused(cloneDestinationNotEmpty);
        case 'jj.cancelled':
          _log.fine('the clone of $url was cancelled');
          return const ProjectSwitchCancelled();
      }
      return _failed('cloning', error, stack);
    }
    return _serial(() {
      // The folder exists now: the registry's key when another spelling of it is listed (a missing entry, say), else
      // its canonical form.
      final String target = projectKey(canonicalPath(spelled));
      return _finish(creation, target, group: group, index: index, opens: opens);
    });
  }

  /// The end a creation and a clone share, in their turn of the call order: switches to the new repository at [path],
  /// or only lists it when the user refuses to leave the open project, or when, before that question or after it, [opens]
  /// answers false or a [closeProject] waits its turn (the user already answered for the open project then).
  Future<ProjectOpenOutcome> _finish(
    ProjectCreation creation,
    String path, {
    String? group,
    int? index,
    ValueGetter<bool>? opens,
  }) async {
    bool mayOpen() => _closesWaiting == 0 && (opens?.call() ?? true);
    bool switches = mayOpen();
    if (switches) {
      _leave();
      // The question can wait for long, for a push say: what holds the switch back may have come meanwhile. A close that
      // shared the question hears its answer after this call, so it gets a turn of the event loop to ask for its own.
      switches = await _mayLeaveFor(null) && await Future<bool>(mayOpen);
    }
    // An earlier repository's at this path.
    _untracked.remove(path);
    if (!switches) {
      if (creation.trackableRemoteBookmarks.isNotEmpty) {
        _untracked[path] = creation.trackableRemoteBookmarks;
      }
      await _registry.add(path, group: group, index: index);
      // An entry that was listed before tells about the folder as it was: missing, say, which would keep it closed.
      await _registry.recordState(path, null, null);
      unawaited(_closeRepo(creation.repo));
      return ProjectAdded(path, warnings: creation.warnings);
    }
    return _switchTo(
      creation.repo,
      path,
      group: group,
      index: index,
      warnings: creation.warnings,
      trackable: creation.trackableRemoteBookmarks,
    );
  }

  /// The switch both an open and a creation end in (11.5's order): [repo] is read, the reading recorded with [path]
  /// registered at [index] in [group], then [current] and [repo] switch and listeners hear it, then the old handle
  /// closes.
  Future<ProjectOpened> _switchTo(
    ProjectRepo repo,
    String path, {
    String? group,
    int? index,
    List<ZanshinWarning> warnings = const <ZanshinWarning>[],
    List<String> trackable = const <String>[],
  }) async {
    // Listening from the start: an operation that lands before the switch (the first reading's own snapshot, another
    // process) reads once more right after it.
    var changedEarly = false;
    _incoming = repo.changes.listen((_) {
      if (identical(repo, _repo)) {
        refresh();
      } else {
        changedEarly = true;
      }
    });
    final ProjectReading? reading = await _read(repo);
    await _registry.add(path, group: group, index: index);
    await _registry.recordOpened(path, at: _clock());
    if (reading != null) {
      await _record(path, reading);
    }
    await _registry.setOpen(path);
    final ProjectRepo? old = _repo;
    await _changes?.cancel();
    _repo = repo;
    _path = path;
    _lastFailure = null;
    _changes = _incoming;
    _incoming = null;
    dropRepair();
    if (!_disposed) {
      // A later open without warnings drops an earlier project's report.
      _openReport.value = warnings.isEmpty && trackable.isEmpty
          ? null
          : ProjectOpenReport(
              name: _registry.entry(path)?.name ?? path,
              warnings: warnings,
              trackableRemoteBookmarks: trackable,
            );
    }
    _notify();
    if (changedEarly) {
      refresh();
    }
    if (old != null) {
      // Not awaited: the worker closes the handle after its running fetch, poll or push, which the project's sync
      // cancels; the queue must not wait for that.
      unawaited(_closeRepo(old));
    }
    return ProjectOpened(warnings: warnings);
  }

  Future<void> _close() async {
    final ProjectRepo? repo = _repo;
    if (repo == null) {
      return;
    }
    await _changes?.cancel();
    _changes = null;
    _repo = null;
    _path = null;
    await _registry.setOpen(null);
    _notify();
    // Not awaited, as in a switch.
    unawaited(_closeRepo(repo));
  }

  /// Closes [repo]; a failure is logged, the project it belonged to is no longer open either way.
  Future<void> _closeRepo(ProjectRepo repo) async {
    try {
      await repo.close();
    } on ZanshinFfiException catch (error, stack) {
      _log
        ..warning('closing a project failed: ${error.code}')
        ..fine('close failure', error, stack);
    }
  }

  /// A failed detect, open or creation ([doing] names it): logged by its code, recorded as [lastFailure].
  ProjectOpenFailed _failed(String doing, ZanshinFfiException error, StackTrace stack) {
    _log
      ..warning('$doing a project failed: ${error.code}')
      ..fine('$doing failure', error, stack);
    final failure = ProjectOpenFailed(
      error.code,
      error.context,
      hints: error.hints,
      warnings: error.warnings,
      configFault: error.configFault,
    );
    _lastFailure = failure;
    _notify();
    return failure;
  }

  Future<void> _record(String path, ProjectReading reading) => _registry.recordState(
    path,
    // A fetch or push keeps the dot on syncing until it ends (Story 11.8, I2).
    _syncing.containsKey(path) ? ProjectStatus.syncing : reading.status,
    reading.status == ProjectStatus.stale ? _registry.entry(path)?.bookmark : reading.bookmark,
  );

  /// One reading, or null when it failed (the last state stays).
  Future<ProjectReading?> _read(ProjectRepo repo) async {
    try {
      return await repo.read();
    } on ZanshinFfiException catch (error, stack) {
      _log
        ..warning('reading the open project failed: ${error.code}')
        ..fine('read failure', error, stack);
      return null;
    }
  }

  /// Reads the open project and records it, in a turn of the serial queue.
  Future<void> _readOpen() async {
    final ProjectRepo? repo = _repo;
    final String? path = _path;
    // The worker runs it only after the fetch or push, and it would hold every call queued behind it (a switch's
    // question among them); the sync's end reads.
    if (repo == null || path == null || _syncing.containsKey(path)) {
      return;
    }
    final ProjectReading? reading = await _read(repo);
    _refreshFailed = reading == null;
    if (reading == null || !identical(repo, _repo)) {
      return;
    }
    await _record(path, reading);
  }

  Future<T> _serial<T>(AsyncValueGetter<T> task) {
    final Future<T> result = _queue.then((_) => task());
    // WHY: keep the chain alive after a failure — the error reaches this task's caller through `result`.
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Signals [leaving] while a project is open.
  void _leave() {
    if (_repo != null && !_disposed) {
      _leaving.value++;
    }
  }
}

/// How a call of [ProjectSession] that opens, adds or creates a project ended.
sealed class ProjectOpenOutcome {
  const ProjectOpenOutcome();
}

/// The project is open (it already was, or it is now); a creation's [warnings] came with it.
final class ProjectOpened extends ProjectOpenOutcome {
  /// The project is open; [warnings] are a creation's, in the CLI's print order (9.33), empty for an open.
  const ProjectOpened({this.warnings = const <ZanshinWarning>[]});

  /// What the creating call warned about, the messages verbatim; empty when there was nothing to report.
  final List<ZanshinWarning> warnings;
}

/// What the project window's toast says about a project: one that opened ([ProjectSession.openReport]), or a creation
/// that was only listed ([ProjectSession.listedReports]). Projects usually closes after an open, so the project window
/// reports them.
@immutable
class ProjectOpenReport {
  /// The project [name] opened with [warnings] and [trackableRemoteBookmarks]; with a [title] it was only listed.
  const ProjectOpenReport({
    required this.name,
    required this.warnings,
    this.title,
    this.trackableRemoteBookmarks = const <String>[],
  });

  /// The project's name.
  final String name;

  /// The title of a project that was only listed, "Cloned ‹name›" say, in place of "Opened ‹name›"; null for an opened
  /// one.
  final String? title;

  /// The creation's warnings, in the CLI's print order.
  final List<ZanshinWarning> warnings;

  /// The remote bookmarks the conversion left untracked (Story 11.22), `NAME@REMOTE` in jj's order.
  final List<String> trackableRemoteBookmarks;
}

/// An open of `path` made outside Projects that ended in `outcome` — a [ProjectOpenFailed], or a missing path — for
/// a dialog over the Projects window ([ProjectSession.failedOpens]).
typedef ProjectFailedOpen = ({String path, ProjectOpenOutcome outcome});

/// The jj workspace is in the registry at [path] without being opened: by [ProjectSession.add], or a creation or clone
/// that did not switch to it; the creation's [warnings] came with it.
final class ProjectAdded extends ProjectOpenOutcome {
  /// The workspace is registered at [path]; [warnings] as in [ProjectOpened].
  const ProjectAdded(this.path, {this.warnings = const <ZanshinWarning>[]});

  /// The registry's key for it: the canonical path, or the spelling an existing entry already has.
  final String path;

  /// What the creating call warned about, the messages verbatim; empty when there was nothing to report.
  final List<ZanshinWarning> warnings;
}

/// The path holds no jj workspace: [kind] is `pathNotFound` (the project is missing), `git` (Projects offers the
/// conversion) or `neither` (Projects offers `jj git init`).
final class ProjectNotARepo extends ProjectOpenOutcome {
  /// The path is of [kind].
  const ProjectNotARepo(this.kind);

  /// What detect found.
  final RepoKind kind;
}

/// The path lies inside the repository at [root], of [kind] (FR-JJ-14); the caller may offer it, the session never
/// opens it by itself.
final class ProjectInsideRepo extends ProjectOpenOutcome {
  /// The enclosing repository at [root].
  const ProjectInsideRepo(this.root, this.kind);

  /// The enclosing repository's root.
  final String root;

  /// The enclosing repository's kind.
  final RepoKind kind;
}

/// Detecting, opening or creating failed with [code] (`docs/rust-error-codes.md`); the current project stays.
final class ProjectOpenFailed extends ProjectOpenOutcome {
  /// The failure [code] with its [context], jj's [hints], the failed call's [warnings] and the broken config file.
  const ProjectOpenFailed(
    this.code,
    this.context, {
    this.hints = const <String>[],
    this.warnings = const <ZanshinWarning>[],
    this.configFault,
  });

  /// The error code, e.g. `jj.repo_not_found`.
  final String code;

  /// The error's detail (a path, for instance), or null.
  final String? context;

  /// jj's hint lines for the failure, verbatim and in jj's order; empty when there are none.
  final List<String> hints;

  /// What the failed call warned about before it failed (9.35), the messages verbatim.
  final List<ZanshinWarning> warnings;

  /// The config file or setting jj could not read, or null when the failure has another cause.
  final ConfigFault? configFault;
}

/// The broken config file `file` that the user repairs for the project at `path` ([ProjectSession.repair]). With `opens`,
/// saving it opens the project at `index` in `group`; without, a creation failed, which is not repeated.
typedef ProjectRepair = ({String path, String file, String? group, int? index, bool opens});

/// The session refused before any jj call, with the jj CLI's [message] for the case — a clone into a folder that is
/// not empty, for instance.
final class ProjectRefused extends ProjectOpenOutcome {
  /// Refused with [message].
  const ProjectRefused(this.message);

  /// The CLI's refusal, verbatim.
  final String message;
}

/// An open whose leaving of the open project was refused ([ProjectSession.mayLeave] answered false — "Discard your
/// edits?" was cancelled), or a clone the user cancelled; the current project stays.
final class ProjectSwitchCancelled extends ProjectOpenOutcome {
  /// The switch was cancelled.
  const ProjectSwitchCancelled();
}

/// A Recent row (the capsule's, File › Open Recent's): opens [path] in [session]; a failed open, a missing folder and
/// a folder that holds no jj workspace (any more) show the Projects window through [windows] with the failure's
/// dialog or the convert/init/enclosing offer an open from there shows (Ralph, 2026-11-01); the open project stays.
Future<void> openRecentProject(ProjectSession session, AppWindowActions? windows, String path) async {
  final ProjectOpenOutcome outcome = await session.open(path);
  switch (outcome) {
    // Without the actions scope nothing opens Projects, so nothing is reported (it would show stale later).
    case ProjectOpenFailed() || ProjectNotARepo() || ProjectInsideRepo() when windows != null:
      session.reportFailedOpen(path, outcome);
      await windows.openProjects();
    case _:
      break;
  }
}
