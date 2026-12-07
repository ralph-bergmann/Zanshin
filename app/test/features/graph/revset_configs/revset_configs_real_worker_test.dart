// SPDX-License-Identifier: MIT

// The jj log Configurations window's counts on the REAL worker isolate and cdylib.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/revset_configs/revset_configs_window.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../../../helpers/icon_registry.dart';
import '../../../helpers/settle_settings.dart';
import '../../../helpers/shell_host.dart';
import '../../../helpers/test_worker.dart';

void main() {
  setUpIconRegistry();

  testWidgets('a configuration that fails on evaluation leaves the count of one selected right after it alone', (
    tester,
  ) async {
    useShellWindow(tester);
    final (ZanshinWorker worker, Directory dir, ProjectRepo repo, SettingsStore store) = (await tester.runAsync(
      () async {
        final ZanshinWorker worker = await startTestWorker();
        final Directory dir = Directory.systemTemp.createTempSync('zanshin_revset_configs_');
        final path = '${dir.resolveSymbolicLinksSync()}/repo';
        Directory(path).createSync();
        await (await worker.initRepo(path, backend: 0)).close();
        final SettingsStore store = await SettingsStore.load(File('${dir.path}/settings.json'));
        await store.update(
          (s) => s.copyWith(
            graph: const GraphSettings(
              revsetConfigs: <RevsetConfiguration>[
                RevsetConfiguration(
                  id: 'failing',
                  name: 'Failing',
                  rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.revset, value: 'exactly(none(), 1)')],
                ),
                RevsetConfiguration(
                  id: 'sound',
                  name: 'Sound',
                  rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.revset, value: 'root()')],
                ),
              ],
            ),
          ),
        );
        return (worker, dir, await WorkerProjectRepos(worker).open(path), store);
      },
    ))!;
    final model = GraphViewModel();
    final source = RepoGraphSource(repo);
    final search = GraphSearchController(
      model: model,
      source: RepoGraphSearchSource(repo, userEmail: () async => null, content: source.content),
      store: MemoryGraphSearchStore(),
      settings: store,
    );
    final preferences = GraphPreferences(store);
    final graph = ActiveGraph()..value = GraphMenuBinding(model: model, preferences: preferences, search: search);
    final windows = AppWindows(exitProcess: () async {});
    await tester.runAsync(() async => model.init(source, actions: RepoGraphActions(repo), revset: search.revset));
    await tester.pumpWidget(
      shellHost(
        Center(
          child: SizedBox(
            width: 880,
            height: 580,
            child: RevsetConfigsWindow(settings: store, graph: graph, windows: windows, openUrl: (_) async {}),
          ),
        ),
      ),
    );
    Finder count(String text) => find.descendant(
      of: find.bySemanticsIdentifier('revset-configs-count'),
      matching: find.textContaining(text, findRichText: true),
    );
    // The entry the window opened with is counted in a batch of its own.
    await _settle(tester, count('of 2 changes match'));

    // No time passes between the two, so both wait for the same pause.
    await tester.tap(find.bySemanticsIdentifier('revset-configs-item-failing'));
    await tester.pump();
    expect(find.textContaining("jj log -r 'exactly(none(), 1)'"), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('revset-configs-item-sound'));
    await tester.pump();
    expect(count(''), findsNothing, reason: 'the pause has not ended');
    await _settle(tester, count(''));
    expect(count('1 of 2 changes match'), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('revset-configs-item-failing'));
    await tester.pump();
    expect(count('The revset has fewer than the expected 1 revisions (got 0)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    search.dispose();
    preferences.dispose();
    graph.dispose();
    model.dispose();
    await settleSettingsWrites(tester, store);
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  });
}

/// Alternates real time and pumps until [shown] finds something, at most 15 s of real time.
Future<void> _settle(WidgetTester tester, Finder shown) async {
  final watch = Stopwatch()..start();
  while (shown.evaluate().isEmpty && watch.elapsed < const Duration(seconds: 15)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(shown, findsWidgets);
}
