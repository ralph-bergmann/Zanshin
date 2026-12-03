// SPDX-License-Identifier: MIT

// One set of expectations for `jj config set`, `unset` and `list`, run against FakeProjectsEnvironment and against
// DesktopProjectsEnvironment on the REAL worker isolate and cdylib: a rule of the fake's own fails here.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../helpers/fake_projects_environment.dart';
import '../helpers/pinned_jj_config.dart';

/// A key no default config holds.
const _key = 'conformance.answer';

/// One environment under test, with the workspace root its repo-scope writes go to.
typedef _Env = ({ProjectsEnvironment env, String root});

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
  };

  group('FakeProjectsEnvironment', () {
    late _Env subject;

    setUp(() {
      final env = FakeProjectsEnvironment();
      // As the tests script it: jj lists each set value at the scope's layer.
      env.onConfigSet = (scope, name, value) => env.configEntries[name] = <ConfigEntry>[
        ConfigEntry(name: name, value: value, source: ConfigValueSource.repo, path: null, overridden: false),
      ];
      subject = (env: env, root: '/repo');
    });

    cases.forEach((name, run) => test(name, () => run(subject)));
  });

  group('DesktopProjectsEnvironment (real worker)', () {
    late ZanshinWorker worker;
    late _Env subject;

    setUpAll(() async {
      worker = await ZanshinWorker.start();
    });

    tearDownAll(() => worker.close());

    setUp(() async {
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_config_conformance_');
      addTearDown(() => dir.delete(recursive: true));
      final String root = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(root, backend: 0)).close();
      subject = (
        env: DesktopProjectsEnvironment(
          worker,
          diagnostics: () =>
              const Diagnostics(appVersion: '0.1.0', gitSha: 'abc1234', logPath: '/logs', jjLibVersion: '0.47.1'),
        ),
        root: root,
      );
    });

    cases.forEach((name, run) => test(name, () => run(subject)));
  }, skip: unpinnedJjConfigSkip);
}
