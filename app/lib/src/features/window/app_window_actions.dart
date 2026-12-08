// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// What a window's content may ask of the app's windows (Story 11.12): opening the other windows, so the content
/// itself stays window-agnostic. 11.13 binds the shortcuts.
abstract interface class AppWindowActions {
  /// Opens the Projects window, or brings it to the front (All Projects…, ⇧⌘O).
  Future<void> openProjects();

  /// Opens the jj log Configurations window, or brings it forward with its edits kept (Edit Configurations…, ⌥⌘L;
  /// Story 10.22).
  Future<void> openRevsetConfigs();

  /// Opens the project window's Push window over its sync's open Push sheet, or brings it to the front (Push…, ⇧⌘P;
  /// Story 11.31).
  Future<void> openPush();

  /// Opens the Settings window, or brings it forward (Story 11.7): without a [target] (⌘, and every "Settings…") on
  /// the tab shown last, its page unchanged; with one, switched to it.
  Future<void> openSettings({SettingsTarget? target});

  /// Opens the Settings window, or brings it forward, on the Config file page of [file]: a project's jj config file,
  /// whether that project is open or not.
  Future<void> openProjectConfigFile(ProjectConfigFile file);
}

/// The jj config file `file` of the project `name` at `root`.
typedef ProjectConfigFile = ({String root, String file, String name});

/// What [AppWindowActions.openSettings] shows (Story 11.7).
enum SettingsTarget {
  /// The General tab.
  general,

  /// The Project tab (General while no project is open).
  project,

  /// The Project tab's Immutable commits page (General while no project is open).
  immutableCommits,

  /// The General tab's Config file page: the user's jj config file.
  userConfigFile,

  /// The Project tab's Config file page: the open project's jj config file (General while no project is open).
  projectConfigFile,
}

/// Provides the [AppWindowActions] to a window's content; the window coordinator places one in each root it builds.
/// Outside one (a test, most catalogue previews) there are none, and the rows that need them stay disabled.
class AppWindowActionsScope extends InheritedWidget {
  /// Provides [actions] to [child].
  const AppWindowActionsScope({required this.actions, required super.child, super.key});

  /// The nearest actions, or null outside a window the coordinator built.
  static AppWindowActions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppWindowActionsScope>()?.actions;

  /// The app's window actions.
  final AppWindowActions actions;

  @override
  bool updateShouldNotify(AppWindowActionsScope oldWidget) => !identical(actions, oldWidget.actions);
}
