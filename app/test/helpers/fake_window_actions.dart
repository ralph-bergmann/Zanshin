// SPDX-License-Identifier: MIT

import 'package:zanshin/src/features/window/app_window_actions.dart';

/// [AppWindowActions] that records what was asked: the windows opened, every Settings target and every config file.
class FakeWindowActions implements AppWindowActions {
  /// Every `openSettings` call's target, in order.
  final settings = <SettingsTarget?>[];

  /// Every `openProjectConfigFile` call's file, in order.
  final configFiles = <ProjectConfigFile>[];

  var projects = 0;
  var configurations = 0;
  var pushes = 0;

  @override
  Future<void> openProjects() async => projects++;

  @override
  Future<void> openRevsetConfigs() async => configurations++;

  @override
  Future<void> openPush() async => pushes++;

  @override
  Future<void> openSettings({SettingsTarget? target}) async => settings.add(target);

  @override
  Future<void> openProjectConfigFile(ProjectConfigFile file) async => configFiles.add(file);
}
