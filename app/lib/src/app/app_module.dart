// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:inject_annotation/inject_annotation.dart';

import '../features/graph/graph_source.dart' show RepoGraphSource;
import '../features/graph/revset_configs/revset_configs_window.dart';
import '../features/home/project_scope.dart';
import '../features/projects/project_session.dart';
import '../features/projects/projects_environment.dart';
import '../features/projects/projects_window.dart';
import '../features/settings/settings_window.dart';
import '../features/settings/settings_window_state.dart';
import '../features/sync/push_window.dart';
import '../features/window/app_window_actions.dart';
import '../features/window/app_windows.dart';
import '../features/window/zanshin_window_root.dart';
import '../links.dart';
import 'app_window_coordinator.dart';
import 'zanshin_app.dart';

/// DI module of the app's frame: the window coordinator over the window contents, the window actions it answers, the
/// browser opener and what each open repository's graph reads through. It installs
/// the graph of an open repository ([ProjectComponent]).
@Module(subcomponents: <Type>[ProjectComponent])
class AppModule {
  /// Provides the window coordinator (Story 11.12) over the session and the app's [windows]: the project window shows
  /// [project] (its `window:main` root over `HomePage`), Projects the [projects] content under the `window:projects`
  /// root, its `onOpened` handed through, and jj log Configurations (Story 10.22) its window under the
  /// `window:revset-configs` root, and Push (Story 11.31) its window under the content-sized `window:push` root.
  ///
  /// Settings (Story 11.7) shows its window under the content-sized `window:settings` root; the Projects window's
  /// Settings… and Set identity… open it through the coordinator's window actions.
  @provides
  @singleton
  AppWindowCoordinator coordinator(
    AppWindows windows,
    ProjectSession session,
    SettingsWindowState settingsState,
    ZanshinAppFactory project,
    ZanshinWindowRootFactory roots,
    ProjectsWindowFactory projects,
    RevsetConfigsWindowFactory revsetConfigs,
    PushWindowFactory push,
    SettingsWindowFactory settings,
  ) => AppWindowCoordinator(
    windows: windows,
    session: session,
    settingsState: settingsState,
    buildProject: project.create,
    buildProjects: (onOpened) => roots.create(
      windowKey: projectsWindowKey,
      child: projects.create(onOpened: onOpened),
    ),
    buildRevsetConfigs: () => roots.create(
      windowKey: revsetConfigsWindowKey,
      child: revsetConfigs.create(),
    ),
    buildPush: () => roots.create(
      windowKey: pushWindowKey,
      sizeToContent: true,
      child: push.create(),
    ),
    buildSettings: () => roots.create(
      windowKey: settingsWindowKey,
      sizeToContent: true,
      child: settings.create(),
    ),
  );

  /// Provides the window actions: the coordinator.
  @provides
  AppWindowActions windowActions(AppWindowCoordinator coordinator) => coordinator;

  /// Provides the browser opener (Help › jj Documentation, the Configurations window's Revset reference):
  /// [openInBrowser] in the app, a recording stand-in in tests.
  @provides
  AsyncValueSetter<Uri> openUrl() => openInBrowser;

  /// Provides what an open repository's graph reads from.
  @provides
  GraphSourceOf graphSourceOf() => RepoGraphSource.new;

  /// Provides what an open repository's Bookmarks and Tags lists read from.
  @provides
  RefListSourceOf refListSourceOf() => repoRefListSourceOf;

  /// Provides what an open repository's Fetch, Push and poll run through.
  @provides
  RemoteSyncOf remoteSyncOf(ProjectsEnvironment environment) => repoRemoteSyncOf(environment);
}
