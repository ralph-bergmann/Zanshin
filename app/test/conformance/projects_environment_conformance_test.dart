// SPDX-License-Identifier: MIT

// One set of expectations for `jj config set`, `unset`, `list`, `path` and `edit`, run against FakeProjectsEnvironment
// and against DesktopProjectsEnvironment on the REAL worker isolate and cdylib: a rule of the fake's own fails here.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../helpers/fake_projects_environment.dart';
import '../helpers/test_worker.dart';

/// A key no default config holds.
const _key = 'conformance.answer';

/// One environment under test, with the workspace root its repo-scope writes go to and the root of another project.
typedef _Env = ({ProjectsEnvironment env, String root, String other});

void main() {
  final cases = <String, AsyncValueSetter<_Env>>{
    'a name nobody set lists no entry': (s) async {
      expect(await s.env.configList(name: _key, workspaceRoot: s.root), isEmpty);
    },
    'a set at repo scope lists one repo entry': (s) async {
      await s.env.configSet(ConfigScope.repo, _key, '42', workspaceRoot: s.root);
      final List<ConfigEntry> entries = await s.env.configList(name: _key, workspaceRoot: s.root);
      expect(entries.map((e) => (e.name, e.source)), <(String, ConfigValueSource)>[(_key, ConfigValueSource.repo)]);
    },
    'unsetting the set key succeeds and the list is empty again': (s) async {
      await s.env.configSet(ConfigScope.repo, _key, '42', workspaceRoot: s.root);
      await s.env.configUnset(ConfigScope.repo, _key, workspaceRoot: s.root);
      expect(await s.env.configList(name: _key, workspaceRoot: s.root), isEmpty);
    },
    'unsetting a key the scope lacks throws jj.config_not_found': (s) async {
      await expectLater(
        s.env.configUnset(ConfigScope.repo, _key, workspaceRoot: s.root),
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.config_not_found')),
      );
    },
    'each project has its own config file': (s) async {
      final ConfigFileText one = await s.env.configFileRead(ConfigScope.repo, workspaceRoot: s.root);
      final ConfigFileText two = await s.env.configFileRead(ConfigScope.repo, workspaceRoot: s.other);
      expect(one.path, isNot(two.path));
      await s.env.configFileWrite(one.path, '$_key = 1\n', workspaceRoot: s.root);
      await s.env.configFileWrite(two.path, '$_key = 2\n', workspaceRoot: s.other);
      for (final (String root, String path, String text) in <(String, String, String)>[
        (s.root, one.path, '$_key = 1\n'),
        (s.other, two.path, '$_key = 2\n'),
      ]) {
        final ConfigFileText read = await s.env.configFileRead(ConfigScope.repo, workspaceRoot: root);
        expect((read.path, read.text), (path, text));
        expect(await s.env.configPath(ConfigScope.repo, workspaceRoot: root), path);
      }
    },
    'without a project there is no project file': (s) async {
      for (final read in <Future<Object>>[
        s.env.configPath(ConfigScope.repo),
        s.env.configFileRead(ConfigScope.repo),
      ]) {
        await expectLater(
          read,
          throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.config_path_not_found')),
        );
      }
    },
  };

  group('FakeProjectsEnvironment', () {
    late _Env subject;

    setUp(() {
      final env = FakeProjectsEnvironment();
      // As the tests script it: jj lists each set value at the scope's layer.
      env.onConfigSet = (scope, name, value) => env.configEntries[name] = <ConfigEntry>[
        ConfigEntry(name: name, value: value, source: ConfigValueSource.repo, path: null, overridden: false),
      ];
      subject = (env: env, root: '/repo', other: '/other');
    });

    cases.forEach((name, run) => test(name, () => run(subject)));
  });

  group('DesktopProjectsEnvironment (real worker)', () {
    late ZanshinWorker worker;
    late _Env subject;

    setUpAll(() async {
      worker = await startTestWorker();
    });

    tearDownAll(() => worker.close());

    setUp(() async {
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_config_conformance_');
      addTearDown(() => dir.delete(recursive: true));
      final String parent = dir.resolveSymbolicLinksSync();
      final root = '$parent/repo';
      final other = '$parent/other';
      for (final path in <String>[root, other]) {
        Directory(path).createSync();
        await (await worker.initRepo(path, backend: 0)).close();
      }
      subject = (
        env: DesktopProjectsEnvironment(
          worker,
          diagnostics: () =>
              const Diagnostics(appVersion: '0.1.0', gitSha: 'abc1234', logPath: '/logs', jjLibVersion: '0.47.1'),
        ),
        root: root,
        other: other,
      );
    });

    cases.forEach((name, run) => test(name, () => run(subject)));
  });
}
