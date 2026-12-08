// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// Starts a real worker, the only way a test of this package does so. It fails the test before the worker starts unless
/// `XDG_CONFIG_HOME` in [environment] (default: the process's) is the gate's throwaway folder: jj keeps repository
/// config below it, so without the pin the worker would read and write the developer's own.
Future<ZanshinWorker> startTestWorker({Map<String, String>? environment}) async {
  final String? configHome = (environment ?? Platform.environment)['XDG_CONFIG_HOME'];
  // jj ignores a relative XDG_CONFIG_HOME and uses ~/.config.
  if (configHome == null || !configHome.startsWith('/') || !configHome.endsWith('/target/test-xdg-config')) {
    fail('XDG_CONFIG_HOME is not pinned to target/test-xdg-config — run `cargo make test-app <path>`');
  }
  return ZanshinWorker.start();
}

/// The length of the shortest unique prefix of [changeId] in a repository that holds only this change and the root, and
/// no bookmark or tag named like a prefix of it. The root's change id is all `z`, so a random id that starts with `z`
/// needs more than one letter.
int prefixBesideRoot(String changeId) => changeId.indexOf(RegExp('[^z]')) + 1;
