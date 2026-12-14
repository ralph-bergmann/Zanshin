// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin/src/features/projects/projects_search_focus.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/settings/settings_window_state.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';

import 'fake_window_actions.dart';
import 'fake_windows.dart';
import 'recording_shell.dart';
import 'settings_rig.dart';
import 'settle_settings.dart';
import 'shell_host.dart';
import 'test_worker.dart';

/// On the REAL worker: the config file of [scope] is no TOML, so a project does not open from Projects; the
/// failure's dialog leads to the file in Settings, and saving the repaired text there opens the project.
Future<void> repairBrokenConfigFile(WidgetTester tester, ConfigScope scope) async {
  const broken = '# my name\n[user\nname = "Me"\n';
  const repaired = '# my name\n[user]\nname = "Me"\n';
  final rig = _Rig(tester);
  await rig.pump(scope, broken);

  final Finder row = find.text('my project').first;
  await tester.tap(row);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(row);
  await tester.pump(kDoubleTapTimeout);
  final Finder failure = find.bySemanticsIdentifier('projects-failure');
  await rig.settle(() => failure.evaluate().isNotEmpty);
  // Its entry: the buttons take no tap before.
  await tester.pump(const Duration(milliseconds: 600));
  for (final part in <String>[
    'Could not open my project',
    'TOML parse error at line 2, column 6',
    'unclosed table, expected `]`',
    rig.file.path,
  ]) {
    final Finder line = find.descendant(of: failure, matching: find.textContaining(part, findRichText: true));
    expect(line, findsOneWidget, reason: part);
  }

  await tester.tap(find.descendant(of: failure, matching: find.text('Open config file')));
  final Finder editor = find.descendant(
    of: find.bySemanticsIdentifier('settings-config-editor'),
    matching: find.byType(EditableText),
  );
  await rig.settle(() => editor.evaluate().isNotEmpty);
  expect(tester.widget<EditableText>(editor).controller.text, broken);
  expect(failure, findsNothing, reason: 'it is gone before Settings shows the file');

  await tester.enterText(editor, repaired);
  await tester.pump();
  await tester.tap(find.bySemanticsIdentifier('settings-config-save'));
  await rig.settle(() => rig.projectRead);
  expect((rig.file.readAsStringSync(), rig.session.current?.path), (repaired, rig.path));
  expect(failure, findsNothing);
  expect(rig.opened, hasLength(1));
  expect(tester.widget<EditableText>(editor).controller.text, repaired, reason: 'the page stays');
  await rig.close();
}

/// Projects and Settings side by side over one session on the real worker.
class _Rig {
  _Rig(this.tester);

  final WidgetTester tester;
  final opened = <ProjectOpened>[];
  final _settings = SettingsWindowState();
  final _graph = ActiveGraph();
  final _codeFonts = InstalledCodeFonts.withReader(() async => const <String>[]);
  final _windows = AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {});
  late final _leave = LeaveSheetModel(windows: _windows);
  late final ProjectSession session;

  /// The project's folder.
  late final String path;

  /// The broken config file.
  late final File file;
  late final ZanshinWorker _worker;
  late final Directory _dir;
  late final SettingsStore _store;
  late final SettingsViewModel _vm;

  /// Whether Settings has read the opened project: the worker must not close before that.
  bool get projectRead => session.current != null && _vm.repoPath != null && _vm.immutableCount != null;

  /// Shows the windows over a project whose [scope] file holds [broken].
  Future<void> pump(ConfigScope scope, String broken) async {
    useShellWindow(tester, const Size(1520, 800));
    ZanshinShellPlatform.instance = RecordingShell();
    await tester.runAsync(() => _create(scope, broken));
    final registry = ProjectRegistry(_store);
    await tester.runAsync(() => registry.add(path));
    session = ProjectSession(registry: registry, repos: WorkerProjectRepos(_worker));
    final environment = DesktopProjectsEnvironment(
      _worker,
      diagnostics: () =>
          const Diagnostics(appVersion: '0.1.0', gitSha: 'abc1234', logPath: '/logs', jjLibVersion: '0.48.0'),
    );
    _vm = SettingsViewModel(
      store: _store,
      environment: environment,
      session: session,
      graph: _graph,
      codeFonts: _codeFonts,
    );
    final projects = ProjectsWindow(
      session: session,
      registry: registry,
      environment: environment,
      searchFocus: ProjectsSearchFocus(),
      windows: _windows,
      work: _leave,
      onOpened: opened.add,
    );
    await tester.pumpWidget(
      shellHost(
        Row(
          children: <Widget>[
            SizedBox(
              width: 900,
              child: AppWindowActionsScope(actions: _Actions(_settings), child: projects),
            ),
            SizedBox(
              width: 620,
              child: settingsWindow(state: _settings, windows: _windows, viewModel: _vm),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
  }

  /// Alternates real time and pumps until [done] holds, at most 15 s of real time.
  Future<void> settle(ValueGetter<bool> done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < const Duration(seconds: 15)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
    await tester.pump();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    _leave.dispose();
    _codeFonts.dispose();
    _graph.dispose();
    _settings.dispose();
    // The session's calls ran in the test's fake zone, so it closes there too.
    unawaited(session.closeProject());
    await settle(() => session.repo == null);
    await settleSettingsWrites(tester, _store);
    session.dispose();
    await tester.runAsync(() async {
      await _worker.close();
      _dir.deleteSync(recursive: true);
    });
  }

  Future<void> _create(ConfigScope scope, String broken) async {
    _worker = await startTestWorker();
    _dir = Directory.systemTemp.createTempSync('zanshin_broken_config_');
    path = '${_dir.resolveSymbolicLinksSync()}/my project';
    Directory(path).createSync();
    await (await _worker.initRepo(path, backend: 0)).close();
    final target = ConfigScopeTarget(scope);
    await _worker.configSet(target, 'ui.color', 'never', workspaceRoot: path);
    // Behind the worker's back, which writes no broken file.
    file = File((await _worker.configFileRead(target, workspaceRoot: path)).path)..writeAsStringSync(broken);
    _store = await SettingsStore.load(File('${_dir.path}/settings.json'));
  }
}

/// Shows in [window] what the app's window coordinator shows in Settings.
class _Actions extends FakeWindowActions {
  _Actions(this.window);

  final SettingsWindowState window;

  @override
  Future<void> openSettings({SettingsTarget? target}) async => window.show(target!);

  @override
  Future<void> openProjectConfigFile(ProjectConfigFile file) async => window.showProjectFile(file);
}
