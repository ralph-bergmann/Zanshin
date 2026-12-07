// SPDX-License-Identifier: MIT

// A broken setting on the REAL worker isolate and cdylib: the project opens, jj refuses the graph's load, the card
// names the setting, and a save on Settings' Config file page brings the graph back. The search field shows only the
// faults of the search itself.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_field.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/settings/settings_config_file_page.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/pinned_jj_config.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();

  testWidgets('a project with a broken template opens, the card leads to its file, and saving it loads the graph', (
    tester,
  ) async {
    useShellWindow(tester);
    const broken = 'description.frst_line()';
    const repoTarget = ConfigScopeTarget(ConfigScope.repo);
    final (ZanshinWorker worker, Directory dir, String path, SettingsStore store) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await ZanshinWorker.start();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_error_');
      final path = '${dir.resolveSymbolicLinksSync()}/repo';
      Directory(path).createSync();
      await (await worker.initRepo(path, backend: 0)).close();
      await worker.configSet(repoTarget, 'templates.op_summary', broken, workspaceRoot: path);
      return (worker, dir, path, await SettingsStore.load(File('${dir.path}/settings.json')));
    }))!;
    final session = ProjectSession(registry: ProjectRegistry(store), repos: WorkerProjectRepos(worker));
    await tester.runAsync(() => session.open(path));
    final model = GraphViewModel();
    final timeline = UndoTimelineModel(RepoUndoTimelineSource(session.repo!), graph: model);
    final preferences = GraphPreferences(store);
    final graph = ActiveGraph()..value = GraphMenuBinding(model: model, preferences: preferences);
    final codeFonts = InstalledCodeFonts.withReader(() async => const <String>[]);
    final vm = _Settings(
      store: store,
      environment: DesktopProjectsEnvironment(
        worker,
        diagnostics: () =>
            const Diagnostics(appVersion: '0.1.0', gitSha: 'abc1234', logPath: '/logs', jjLibVersion: '0.48.0'),
      ),
      session: session,
      graph: graph,
      codeFonts: codeFonts,
    )..init();
    await tester.runAsync(
      () async => model.init(RepoGraphSource(session.repo!), actions: RepoGraphActions(session.repo!)),
    );
    final windows = FakeWindowActions();
    Future<void> pump({bool settings = false}) => tester.pumpWidget(
      shellHost(
        AppWindowActionsScope(
          actions: windows,
          child: Row(
            children: <Widget>[
              Expanded(child: GraphView(model: model)),
              if (settings)
                SizedBox(
                  width: 620,
                  child: SettingsConfigFilePage(
                    vm: vm,
                    scope: ConfigScope.repo,
                    back: 'repo',
                    onBack: () {},
                    onEditing: (_) {},
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await pump();
    final Finder card = find.bySemanticsIdentifier('graph-error');
    Finder text(String text) => find.descendant(of: card, matching: find.textContaining(text, findRichText: true));
    await _settle(tester, () => card.evaluate().isNotEmpty && timeline.error != null);

    final ConfigFileText file = (await tester.runAsync(
      () => worker.configFileRead(repoTarget, workspaceRoot: path),
    ))!;
    expect(text("jj can't read templates.op_summary"), findsOneWidget);
    expect(text(broken), findsOneWidget);
    expect(text(file.path), findsOneWidget);
    await tester.tap(find.text('Open config file'));
    expect(windows.settings, <SettingsTarget?>[SettingsTarget.projectConfigFile]);

    await pump(settings: true);
    final Finder editor = find.byType(EditableText);
    await _settle(tester, () => editor.evaluate().isNotEmpty);
    expect(tester.widget<EditableText>(editor).controller.text, file.text);
    await tester.enterText(editor, file.text.replaceFirst('frst_line', 'first_line'));
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier('settings-config-save'));
    await tester.pump();
    await _settle(tester, () => model.layout != null && timeline.operations.isNotEmpty);
    expect(card, findsNothing, reason: 'the save loads the graph, without Retry');
    expect((model.error, timeline.error, model.actionsEnabled), (null, null, true));
    await _settle(tester, () => vm.readAgain);

    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
    codeFonts.dispose();
    graph.dispose();
    timeline.dispose();
    model.dispose();
    preferences.dispose();
    await settleSettingsWrites(tester, store);
    await tester.runAsync(() async {
      await session.closeProject();
      session.dispose();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  }, skip: unpinnedJjConfigSkip != null);

  testWidgets('with nothing to snapshot, an immutable_heads() that does not resolve is the card\'s, not the search '
      'field\'s; a search for a missing name stays the field\'s', (tester) async {
    useShellWindow(tester);
    const repoTarget = ConfigScopeTarget(ConfigScope.repo);
    final (ZanshinWorker worker, Directory dir, String path, SettingsStore store) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await ZanshinWorker.start();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_alias_');
      final path = '${dir.resolveSymbolicLinksSync()}/repo';
      Directory(path).createSync();
      await (await worker.initRepo(path, backend: 0)).close();
      await worker.configSet(repoTarget, 'revset-aliases."immutable_heads()"', 'nope', workspaceRoot: path);
      return (worker, dir, path, await SettingsStore.load(File('${dir.path}/settings.json')));
    }))!;
    final session = ProjectSession(registry: ProjectRegistry(store), repos: WorkerProjectRepos(worker));
    await tester.runAsync(() => session.open(path));
    final model = GraphViewModel();
    final source = RepoGraphSource(session.repo!);
    final settings = ValueNotifier<AppSettings>(
      const AppSettings(
        graph: GraphSettings(
          revsetConfigs: <RevsetConfiguration>[
            RevsetConfiguration(
              id: 'own',
              name: 'Own',
              rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.revset, value: 'missing')],
            ),
          ],
        ),
      ),
    );
    final search = GraphSearchController(
      model: model,
      source: RepoGraphSearchSource(session.repo!, userEmail: () async => null, content: source.content),
      store: MemoryGraphSearchStore(),
      settings: settings,
    );
    await tester.runAsync(
      () async => model.init(source, actions: RepoGraphActions(session.repo!), revset: search.revset),
    );
    final shell = ShellController();
    await tester.pumpWidget(
      shellHost(
        AppWindowActionsScope(
          actions: FakeWindowActions(),
          child: FloatingShell(
            controller: shell,
            graph: GraphView(model: model),
            view: GraphSearchField(search: search),
          ),
        ),
      ),
    );
    await _settle(tester, () => model.error != null || model.revsetError != null);

    final Finder card = find.bySemanticsIdentifier('graph-error');
    final Finder fieldError = find.bySemanticsIdentifier('graph-search-error');
    final Finder pill = find.bySemanticsIdentifier('graph-search-pill');
    Finder text(Finder of, String text) =>
        find.descendant(of: of, matching: find.textContaining(text, findRichText: true));
    final ConfigFileText file = (await tester.runAsync(
      () => worker.configFileRead(repoTarget, workspaceRoot: path),
    ))!;
    await tester.tap(pill);
    await tester.pump();
    expect(find.bySemanticsIdentifier('graph-search-menu-config-own'), findsOneWidget, reason: 'the menu is open');
    expect(fieldError, findsNothing);
    expect(text(card, "jj can't use the setting revset-aliases.immutable_heads()"), findsOneWidget);
    expect(text(card, file.path), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('graph-search-menu-config-own'));
    await _settle(tester, () => model.revsetError != null);
    expect(card, findsNothing);
    await tester.tap(pill);
    await tester.pump();
    expect(text(fieldError, "Revision `missing` doesn't exist"), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    search.dispose();
    settings.dispose();
    shell.dispose();
    model.dispose();
    await settleSettingsWrites(tester, store);
    await tester.runAsync(() async {
      await session.closeProject();
      session.dispose();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  }, skip: unpinnedJjConfigSkip != null);
}

/// Says when the reads after a save are done: the worker must not close before them.
class _Settings extends SettingsViewModel {
  _Settings({
    required super.store,
    required super.environment,
    required super.session,
    required super.graph,
    required super.codeFonts,
  });

  var readAgain = false;

  @override
  Future<void> configFileSaved() async {
    await super.configFileSaved();
    readAgain = true;
  }
}

/// Alternates real time and pumps until [done] holds, at most 15 s of real time.
Future<void> _settle(WidgetTester tester, ValueGetter<bool> done) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 15)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
  await tester.pump();
}
