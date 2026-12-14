// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show ProjectEntry;
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../bookmarks/list_rail_item.dart';
import '../bookmarks/ref_links.dart';
import '../graph/active_graph.dart';
import '../graph/graph_search_shortcuts.dart';
import '../notifications/notifications_rail_item.dart';
import '../projects/project_capsule.dart';
import '../projects/project_session.dart';
import '../projects/project_window_title.dart';
import '../shell/floating_shell.dart';
import '../shell/floating_shell_view_model.dart';
import '../shell/shell_controller.dart' show ShellRailItem;
import '../shell/shell_empty_island.dart';
import '../shell/shell_toasts.dart';
import '../undo_timeline/operation_changes_model.dart' show OperationChangesViewFactory;
import '../undo_timeline/undo_timeline_rail_item.dart';
import '../window/app_window_actions.dart';
import '../window/app_windows.dart' show mainWindowTitle;
import 'home_page_view_model.dart';
import 'project_graph_host.dart';
import 'project_scope.dart';

part 'home_page.factory.dart';

/// The project window's content: the floating shell (Story 11.3) on the window canvas, `ZsCanvas` (Story 11.4).
///
/// PLACE holds the open project's capsule (Story 11.5), the empty island while none is open; the window takes the
/// project's name as its title, "Zanshin" without one. The toast slot hosts the open project's [ShellToasts] while one
/// shows or leaves, a creation's warnings and the graph's toasts among them; the bell bottom left keeps their messages.
///
/// Story 10.12: while a project is open the shell holds its commit graph ([ProjectGraphHost]): the graph, VIEW's
/// controls and search, New change, the inspector, the @ pill and the stale notice; the graph is published to
/// [ActiveGraph], and the rail's Undo Timeline runs through its model. ACTION's sync island is Reload (⌘R's tooltip):
/// one [ProjectSession.refresh] and one graph reload per press, each coalesced; disabled without a project — then
/// Fetch and Push… (Story 11.8). Without
/// one VIEW and New change stay empty islands. The bar's row is the window's drag region (design question (a),
/// decision (g); Story 11.4): from the window's top edge down to the content top, the part the islands leave empty
/// moves the window on a drag and runs the system's titlebar action on a double-click.
@immutable
class HomePage extends StatelessWidget {
  @assistedInject
  const HomePage({
    required this.viewModelFactory,
    required this.pageViewModelFactory,
    required this.projects,
    required this.graphHosts,
    required this.operationViews,
    @assisted super.key,
  });

  /// Binds the shell's view model to this page.
  final ViewModelFactory<FloatingShellViewModel> viewModelFactory;

  /// Binds the page's own view model: the window's key status and the open reports.
  final ViewModelFactory<HomePageViewModel> pageViewModelFactory;

  /// The open project.
  final ProjectSession projects;

  /// Creates the graph host of the open repository.
  final ProjectGraphHostFactory graphHosts;

  /// Creates the Undo Timeline's operation view.
  final OperationChangesViewFactory operationViews;

  @override
  Widget build(BuildContext context) => pageViewModelFactory(
    init: (page) => page.showOpenReports(),
    builder: (context, page, _) => _OnWindowActive(
      page: page,
      child: ListenableBuilder(
        listenable: projects,
        builder: (context, shell) =>
            ProjectWindowTitle(title: projects.current?.name ?? mainWindowTitle, child: shell!),
        child: viewModelFactory(
          builder: (context, vm, _) => graphHosts.create(
            builder: (context, graph) => _ProjectShell(
              graph: graph,
              vm: vm,
              page: page,
              projects: projects,
              operationViews: operationViews,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The bell of [scope]'s project; the names in its messages lead into the project's lists.
ShellRailItem _bell(AppLocalizations strings, ProjectScope scope) => NotificationsRailItem(
  strings,
  scope.toasts,
  now: scope.model.now,
  links: RefLinks(bookmarks: scope.bookmarks, tags: scope.tags),
);

/// The floating shell around the open project's [graph] slots, its rail items from the graph's scope and PLACE's
/// capsule; the search shortcuts reach the graph's search.
class _ProjectShell extends StatelessWidget {
  const _ProjectShell({
    required this.graph,
    required this.vm,
    required this.page,
    required this.projects,
    required this.operationViews,
  });

  final ProjectGraphSlots graph;
  final FloatingShellViewModel vm;
  final HomePageViewModel page;
  final ProjectSession projects;
  final OperationChangesViewFactory operationViews;

  @override
  Widget build(BuildContext context) {
    final ProjectScope? scope = graph.scope;
    final ShellToasts? toasts = scope?.toasts;
    // One ListenableBuilder either way, so nothing below remounts when a project opens or closes. The
    // bookmark and tag lists' rail items show their counts and the bell its badge, so it rebuilds with them.
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[scope?.bookmarks, scope?.tags, toasts]),
      builder: (context, _) {
        final shell = FloatingShell(
          controller: vm.shell,
          railItems: <ShellRailItem>[
            if (scope != null) ...<ShellRailItem>[
              ListRailItem(context.l10n, scope.bookmarks),
              ListRailItem(context.l10n, scope.tags),
              UndoTimelineRailItem(
                context.l10n,
                scope.undoTimeline,
                changes: scope.operationChanges,
                changesView: operationViews.create,
                actions: scope.model,
              ),
            ],
          ],
          cornerItem: scope == null ? null : _bell(context.l10n, scope),
          canvas: const ZsCanvas(),
          graph: graph.graph,
          // An opaque target, so a press in the bar's row moves the window and never reaches the graph below.
          barRow: const WindowDragArea(child: ColoredBox(color: Color(0x00000000))),
          projectCapsule: ListenableBuilder(
            listenable: projects,
            builder: (context, _) => _Place(projects: projects, menu: page.capsuleMenu),
          ),
          view: graph.view,
          syncGroup: graph.sync,
          newChange: graph.newChange,
          inspector: graph.inspector,
          inspectorOwner: scope,
          minimap: graph.minimap,
          minimapWidth: scope?.model.minimapSource.cardWidth,
          atPill: graph.atPill,
          staleNotice: graph.staleNotice,
          toast: toasts != null && toasts.occupied ? ShellToastView(toasts: toasts) : null,
        );
        return GraphSearchShortcuts(search: scope?.search, child: shell);
      },
    );
  }
}

/// PLACE: the capsule of the open project, else the empty island. All Projects… opens or brings forward the Projects
/// window through the window's [AppWindowActionsScope] and stays disabled without one (a catalogue preview), and so do
/// Project Settings… (the Project tab) and Settings… (the tab shown last). The page's view model owns the capsule's
/// [menu].
class _Place extends StatelessWidget {
  const _Place({required this.projects, required this.menu});

  final ProjectSession projects;
  final ProjectCapsuleMenu menu;

  @override
  Widget build(BuildContext context) {
    final ProjectEntry? project = projects.current;
    if (project == null) {
      return const ShellEmptyIsland();
    }
    final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
    return ProjectCapsule(
      project: project,
      recent: projects.recent,
      onOpen: (path) => unawaited(openRecentProject(projects, windows, path)),
      onAllProjects: windows == null ? null : () => unawaited(windows.openProjects()),
      onProjectSettings: windows == null ? null : () => unawaited(windows.openSettings(target: SettingsTarget.project)),
      onSettings: windows == null ? null : () => unawaited(windows.openSettings()),
      menu: menu,
    );
  }
}

/// Hands the window's key status ([ZsAppearance.inactive]) to [page] at mount and whenever it changes, so the page
/// refreshes the project each time the window turns active again.
class _OnWindowActive extends StatelessWidget {
  const _OnWindowActive({required this.page, required this.child});

  final HomePageViewModel page;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Only the appearance and the parent rebuild this widget; the view model acts on a change of the flag only.
    page.windowInactive(inactive: ZsAppearance.of(context).inactive);
    return child;
  }
}
