// SPDX-License-Identifier: MIT

// The story's witnesses (Story 10.12): GraphView and GraphViewModel over RepoGraphSource on the REAL worker isolate and
// cdylib, an in-test native-backend repository in a temp folder. Worker I/O runs in `tester.runAsync`; what the view
// starts in the fake zone settles by alternating real time and pumps. Story 10.32 adds the inspector diff's word marks
// over the same real data path.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/bookmarks/bookmark_chip_state.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_edge_painter.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_metrics.dart';
import 'package:zanshin/src/features/graph/graph_name_sheet.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/inspector_diff_view.dart';
import 'package:zanshin/src/features/graph/inspector_viewed_store.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffLayoutSetting, SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_graph_search_source.dart';
import '../../helpers/fake_projects_environment.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';
import '../../helpers/toast_lines.dart';
import '../../helpers/word_marks.dart';

void main() {
  setUpIconRegistry();

  testWidgets('a describe reloads in place, a double-click edit moves @ and its lineage, all() shows more', (
    tester,
  ) async {
    useShellWindow(tester);
    final (ZanshinWorker worker, Directory dir, ProjectRepo repo) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await startTestWorker();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_real_repo_');
      final String path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      return (worker, dir, await WorkerProjectRepos(worker).open(path));
    }))!;
    final (String first, String second) = (await tester.runAsync(() async {
      final RepoHandle handle = repo.handle;
      final String first = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: first, description: 'first');
      final String second = (await handle.newChange(<String>[first])).newChangeIds.single;
      await handle.describe(changeId: second, description: 'second');
      return (first, second);
    }))!;
    final model = GraphViewModel();
    await tester.runAsync(() async => model.init(RepoGraphSource(repo), actions: RepoGraphActions(repo)));
    await tester.pumpWidget(shellHost(GraphView(model: model)));
    await _settle(tester, () => model.layout != null);
    await _settle(tester, () => _cardOf(second).evaluate().isNotEmpty);

    // A describe through the handle: the watcher's event reloads, the anchored (selected) card keeps its place.
    model.select(first);
    await tester.pump();
    final Finder firstCard = _cardOf(first);
    final Offset before = tester.getTopLeft(firstCard);
    final int version = model.layout!.version;
    await tester.runAsync(() => repo.handle.describe(changeId: first, description: 'first, described again'));
    await _settle(tester, () => model.layout!.version != version && !model.loading);
    expect(tester.getTopLeft(firstCard), before, reason: 'the anchored node keeps its place');
    final int node = model.layout!.indexOfKey(first)!;
    await _settle(tester, () => model.content.of(model.layout!, node)?.subject == 'first, described again');

    // A double-click on first runs `jj edit` through the model: @ moves there, and so does the gold lineage.
    model.select(null);
    await tester.pump();
    final Offset at = tester.getCenter(firstCard);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await tester.pump();
    await _settle(tester, () {
      final GraphLayout? layout = model.layout;
      return layout != null && layout.workingCopyIndex != null && layout.keyOf(layout.workingCopyIndex!) == first;
    });
    final String? workingCopy = (await tester.runAsync(() => repo.handle.status()))!.workingCopyChangeId;
    expect(workingCopy, first);
    final GraphLayout edited = model.layout!;
    final RouteGeometry geometry = (await tester.runAsync(() async => routeGraph(edited, GraphMetrics())))!;
    final painter = GraphEdgePainter(layout: edited, geometry: geometry, theme: GraphTheme.night);
    expect(painter.inLineage(edited.indexOfKey(first)!), isTrue);
    expect(
      painter.inLineage(edited.indexOfKey(second)!),
      isFalse,
      reason: "second is first's child, outside @'s lineage now",
    );

    // From `@` alone to all(): more nodes, and shown of total right in both.
    model.setRevset('@');
    await _settle(tester, () => model.request?.revset == '@' && model.shown == 1);
    final int total = model.total!;
    expect(total, greaterThan(1));
    model.setRevset('all()');
    await _settle(tester, () => model.request?.revset == 'all()' && model.shown! > 1);
    expect(model.shown, total, reason: 'all() shows every visible commit');
    expect(model.total, total);

    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  });

  // Story 10.32: the word segments for Ralph's three examples and a new file, read as the inspector reads them, reach
  // the paint surface exactly as the I/O matrix says, re-derived from the real worker's color-words lines (Story 5.10).
  testWidgets('a rewrite read through RepoGraphDetails.diff paints jj\'s changed words; an inserted line none', (
    tester,
  ) async {
    final (ZanshinWorker worker, Directory dir, ProjectRepo repo) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await startTestWorker();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_word_marks_');
      final String path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      return (worker, dir, await WorkerProjectRepos(worker).open(path));
    }))!;
    final Map<String, FileDiff> files = (await tester.runAsync(() async {
      final String path = dir.resolveSymbolicLinksSync();
      void write(String name, String text) => File('$path/$name').writeAsStringSync(text);
      write(
        'expression.dart',
        '    child: Text(isLastStep ? s.functionWizard_save : s.functionWizard_next),\n'
            '    a.functionWizard_save,\n'
            '    final größe = 1;\n',
      );
      write('split.dart', '    Expanded(child: _Line(color: isFirst ? null : lineColor)),\n    DecoratedBox(\n');
      write('comment.dart', '  padding: Spacing.spacing8,\n  child: label,\n');
      final RepoHandle handle = repo.handle;
      // `status` snapshots the three files into @; `new` puts an empty @ on top of them.
      await handle.newChange(<String>[(await handle.status()).workingCopyChangeId!]);
      write(
        'expression.dart',
        '    child: Text(isLastStep ? saveLabel : s.functionWizard_next),\n'
            '    a.functionWizard_next,\n'
            '    final größe = 2;\n',
      );
      write(
        'split.dart',
        '    Expanded(\n      child: _Line(color: isFirst ? null : lineColor),\n    ),\n    DecoratedBox(\n',
      );
      write('comment.dart', '  // Small side padding.\n  padding: Spacing.spacing2,\n  child: label,\n');
      write('fresh.dart', '// A new file.\nconst fresh = true;\n');
      final details = RepoGraphDetails(repo, FakeProjectsEnvironment(), root: path);
      // A commit id, as the inspector passes it (`show` snapshots the rewrite first).
      final String commitId = (await details.show('@')).change.commitId;
      return <String, FileDiff>{for (final FileDiff file in (await details.diff(commitId)).files) file.path: file};
    }))!;
    expect(files.keys, unorderedEquals(<String>['comment.dart', 'expression.dart', 'fresh.dart', 'split.dart']));

    // Story 5.10: the CLI's color-words lines — each block is inlined, so a changed line holds both sides' words.
    const expected = <String, Map<String, List<String>>>{
      'expression.dart': <String, List<String>>{
        '    child: Text(isLastStep ? s.functionWizard_savesaveLabel : s.functionWizard_next),': <String>[
          '-s.functionWizard_save',
          '+saveLabel',
        ],
        '    a.functionWizard_savefunctionWizard_next,': <String>['-functionWizard_save', '+functionWizard_next'],
        '    final größe = 12;': <String>['-1', '+2'],
      },
      // `    Expanded(`'s only changed run is its line break: no mark.
      'split.dart': <String, List<String>>{
        '      child: _Line(color: isFirst ? null : lineColor),': <String>['+      ', '+,'],
        '    ),': <String>['+    '],
      },
      // The inserted comment shares old line 1's number, so it is a changed line marking the comment.
      'comment.dart': <String, List<String>>{
        '  // Small side padding.': <String>['+// Small side padding.'],
        '  padding: Spacing.spacing8spacing2,': <String>['+  ', '-spacing8', '+spacing2'],
      },
      'fresh.dart': <String, List<String>>{},
    };
    for (final MapEntry<String, Map<String, List<String>>>(key: path, value: marks) in expected.entries) {
      await tester.pumpWidget(
        shellHost(
          SizedBox(
            width: 700,
            child: InspectorDiffView(
              path: path,
              diff: files[path],
              error: null,
              layout: DiffLayoutSetting.unified,
              onLayoutChanged: (_) {},
            ),
          ),
        ),
      );
      expect(paintedWordMarks(tester, ZsColors.night), marks, reason: path);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  });

  testWidgets('Move to… a typed `@-` confirmed with ↩ moves the bookmark there and toasts what ran', (tester) async {
    useShellWindow(tester);
    final (ZanshinWorker worker, Directory dir, ProjectRepo repo) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await startTestWorker();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_move_to_');
      final String path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      return (worker, dir, await WorkerProjectRepos(worker).open(path));
    }))!;
    final RepoHandle handle = repo.handle;
    // first ← second ← @, the bookmark on first: `@-` is second, a move forwards.
    final (String first, String secondCommit) = (await tester.runAsync(() async {
      final String first = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: first, description: 'first');
      final String second = (await handle.newChange(<String>[first])).newChangeIds.single;
      await handle.describe(changeId: second, description: 'second');
      await handle.newChange(<String>[second]);
      await handle.bookmarkCreate(<String>['b-mark'], revision: first);
      return (first, (await handle.show(revset: second)).single.change.commitId);
    }))!;
    final model = GraphViewModel();
    await tester.runAsync(() async => model.init(RepoGraphSource(repo), actions: RepoGraphActions(repo)));
    final toasts = ShellToasts();
    final binding = GraphToasts(model, toasts);
    await tester.pumpWidget(shellHost(GraphView(model: model, bookmarks: () => handle.bookmarks(allRemotes: true))));
    await _settle(tester, () => _cardOf(first).evaluate().isNotEmpty);

    tester
        .widget<GraphCanvas>(find.byType(GraphCanvas))
        .cards
        .openBookmarks(first, Rect.fromCenter(center: tester.getCenter(_cardOf(first)), width: 40, height: 16));
    await _settle(tester, () => find.text('b-mark').evaluate().isNotEmpty);
    await tester.tap(find.text('b-mark'));
    await _settle(tester, () => find.text('Move to…').evaluate().isNotEmpty);
    await tester.tap(find.text('Move to…'));
    await _settle(tester, () => find.byType(GraphNameSheet).evaluate().isNotEmpty);
    await tester.enterText(find.byType(EditableText), '@-');
    await tester.pump();
    expect(find.text('jj bookmark move b-mark --to @-'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester, () => model.outcome.value != null && !model.loading);

    final Bookmark moved = (await tester.runAsync(handle.bookmarks))!.singleWhere((b) => b.name == 'b-mark');
    expect(moved.targetCommitId, secondCommit);
    final GraphOutcome outcome = model.outcome.value!;
    expect(outcome.action.command, 'jj bookmark move b-mark --to @-');
    final ShellToastEntry toast = toasts.current!;
    expect(
      toast.build(tester.element(find.byType(GraphView)), () {}).message.toPlainText(),
      'Moved b-mark to @-',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    binding.dispose();
    model.dispose();
    toasts.dispose();
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  });

  testWidgets(
    "an abandon of a hidden commit and a visible change says the CLI's Skipping line, then names only the visible one",
    (
      tester,
    ) async {
      final r = _ToastRepo(tester);
      final (:String hidden, first: _, :String second) = await r.chain();

      await tester.runAsync(() => r.model.run(GraphAbandon(<String>[hidden, second])));
      await r.ran();

      expect(
        r.message.toPlainText(),
        'Skipping 1 revisions that are already hidden.\nAbandoned ${second.substring(0, 8)}',
      );
      r.expectLinesPainted();
      await r.close();
    },
  );

  testWidgets("an abandon of a hidden commit only paints both of the CLI's lines", (tester) async {
    final r = _ToastRepo(tester);
    final (:String hidden, first: _, second: _) = await r.chain();

    await tester.runAsync(() => r.model.run(GraphAbandon(<String>[hidden])));
    await r.ran();

    expect(r.message.toPlainText(), 'Skipping 1 revisions that are already hidden.\nNo revisions to abandon.');
    r.expectLinesPainted();
    await r.close();
  });

  testWidgets("a rebase of changes already in place paints both of the CLI's lines", (tester) async {
    final r = _ToastRepo(tester);
    final (hidden: _, :String first, :String second) = await r.chain();

    await tester.runAsync(() => r.model.run(GraphRebase(source: <String>[second], onto: <String>[first])));
    await r.ran();

    expect(
      r.message.toPlainText(),
      'Skipped rebase of 2 commits that were already in place.\nNothing changed.',
      reason: 'second and @ on it',
    );
    r.expectLinesPainted();
    await r.close();
  });

  testWidgets(
    "a rebase that moves a sibling and leaves its own change in place says the CLI's Skipped line, then what it did",
    (tester) async {
      final r = _ToastRepo(tester);
      final (hidden: _, :String first, :String second) = await r.chain(sibling: true);

      await tester.runAsync(() => r.model.run(GraphRebase(revisions: <String>[second], insertAfter: <String>[first])));
      await r.ran();

      expect(
        r.message.toPlainText(),
        'Skipped rebase of 1 commits that were already in place.\n'
        'Inserted ${second.substring(0, 8)} after ${first.substring(0, 8)}',
      );
      r.expectLinesPainted();
      await r.close();
    },
  );

  testWidgets("jj's refusal to abandon an immutable change paints its text and every line of its hints", (
    tester,
  ) async {
    final r = _ToastRepo(tester);
    final (hidden: _, first: _, :String second) = await r.chain();
    await tester.runAsync(() => r.handle.tagSet(<String>['v1'], revision: second));

    await tester.runAsync(() => r.model.run(GraphAbandon(<String>[second])));
    await r.ran();

    final List<String> lines = r.message.toPlainText().split('\n');
    expect(lines, hasLength(7));
    expect(lines[1], startsWith('Could not modify commit: '));
    expect(lines.last, 'This operation would rewrite 1 immutable commits.');
    r.expectLinesPainted();
    await r.close();
  });

  testWidgets("jj's refusal to edit an immutable change paints the CLI's sentence, then its hints, one per line", (
    tester,
  ) async {
    final r = _ToastRepo(tester);
    final (hidden: _, :String first, :String second) = await r.chain();
    final String commit = (await tester.runAsync(() async {
      await r.handle.tagSet(<String>['v1'], revision: second);
      return (await r.handle.show(revset: first)).single.change.commitId;
    }))!;

    await tester.runAsync(() => r.model.run(GraphEdit(first)));
    await r.ran();

    expect(r.message.toPlainText().split('\n'), <String>[
      'Commit ${commit.substring(0, 12)} is immutable',
      'Could not modify commit: ${first.substring(0, 8)} ${commit.substring(0, 8)} (empty) first, described again',
      'Immutable commits are used to protect shared history.',
      'For more information, see:',
      '      - https://docs.jj-vcs.dev/latest/config/#set-of-immutable-commits',
      '      - `jj help -k config`, "Set of immutable commits"',
      'This operation would rewrite 2 immutable commits.',
    ]);
    r.expectLinesPainted();
    await r.close();
  });

  testWidgets("a tag on @ paints the whole of jj's one-line warning that @ became immutable", (tester) async {
    final r = _ToastRepo(tester);
    await r.chain();

    await tester.runAsync(() => r.model.run(const GraphTagSet(<String>['v1'])));
    await r.ran();

    expect(
      r.message.toPlainText(),
      endsWith(' · The working-copy commit became immutable; a new commit has been created on top of it.'),
    );
    r.expectLinesPainted();
    await r.close();
  });

  testWidgets("a failed update-stale paints every line of jj's error and its hint", (tester) async {
    final r = _ToastRepo(tester);
    await r.chain();
    await tester.runAsync(
      () => r.worker.configSet(
        const ConfigScopeTarget(ConfigScope.repo),
        'snapshot.max-new-file-size',
        'many',
        workspaceRoot: r.path,
      ),
    );

    await tester.runAsync(r.model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final List<String> lines = r.message.toPlainText().split('\n');
    expect(
      lines.first,
      'Updating the working copy failed — Invalid type or value for snapshot.max-new-file-size',
    );
    expect(lines[1], startsWith('Caused by: '));
    expect(lines.last, startsWith('Check the config file: '));
    r.expectLinesPainted();
    await r.close();
  });

  for (final (String verb, GraphAction Function(String root) action) in <(String, GraphAction Function(String))>[
    ('edit', GraphEdit.new),
    ('describe', (root) => GraphDescribe(root, 'x')),
    ('abandon', (root) => GraphAbandon(<String>[root])),
  ]) {
    testWidgets("jj's refusal to $verb the root commit paints the CLI's sentence alone", (tester) async {
      final r = _ToastRepo(tester);
      await r.chain();
      final String root = (await tester.runAsync(() => r.handle.show(revset: 'root()')))!.single.change.id;

      await tester.runAsync(() => r.model.run(action(root)));
      await r.ran();

      expect(r.message.toPlainText(), 'The root commit 000000000000 is immutable');
      r.expectLinesPainted();
      await r.close();
    });
  }

  testWidgets(
    'an op restore to the current operation paints every line of a four-line op_summary, then "Nothing changed."',
    (tester) async {
      final r = _ToastRepo(tester);
      await r.restore(opSummary: r"""'"one\ntwo\nthree\nfour"'""", current: true);

      expect(r.message.toPlainText(), 'Restored to operation: one\ntwo\nthree\nfour\nNothing changed.');
      r.expectLinesPainted();
      await r.close();
    },
  );

  testWidgets(
    'an op restore under a repo templates.op_summary and format_timestamp toasts their rendering as plain text',
    (tester) async {
      final r = _ToastRepo(tester);
      final Operation target = await r.restore(
        opSummary: 'separate(" ", "custom", format_timestamp(self.time().end()), self.description().first_line().substr(0, 15))',
        formatTimestamp: 'timestamp.format("stamp")',
      );

      expect(r.message.toPlainText(), 'Restored to operation: custom stamp ${target.description.substring(0, 15)}');
      expect(r.monoLeaves, isEmpty);
      await r.close();
    },
  );

  testWidgets(
    "an op restore under jj's default op_summary toasts the id in mono, the local end time and first line",
    (tester) async {
      final r = _ToastRepo(tester);
      final Operation target = await r.restore();

      final String id = target.id.substring(0, 12);
      final end = DateTime.fromMillisecondsSinceEpoch(target.timestampMillis);
      String pad(int value, [int width = 2]) => value.toString().padLeft(width, '0');
      final when =
          '${pad(end.year, 4)}-${pad(end.month)}-${pad(end.day)} ${pad(end.hour)}:${pad(end.minute)}:${pad(end.second)}';
      expect(r.message.toPlainText(), 'Restored to operation: $id ($when) ${target.description.split('\n').first}');
      expect(r.monoLeaves, <String>[id]);
      await r.close();
    },
  );

  testWidgets(
    "an op restore under jj's default op_summary and a repo format_timestamp toasts that time, the id still in mono",
    (tester) async {
      final r = _ToastRepo(tester);
      final Operation target = await r.restore(formatTimestamp: 'timestamp.format("stamp")');

      final String id = target.id.substring(0, 12);
      expect(r.message.toPlainText(), 'Restored to operation: $id (stamp) ${target.description.split('\n').first}');
      expect(r.monoLeaves, <String>[id]);
      await r.close();
    },
  );

  testWidgets(
    'an op restore under a two-line op_summary that starts with the id and ends with a line break paints two lines, '
    'none of it in mono',
    (tester) async {
      final r = _ToastRepo(tester);
      // A TOML literal string: jj takes no bare value that ends with a quote.
      final Operation target = await r.restore(opSummary: r"""'self.id().short() ++ "\nsecond line\n"'""");

      expect(r.monoLeaves, isEmpty);
      expect(r.message.toPlainText(), 'Restored to operation: ${target.id.substring(0, 12)}\nsecond line');
      r.expectLinesPainted();
      await r.close();
    },
  );

  testWidgets('a bookmark jj calls synced because no remote tracks it reads "local" on its chip, never ✓', (
    tester,
  ) async {
    final r = _ToastRepo(tester);
    await r.open();
    final String at = (await tester.runAsync(() async {
      final String at = (await r.handle.status()).workingCopyChangeId!;
      await r.handle.bookmarkCreate(<String>['solo'], revision: at);
      return at;
    }))!;
    final SettingsStore settings = (await tester.runAsync(
      () => SettingsStore.load(File('${r.dir.path}/settings.json')),
    ))!;
    await r.show();
    final search = GraphSearchController(
      model: r.model,
      source: FakeGraphSearchSource(),
      store: MemoryGraphSearchStore(),
    );
    final bookmarks = ListModel.bookmark(RepoBookmarkListSource(r.repo), search: search);
    final inspector = InspectorViewModel(
      graph: r.model,
      details: RepoGraphDetails(r.repo, FakeProjectsEnvironment(), root: r.path),
      viewed: ProjectViewedStore(settings, r.path),
      settings: settings,
    );
    await tester.pumpWidget(
      shellHost(
        SizedBox(
          width: 460,
          height: 840,
          child: GraphInspector(
            model: inspector,
            bookmarkState: (name) => BookmarkChipState(model: bookmarks, name: name),
          ),
        ),
      ),
    );
    await _settle(tester, () => r.model.layout != null && bookmarks.loaded);
    final GraphLayout layout = r.model.layout!;
    final GraphRef ref = layout.refsOf(layout.indexOfKey(at)!).single;
    expect((ref.name, ref.synced), ('solo', true));
    r.model.select(at);
    await tester.pump();

    expect(find.text('solo'), findsOneWidget);
    expect(find.text('local'), findsOneWidget);
    expect(find.text('✓'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    inspector.dispose();
    bookmarks.dispose();
    search.dispose();
    await settleSettingsWrites(tester, settings);
    await r.close();
  });

  testWidgets('an untouched composer whose description changed unseen commits nothing and shows the hint; a second '
      'Commit writes the text it shows', (tester) async {
    useShellWindow(tester);
    final (ZanshinWorker worker, Directory dir, ProjectRepo repo, String path) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await startTestWorker();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_composer_race_');
      final String path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      return (worker, dir, await WorkerProjectRepos(worker).open(path), path);
    }))!;
    final RepoHandle handle = repo.handle;
    final String at = (await tester.runAsync(() async {
      File('$path/a.txt').writeAsStringSync('one\n');
      final String at = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: at, description: 'loaded\n');
      return at;
    }))!;
    final SettingsStore settings = (await tester.runAsync(
      () => SettingsStore.load(File('${dir.path}/settings.json')),
    ))!;
    final source = _LateEventsSource(repo);
    // Not in `runAsync`: there a layout would land in real time and overtake the pressed verb, which goes on only with a
    // pump. In the app both run in one zone, and the layout waits for the verb.
    final graph = GraphViewModel()..init(source, actions: RepoGraphActions(repo));
    final inspector = InspectorViewModel(
      graph: graph,
      details: RepoGraphDetails(repo, FakeProjectsEnvironment(), root: path),
      viewed: ProjectViewedStore(settings, path),
      settings: settings,
    );
    await tester.pumpWidget(
      shellHost(SizedBox(width: 460, height: 840, child: GraphInspector(model: inspector))),
    );
    await _settle(tester, () => graph.layout != null);
    graph.select(at);
    final Finder summary = find.descendant(of: _id('inspector-composer-summary'), matching: find.byType(EditableText));
    String shown() => tester.widget<EditableText>(summary).controller.text;
    await _settle(tester, () => summary.evaluate().isNotEmpty && shown() == 'loaded');
    final Finder hint = find.text('The description changed since you opened this.');

    // An agent describes @, and the press lands before the watcher's event reloads the graph.
    await tester.runAsync(() => handle.describe(changeId: at, description: 'theirs\n'));
    await tester.tap(_part('inspector-composer-run'));
    source.released.complete();
    await tester.pump();
    await _settle(tester, () => hint.evaluate().isNotEmpty || graph.outcome.value != null);
    final (String? workingCopy, String description) = (await tester.runAsync(
      () async =>
          ((await handle.status()).workingCopyChangeId, (await handle.show(revset: at)).single.change.description),
    ))!;
    expect((workingCopy, description), (at, 'theirs\n'), reason: 'the first Commit writes nothing');
    expect(hint, findsOneWidget);
    expect(shown(), 'loaded', reason: 'the fields keep the text they showed');

    // The graph loads `theirs` meanwhile; the hint and the text stay until the user decides.
    await _settle(tester, () => inspector.description == 'theirs\n');
    expect(hint, findsOneWidget);
    expect(shown(), 'loaded');
    await tester.tap(_part('inspector-composer-run'));
    await tester.pump();
    await _settle(tester, () => graph.outcome.value != null);
    final (String? next, String committed) = (await tester.runAsync(
      () async =>
          ((await handle.status()).workingCopyChangeId, (await handle.show(revset: at)).single.change.description),
    ))!;
    expect(next, isNot(at), reason: 'the second Commit started a new working copy');
    expect(committed, 'loaded\n', reason: 'the second Commit writes the text shown');
    // The composer shows the change as it was until the new layout lands, then fades.
    await _settle(tester, () => !inspector.composerSettling);
    await tester.pump(const Duration(milliseconds: 300));
    expect(hint, findsNothing);
    expect(inspector.composerDescribedMeanwhile(at), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    inspector.dispose();
    graph.dispose();
    await settleSettingsWrites(tester, settings);
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  });
}

Finder _id(String identifier) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    final ZsControl control => control.identifier == identifier,
    final ZsControlCore core => core.identifier == identifier,
    _ => false,
  },
);

/// A split button's part by its identifier.
Finder _part(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsControlCore && widget.identifier == identifier);

Finder _cardOf(String key) =>
    find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key, skipOffstage: false);

/// A source whose events arrive only once [released] completes: late, as on a slow machine, but none is lost.
class _LateEventsSource extends RepoGraphSource {
  _LateEventsSource(super._repo);

  final released = Completer<void>();

  @override
  Stream<RepoEvent> get events => super.events.asyncMap((event) async {
    await released.future;
    return event;
  });
}

/// A fresh native-backend repository on the real worker; [show] puts the graph and its toasts over it.
class _ToastRepo {
  _ToastRepo(this.tester);

  final WidgetTester tester;
  final model = GraphViewModel();
  final toasts = ShellToasts();
  late final ZanshinWorker worker;
  late final Directory dir;
  late final ProjectRepo repo;
  late final String path;
  late final GraphToasts _binding;

  RepoHandle get handle => repo.handle;

  /// The message of the toast on screen.
  InlineSpan get message => tester.widget<ZsToast>(find.byType(ZsToast)).message;

  /// The parts of [message] in the id font, in order.
  List<String> get monoLeaves {
    final leaves = <String>[];
    message.visitChildren((span) {
      if (span case TextSpan(:final String text, style: TextStyle(fontFamily: ZsType.monoFamily))) {
        leaves.add(text);
      }
      return true;
    });
    return leaves;
  }

  /// Every line of [message] is painted inside the toast.
  void expectLinesPainted() => expectToastLinesPainted(tester);

  Future<void> open() async {
    useShellWindow(tester);
    await tester.runAsync(() async {
      worker = await startTestWorker();
      dir = Directory.systemTemp.createTempSync('zanshin_graph_toasts_');
      path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      repo = await WorkerProjectRepos(worker).open(path);
    });
  }

  Future<void> show() async {
    await tester.runAsync(() async => model.init(RepoGraphSource(repo), actions: RepoGraphActions(repo)));
    _binding = GraphToasts(model, toasts);
    await tester.pumpWidget(
      shellHost(
        BackdropGroup(
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: <Widget>[
              GraphView(model: model),
              ListenableBuilder(
                listenable: toasts,
                builder: (context, _) => toasts.occupied ? ShellToastView(toasts: toasts) : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
    await _settle(tester, () => model.layout != null);
  }

  /// Waits until the action the test started has an outcome and its toast is in.
  Future<void> ran() async {
    await _settle(tester, () => model.outcome.value != null && !model.loading);
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Opens and shows a repository of `first`, `second` on it and @ on `second` — with [sibling], @ on `first` beside
  /// `second` — where `hidden` is an earlier commit of `first`.
  Future<({String hidden, String first, String second})> chain({bool sibling = false}) async {
    await open();
    final ({String hidden, String first, String second}) ids = (await tester.runAsync(() async {
      final String first = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: first, description: 'first');
      final String hidden = (await handle.show(revset: first)).single.change.commitId;
      await handle.describe(changeId: first, description: 'first, described again');
      final String second = (await handle.newChange(<String>[first])).newChangeIds.single;
      // jj drops an empty change without a description when @ leaves it for a sibling.
      await handle.describe(changeId: second, description: 'second');
      await handle.newChange(<String>[if (sibling) first else second]);
      return (hidden: hidden, first: first, second: second);
    }))!;
    await show();
    return ids;
  }

  /// Opens a repository with [opSummary] and [formatTimestamp] in its repo config (null: jj's own), shows it and
  /// restores the operation before the last, or the [current] one; it returns that operation.
  Future<Operation> restore({String? opSummary, String? formatTimestamp, bool current = false}) async {
    await open();
    final Operation target = (await tester.runAsync(() async {
      final String at = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: at, description: 'one');
      await handle.describe(changeId: at, description: 'two');
      for (final (String name, String? value) in <(String, String?)>[
        ('templates.op_summary', opSummary),
        ("template-aliases.'format_timestamp(timestamp)'", formatTimestamp),
      ]) {
        if (value != null) {
          await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), name, value, workspaceRoot: path);
        }
      }
      return (await handle.opLog())[current ? 0 : 1];
    }))!;
    await show();
    await tester.runAsync(() => model.restoreOperation(target));
    await ran();
    return target;
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    _binding.dispose();
    model.dispose();
    toasts.dispose();
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  }
}

/// Alternates real time and pumps until [done] holds, at most 15 s of real time.
Future<void> _settle(WidgetTester tester, ValueGetter<bool> done) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 15)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    // Fake time too: the content pages wait for the scroll to settle.
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
  await tester.pump();
}
