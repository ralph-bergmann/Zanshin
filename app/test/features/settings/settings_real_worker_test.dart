// SPDX-License-Identifier: MIT

// The Settings view model's writes on the REAL worker isolate and cdylib, over an in-test repository: what the page
// sends is what jj stores and parses.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart' show remoteBookmarkSymbol;
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show JjMessage;

import '../../helpers/test_worker.dart';

void main() {
  late ZanshinWorker worker;
  late Directory dir;
  late String path;
  late DesktopProjectsEnvironment environment;
  late ProjectSession session;
  late SettingsViewModel vm;

  setUp(() async {
    worker = await startTestWorker();
    dir = Directory.systemTemp.createTempSync('zanshin_settings_real_');
    path = dir.resolveSymbolicLinksSync();
    await (await worker.initRepo(path, backend: 0)).close();
    environment = DesktopProjectsEnvironment(
      worker,
      diagnostics: () =>
          const Diagnostics(appVersion: '0.1.0', gitSha: 'abc1234', logPath: '/logs', jjLibVersion: '0.47.1'),
    );
    final SettingsStore store = await SettingsStore.load(File('$path.settings.json'));
    session = ProjectSession(registry: ProjectRegistry(store), repos: WorkerProjectRepos(worker));
    await session.open(path);
    final codeFonts = InstalledCodeFonts.withReader(() async => const <String>[]);
    final graph = ActiveGraph();
    vm = SettingsViewModel(
      store: store,
      environment: environment,
      session: session,
      graph: graph,
      codeFonts: codeFonts,
    );
    // The first read of the project's config lands before any write, so it cannot overwrite a write's re-read.
    final loaded = Completer<void>();
    void projectRead() {
      if (vm.repoPath != null && !loaded.isCompleted) {
        loaded.complete();
      }
    }

    vm
      ..addListener(projectRead)
      ..init();
    await loaded.future.timeout(const Duration(seconds: 30));
    vm.removeListener(projectRead);
    addTearDown(() async {
      vm.dispose();
      graph.dispose();
      codeFonts.dispose();
      await session.closeProject();
      session.dispose();
      await worker.close();
      dir.deleteSync(recursive: true);
      File('$path.settings.json').deleteSync();
    });
  });

  test('a string value goes to jj as a TOML string and reads back as typed', () async {
    // The repo layer's own entry: the test environment's JJ_USER overrides user.name above it.
    Future<String?> repoName() async => tomlStringValue(
      (await environment.configList(
        name: SettingsKeys.userName,
        workspaceRoot: path,
      )).lastWhere((entry) => entry.source == ConfigValueSource.repo).value,
    );
    for (final text in <String>['Jane Doe [C]', '"my trunk"', r'a\b']) {
      expect(await vm.setString(ConfigScope.repo, SettingsKeys.userName, text), isTrue, reason: text);
      expect(vm.errors, isEmpty, reason: text);
      expect(await repoName(), text);
    }
  });

  test('chips and a trunk that are no identifiers write aliases jj parses', () async {
    // Without the built-ins: they hold `trunk()` bare, and no remote bookmark `c++20@origin` exists here.
    const heads = ImmutableHeads(builtins: <String>{}, bookmarks: <String>['c++20', 'foo-', 'a@b']);
    expect(await vm.writeImmutable(heads), isTrue);
    for (final (String name, String trunk) in const <(String, String)>[
      ('c++20', '"c++20"@origin'),
      ('ümlaut', 'ümlaut@origin'),
    ]) {
      expect(await vm.setString(ConfigScope.repo, trunkKey, remoteBookmarkSymbol(name, 'origin')), isTrue);
      expect(vm.errors, isEmpty);

      expect(await vm.revsetError('::immutable_heads()'), isNull);
      expect(await vm.revsetError('present(trunk())'), isNull);
      expect(vm.stringValue(trunkKey, project: true), trunk);
    }
    expect(vm.immutableHeads, heads, reason: 'the page reads its chips back');
  });

  test("a revset that does not parse is jj's message on one line, with its column", () async {
    expect(await vm.revsetError('bad(('), 'Syntax error at 6: expected <expression>');
    expect(await vm.revsetError('  bad(('), 'Syntax error at 8: expected <expression>');
    expect(
      await vm.revsetError('builtin_immutable_heads() | bad(('),
      'Syntax error at 34: expected <expression>',
    );
  });

  test("a revset that fails only on evaluation is jj's reason; one that matches nothing passes", () async {
    const failing = 'The revset has fewer than the expected 1 revisions (got 0)';
    expect(await vm.revsetError('exactly(none(), 1)'), failing);
    expect(await vm.revsetError('present(none()) | exactly(none(), 1)'), failing);
    expect(await vm.revsetError('none()'), isNull);
  });

  test('a revsets.short-prefixes that does not parse fails the check of any revset with a diagram', () async {
    expect(await vm.setString(ConfigScope.repo, 'revsets.short-prefixes', 'gone(& x'), isTrue);
    final error = JjMessage((await vm.revsetError('root()'))!);
    expect(error.hasDiagram, isTrue);
    expect(error.spoken, 'Invalid `revsets.short-prefixes`: Expected <argument>.');
  });
}
