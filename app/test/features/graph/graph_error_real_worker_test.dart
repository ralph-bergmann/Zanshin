// SPDX-License-Identifier: MIT

// A broken setting or config file on the REAL worker isolate and cdylib: the project opens, jj refuses the graph's
// load, the card names what is broken, and a save on Settings' Config file page brings the graph back. The search field
// shows the faults of the search itself, and so does the card while there is no graph; those of `revsets.log` show on
// the card and in the field's menu.

import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_field.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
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
import 'package:zanshin_ui/zanshin_ui.dart' show JjMessage;

import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';

void main() {
  setUpIconRegistry();

  // With `opened`, the file breaks only after the graph has loaded.
  for (final (String name, :bool opened, :String broken, :String repaired, :List<String> shown, :String spoken)
      in <(String, {bool opened, String broken, String repaired, List<String> shown, String spoken})>[
        (
          'a project with a broken template opens, the card leads to its file, and saving it loads the graph',
          opened: false,
          broken: "templates.op_summary = 'description.frst_line()'\n",
          repaired: "templates.op_summary = 'description.first_line()'\n",
          shown: <String>["jj can't read templates.op_summary", 'description.frst_line()'],
          spoken: "Method `frst_line` doesn't exist for type `String`",
        ),
        (
          "an open project's file that is no TOML any more: the card leads to it, and saving it loads the graph",
          opened: true,
          broken: '# my name\n[user\nname = "Me"\n',
          repaired: '# my name\n[user]\nname = "Me"\n',
          shown: <String>[
            'A jj config file is broken',
            "jj can't read this file, so it refuses every command in this repository. Your changes are safe.",
            'TOML parse error at line 2, column 6',
            '  |\n2 | [user\n  |      ^',
          ],
          spoken:
              'Configuration cannot be parsed as TOML document. Caused by: TOML parse error at line 2, column 6. '
              'Unclosed table, expected `]`.',
        ),
      ]) {
    testWidgets(name, (tester) async {
      useShellWindow(tester);
      final (ZanshinWorker worker, Directory dir, String path, File file, SettingsStore store) = (await tester.runAsync(
        () async {
          final ZanshinWorker worker = await startTestWorker();
          final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_error_');
          final path = '${dir.resolveSymbolicLinksSync()}/repo';
          Directory(path).createSync();
          await (await worker.initRepo(path, backend: 0)).close();
          await worker.configSet(_repoTarget, 'ui.color', 'never', workspaceRoot: path);
          final file = File((await worker.configFileRead(_repoTarget, workspaceRoot: path)).path);
          if (!opened) {
            file.writeAsStringSync(broken);
          }
          return (worker, dir, path, file, await SettingsStore.load(File('${dir.path}/settings.json')));
        },
      ))!;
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
      if (opened) {
        await _settle(tester, () => model.layout != null && timeline.operations.isNotEmpty);
        expect(card, findsNothing);
        file.writeAsStringSync(broken);
        model.reload();
      }
      await _settle(tester, () => card.evaluate().isNotEmpty && (opened || timeline.error != null));

      for (final part in shown) {
        expect(text(part), findsOneWidget, reason: part);
      }
      expect(tester.getSemantics(card).label, endsWith(' is broken. $spoken'));
      // jj's hint can hold the path too.
      expect(find.descendant(of: card, matching: find.text(file.path)), findsOneWidget);
      await tester.tap(find.text('Open config file'));
      expect(windows.settings, <SettingsTarget?>[SettingsTarget.projectConfigFile]);

      await pump(settings: true);
      final Finder editor = find.byType(EditableText);
      await _settle(tester, () => editor.evaluate().isNotEmpty);
      expect(tester.widget<EditableText>(editor).controller.text, broken);
      await tester.enterText(editor, repaired);
      await tester.pump();
      await tester.tap(find.bySemanticsIdentifier('settings-config-save'));
      await tester.pump();
      await _settle(tester, () => model.error == null && model.layout != null && timeline.operations.isNotEmpty);
      expect(file.readAsStringSync(), repaired);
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
    });
  }

  test("a broken mutable(): jj's refusal of absorb holds a diagram, the words the app shows do not", () async {
    final ZanshinWorker worker = await startTestWorker();
    addTearDown(worker.close);
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_absorb_refusal_');
    addTearDown(() => dir.delete(recursive: true));
    final String path = dir.resolveSymbolicLinksSync();
    final RepoHandle handle = await worker.initRepo(path, backend: 0);
    addTearDown(handle.close);
    final String first = (await handle.status()).workingCopyChangeId!;
    await handle.describe(changeId: first, description: 'first');
    await handle.newChange(<String>[first]);
    await worker.configSet(_repoTarget, 'revset-aliases."mutable()"', 'gone(', workspaceRoot: path);

    final ActionRefusal refusal = (await handle.changeActions(first)).absorb.refusal!;
    expect(refusal.context, contains('1 | gone(\n  |      ^---'));
    expect(refusal.words, 'In alias `mutable()`: Expected <argument>.');
  });

  test(
    'a broken revsets.short-prefixes: the bookmark and the tag read fail with a diagram, the reason below it',
    () async {
      final ZanshinWorker worker = await startTestWorker();
      addTearDown(worker.close);
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_refs_failure_');
      addTearDown(() => dir.delete(recursive: true));
      final String path = dir.resolveSymbolicLinksSync();
      final RepoHandle handle = await worker.initRepo(path, backend: 0);
      addTearDown(handle.close);
      await worker.configSet(_repoTarget, 'revsets.short-prefixes', 'gone(', workspaceRoot: path);

      for (final read in <AsyncCallback>[() => handle.bookmarks(allRemotes: true), handle.tags]) {
        await expectLater(
          read(),
          throwsA(
            isA<ZanshinFfiException>()
                .having((e) => e.context, 'context', contains('1 | gone(\n  |      ^---'))
                .having((e) => JjMessage(e.context!).reason, 'reason', 'Expected <argument>.'),
          ),
        );
      }
    },
  );

  const evaluation = 'The revset has fewer than the expected 1 revisions (got 0)';
  // A sound `immutable_heads()` shows the graph before the search, a broken one the card.
  for (final (String name, :String heads, :bool sound, search: String query, :String message)
      in const <(String, {String heads, bool sound, String search, String message})>[
        (
          "with nothing to snapshot, an immutable_heads() that does not resolve is the card's, not the search field's; "
              "a search for a missing name is the field's and, without a graph, the search card's",
          heads: 'nope',
          sound: false,
          search: 'missing',
          message: "Revision `missing` doesn't exist",
        ),
        (
          "an immutable_heads() that fails on evaluation is the card's; a search that fails so is the field's and, "
              "without a graph, the search card's",
          heads: 'exactly(none(), 2)',
          sound: false,
          search: 'exactly(none(), 1)',
          message: evaluation,
        ),
        (
          "with a sound immutable_heads(), a search that fails on evaluation is the field's alone: the graph shows",
          heads: 'none()',
          sound: true,
          search: 'exactly(none(), 1)',
          message: evaluation,
        ),
      ]) {
    testWidgets(name, (tester) async {
      final rig = _SearchRig(tester);
      await rig.open(<String, String>{'revset-aliases."immutable_heads()"': heads}, query: query);
      final _SearchRig(:GraphViewModel model, :Finder card, :Finder pill) = rig;

      final Finder fieldError = find.bySemanticsIdentifier('graph-search-error');
      await tester.tap(pill);
      await tester.pump();
      expect(find.bySemanticsIdentifier('graph-search-menu-config-own'), findsOneWidget, reason: 'the menu is open');
      expect(fieldError, findsNothing);
      if (sound) {
        expect(card, findsNothing);
      } else {
        expect(_text(card, "jj can't use the setting revset-aliases.immutable_heads()"), findsOneWidget);
        expect(_text(card, await rig.configFile(ConfigScope.repo)), findsOneWidget);
        expect(_text(card, 'Open config file'), findsOneWidget);
      }

      await tester.tap(find.bySemanticsIdentifier('graph-search-menu-config-own'));
      await _settle(tester, () => model.revsetError != null);
      // Over a graph the field alone says it; without one the card does too.
      expect(card, sound ? findsNothing : findsOneWidget);
      expect(_text(card, 'This search fails'), sound ? findsNothing : findsOneWidget);
      expect(_text(card, "jj can't use the setting"), findsNothing);
      await tester.tap(pill);
      await tester.pump();
      expect(_text(fieldError, message), findsOneWidget);
      await rig.close();
    });
  }

  // The card shows jj's whole text, the menu's row its one-line message.
  for (final (
        String fails,
        Map<String, String> config,
        String code,
        :String setting,
        :List<String> reason,
        :String spoken,
        :String message,
      )
      in const <
        (String, Map<String, String>, String, {String setting, List<String> reason, String spoken, String message})
      >[
        (
          'names a missing revision',
          <String, String>{'revsets.log': 'gone'},
          'jj.revset_resolution_error',
          setting: 'revsets.log',
          reason: <String>["Revision `gone` doesn't exist"],
          spoken: "Revision `gone` doesn't exist",
          message: "Revision `gone` doesn't exist",
        ),
        (
          'does not parse',
          // Without a setting of its own, `revsets.short-prefixes` is the broken text too, and jj names that setting.
          <String, String>{'revsets.log': 'gone(', 'revsets.short-prefixes': 'none()'},
          'jj.revset_parse_error',
          setting: 'revsets.log',
          reason: <String>[' --> 1:6', '  |\n1 | gone(\n  |      ^---\n  |', '  = expected <argument>'],
          spoken: 'Expected <argument>.',
          message: 'Syntax error at 6: expected <argument>',
        ),
        (
          'uses an alias that does not parse',
          <String, String>{
            'revsets.log': 'none() | bad',
            'revset-aliases.bad': 'y &',
            'revsets.short-prefixes': 'none()',
          },
          'jj.revset_parse_error',
          setting: 'revset-aliases.bad',
          reason: <String>[
            ' --> 1:10',
            '  |\n1 | none() | bad\n  |          ^-^\n  |',
            '  = In alias `bad`:  --> 1:4',
            '  |\n1 | y &\n  |    ^---\n  |',
            '  = expected `::`, `..`, `~`, or <primary>',
          ],
          spoken: 'In alias `bad`: Expected `::`, `..`, `~`, or <primary>.',
          message: 'Error at 10: In alias `bad`: Syntax error: expected `::`, `..`, `~`, or <primary>',
        ),
        (
          'fails on evaluation',
          <String, String>{'revsets.log': 'exactly(none(), 1)'},
          'jj.revset_resolution_error',
          setting: 'revsets.log',
          reason: <String>[evaluation],
          spoken: evaluation,
          message: evaluation,
        ),
      ]) {
    testWidgets("a revsets.log that $fails is the card's without a search, and the menu's; another view and the "
        'repaired setting load the graph', (tester) async {
      final rig = _SearchRig(tester);
      await rig.open(config);
      final _SearchRig(:GraphViewModel model, :Finder card, :Finder pill) = rig;
      final Finder log = find.bySemanticsIdentifier('graph-search-menu-log');

      expect(_text(card, 'The graph could not be loaded'), findsOneWidget);
      for (final part in reason) {
        expect(_text(card, part), findsOneWidget, reason: part);
      }
      expect(tester.getSemantics(card).label, 'The graph could not be loaded. $spoken');
      expect(_text(card, 'Retry'), findsOneWidget);
      expect(model.error?.code, code);
      expect(_text(card, "jj can't use the setting $setting."), findsOneWidget);
      expect(_text(card, await rig.configFile(ConfigScope.repo)), findsOneWidget);
      await tester.tap(_text(card, 'Open config file'));
      expect(rig.windows.settings, <SettingsTarget?>[SettingsTarget.projectConfigFile]);
      await tester.tap(pill);
      await tester.pump();
      expect(_text(log, 'Fails: $message'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('graph-search-menu-all'));
      await _settle(tester, () => model.layout != null);
      expect(card, findsNothing);

      await tester.tap(pill);
      await tester.pump();
      await tester.tap(log);
      await _settle(tester, () => card.evaluate().isNotEmpty);
      await tester.runAsync(() => rig.worker.configSet(_repoTarget, 'revsets.log', 'root()', workspaceRoot: rig.path));
      await tester.tap(_text(card, 'Retry'));
      await _settle(tester, () => card.evaluate().isEmpty);
      expect((model.shown, model.revsetError), (1, null), reason: 'the repaired setting');
      await rig.close();
    });
  }

  testWidgets("a revsets.log in the workspace's config, which Zanshin does not edit: its path, no Open config file", (
    tester,
  ) async {
    final rig = _SearchRig(tester);
    await rig.open(<String, String>{'revsets.log': 'gone'}, scope: ConfigScope.workspace);

    expect(_text(rig.card, "jj can't use the setting revsets.log."), findsOneWidget);
    expect(_text(rig.card, await rig.configFile(ConfigScope.workspace)), findsOneWidget);
    expect(_text(rig.card, 'Retry'), findsOneWidget);
    expect(_text(rig.card, 'Open config file'), findsNothing);
    await rig.close();
  });

  // A filter for a path outside the repository does not parse.
  final outside = GraphFilterView(GraphFilter.files('../../outside'));
  const own = GraphConfigView('own');
  for (final (
        String name,
        :GraphShownView view,
        :String query,
        :String home,
        :Map<String, String> config,
        :String code,
        :String reason,
      )
      in <
        (
          String, {
          GraphShownView view,
          String query,
          String home,
          Map<String, String> config,
          String code,
          String reason,
        })
      >[
        (
          'a configuration that does not parse',
          view: own,
          query: 'gone(',
          home: revsetDefaultLog,
          config: const <String, String>{},
          code: 'jj.revset_parse_error',
          reason: 'expected <argument>',
        ),
        (
          'a configuration as the default search that names a missing revision',
          view: GraphShownView.defaultSearch,
          query: 'missing',
          home: 'own',
          config: const <String, String>{},
          code: 'jj.revset_resolution_error',
          reason: "Revision `missing` doesn't exist",
        ),
        (
          'a configuration with the text of revsets.log that fails on evaluation',
          view: own,
          query: 'exactly(none(), 1)',
          home: revsetDefaultLog,
          config: const <String, String>{'revsets.log': 'exactly(none(), 1)'},
          code: 'jj.revset_resolution_error',
          reason: evaluation,
        ),
        (
          'a filter',
          view: outside,
          query: 'all()',
          home: revsetDefaultLog,
          config: const <String, String>{},
          code: 'jj.revset_parse_error',
          reason: 'Invalid file pattern',
        ),
      ]) {
    testWidgets('the first load fails because of the stored search, $name: the card says so without a click, Edit '
        'search leads to it, and all() shows the graph and keeps it stored', (tester) async {
      final rig = _SearchRig(tester);
      await rig.open(config, query: query, view: view, home: home);
      final _SearchRig(:GraphViewModel model, :Finder card) = rig;
      final String text = view == outside ? outside.filter.revset : query;

      expect(_text(card, 'This search fails'), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text(text)), findsOneWidget);
      expect(_text(card, reason), findsWidgets);
      expect(_text(card, 'Retry'), findsNothing);
      expect(_text(card, 'Open config file'), findsNothing);
      expect(_text(card, "jj can't use the setting"), findsNothing);
      expect((model.error?.code, model.actionsEnabled), (code, false));

      await tester.tap(find.bySemanticsIdentifier('graph.edit-search'));
      await tester.pump();
      final EditableText field = tester.widget<EditableText>(
        find.descendant(of: find.byType(GraphSearchField), matching: find.byType(EditableText)),
      );
      if (view == outside) {
        expect((field.focusNode.hasFocus, field.controller.text), (true, '../../outside'));
        expect(rig.windows.configurations, 0);
      } else {
        expect((field.focusNode.hasFocus, rig.windows.configurations), (false, 1));
      }

      // A mouse press outside takes the focus from the field.
      await tester.tap(find.bySemanticsIdentifier('graph.show-all'), kind: PointerDeviceKind.mouse);
      await _settle(tester, () => model.layout != null);
      expect(card, findsNothing);
      expect((model.request?.revset, model.shown), ('all()', 2));
      expect(find.descendant(of: find.byType(GraphSearchField), matching: find.text('all()')), findsOneWidget);
      expect(field.controller.text, '', reason: 'the field reads the name alone');
      expect(rig.store.loadView(), view, reason: 'the stored search stays');
      await rig.close();
    });
  }

  for (final (String setting, Map<String, String> config, String reason)
      in const <(String, Map<String, String>, String)>[
        (
          'revsets.log-graph-prioritize',
          <String, String>{'revsets.log-graph-prioritize': 'missing'},
          "Revision `missing` doesn't exist",
        ),
        // An anchor of every request. The other settings keep jj's start from reading it first.
        (
          'revset-aliases.trunk()',
          <String, String>{
            'revsets.log': 'all()',
            'revset-aliases."immutable_heads()"': 'none()',
            'revset-aliases."trunk()"': 'gone(',
          },
          'expected <argument>',
        ),
      ]) {
    testWidgets("a broken $setting under a sound stored search is the card of that setting, not the search's", (
      tester,
    ) async {
      final rig = _SearchRig(tester);
      await rig.open(config, query: 'root()', view: own);

      expect(_text(rig.card, "jj can't use the setting $setting."), findsOneWidget);
      expect(_text(rig.card, reason), findsOneWidget);
      expect(_text(rig.card, 'Retry'), findsOneWidget);
      expect(_text(rig.card, 'Open config file'), findsOneWidget);
      expect(_text(rig.card, 'This search fails'), findsNothing);
      await tester.tap(rig.pill);
      await tester.pump();
      expect(find.bySemanticsIdentifier('graph-search-menu-config-own'), findsOneWidget, reason: 'the menu is open');
      expect(find.bySemanticsIdentifier('graph-search-error'), findsNothing);
      await rig.close();
    });
  }
}

const _repoTarget = ConfigScopeTarget(ConfigScope.repo);

/// Text inside [of] that contains [text], however it is styled.
Finder _text(Finder of, String text) =>
    find.descendant(of: of, matching: find.textContaining(text, findRichText: true));

/// The graph and its search field over a new repository on the real worker.
class _SearchRig {
  _SearchRig(this.tester);

  final WidgetTester tester;
  final model = GraphViewModel();
  final Finder card = find.bySemanticsIdentifier('graph-error');
  final Finder pill = find.bySemanticsIdentifier('graph-search-pill');
  final windows = FakeWindowActions();
  final _shell = ShellController();
  late final ZanshinWorker worker;
  late final String path;

  /// Holds the shown view.
  late final MemoryGraphSearchStore store;
  late final Directory _dir;
  late final SettingsStore _store;
  late final ProjectSession _session;
  late final ValueNotifier<AppSettings> _settings;
  late final GraphSearchController _search;

  /// Opens a repository whose config of [scope] sets [config] and waits for the first load; the saved search `own` is
  /// [query], the stored view is [view], the default search [home].
  Future<void> open(
    Map<String, String> config, {
    String query = 'all()',
    GraphShownView view = GraphShownView.defaultSearch,
    String home = revsetDefaultLog,
    ConfigScope scope = ConfigScope.repo,
  }) async {
    useShellWindow(tester);
    await tester.runAsync(() => _create(config, scope));
    store = MemoryGraphSearchStore(view: view);
    _session = ProjectSession(registry: ProjectRegistry(_store), repos: WorkerProjectRepos(worker));
    await tester.runAsync(() => _session.open(path));
    final source = RepoGraphSource(_session.repo!);
    _settings = ValueNotifier<AppSettings>(
      AppSettings(
        graph: GraphSettings(
          revsetConfigs: <RevsetConfiguration>[
            RevsetConfiguration(
              id: 'own',
              name: 'Own',
              rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.revset, value: query)],
            ),
          ],
          revsetDefault: home,
        ),
      ),
    );
    _search = GraphSearchController(
      model: model,
      source: RepoGraphSearchSource(_session.repo!, userEmail: () async => null, content: source.content),
      store: store,
      settings: _settings,
    );
    await tester.runAsync(
      () async => model.init(source, actions: RepoGraphActions(_session.repo!), revset: _search.revset),
    );
    await tester.pumpWidget(
      shellHost(
        AppWindowActionsScope(
          actions: windows,
          child: FloatingShell(
            controller: _shell,
            graph: GraphView(model: model, search: _search),
            view: GraphSearchField(search: _search),
          ),
        ),
      ),
    );
    await _settle(tester, () => model.error != null || model.revsetError != null || model.layout != null);
  }

  /// The path of the repository's config file of [scope].
  Future<String> configFile(ConfigScope scope) async {
    final ConfigFileText file = (await tester.runAsync(
      () => worker.configFileRead(ConfigScopeTarget(scope), workspaceRoot: path),
    ))!;
    return file.path;
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    _search.dispose();
    _settings.dispose();
    _shell.dispose();
    model.dispose();
    await settleSettingsWrites(tester, _store);
    await tester.runAsync(() async {
      await _session.closeProject();
      _session.dispose();
      await worker.close();
      _dir.deleteSync(recursive: true);
    });
  }

  Future<void> _create(Map<String, String> config, ConfigScope scope) async {
    worker = await startTestWorker();
    _dir = Directory.systemTemp.createTempSync('zanshin_graph_search_');
    path = '${_dir.resolveSymbolicLinksSync()}/repo';
    Directory(path).createSync();
    await (await worker.initRepo(path, backend: 0)).close();
    for (final MapEntry<String, String>(:key, :value) in config.entries) {
      await worker.configSet(ConfigScopeTarget(scope), key, value, workspaceRoot: path);
    }
    _store = await SettingsStore.load(File('${_dir.path}/settings.json'));
  }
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
