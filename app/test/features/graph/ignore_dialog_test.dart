// SPDX-License-Identifier: MIT

// "Ignore…" in the inspector's file menu: first on a real worker with a Git-backed repository, from the right-click to
// the toast's Undo, then the dialog's own states over a stand-in that answers as `zanshin-jj` does.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/semantics.dart' show SemanticsProperties;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/ignore_dialog.dart';
import 'package:zanshin/src/features/graph/ignore_flow.dart';
import 'package:zanshin/src/features/graph/ignore_host.dart';
import 'package:zanshin/src/features/graph/inspector_diff_hunk.dart' show InspectorDiffHunk;
import 'package:zanshin/src/features/graph/inspector_viewed_store.dart';
import 'package:zanshin/src/features/graph/project_files.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffFileListSetting, SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_bookmark_list.dart' show RecordingGraphActions;
import '../../helpers/fake_projects_environment.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';

void main() {
  setUpIconRegistry();

  group('on a real worker', () {
    testWidgets('a new file is ignored by its extension in the project; Undo tracks it again, the rule stays', (
      tester,
    ) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['build/out.log', 'keep.txt', 'logs/app.log']);
      await r.ignore('build/out.log');

      expect(find.text('Ignore out.log'), findsOneWidget);
      expect(_choices(), <String>['file', 'name', 'extension', 'extensionHere', 'folder', 'pattern']);
      final rules = <String>[_rule(tester)];
      for (final choice in <String>['name', 'extensionHere', 'folder', 'extension']) {
        await _tap(tester, _id('ignore-what-$choice'));
        rules.add(_rule(tester));
      }
      expect(rules, <String>['/build/out.log', 'out.log', '/build/*.log', '/build/', '*.log']);
      await r.settle(() => r.flow.dialog!.ready);
      expect(_checks(tester), <String, bool?>{
        'Stop tracking all: New in @': true,
        'Stop tracking build/out.log': true,
        'Stop tracking logs/app.log': true,
      });

      await _confirm(tester, 'Ignore');
      await r.ran();
      expect(r.toast, 'Ignored *.log · stopped tracking 2 files');
      expect(find.byType(ZsConfirmDialog), findsNothing);
      expect(r.read('.gitignore'), '*.log\n');
      expect(await r.tracked(), <String>['.gitignore', 'keep.txt']);
      expect(r.read('build/out.log'), 'build/out.log', reason: 'it stays on disk');

      await _tap(tester, find.text('Undo'));
      await r.settle(() => r.toast?.startsWith('Tracked') ?? false);
      // `jj undo` warns too: the file it would write is on disk already.
      expect(
        r.toast,
        'Tracked again. The rule *.log stays. · 2 of those updates were skipped because there were conflicting '
        'changes in the working copy.',
      );
      expect(r.read('.gitignore'), '*.log\n');
      expect(await r.tracked(), <String>['.gitignore', 'build/out.log', 'keep.txt', 'logs/app.log']);
      await r.close();
    });

    testWidgets('the keyboard alone opens the dialog for the current row', (tester) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['build/out.log', 'keep.txt']);
      await r.settle(() => _fileRow('keep.txt').evaluate().isNotEmpty && r.model.actionsEnabled);
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      // Tab moves on from a focused node: start at the first Tab stop.
      FocusManager.instance.rootScope.traversalDescendants.first.requestFocus();
      await tester.pump();
      for (var i = 0; i < 100 && FocusManager.instance.primaryFocus?.debugLabel != 'inspector files'; i++) {
        await press(LogicalKeyboardKey.tab);
      }
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'inspector files');
      await press(LogicalKeyboardKey.arrowDown);
      await press(LogicalKeyboardKey.contextMenu);
      expect(find.text('Ignore…'), findsOneWidget);
      // Nothing follows "Ignore…" in the menu of @.
      await press(LogicalKeyboardKey.end);
      await press(LogicalKeyboardKey.enter);
      await r.settle(() => r.flow.dialog != null);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Ignore keep.txt'), findsOneWidget);
      expect(_rule(tester), '/keep.txt');
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      await r.close();
    });

    testWidgets('a file in the root offers no folder, one without an extension no kind; a folder itself or a pattern', (
      tester,
    ) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['Makefile', 'a/b/one.txt', 'a/b/two.txt'], list: DiffFileListSetting.tree);
      await r.ignore('Makefile');
      expect(_choices(), <String>['file', 'name', 'pattern']);
      expect(_labels(), <String>['Only this file', 'Files named Makefile anywhere', 'Pattern']);
      expect(_rule(tester), '/Makefile');
      expect(_places(tester), isNot(contains(IgnorePlace.folder)));
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(r.flow.dialog, isNull);

      await r.ignore('a/b', folder: true);
      expect(find.text('Ignore b'), findsOneWidget);
      expect(_choices(), <String>['folder', 'pattern']);
      expect(_labels(), <String>['The folder a/b/', 'Pattern']);
      expect(_rule(tester), '/a/b/');
      expect(_checks(tester), <String, bool?>{
        'Stop tracking all: New in @': true,
        'Stop tracking a/b/one.txt': true,
        'Stop tracking a/b/two.txt': true,
      });
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      await r.close();
    });

    testWidgets('of two committed files @ deletes only the checked one; both stay on disk', (tester) async {
      final r = _Repo(tester);
      await r.open(committed: <String>['a.log', 'b.log'], newFiles: <String>['c.log']);
      await r.ignore('c.log');
      expect(_labels(), contains('All *.log files directly in the project’s folder'));
      await _tap(tester, _id('ignore-what-extension'));
      await r.settle(() => r.flow.dialog!.ready);
      expect(_checks(tester), <String, bool?>{
        'Stop tracking all: New in @': true,
        'Stop tracking c.log': true,
        'Stop tracking all: Committed': false,
        'Stop tracking a.log': false,
        'Stop tracking b.log': false,
      });
      await _tap(tester, _box('Stop tracking b.log'));
      await _confirm(tester, 'Ignore and stop tracking');
      await r.ran();
      expect(r.toast, 'Ignored *.log · stopped tracking 2 files');
      expect(await r.tracked(), <String>['.gitignore', 'a.log']);
      expect((r.read('a.log'), r.read('b.log')), ('a.log', 'b.log'));
      await r.close();
    });

    testWidgets("the rule goes to the chosen file: the folder's own, not the project's", (tester) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['build/out.log']);
      await r.ignore('build/out.log');
      await _pick(tester, '.gitignore in build/');
      await r.settle(() => r.flow.dialog!.ready);
      await _confirm(tester, 'Ignore');
      await r.ran();
      expect(r.toast, 'Ignored /out.log · stopped tracking 1 file');
      expect(r.read('build/.gitignore'), '/out.log\n');
      expect(File('${r.path}/.gitignore').existsSync(), isFalse);
      expect(await r.tracked(), <String>['build/.gitignore']);
      await r.close();
    });

    testWidgets('a generated file is ignored by its two extensions; a hand-written one stays', (tester) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['lib/main.dart', 'lib/model_1.g.dart', 'test/b.g.dart']);
      await r.ignore('lib/model_1.g.dart');
      expect(_choices(), <String>[
        'file',
        'name',
        'extension',
        'doubleExtension',
        'extensionHere',
        'folder',
        'pattern',
      ]);
      expect(
        _labels(),
        containsAllInOrder(<String>[
          'All *.dart files anywhere',
          'All *.g.dart files anywhere',
          'All *.dart files directly in lib/',
        ]),
      );
      await _pick(tester, '.gitignore in lib/');
      expect(_labels(), contains('All *.g.dart files in lib/ and below'));
      await _pick(tester, '.gitignore in the project');

      await _tap(tester, _id('ignore-what-doubleExtension'));
      expect(_rule(tester), '*.g.dart');
      await r.settle(() => r.flow.dialog!.ready);
      await _confirm(tester, 'Ignore');
      await r.ran();
      expect(r.toast, 'Ignored *.g.dart · stopped tracking 2 files');
      expect(r.read('.gitignore'), '*.g.dart\n');
      expect(await r.tracked(), <String>['.gitignore', 'lib/main.dart']);
      await r.close();
    });

    testWidgets('a .gitignore that is a link is not offered, and the next place takes the rule, through a link too', (
      tester,
    ) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['build/out.log', 'keep.txt']);
      final shared = File('${r.dir.path}/shared')..writeAsStringSync('x\n');
      Link('${r.path}/.gitignore').createSync(shared.path);
      await r.ignore('build/out.log');
      expect(_places(tester), isNot(contains(IgnorePlace.project)));
      expect(r.flow.dialog!.place, IgnorePlace.folder);
      expect(_rule(tester), '/out.log');
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));

      Link('${r.path}/build/.gitignore').createSync(shared.path);
      final exclude = File('${r.path}/.git/info/exclude')..deleteSync();
      Link(exclude.path).createSync(shared.path);
      await r.ignore('build/out.log');
      expect(_places(tester), <IgnorePlace>[IgnorePlace.infoExclude, IgnorePlace.global]);
      expect(r.flow.dialog!.place, IgnorePlace.infoExclude);
      await _confirm(tester, 'Ignore');
      await r.ran();
      expect(r.toast, 'Ignored /build/out.log · stopped tracking 1 file');
      expect(shared.readAsStringSync(), 'x\n/build/out.log\n');
      expect(FileSystemEntity.isLinkSync(exclude.path), isTrue);
      expect(await r.tracked(), isNot(contains('build/out.log')));
      await r.close();
    });

    testWidgets('without a checked file only the rule is written, and the toast has no Undo', (tester) async {
      final r = _Repo(tester);
      await r.open(committed: <String>['a.log'], newFiles: <String>['c.log']);
      await r.ignore('c.log');
      await _tap(tester, _box('Stop tracking c.log'));
      await _confirm(tester, 'Ignore');
      await r.ran();
      expect(r.toast, 'Ignored /c.log');
      expect(find.text('Undo'), findsNothing);
      expect(r.read('.gitignore'), '/c.log\n');
      expect(await r.tracked(), containsAll(<String>['a.log', 'c.log']));
      await r.close();
    });

    testWidgets('a .gitignore that becomes a link while the dialog is open takes no rule without a checked file', (
      tester,
    ) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['c.log']);
      await r.ignore('c.log');
      expect(r.flow.dialog!.place, IgnorePlace.project);
      final shared = File('${r.dir.path}/shared')..writeAsStringSync('x\n');
      Link('${r.path}/.gitignore').createSync(shared.path);
      await _tap(tester, _box('Stop tracking c.log'));
      await _confirm(tester, 'Ignore');
      await r.settle(() => r.flow.dialog?.error != null || r.toast != null);
      expect(r.toast, isNull);
      expect(_boxText(tester, 'ignore-error'), '.gitignore is a symbolic link, which jj does not read');
      expect(shared.readAsStringSync(), 'x\n');
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      await r.close();
    });

    testWidgets("a later rule un-ignores the file: the dialog stays with jj's words, no toast, no rule written", (
      tester,
    ) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['build/out.log', 'build/.gitignore']);
      File('${r.path}/build/.gitignore').writeAsStringSync('!out.log\n');
      await r.ignore('build/out.log');
      await _tap(tester, _id('ignore-what-extension'));
      await r.settle(() => r.flow.dialog!.ready);
      await _confirm(tester, 'Ignore');
      await r.settle(() => r.flow.dialog?.error != null);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        _boxText(tester, 'ignore-error'),
        startsWith("'build/out.log' is not ignored.\nFiles that are not ignored will be added back"),
      );
      expect(r.toasts.current, isNull);
      expect(File('${r.path}/.gitignore').existsSync(), isFalse);

      // Another choice takes the refusal away.
      await _tap(tester, _id('ignore-what-name'));
      expect(_id('ignore-error'), findsNothing);
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      await r.close();
    });

    testWidgets('a read-only ignore file: the dialog stays with the reason, and nothing changes', (tester) async {
      final r = _Repo(tester);
      await r.open(newFiles: <String>['.gitignore', 'c.log']);
      Process.runSync('chmod', <String>['444', '${r.path}/.gitignore']);
      await r.ignore('c.log');
      await _confirm(tester, 'Ignore');
      await r.settle(() => r.flow.dialog?.error != null);
      expect(_boxText(tester, 'ignore-error'), startsWith('Failed to write .gitignore: Permission denied'));
      expect(r.toasts.current, isNull);
      expect(r.read('.gitignore'), '.gitignore');
      expect(await r.tracked(), <String>['c.log'], reason: 'that .gitignore ignores itself');
      await _tap(tester, find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));
      await r.close();
    });

    testWidgets('only a file of @ has the row: not a line of its diff, nor a file or a folder of the change below it', (
      tester,
    ) async {
      final r = _Repo(tester);
      await r.open(committed: <String>['d/a.log'], newFiles: <String>['c.log'], list: DiffFileListSetting.tree);
      await r.menu('c.log');
      expect(find.text('Ignore…'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      final Finder line = find.descendant(
        of: find.byType(InspectorDiffHunk),
        matching: find.textContaining('c.log', findRichText: true),
      );
      await r.settle(() => line.evaluate().isNotEmpty);
      await tester.tap(line.first, buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Copy path:line'), findsOneWidget);
      expect(find.text('Ignore…'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      r.model.select(r.parent);
      await r.settle(() => _fileRow('d/a.log').evaluate().isNotEmpty);
      for (final (String row, bool folder) in <(String, bool)>[('d/a.log', false), ('d', true)]) {
        await r.menu(row, folder: folder);
        expect(find.text('Copy relative path'), findsOneWidget);
        expect(find.text('Ignore…'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
      }
      await r.close();
    });
  });

  group('the dialog', () {
    const options = IgnoreOptions(
      targets: <IgnoreTarget>[
        IgnoreTarget(place: IgnorePlace.project, path: '.gitignore'),
        IgnoreTarget(place: IgnorePlace.folder, path: 'build/.gitignore'),
        IgnoreTarget(place: IgnorePlace.infoExclude, path: '.jj/repo/store/git/info/exclude'),
        IgnoreTarget(place: IgnorePlace.global, path: _longPath),
      ],
      rules: <(IgnoreChoice, IgnorePlace), String>{
        (IgnoreChoice.file, IgnorePlace.project): '/build/out.log',
        (IgnoreChoice.file, IgnorePlace.folder): '/out.log',
        (IgnoreChoice.file, IgnorePlace.infoExclude): '/build/out.log',
        (IgnoreChoice.file, IgnorePlace.global): '/build/out.log',
        (IgnoreChoice.name, IgnorePlace.project): 'out.log',
        (IgnoreChoice.name, IgnorePlace.folder): 'out.log',
        (IgnoreChoice.name, IgnorePlace.infoExclude): 'out.log',
        (IgnoreChoice.name, IgnorePlace.global): 'out.log',
        (IgnoreChoice.extension, IgnorePlace.project): '*.log',
        (IgnoreChoice.extension, IgnorePlace.folder): '*.log',
        (IgnoreChoice.extension, IgnorePlace.infoExclude): '*.log',
        (IgnoreChoice.extension, IgnorePlace.global): '*.log',
        (IgnoreChoice.extensionHere, IgnorePlace.project): '/build/*.log',
        (IgnoreChoice.extensionHere, IgnorePlace.folder): '/*.log',
        (IgnoreChoice.extensionHere, IgnorePlace.infoExclude): '/build/*.log',
        (IgnoreChoice.extensionHere, IgnorePlace.global): '/build/*.log',
        (IgnoreChoice.folder, IgnorePlace.project): '/build/',
        (IgnoreChoice.folder, IgnorePlace.infoExclude): '/build/',
        (IgnoreChoice.folder, IgnorePlace.global): '/build/',
      },
    );
    late _Matches reads;
    late IgnoreDialogModel model;
    late int confirmed;
    late int cancelled;

    Future<void> show(
      WidgetTester tester, {
      String path = 'build/out.log',
      bool folder = false,
      ZsDensity density = ZsDensity.compact,
      IgnoreOptions read = options,
    }) async {
      confirmed = 0;
      cancelled = 0;
      useShellWindow(tester);
      await loadAppFonts(tester);
      model = IgnoreDialogModel(path: path, folder: folder, options: read, matches: reads.call)..ruleChanged();
      addTearDown(model.dispose);
      await tester.pumpWidget(
        shellHost(
          IgnoreDialog(model: model, onConfirm: () => confirmed++, onCancel: () => cancelled++),
          appearance: ZsAppearance(density: density),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    setUp(() => reads = _Matches());

    /// The dialog over [source]'s graph, opened through the flow and its host; [body] gets both.
    Future<void> overGraph(
      WidgetTester tester,
      _OverGraph body,
    ) async {
      useShellWindow(tester);
      await loadAppFonts(tester);
      final source = ScriptedGraphSource();
      final actions = RecordingGraphActions();
      final graph = GraphViewModel()..init(source, actions: actions);
      final flow = IgnoreFlow(graph: graph, options: (path, {required folder}) async => options, matches: reads.call);
      await tester.pumpWidget(shellHost(IgnoreHost(flow: flow, child: const SizedBox.expand())));
      await tester.pump();
      await flow.open('build/out.log', folder: false);
      model = flow.dialog!;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await body(source, graph, actions);
      await tester.pumpWidget(const SizedBox.shrink());
      flow.dispose();
      graph.dispose();
    }

    /// Whether each group is unfolded, read at both ends of the list: a finder skips a heading out of view.
    Future<Map<String, bool>> folding(WidgetTester tester) async {
      final open = <String, bool>{};
      for (final end in <bool>[true, false]) {
        model.scroll.jumpTo(end ? model.scroll.position.maxScrollExtent : 0);
        await tester.pump();
        open.addAll(_groups(tester).map((title, group) => MapEntry(title, group.$1)));
      }
      return open;
    }

    testWidgets('a stale working copy switches Ignore off and the dialog says why', (tester) async {
      await overGraph(tester, (source, graph, _) async {
        expect(_on(tester), isTrue);
        expect(_id('ignore-error'), findsNothing);
        source.respond = (_) => throw staleError('stale');
        graph.reload();
        await tester.pump();
        await tester.pump();
        expect(_boxText(tester, 'ignore-error'), 'Working copy is stale');
        expect(_on(tester), isFalse);
      });
    });

    testWidgets('while the rule is written the form is locked and no reason shows; a refusal is about that rule', (
      tester,
    ) async {
      await overGraph(tester, (_, _, actions) async {
        await _tap(tester, _id('ignore-what-pattern'));
        await tester.enterText(find.byType(EditableText), 'out.log');
        await tester.pump();
        await tester.pump();
        actions
          ..gate = Completer<void>()
          ..refuse.add('jj file untrack root-file:build/out.log');
        await _confirm(tester, 'Ignore');
        expect(model.busy, isTrue);
        expect(_id('ignore-error'), findsNothing);
        for (final control in <Finder>[_id('ignore-what-folder'), _box('Stop tracking build/out.log')]) {
          await tester.tap(control, warnIfMissed: false);
          await tester.pump();
        }
        expect(tester.state<EditableTextState>(find.byType(EditableText)).widget.focusNode.hasFocus, isFalse);
        expect(_rule(tester), 'out.log');
        expect(model.untrack, <String>['build/out.log']);

        actions.gate!.complete();
        await tester.pump();
        await tester.pump();
        expect(_boxText(tester, 'ignore-error'), startsWith('refused: jj file untrack'));
        await _tap(tester, _id('ignore-what-folder'));
        expect(_rule(tester), '/build/');
      });
    });

    testWidgets('@ changes while the dialog is open: the files are read again, and a committed one warns', (
      tester,
    ) async {
      await overGraph(tester, (_, graph, _) async {
        expect(_id('ignore-warning'), findsNothing);
        final int asked = reads.asked.length;
        reads
          ..files = const <IgnoreMatch>[IgnoreMatch(path: 'build/out.log', committed: true)]
          ..gate = Completer<void>();
        graph.reload();
        await tester.pump();
        await tester.pump();
        expect((_on(tester), reads.asked.length), (true, asked + 1), reason: 'no click is lost while it reads');
        reads.gate!.complete();
        await tester.pump();
        await tester.pump();
        expect(_id('ignore-warning'), findsOneWidget);
        expect(find.text('Ignore and stop tracking'), findsOneWidget);
      });
    });

    testWidgets('opened on a folder, committed files below it are checked, others are not', (tester) async {
      reads.files = const <IgnoreMatch>[
        IgnoreMatch(path: 'build/a', committed: true),
        IgnoreMatch(path: 'build2/b', committed: true),
        IgnoreMatch(path: 'c', committed: true),
      ];
      await show(tester, path: 'build', folder: true);
      expect(_checks(tester), <String, bool?>{
        'Stop tracking all: Committed': null,
        'Stop tracking build/a': true,
        'Stop tracking build2/b': false,
        'Stop tracking c': false,
      });
    });

    testWidgets('the place says what it means and shows the path jj reads, cut in the middle where it is too long', (
      tester,
    ) async {
      await show(tester);
      expect(find.text('Committed with the project.'), findsOneWidget);
      final List<ZsSelectOption<IgnorePlace>> places = _options(tester);
      expect(
        places.map((option) => option.text),
        <String>[
          '.gitignore in the project',
          '.gitignore in build/',
          '.jj/repo/store/git/info/exclude (not committed)',
          'Global ignore file ($_longPath)',
        ],
      );
      expect(places.last.label, matches(RegExp(r'^Global ignore file \(~/a.*….*/ignore\)$')));

      expect(_labels(), <String>[
        'Only this file',
        'Files named out.log anywhere',
        'All *.log files anywhere',
        'All *.log files directly in build/',
        'The folder build/',
        'Pattern',
      ]);
      await _pick(tester, '.gitignore in build/');
      expect(
        _labels(),
        containsAll(<String>['Files named out.log in build/ and below', 'All *.log files in build/ and below']),
      );
      expect(_rule(tester), '/out.log');
      expect(find.text('Committed with the project.'), findsOneWidget);
      await _pick(tester, places[2].label);
      expect(find.text('Holds in this repository only.'), findsOneWidget);
      await _pick(tester, places.last.label);
      expect(find.text('Holds in all repositories on this Mac.'), findsOneWidget);
    });

    testWidgets('a choice with a name in mono is as high as one without, all at weight 400', (tester) async {
      await show(tester);
      for (final String choice in _choices()) {
        final Text label = tester.widget<Text>(
          find.descendant(of: _id('ignore-what-$choice'), matching: find.byType(Text)),
        );
        expect(label.style!.fontVariations, const <FontVariation>[FontVariation.weight(400)]);
      }
      final heights = <double>{
        for (final choice in _choices()) tester.getSize(_id('ignore-what-$choice')).height,
      };
      expect(heights, hasLength(1));
    });

    testWidgets('the folder is not offered in its own ignore file: choosing it moves the place to the project', (
      tester,
    ) async {
      await show(tester);
      await _pick(tester, '.gitignore in build/');
      await _tap(tester, _id('ignore-what-folder'));
      expect((model.place, _rule(tester)), (IgnorePlace.project, '/build/'));
      expect(_places(tester), isNot(contains(IgnorePlace.folder)));
    });

    testWidgets('a name no rule fits starts with a pattern for the first ignore file that is offered', (tester) async {
      await show(
        tester,
        path: 'a\nb',
        read: const IgnoreOptions(
          targets: <IgnoreTarget>[
            IgnoreTarget(place: IgnorePlace.infoExclude, path: '.git/info/exclude'),
            IgnoreTarget(place: IgnorePlace.global, path: _longPath),
          ],
          rules: <(IgnoreChoice, IgnorePlace), String>{},
        ),
      );
      expect(_choices(), <String>['pattern']);
      expect(find.text('Holds in this repository only.'), findsOneWidget);
      expect(tester.widget<ZsSelect<IgnorePlace>>(find.byType(ZsSelect<IgnorePlace>)).value, IgnorePlace.infoExclude);
    });

    testWidgets('the chosen place stays when the next choice fits it', (tester) async {
      await show(tester);
      await _pick(tester, _options(tester).last.label);
      for (final (String choice, String rule) in <(String, String)>[
        ('extension', '*.log'),
        ('folder', '/build/'),
        ('pattern', '*.log'),
      ]) {
        await _tap(tester, _id('ignore-what-$choice'));
        expect(_rule(tester), rule);
        expect(find.text('Holds in all repositories on this Mac.'), findsOneWidget, reason: choice);
      }
      expect(reads.asked.last, (IgnorePlace.global, '*.log'));
    });

    testWidgets('a click beside the open list of places closes only the list', (tester) async {
      await show(tester);
      await _tap(tester, find.byType(ZsSelect<IgnorePlace>));
      await tester.pumpAndSettle();
      expect(find.text('.gitignore in build/'), findsOneWidget);
      await tester.tap(find.text('Ignore out.log'));
      await tester.pumpAndSettle();
      expect(find.text('.gitignore in build/'), findsNothing);
      expect(cancelled, 0);
      expect(find.byType(ZsConfirmDialog), findsOneWidget);
    });

    testWidgets('a pattern is taken as typed; a blank one switches Ignore off and is never read', (tester) async {
      await show(tester);
      await _tap(tester, _id('ignore-what-pattern'));
      expect(_rule(tester), '*.log', reason: 'it starts with the kind of file');
      await tester.enterText(find.byType(EditableText), r'!keep\ ');
      await tester.pump();
      expect(_rule(tester), r'!keep\ ');
      expect(reads.asked.last, (IgnorePlace.project, r'!keep\ '));
      expect(_on(tester), isTrue);

      final int asked = reads.asked.length;
      await tester.enterText(find.byType(EditableText), '   ');
      await tester.pump();
      expect(_on(tester), isFalse);
      await _tap(tester, find.widgetWithText(ZsButton, 'Ignore'));
      expect((confirmed, reads.asked.length), (0, asked));
      final Finder noMatch = find.textContaining('The rule holds for new files.');
      expect(noMatch, findsNothing, reason: 'there is no rule');

      // A pasted NUL, which no call to the repository takes.
      model.pattern.text = 'a\u0000b';
      model.ruleChanged();
      await tester.pump();
      expect((_on(tester), reads.asked.length), (false, asked));
      expect(noMatch, findsNothing);
    });

    testWidgets('one read runs at a time and the last rule wins; Ignore is off until its files are shown', (
      tester,
    ) async {
      await show(tester);
      await _tap(tester, _id('ignore-what-pattern'));
      reads
        ..asked.clear()
        ..gate = Completer<void>();
      for (final text in <String>['a', 'ab', 'abc']) {
        await tester.enterText(find.byType(EditableText), text);
        await tester.pump();
      }
      expect(reads.asked, <(IgnorePlace, String)>[(IgnorePlace.project, 'a')]);
      expect(_on(tester), isFalse);
      reads.gate!.complete();
      reads.gate = null;
      await tester.pump();
      await tester.pump();
      expect(reads.asked, <(IgnorePlace, String)>[(IgnorePlace.project, 'a'), (IgnorePlace.project, 'abc')]);
      expect(_on(tester), isTrue);
    });

    testWidgets("a read that fails shows jj's text and switches Ignore off; the next rule takes both away", (
      tester,
    ) async {
      await show(tester);
      reads.refuse = const ZanshinFfiException('jj.internal', 'Failed to read the tree');
      await _tap(tester, _id('ignore-what-extension'));
      await tester.pump();
      expect(_boxText(tester, 'ignore-error'), 'Failed to read the tree');
      expect(_on(tester), isFalse);
      reads.refuse = null;
      await _tap(tester, _id('ignore-what-folder'));
      await tester.pump();
      expect(_id('ignore-error'), findsNothing);
      expect(_on(tester), isTrue);
    });

    testWidgets('a group turns all its files on or off; the checks stay when the rule changes', (tester) async {
      reads.files = const <IgnoreMatch>[
        IgnoreMatch(path: 'build/out.log', committed: false),
        IgnoreMatch(path: 'a.log', committed: true),
        IgnoreMatch(path: 'b.log', committed: true),
      ];
      await show(tester);
      const all = 'Stop tracking all: Committed';
      expect(find.text('jj keeps tracking the files you don’t pick, despite the rule.'), findsOneWidget);
      expect(_id('ignore-warning'), findsNothing);
      expect(find.textContaining('0 of 2', findRichText: true), findsOneWidget);

      await _tap(tester, _box('Stop tracking a.log'));
      expect(_checks(tester)[all], isNull);
      expect(_boxText(tester, 'ignore-warning'), startsWith('a.log is already committed.'));
      expect(_boxText(tester, 'ignore-warning'), contains('others lose it when they pull'));
      expect(_boxText(tester, 'ignore-warning'), contains('until you move to an older change and back'));
      expect(tester.widget<ZsConfirmDialog>(find.byType(ZsConfirmDialog)).tone, ZsConfirmTone.warn);

      await _tap(tester, _box(all));
      expect(_checks(tester).values, everyElement(isTrue));
      expect(_boxText(tester, 'ignore-warning'), startsWith('2 files are already committed.'));
      expect(find.text('jj keeps tracking the files you don’t pick, despite the rule.'), findsNothing);
      expect(find.text('Ignore and stop tracking'), findsOneWidget);

      await _tap(tester, _id('ignore-what-extension'));
      await tester.pump();
      expect(model.untrack, <String>['build/out.log', 'a.log', 'b.log']);
      await _tap(tester, _box(all));
      expect(model.untrack, <String>['build/out.log']);
      expect(_id('ignore-warning'), findsNothing);
      expect(find.text('Ignore and stop tracking'), findsNothing);
    });

    testWidgets('a committed file that was clicked is checked from the start, another is not', (tester) async {
      reads.files = const <IgnoreMatch>[
        IgnoreMatch(path: 'a.log', committed: true),
        IgnoreMatch(path: 'build/out.log', committed: true),
      ];
      await show(tester);
      // As a list: a map's equality does not see the order, and the clicked file comes first.
      expect(_checks(tester).entries.map((check) => (check.key, check.value)), <(String, bool?)>[
        ('Stop tracking all: Committed', null),
        ('Stop tracking build/out.log', true),
        ('Stop tracking a.log', false),
      ]);
    });

    testWidgets('the groups start unfolded up to the height of the list, and folded from the next size on', (
      tester,
    ) async {
      for (final (int fresh, int committed, ZsDensity density, bool open) in const <(int, int, ZsDensity, bool)>[
        (5, 0, ZsDensity.compact, true),
        (6, 0, ZsDensity.compact, false),
        (2, 1, ZsDensity.compact, true),
        (2, 2, ZsDensity.compact, true),
        (3, 2, ZsDensity.compact, false),
        (4, 0, ZsDensity.comfy, true),
        (5, 0, ZsDensity.comfy, false),
      ]) {
        reads.files = _many(fresh, committed);
        await show(tester, density: density);
        final reason = '$fresh new, $committed committed, $density';
        expect(_groups(tester).values.map((group) => group.$1).toSet(), <bool>{open}, reason: reason);
        expect(model.scroll.position.maxScrollExtent, 0, reason: reason);
      }
    });

    testWidgets('groups that fit start unfolded and nothing scrolls; the clicked file is the first of its group', (
      tester,
    ) async {
      reads.files = const <IgnoreMatch>[
        IgnoreMatch(path: 'a.log', committed: true),
        IgnoreMatch(path: 'b.log', committed: false),
        IgnoreMatch(path: 'build/out.log', committed: false),
      ];
      await show(tester);
      expect(_groups(tester), <String, (bool, String)>{_new: (true, '2 of 2'), _committed: (true, '0 of 1')});
      expect(_checks(tester).keys, <String>[
        'Stop tracking all: New in @',
        'Stop tracking build/out.log',
        'Stop tracking b.log',
        'Stop tracking all: Committed',
        'Stop tracking a.log',
      ]);
      expect(model.scroll.position.maxScrollExtent, 0);
    });

    testWidgets('groups that do not fit start folded, both headings in view; unfolded, the clicked file comes first', (
      tester,
    ) async {
      reads.files = _many(312, 40);
      await show(tester);
      expect(_groups(tester), <String, (bool, String)>{_new: (false, '312 of 312'), _committed: (false, '0 of 40')});
      expect(_checks(tester), <String, bool?>{
        'Stop tracking all: New in @': true,
        'Stop tracking all: Committed': false,
      });
      expect(model.scroll.position.maxScrollExtent, 0);

      await _tap(tester, _fold(_new));
      expect(_checks(tester).keys.take(4), <String>[
        'Stop tracking all: New in @',
        'Stop tracking build/out.log',
        'Stop tracking a/0.log',
        'Stop tracking a/1.log',
      ]);
      expect(
        tester.getRect(_id('ignore-files')).right - tester.getRect(find.text('312 of 312')).right,
        greaterThanOrEqualTo(ZsMetrics.standard.scrollGutter),
        reason: 'the scroll bar does not cover the count',
      );
      // Every file is still in the list: the last row is the other group's heading.
      model.scroll.jumpTo(model.scroll.position.maxScrollExtent);
      await tester.pump();
      expect(_checks(tester).keys.toList().reversed.take(2), <String>[
        'Stop tracking all: Committed',
        'Stop tracking z/154.log',
      ]);
    });

    testWidgets('the warning, its tone, the count and the note show while the groups are folded', (tester) async {
      const note = 'jj keeps tracking the files you don’t pick, despite the rule.';
      reads.files = _many(312, 40);
      await show(tester);
      expect(find.text(note), findsOneWidget, reason: 'the committed files have no check');
      await _tap(tester, _box('Stop tracking all: Committed'));
      expect(_groups(tester)[_committed], (false, '40 of 40'), reason: 'the check does not unfold');
      expect(_boxText(tester, 'ignore-warning'), startsWith('40 files are already committed.'));
      expect(find.text(note), findsNothing);

      await _tap(tester, _fold(_committed));
      await _tap(tester, _box('Stop tracking c/0.log'));
      await _tap(tester, _fold(_committed));
      expect(_groups(tester)[_committed], (false, '39 of 40'));
      expect(_checks(tester), <String, bool?>{
        'Stop tracking all: New in @': true,
        'Stop tracking all: Committed': null,
      });
      expect(_boxText(tester, 'ignore-warning'), startsWith('39 files are already committed.'));
      expect(tester.widget<ZsConfirmDialog>(find.byType(ZsConfirmDialog)).tone, ZsConfirmTone.warn);
      expect(find.text(note), findsOneWidget);
    });

    /// The graph reloads, and the same rule now matches [files].
    Future<void> readAgain(WidgetTester tester, GraphViewModel graph, List<IgnoreMatch> files) async {
      reads.files = files;
      final int asked = reads.asked.length;
      graph.reload();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(reads.asked.length, asked + 1);
    }

    testWidgets('the first files of a rule start its groups; a read that failed or found none keeps the folding', (
      tester,
    ) async {
      reads.files = const <IgnoreMatch>[];
      await overGraph(tester, (_, graph, _) async {
        await readAgain(tester, graph, _many(312, 40));
        expect(await folding(tester), <String, bool>{_new: false, _committed: false});

        await _tap(tester, _fold(_new));
        reads.refuse = const ZanshinFfiException('jj.internal', 'Failed to read the tree');
        await readAgain(tester, graph, _many(312, 40));
        expect(find.byType(ZsDisclosure), findsNothing);
        reads.refuse = null;
        await readAgain(tester, graph, _many(312, 40));
        expect(await folding(tester), <String, bool>{_new: true, _committed: false});

        await readAgain(tester, graph, const <IgnoreMatch>[]);
        await readAgain(tester, graph, _many(312, 40));
        expect(await folding(tester), <String, bool>{_new: true, _committed: false});

        // Another rule after the failed read starts afresh, also with the same files.
        reads.refuse = const ZanshinFfiException('jj.internal', 'Failed to read the tree');
        await readAgain(tester, graph, _many(312, 40));
        reads.refuse = null;
        await _tap(tester, _id('ignore-what-extension'));
        await tester.pump();
        expect(await folding(tester), <String, bool>{_new: false, _committed: false});
      });
    });

    testWidgets('a fold control keeps the keyboard when the group before it goes', (tester) async {
      reads.files = _many(312, 40);
      await overGraph(tester, (_, graph, _) async {
        Focus.of(tester.element(find.text(_committed))).requestFocus();
        await tester.pump();
        await readAgain(tester, graph, _many(0, 40));
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(await folding(tester), <String, bool>{_committed: true});
      });
    });

    testWidgets('the same rule read again keeps the folding, of a group the user did not touch too', (tester) async {
      reads.files = _many(312, 40);
      await overGraph(tester, (_, graph, _) async {
        await _tap(tester, _fold(_new));
        await readAgain(tester, graph, _many(1, 1));
        expect(await folding(tester), <String, bool>{_new: true, _committed: false});
        expect(_groups(tester)[_committed]!.$2, '0 of 1');
      });

      reads.files = _many(1, 1);
      await overGraph(tester, (_, graph, _) async {
        await _tap(tester, _fold(_committed));
        await readAgain(tester, graph, _many(312, 40));
        expect(await folding(tester), <String, bool>{_new: true, _committed: false});
      });
    });

    testWidgets('another rule with other files starts afresh; another place with the same files keeps the folding', (
      tester,
    ) async {
      reads.files = _many(312, 40);
      await show(tester);
      await _tap(tester, _fold(_new));
      await _pick(tester, _options(tester).last.label);
      expect(reads.asked.last, (IgnorePlace.global, '/build/out.log'));
      expect(await folding(tester), <String, bool>{_new: true, _committed: false}, reason: 'the files are the same');

      reads.files = _many(300, 40);
      await _tap(tester, _id('ignore-what-extension'));
      await tester.pump();
      expect(await folding(tester), <String, bool>{_new: false, _committed: false});

      reads.files = _many(1, 1);
      await _tap(tester, _id('ignore-what-name'));
      await tester.pump();
      expect(await folding(tester), <String, bool>{_new: true, _committed: true});
    });

    testWidgets('after a blank rule or a read that failed the next list starts afresh, with the same files too', (
      tester,
    ) async {
      reads.files = _many(312, 40);
      await show(tester);
      await _tap(tester, _id('ignore-what-pattern'));
      await tester.pump();
      for (final gone in <AsyncCallback>[
        () => tester.enterText(find.byType(EditableText), ' '),
        () async {
          reads.refuse = const ZanshinFfiException('jj.internal', 'Failed to read the tree');
          await tester.enterText(find.byType(EditableText), 'x');
        },
      ]) {
        await _tap(tester, _fold(_new));
        expect(_groups(tester)[_new]!.$1, isTrue);
        await gone();
        await tester.pump();
        await tester.pump();
        reads.refuse = null;
        await tester.enterText(find.byType(EditableText), '*.log');
        await tester.pump();
        await tester.pump();
        expect(_groups(tester)[_new]!.$1, isFalse);
      }
    });

    testWidgets('the fold control folds by click, Space, → and ← without a change of the checks; its checkbox never', (
      tester,
    ) async {
      reads.files = _many(312, 40);
      await show(tester);
      final List<String> untrack = model.untrack;
      bool open() => _groups(tester)[_new]!.$1;

      await _tap(tester, _fold(_new));
      expect(open(), isTrue);
      await _tap(tester, _fold(_new));
      expect(open(), isFalse);

      // The place's button is the Tab stop before the list.
      await _tap(tester, find.byType(ZsSelect<IgnorePlace>));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      for (final (LogicalKeyboardKey key, bool shown) in <(LogicalKeyboardKey, bool)>[
        (LogicalKeyboardKey.space, true),
        (LogicalKeyboardKey.space, false),
        (LogicalKeyboardKey.arrowRight, true),
        (LogicalKeyboardKey.arrowRight, true),
        (LogicalKeyboardKey.arrowLeft, false),
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(open(), shown, reason: '$key');
      }
      expect(model.untrack, untrack);
      expect((confirmed, cancelled), (0, 0));

      await _tap(tester, _box('Stop tracking all: New in @'));
      expect(open(), isFalse);
      expect(model.untrack, isEmpty);
    });

    testWidgets('VoiceOver reads the heading as a checkbox and a button, expanded or collapsed, with the count', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      reads.files = _many(312, 40);
      await show(tester);
      await _tap(tester, _fold(_new));
      await _tap(tester, _box('Stop tracking a/0.log'));
      for (final (String title, String count, bool open) in const <(String, String, bool)>[
        (_new, '311 of 312', true),
        (_committed, '0 of 40', false),
      ]) {
        model.scroll.jumpTo(open ? 0 : model.scroll.position.maxScrollExtent);
        await tester.pump();
        expect(
          tester.getSemantics(find.bySemanticsLabel(title)),
          isSemantics(label: title, value: count, isButton: true, hasExpandedState: true, isExpanded: open),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Stop tracking all: $title')),
          isSemantics(hasCheckedState: true, isCheckStateMixed: open),
        );
      }
      semantics.dispose();
    });

    testWidgets('only the rows in view are built, and a long path is cut in the middle', (tester) async {
      reads.files = <IgnoreMatch>[
        const IgnoreMatch(path: _longFile, committed: false),
        for (var i = 0; i < 20000; i++) IgnoreMatch(path: 'f$i', committed: false),
      ];
      await show(tester);
      await _tap(tester, _fold(_new));
      expect(find.byType(ZsCheckbox).evaluate().length, inInclusiveRange(5, 30));
      final Finder row = find.descendant(of: _id('ignore-files'), matching: find.textContaining('…'));
      expect(tester.widget<Text>(row).data, matches(RegExp(r'^packages/.*….*last_part\.dart$')));
    });

    testWidgets('no file matches: the dialog says so, and Ignore writes the rule alone', (tester) async {
      reads.files = const <IgnoreMatch>[];
      await show(tester);
      expect(find.text('No file in @ matches. The rule holds for new files.'), findsOneWidget);
      await _confirm(tester, 'Ignore');
      expect(confirmed, 1);
    });
  });

  test("jj's refusal of several files reads as the CLI prints it; another refusal keeps its own text", () {
    expect(
      ignoreRefusalText(
        const ZanshinFfiException.withReport(
          'jj.path_not_ignored',
          'a\nb\nc',
          precondition: null,
          warnings: <ZanshinWarning>[],
          hints: <String>['Hint'],
        ),
      ),
      "'a' and 2 other files are not ignored.\nHint",
    );
    expect(
      ignoreRefusalText(
        const ZanshinFfiException.withReport(
          'jj.config_error',
          'Config error\nCaused by: no TOML\n',
          precondition: null,
          warnings: <ZanshinWarning>[],
          hints: <String>['Hint'],
        ),
      ),
      'Config error\nCaused by: no TOML\nHint',
    );
    expect(ignoreRefusalText(const ZanshinFfiException('jj.io', 'x\ny')), 'x\ny');
    expect(ignoreRefusalText(const ZanshinFfiException('jj.io')), 'jj.io');
    expect(
      ignoreRefusalText(staleError('stale')),
      startsWith(
        'The working copy is stale (not updated since operation aaaaaaaaaaaa).\nRun `jj workspace update-stale`',
      ),
      reason: 'without the cause and the operation ids before it',
    );
  });

  test('a path is cut no further than it must be', () {
    expect(cutPath('a/b', fits: (cut) => cut.length <= 3), 'a/b');
    expect(cutPath('abcdefghijkl', fits: (cut) => cut.length <= 7), 'ab…ijkl');
    expect(cutPath('abcdef', fits: (_) => false), '…f');
  });

  testWidgets('a first read that fails is a toast, and no dialog opens', (tester) async {
    useShellWindow(tester);
    final toasts = ShellToasts();
    final graph = GraphViewModel();
    final flow = IgnoreFlow(
      graph: graph,
      options: (path, {required folder}) async => throw const ZanshinFfiException('jj.io', 'No such file'),
      matches: _Matches().call,
      toasts: toasts,
    );
    await tester.pumpWidget(shellHost(IgnoreHost(flow: flow, child: const SizedBox.expand())));
    await flow.open('a', folder: false);
    await tester.pump();
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(_toastText(tester, toasts), 'No such file');
    await tester.pumpWidget(const SizedBox.shrink());
    flow.dispose();
    graph.dispose();
    toasts.dispose();
  });

  testWidgets('no ignore file can take the rule: a warn toast says so, and no dialog opens', (tester) async {
    useShellWindow(tester);
    final toasts = ShellToasts();
    final graph = GraphViewModel();
    final reads = _Matches();
    final flow = IgnoreFlow(
      graph: graph,
      options: (path, {required folder}) async => _noPlace,
      matches: reads.call,
      toasts: toasts,
    );
    await tester.pumpWidget(shellHost(IgnoreHost(flow: flow, child: const SizedBox.expand())));
    await flow.open('a', folder: false);
    await tester.pump();
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(_toastText(tester, toasts), 'Nothing ignored — every .gitignore here is a link, and jj skips those.');
    expect(toasts.current!.tone, ZsToastTone.warn);
    expect(reads.asked, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    flow.dispose();
    graph.dispose();
    toasts.dispose();
  });

  test('the project is left while the dialog opens: no dialog, no toast, no error', () async {
    const read = IgnoreOptions(
      targets: <IgnoreTarget>[IgnoreTarget(place: IgnorePlace.project, path: '.gitignore')],
      rules: <(IgnoreChoice, IgnorePlace), String>{(IgnoreChoice.file, IgnorePlace.project): '/a'},
    );
    for (final answer in <ValueGetter<IgnoreOptions>>[
      () => read,
      () => _noPlace,
      () => throw RepoHandleClosedError(),
      () => throw const ZanshinFfiException('jj.io', 'No such file'),
    ]) {
      final toasts = ShellToasts();
      final graph = GraphViewModel();
      final gate = Completer<void>();
      final flow = IgnoreFlow(
        graph: graph,
        options: (path, {required folder}) => gate.future.then((_) => answer()),
        matches: _Matches().call,
        toasts: toasts,
      );
      final Future<void> opened = flow.open('a', folder: false);
      flow.dispose();
      gate.complete();
      await opened;
      expect((flow.dialog, toasts.current), (null, null));
      graph.dispose();
      toasts.dispose();
    }
  });

  testWidgets('the project is left while the rule is written: the late end throws nothing', (tester) async {
    for (final refused in <bool>[false, true]) {
      final actions = RecordingGraphActions()..gate = Completer<void>();
      final graph = GraphViewModel()..init(ScriptedGraphSource(), actions: actions);
      final flow = IgnoreFlow(
        graph: graph,
        options: (path, {required folder}) async => const IgnoreOptions(
          targets: <IgnoreTarget>[IgnoreTarget(place: IgnorePlace.project, path: '.gitignore')],
          rules: <(IgnoreChoice, IgnorePlace), String>{(IgnoreChoice.file, IgnorePlace.project): '/a'},
        ),
        matches: _Matches().call,
      );
      await tester.pumpWidget(shellHost(IgnoreHost(flow: flow, child: const SizedBox.expand())));
      await flow.open('a', folder: false);
      final Future<void> confirmed = flow.confirm();
      await tester.pump();
      expect(actions.ran, hasLength(1));
      if (refused) {
        actions.refuse.add(actions.ran.single.command);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      flow.dispose();
      actions.gate!.complete();
      await confirmed;
      await tester.pump();
      graph.dispose();
    }
  });
}

const _longPath = '~/a/folder/with/a/very/long/name/that/no/list/of/places/can/show/on/one/line/git/ignore';
const _longFile = 'packages/with_a_long_name/lib/src/features/with_a_long_name_too/and_more/last_part.dart';

/// The answer when every `.gitignore` is a link and the project has no other ignore file.
const _noPlace = IgnoreOptions(targets: <IgnoreTarget>[], rules: <(IgnoreChoice, IgnorePlace), String>{});

const _new = 'New in @';
const _committed = 'Committed';

/// [fresh] new files with `build/out.log` in their middle, and [committed] committed ones.
List<IgnoreMatch> _many(int fresh, int committed) => <IgnoreMatch>[
  for (var i = 0; i < fresh ~/ 2; i++) IgnoreMatch(path: 'a/$i.log', committed: false),
  if (fresh > 0) const IgnoreMatch(path: 'build/out.log', committed: false),
  for (var i = 0; i < (fresh - 1) ~/ 2; i++) IgnoreMatch(path: 'z/$i.log', committed: false),
  for (var i = 0; i < committed; i++) IgnoreMatch(path: 'c/$i.log', committed: true),
];

/// The fold control of the group [title].
Finder _fold(String title) => find.byWidgetPredicate((widget) => widget is ZsDisclosure && widget.label == title);

/// Each group's title with whether it is unfolded, and its count, in order.
Map<String, (bool, String)> _groups(WidgetTester tester) => <String, (bool, String)>{
  for (final ZsDisclosure group in tester.widgetList<ZsDisclosure>(find.byType(ZsDisclosure)))
    group.label: (group.open, group.meta!),
};

Finder _fileRow(String path) => find.byKey(ValueKey<String>('inspector-file $path'));

Finder _id(String identifier) =>
    find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.identifier == identifier);

Finder _box(String label) => find.byWidgetPredicate((widget) => widget is ZsCheckbox && widget.label == label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump();
}

/// Presses the dialog's confirm button, which reads [label].
Future<void> _confirm(WidgetTester tester, String label) => _tap(tester, find.widgetWithText(ZsButton, label));

/// Chooses the place [label] in the dialog's list.
Future<void> _pick(WidgetTester tester, String label) async {
  await _tap(tester, find.byType(ZsSelect<IgnorePlace>));
  await tester.pump(const Duration(milliseconds: 500));
  await _tap(tester, find.text(label).last);
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// Whether the confirm button can be pressed.
bool _on(WidgetTester tester) => tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Ignore')).onPressed != null;

/// The line in the rule's well.
String _rule(WidgetTester tester) => _boxText(tester, 'ignore-rule');

String _boxText(WidgetTester tester, String identifier) {
  final Text text = tester.widget<Text>(find.descendant(of: _id(identifier), matching: find.byType(Text)));
  return text.data ?? text.textSpan!.toPlainText();
}

/// A test of the dialog over a scripted graph.
typedef _OverGraph = Future<void> Function(
  ScriptedGraphSource source,
  GraphViewModel graph,
  RecordingGraphActions actions,
);

/// The radios, in order.
Iterable<SemanticsProperties> get _radios => find
    .byWidgetPredicate(
      (widget) => widget is Semantics && (widget.properties.identifier?.startsWith('ignore-what-') ?? false),
    )
    .evaluate()
    .map((element) => (element.widget as Semantics).properties);

List<String> _choices() => <String>[
  for (final SemanticsProperties radio in _radios) radio.identifier!.replaceFirst('ignore-what-', ''),
];

/// What the radios say, in order.
List<String> _labels() => <String>[for (final SemanticsProperties radio in _radios) radio.label!];

/// Each checkbox's state by its label, in order; null is mixed.
Map<String, bool?> _checks(WidgetTester tester) => <String, bool?>{
  for (final ZsCheckbox box in tester.widgetList<ZsCheckbox>(
    find.descendant(of: find.byType(ZsConfirmDialog), matching: find.byType(ZsCheckbox)),
  ))
    box.label!: box.value,
};

List<ZsSelectOption<IgnorePlace>> _options(WidgetTester tester) => tester
    .widget<ZsSelect<IgnorePlace>>(find.byType(ZsSelect<IgnorePlace>))
    .options
    .whereType<ZsSelectOption<IgnorePlace>>()
    .toList();

List<IgnorePlace> _places(WidgetTester tester) => <IgnorePlace>[
  for (final ZsSelectOption<IgnorePlace> option in _options(tester)) option.value,
];

String? _toastText(WidgetTester tester, ShellToasts toasts) =>
    toasts.current?.build(tester.element(find.byType(Overlay).first), () {}).message.toPlainText();

/// `RepoHandle.ignoreMatches` with scripted [files]; a blank rule throws, as `zanshin-jj` refuses it.
class _Matches {
  final asked = <(IgnorePlace, String)>[];
  var files = const <IgnoreMatch>[IgnoreMatch(path: 'build/out.log', committed: false)];
  Completer<void>? gate;
  ZanshinFfiException? refuse;

  Future<List<IgnoreMatch>> call(String path, IgnorePlace place, String rule) async {
    asked.add((place, rule));
    if (gate case final Completer<void> held) {
      await held.future;
    }
    if (rule.trim().isEmpty) {
      throw const ZanshinFfiException('jj.invalid_input', 'The rule is empty');
    }
    if (refuse case final ZanshinFfiException error) {
      throw error;
    }
    return files;
  }
}

/// A Git-backed repository on the real worker with the graph, the inspector on @, the ignore flow and the toasts, wired
/// as the project window wires them.
class _Repo {
  _Repo(this.tester);

  final WidgetTester tester;
  final model = GraphViewModel();
  final toasts = ShellToasts();
  late final ZanshinWorker worker;
  late final Directory dir;
  late final ProjectRepo repo;
  late final String path;
  late final String parent;
  late final SettingsStore settings;
  late final flow = IgnoreFlow(
    graph: model,
    options: (path, {required folder}) => repo.handle.ignoreOptions(path, folder: folder),
    matches: (path, place, rule) => repo.handle.ignoreMatches(path, place, rule),
    toasts: toasts,
  );
  late final inspector = InspectorViewModel(
    graph: model,
    details: RepoGraphDetails(repo, FakeProjectsEnvironment(), root: path),
    viewed: ProjectViewedStore(settings, path),
    settings: settings,
    files: ProjectFiles(
      root: path,
      settings: settings,
      toasts: toasts,
      environment: () => const <String, String>{},
      start: (executable, arguments, environment) async {},
    ),
    ignore: (path, {required folder}) => unawaited(flow.open(path, folder: folder)),
  );
  late final GraphToasts _binding;

  /// The text of the toast on screen.
  String? get toast => _toastText(tester, toasts);

  Widget get _window => Stack(
    children: <Widget>[
      Positioned.fill(
        child: IgnoreHost(
          flow: flow,
          child: GraphView(model: model),
        ),
      ),
      Align(
        alignment: Alignment.topRight,
        child: SizedBox(width: 460, height: 840, child: GraphInspector(model: inspector)),
      ),
      Align(
        alignment: Alignment.bottomLeft,
        child: ListenableBuilder(
          listenable: toasts,
          builder: (context, _) => toasts.occupied ? ShellToastView(toasts: toasts) : const SizedBox.shrink(),
        ),
      ),
    ],
  );

  String read(String file) => File('$path/$file').readAsStringSync();

  Future<List<String>> tracked() async =>
      (await tester.runAsync(() async => <String>[for (final entry in await repo.handle.fileList()) entry.path]))!;

  /// A repository with [committed] in the parent of @ and [newFiles] in @; every file holds its own path.
  Future<void> open({
    List<String> committed = const <String>[],
    List<String> newFiles = const <String>[],
    DiffFileListSetting list = DiffFileListSetting.flat,
  }) async {
    useShellWindow(tester);
    await loadAppFonts(tester);
    final String at = (await tester.runAsync(() async {
      worker = await startTestWorker();
      dir = Directory.systemTemp.createTempSync('zanshin_ignore_');
      path = '${dir.resolveSymbolicLinksSync()}/repo';
      Directory(path).createSync();
      await (await worker.initRepo(path, backend: 1)).close();
      repo = await WorkerProjectRepos(worker).open(path);
      _write(committed);
      parent = (await repo.handle.status()).workingCopyChangeId!;
      final String at = (await repo.handle.newChange(<String>[parent])).newChangeIds.single;
      _write(newFiles);
      await repo.handle.snapshot();
      settings = await SettingsStore.load(File('${dir.path}/settings.json'));
      await settings.update((s) => s.copyWith.general(diffFileList: list));
      model.init(RepoGraphSource(repo), actions: RepoGraphActions(repo));
      return at;
    }))!;
    _binding = GraphToasts(model, toasts);
    await tester.pumpWidget(shellHost(BackdropGroup(child: _window)));
    await settle(() => model.layout != null);
    model.select(at);
    await tester.pump();
  }

  /// Right-clicks the row of [target].
  Future<void> menu(String target, {bool folder = false}) async {
    final Finder row = folder ? find.byKey(ValueKey<String>('inspector-folder $target')) : _fileRow(target);
    await settle(() => row.evaluate().isNotEmpty && model.actionsEnabled);
    await tester.tap(row, buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// Chooses "Ignore…" in the menu of [target] and waits for the dialog.
  Future<void> ignore(String target, {bool folder = false}) async {
    await menu(target, folder: folder);
    await _tap(tester, find.text('Ignore…'));
    await tester.pump(const Duration(seconds: 1));
    await settle(() => flow.dialog != null);
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// Waits until the confirmed rule has its toast and the dialog has left.
  Future<void> ran() async {
    await settle(() => toasts.current != null && flow.dialog == null);
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    _binding.dispose();
    inspector.dispose();
    flow.dispose();
    model.dispose();
    toasts.dispose();
    await settleSettingsWrites(tester, settings);
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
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

  void _write(List<String> files) {
    for (final file in files) {
      File('$path/$file')
        ..createSync(recursive: true)
        ..writeAsStringSync(file);
    }
  }
}
