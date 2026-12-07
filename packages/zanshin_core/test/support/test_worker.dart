// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:test/test.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

/// Starts a real worker, the only way a test of this package does so. It fails the test before the worker starts unless
/// `XDG_CONFIG_HOME` in [environment] (default: the process's) is the gate's throwaway folder: jj keeps repository
/// config below it, so without the pin the worker would read and write the developer's own.
///
/// [failBeforeHandshake] and [throwAsyncErrorAfterHandshake] are those of [ZanshinWorker.start].
Future<ZanshinWorker> startTestWorker({
  Map<String, String>? environment,
  bool failBeforeHandshake = false,
  bool throwAsyncErrorAfterHandshake = false,
}) async {
  final String? configHome = (environment ?? Platform.environment)['XDG_CONFIG_HOME'];
  // jj ignores a relative XDG_CONFIG_HOME and uses ~/.config.
  if (configHome == null || !configHome.startsWith('/') || !configHome.endsWith('/target/test-xdg-config')) {
    fail('XDG_CONFIG_HOME is not pinned to target/test-xdg-config — run `cargo make test-core <path>`');
  }
  return ZanshinWorker.start(
    failBeforeHandshake: failBeforeHandshake,
    throwAsyncErrorAfterHandshake: throwAsyncErrorAfterHandshake,
  );
}
