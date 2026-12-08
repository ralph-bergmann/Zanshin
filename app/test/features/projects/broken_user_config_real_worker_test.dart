// SPDX-License-Identifier: MIT

// A file of its own: the environment with this test's user config is adopted for the whole process.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_core/zanshin_core.dart' show ConfigScope, adoptLoginShellEnvironment;

import '../../helpers/broken_config_repair.dart';
import '../../helpers/icon_registry.dart';

void main() {
  setUpIconRegistry();

  setUpAll(() async {
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_user_config_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final String home = dir.resolveSymbolicLinksSync();
    File('$home/config.toml').createSync();
    // A login shell gets `-l -i -c <command>`.
    final shell = File('$home/shell')
      ..writeAsStringSync('#!/bin/sh\nexport JJ_CONFIG=\'$home/config.toml\'\nexec /bin/sh -c "\$4"\n');
    expect(Process.runSync('chmod', <String>['755', shell.path]).exitCode, 0);
    expect((await adoptLoginShellEnvironment(shell: shell.path)).warnings, isEmpty);
  });

  testWidgets(
    "a project opens once the user's config file, which is no TOML, is repaired from the message",
    (tester) => repairBrokenConfigFile(tester, ConfigScope.user),
  );
}
