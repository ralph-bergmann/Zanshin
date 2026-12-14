// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show Bookmark, UnsignedCommit;
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting, SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../bookmarks/list_model.dart';
import '../bookmarks/ref_delete_flow.dart';
import '../graph/active_graph.dart';
import '../graph/graph_actions.dart';
import '../graph/graph_inspector.dart';
import '../graph/graph_preferences.dart';
import '../graph/graph_search_controller.dart';
import '../graph/graph_search_store.dart';
import '../graph/graph_source.dart';
import '../graph/graph_toasts.dart';
import '../graph/graph_view_model.dart';
import '../graph/ignore_flow.dart';
import '../graph/immutable_reasons.dart';
import '../graph/inspector_viewed_store.dart';
import '../graph/project_files.dart';
import '../graph/project_stack_store.dart';
import '../graph/unsaved_drafts_question.dart';
import '../graph/view_state_cleanup.dart';
import '../projects/project_repos.dart' show ProjectRepo;
import '../projects/project_session.dart';
import '../projects/projects_environment.dart';
import '../settings/immutable_heads.dart';
import '../shell/shell_toasts.dart';
import '../sync/leave_sheet_model.dart';
import '../sync/remote_sync.dart';
import '../sync/sync_model.dart';
import '../undo_timeline/operation_changes_model.dart';
import '../undo_timeline/undo_timeline_model.dart';
import '../window/app_windows.dart';

/// Marks the open repository's root folder in the project graph.
const projectRoot = Qualifier(#projectRoot);

/// Marks the rail's bookmark list in the project graph.
const bookmarkListModel = Qualifier(#bookmarkListModel);

/// Marks the rail's tag list in the project graph.
const tagListModel = Qualifier(#tagListModel);

/// Opens the graph source of a repository. The app binds [RepoGraphSource]; tests bind a scripted source.
typedef GraphSourceOf = GraphSource Function(ProjectRepo repo);

/// Opens the bookmark or tag list source of a repository. The app binds [repoRefListSourceOf]; tests bind a fake.
typedef RefListSourceOf = BookmarkListSource Function(ProjectRepo repo, RefKind kind);

/// The app's [RefListSourceOf]: jj's bookmark or tag reads over the repository's handle.
BookmarkListSource repoRefListSourceOf(ProjectRepo repo, RefKind kind) => switch (kind) {
  RefKind.bookmark => RepoBookmarkListSource(repo),
  RefKind.tag => RepoTagListSource(repo),
};

/// Opens the remote sync of the repository at `root`. The app binds [repoRemoteSyncOf]; tests bind a fake.
typedef RemoteSyncOf = RemoteSync Function(ProjectRepo repo, String root);

/// The app's [RemoteSyncOf]: jj's Git verbs over the repository's handle, the config read through [environment].
RemoteSyncOf repoRemoteSyncOf(ProjectsEnvironment environment) =>
    (repo, root) => RepoRemoteSync(
      () => repo.handle,
      config: (name) async =>
          effectiveConfigEntry(await environment.configList(name: name, workspaceRoot: root))?.value,
    );

/// The objects of one open repository. The project window's graph host gets one from a [ProjectComponent] per
/// repository and disposes it, because inject.dart disposes nothing.
@inject
@singleton
class ProjectScope {
  /// The scope over the repository's objects. [preferences] comes right after [model] because it starts the model.
  ProjectScope(
    this.model,
    this.preferences,
    this._cleanup,
    this.search,
    this.inspector,
    this.draftsQuestion,
    this.reasons,
    this.toasts,
    this._graphToasts,
    this.sync,
    this.leave,
    this.refDelete,
    this.ignore,
    @bookmarkListModel this.bookmarks,
    @tagListModel this.tags,
    this.undoTimeline,
    this.operationChanges,
    this._environment,
    this._repo,
    this._windows,
  ) {
    toasts.enter();
    inspector.unsavedDrafts.addListener(_draftsChanged);
    _environment.configWrites
      // A config write in Settings changes the alias without an operation: the reasons are read again.
      ..addListener(reasons.invalidate)
      // It may change `diff.color-words.*`: the open diff reads again.
      ..addListener(inspector.configChanged);
    // Once each time Zanshin becomes the active app.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(sync.poll()));
    _detachLeave = leave.attach(sync);
  }

  /// The graph's view model.
  final GraphViewModel model;

  /// The graph's View preferences.
  final GraphPreferences preferences;

  /// The graph search.
  final GraphSearchController search;

  /// The inspector of the graph's selection.
  final InspectorViewModel inspector;

  /// The question before the project is left while [inspector] keeps unsaved drafts.
  final UnsavedDraftsQuestion draftsQuestion;

  /// Why a change is immutable.
  final ImmutableReasons reasons;

  /// The project's toasts and messages. They outlive the scope: [dispose] only leaves them.
  final ShellToasts toasts;

  /// Fetch, Push and the remote-change poll.
  final SyncModel sync;

  /// The app's question whether to wait for a running push or fetch before the project is left; it follows [sync]
  /// while this scope lives.
  final LeaveSheetModel leave;

  /// The delete flow of bookmarks and tags.
  final RefDeleteFlow refDelete;

  /// The ignore flow of the inspector's file menu.
  final IgnoreFlow ignore;

  /// The rail's bookmark list.
  final ListModel bookmarks;

  /// The rail's tag list.
  final ListModel tags;

  /// The rail's Undo Timeline.
  final UndoTimelineModel undoTimeline;

  /// Builds the Undo Timeline's Show changes view of one operation.
  final OperationChangesOf operationChanges;

  final ViewStateCleanup _cleanup;
  final GraphToasts _graphToasts;
  final ProjectsEnvironment _environment;
  final ProjectRepo _repo;
  final AppWindows _windows;
  late final AppLifecycleListener _lifecycle;
  late final VoidCallback _detachLeave;

  /// What the menu bar, Settings and jj log Configurations use of this graph.
  late final binding = GraphMenuBinding(
    model: model,
    preferences: preferences,
    search: search,
    focusSearch: search.focusField,
    squash: inspector.squash,
    sync: sync,
  );

  /// The graph's toasts, the inspector's cleared picks among them; only tests read it, to check the wiring.
  @visibleForTesting
  GraphToasts get graphToasts => _graphToasts;

  /// The bookmark popover's `jj bookmark list --all-remotes`.
  Future<List<Bookmark>> remoteBookmarks() => _repo.handle.bookmarks(allRemotes: true);

  /// The tag popover's `jj tag list --all-remotes`, as bookmark-shaped rows (Story 10.45).
  Future<List<Bookmark>> remoteTags() => RepoTagListSource(_repo).bookmarks();

  /// The unsigned commits tag [name] on [revision] would make immutable, for the tag notices (Story 11.30).
  Future<List<UnsignedCommit>> tagUnsigned(String name, String revision) =>
      _repo.handle.tagUnsigned(name, revision: revision);

  /// Disposes the objects, those that read the graph before the graph.
  void dispose() {
    // First, so no toast or row follows or runs anything of the objects below any more.
    toasts.leave();
    _lifecycle.dispose();
    undoTimeline.dispose();
    // The bookmark list listens to the tag list.
    bookmarks.dispose();
    tags.dispose();
    refDelete.dispose();
    ignore.dispose();
    // It follows the sync's operations.
    _detachLeave();
    sync.dispose();
    _environment.configWrites
      ..removeListener(reasons.invalidate)
      ..removeListener(inspector.configChanged);
    _graphToasts.dispose();
    _cleanup.dispose();
    draftsQuestion.dispose();
    // The drafts are kept for the session only: a close, a switch or a quit drops them.
    inspector.unsavedDrafts.removeListener(_draftsChanged);
    _windows.setEdited(mainWindowKey, edited: false);
    inspector.dispose();
    search.dispose();
    preferences.dispose();
    model.dispose();
  }

  /// The project window shows unsaved edits while the inspector holds a draft.
  void _draftsChanged() => _windows.setEdited(mainWindowKey, edited: inspector.unsavedDrafts.value);
}

/// Provides the objects that exist once per open repository. Each is a `@singleton` of one [ProjectComponent], so a
/// project switch gets a new set.
@module
class ProjectModule {
  /// Provides the graph's view model, which [graphPreferences] starts.
  @provides
  @singleton
  // WHY: the provider scopes a singleton to the project subcomponent, one per open repository.
  // ignore: inject_lints/prefer_inject_over_provides
  GraphViewModel graphViewModel() => GraphViewModel();

  /// Provides what the graph reads from the repository.
  @provides
  @singleton
  GraphSource graphSource(GraphSourceOf sourceOf, ProjectRepo repo) => sourceOf(repo);

  /// Provides the graph search, its state stored per repository.
  @provides
  @singleton
  GraphSearchController graphSearch(
    GraphViewModel model,
    GraphSource source,
    ProjectRepo repo,
    ProjectsEnvironment environment,
    SettingsStore settings,
    @projectRoot String root,
  ) => GraphSearchController(
    model: model,
    source: RepoGraphSearchSource(
      repo,
      userEmail: () async => (await environment.identity(workspaceRoot: root)).email,
      content: source.content,
    ),
    store: ProjectSearchStore(settings, root),
    settings: settings,
  );

  /// Provides the repository's stack toggles, shared by the graph and the view state cleanup.
  @provides
  @singleton
  GraphStackStore stackStore(SettingsStore settings, @projectRoot String root) => ProjectStackStore(settings, root);

  /// Provides the repository's Viewed marks, shared by the inspector and the view state cleanup.
  @provides
  @singleton
  InspectorViewedStore viewedStore(SettingsStore settings, @projectRoot String root) =>
      ProjectViewedStore(settings, root);

  /// Provides the View preferences and starts [model]: its first request needs the stored layout and the search's
  /// revset.
  @provides
  @singleton
  GraphPreferences graphPreferences(
    GraphViewModel model,
    GraphSource source,
    GraphSearchController search,
    ProjectRepo repo,
    SettingsStore settings,
    GraphStackStore stacks,
  ) => GraphPreferences(settings)
    ..init(
      model,
      source,
      actions: RepoGraphActions(repo),
      drops: RepoGraphDrops(repo),
      stackStore: stacks,
      revset: search.revset,
    );

  /// Provides the repository's files on disk: copy, Open in Editor, Reveal in Finder.
  @provides
  @singleton
  // WHY: the provider scopes a singleton to the project subcomponent, one per open repository.
  // ignore: inject_lints/prefer_inject_over_provides
  ProjectFiles projectFiles(@projectRoot String root, SettingsStore settings, ShellToasts toasts) =>
      ProjectFiles(root: root, settings: settings, toasts: toasts);

  /// Provides the inspector of the graph's selection.
  @provides
  @singleton
  InspectorViewModel inspector(
    GraphViewModel model,
    ProjectRepo repo,
    SettingsStore settings,
    InspectorViewedStore viewed,
    ProjectsEnvironment environment,
    ProjectFiles files,
    IgnoreFlow ignore,
  ) => InspectorViewModel(
    graph: model,
    details: RepoGraphDetails(repo, environment, root: files.root),
    viewed: viewed,
    settings: settings,
    files: files,
    ignore: (path, {required folder}) => unawaited(ignore.open(path, folder: folder)),
  );

  /// Provides the question before the project is left while [inspector] keeps unsaved drafts.
  @provides
  @singleton
  // WHY: the provider scopes a singleton to the project subcomponent, one per open repository.
  // ignore: inject_lints/prefer_inject_over_provides
  UnsavedDraftsQuestion unsavedDraftsQuestion(InspectorViewModel inspector, AppWindows windows) =>
      UnsavedDraftsQuestion(inspector, windows);

  /// Provides the passes that drop the view state and the inspector's drafts of changes gone from the repository, and
  /// find the commits of the drafts the graph lost.
  @provides
  @singleton
  ViewStateCleanup viewStateCleanup(
    GraphViewModel model,
    GraphStackStore stacks,
    InspectorViewedStore viewed,
    InspectorViewModel inspector,
    ProjectRepo repo,
  ) => ViewStateCleanup(
    graph: model,
    stacks: stacks,
    viewed: viewed,
    inspector: inspector,
    find: (operationId, expression, {required limit, required shortPrefixes, since}) =>
        repo.handle.findChanges(operationId, expression, limit: limit, shortPrefixes: shortPrefixes, since: since),
  );

  /// Provides why a change is immutable, for the peek and the inspector.
  @provides
  @singleton
  ImmutableReasons immutableReasons(ProjectRepo repo, ProjectsEnvironment environment, @projectRoot String root) =>
      ImmutableReasons(
        readAlias: () async => tomlStringValue(
          effectiveConfigEntry(await environment.configList(name: immutableHeadsKey, workspaceRoot: root))?.value,
        ),
        counts: (operationId, expressions, {required cap}) =>
            repo.handle.revsetCounts(operationId, expressions, cap: cap),
      );

  /// Provides the graph's toasts among the project's, the inspector's cleared picks among them.
  @provides
  @singleton
  // WHY: the provider scopes a singleton to the project subcomponent, one per open repository.
  // ignore: inject_lints/prefer_inject_over_provides
  GraphToasts graphToasts(GraphViewModel model, ShellToasts toasts, InspectorViewModel inspector) =>
      GraphToasts(model, toasts, inspector: inspector);

  /// Provides Fetch, Push and the remote-change poll.
  @provides
  @singleton
  SyncModel syncModel(
    GraphViewModel model,
    RemoteSyncOf syncOf,
    ProjectRepo repo,
    ShellToasts toasts,
    ProjectSession session,
    @projectRoot String root,
  ) => SyncModel(
    sync: syncOf(repo, root),
    graph: model,
    toasts: toasts,
    pollSetting: () => session.current?.remotePoll ?? RemotePollSetting.fifteenMinutes,
    pollChanged: session,
    changeTarget: () => switch (model.actionTarget) {
      final String key => switch (targetName(model, key)) {
        final ZsChangeId at when at.id == graphWorkingCopySymbol => (shown: at, rev: graphWorkingCopySymbol),
        final ZsChangeId shown => (shown: shown, rev: key),
      },
      null => null,
    },
    syncing: session.syncing,
    refresh: session.refreshed,
    leaving: session.leaving,
  );

  /// Provides the one delete flow of bookmarks and tags: the verbs through [model], the "now" choice's push through
  /// [sync], a confirm that cannot run in [toasts].
  @provides
  @singleton
  RefDeleteFlow refDelete(GraphViewModel model, SyncModel sync, ShellToasts toasts) =>
      RefDeleteFlow(graph: model, push: sync.pushNow, toasts: toasts);

  /// Provides the ignore flow: its reads go to the repository, the rule and the untracking through [model].
  @provides
  @singleton
  IgnoreFlow ignoreFlow(GraphViewModel model, ProjectRepo repo, ShellToasts toasts) => IgnoreFlow(
    graph: model,
    // WHY: each read asks for the handle when it runs.
    // ignore: extra_lints/prefer_moving_to_variable
    options: (path, {required folder}) => repo.handle.ignoreOptions(path, folder: folder),
    // ignore: extra_lints/prefer_moving_to_variable
    matches: (path, place, rule) => repo.handle.ignoreMatches(path, place, rule),
    toasts: toasts,
  );

  /// Provides the rail's bookmark list, its picks going through [search].
  @provides
  @singleton
  @bookmarkListModel
  ListModel bookmarkList(
    RefListSourceOf sourceOf,
    ProjectRepo repo,
    GraphSearchController search,
    RefDeleteFlow deletes,
    @tagListModel ListModel tags,
  ) => ListModel.bookmark(sourceOf(repo, RefKind.bookmark), search: search, deletes: deletes, tags: tags);

  /// Provides the rail's tag list, its picks going through [search].
  @provides
  @singleton
  @tagListModel
  ListModel tagList(
    RefListSourceOf sourceOf,
    ProjectRepo repo,
    GraphSearchController search,
    RefDeleteFlow deletes,
  ) => ListModel.tag(sourceOf(repo, RefKind.tag), search: search, deletes: deletes);

  /// Provides the rail's Undo Timeline.
  @provides
  @singleton
  UndoTimelineModel undoTimeline(ProjectRepo repo, GraphViewModel graph) =>
      UndoTimelineModel(RepoUndoTimelineSource(repo), graph: graph);

  /// Provides what the Undo Timeline's Show changes reads.
  @provides
  OperationChangesSource operationChangesSource(
    ProjectRepo repo,
    ProjectsEnvironment environment,
    @projectRoot String root,
  ) => RepoOperationChangesSource(repo, environment: environment, root: root);

  /// Provides the view Show changes opens. A provider, because inject.dart finds a generated factory only from a
  /// provider's parameter or a component getter, not from an `@inject` constructor.
  @provides
  OperationChangesOf operationChanges(OperationChangesModelFactory factory) => factory.create;
}

/// The graph of one open repository: every `@singleton` in it exists once per [ProjectComponentFactory.create].
@Subcomponent([ProjectModule])
abstract class ProjectComponent {
  /// The repository's objects.
  ProjectScope get scope;
}

/// Creates the graph of one open repository.
@subcomponentFactory
abstract class ProjectComponentFactory {
  /// The graph of [repo], open at [root], with the [toasts] of that root.
  ProjectComponent create(ProjectRepo repo, @projectRoot String root, ShellToasts toasts);
}
