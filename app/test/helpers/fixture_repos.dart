// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// Unpacks `test-fixtures/repos/<name>.tar` with the system `tar` into a fresh temp folder and opens it with
/// [worker]. The handle is closed and the folder deleted when the calling test (or, from `setUpAll`, its group)
/// ends.
///
/// Only plain `.tar` archives: macOS `tar` reads `.tar.zst` only through an external `zstd`.
Future<({String path, RepoHandle handle})> openFixtureRepo(ZanshinWorker worker, String name) async {
  final Directory dir = Directory.systemTemp.createTempSync('zanshin_fixture_$name');
  addTearDown(() => dir.delete(recursive: true));
  final ProcessResult tar = await Process.run('tar', <String>[
    '-xf',
    '../test-fixtures/repos/$name.tar',
    '-C',
    dir.path,
  ]);
  expect(tar.exitCode, 0, reason: '${tar.stderr}');
  final String path = dir.resolveSymbolicLinksSync();
  final RepoHandle handle = await worker.openRepo(path);
  addTearDown(handle.close);
  return (path: path, handle: handle);
}
