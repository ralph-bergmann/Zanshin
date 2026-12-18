// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart' show ActiveGraph, GraphMenuBinding;
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/revset_configs/revset_configs_draft.dart';
import 'package:zanshin/src/features/graph/revset_configs/revset_configs_window.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../../helpers/fake_graph_search_source.dart';
import '../../../helpers/fake_projects.dart';
import '../../../helpers/fake_window_actions.dart';
import '../../../helpers/icon_registry.dart';
import '../../../helpers/jj_marker.dart';
import '../../../helpers/scripted_graph_source.dart';
import '../../../helpers/settle_settings.dart';
import '../../../helpers/shell_host.dart';
import '../../../helpers/tab_walk.dart';
import '../graph_harness.dart';

const _mine = RevsetConfiguration(
  id: 'c1',
  name: 'Mine',
  rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
);
const _lena = RevsetConfiguration(
  id: 'c2',
  name: 'Lena',
  rules: <RevsetRule>[
    RevsetRule(fn: RevsetRuleFunction.description, value: 'fix'),
    RevsetRule(fn: RevsetRuleFunction.author, value: 'lena'),
  ],
);

/// Windows that record what the window asks of them; the close handler is the red button's.
class _Windows extends AppWindows {
  _Windows() : super(exitProcess: () async {});

  final closed = <String>[];
  final activated = <String>[];
  CloseHandler? redButton;

  @override
  void close(String key) => closed.add(key);

  @override
  void activate(String key) => activated.add(key);

  @override
  void setCloseHandler(String key, CloseHandler? handler) {
    redButton = handler;
    super.setCloseHandler(key, handler);
  }
}

class _Rig {
  late final SettingsStore store;
  late final File file;
  final windows = _Windows();
  final searchSource = FakeGraphSearchSource()..email = 'lena@example.org';
  // Pinned to an operation, as a worker layout is: counts and reads are per operation.
  final source = ScriptedGraphSource(
    respond: (_) => handLayout(
      const <(String, int, int)>[('a', 2, 0), ('b', 1, 0), ('c', 0, 0)],
      edges: const <(int, int)>[(0, 1), (1, 2)],
      workingCopy: 0,
      operationId: 'op1',
      totalCount: 3,
    ),
  );
  final model = GraphViewModel();
  final graph = ActiveGraph();
  final urls = <Uri>[];
  late final GraphSearchController search;
  late final GraphPreferences preferences;
  final key = GlobalKey<RevsetConfigsWindowState>();

  RevsetConfigsWindowState get state => key.currentState!;

  Future<void> setUp(
    WidgetTester tester, {
    GraphShownView view = GraphShownView.defaultSearch,
    bool project = true,
    String home = revsetDefaultLog,
  }) async {
    useShellWindow(tester);
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('revset_configs_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    file = File('${dir.path}/settings.json');
    store = (await tester.runAsync(() async {
      final SettingsStore store = await SettingsStore.load(file);
      await store.update(
        (s) => s.copyWith(
          graph: GraphSettings(revsetConfigs: const <RevsetConfiguration>[_mine, _lena], revsetDefault: home),
        ),
      );
      return store;
    }))!;
    final SettingsStore loaded = store;
    addTearDown(() => settleSettingsWrites(tester, loaded));
    search = GraphSearchController(
      model: model,
      source: searchSource,
      store: MemoryGraphSearchStore(view: view),
      settings: store,
      pause: Duration.zero,
    );
    preferences = GraphPreferences(store);
    model.init(source, revset: search.revset);
    if (project) {
      graph.value = GraphMenuBinding(model: model, preferences: preferences, search: search);
    }
    await _pumpWindow(tester);
    await settle(tester);
  }

  /// Unmounts the window and disposes the graph (its minute tick is a timer).
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    search.dispose();
    preferences.dispose();
    model.dispose();
    graph.dispose();
  }

  /// Lets the counts' batch run.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> tap(WidgetTester tester, String identifier) async {
    await tester.ensureVisible(find.bySemanticsIdentifier(identifier));
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier(identifier));
    await settle(tester);
  }

  Future<void> type(WidgetTester tester, String identifier, String text) async {
    await tester.enterText(
      find.descendant(of: find.bySemanticsIdentifier(identifier), matching: find.byType(EditableText)),
      text,
    );
    await settle(tester);
  }

  /// The control [identifier].
  T control<T extends Widget>(WidgetTester tester, String identifier) => tester.widget<T>(
    find.byWidgetPredicate(
      (w) => switch (w) {
        final ZsControl c => c.identifier == identifier,
        _ => false,
      },
    ),
  );

  bool enabled(WidgetTester tester, String identifier) => switch (control<Widget>(tester, identifier)) {
    final ZsButton b => b.onPressed != null,
    final ZsSwitch s => s.onChanged != null,
    final Widget w => throw StateError('no enablement for $w'),
  };

  /// [file] reloaded once the store's write chain (real file IO) has landed the in-memory graph settings — polled,
  /// since a fixed wait loses under a loaded test run.
  Future<SettingsStore> reloadSaved(WidgetTester tester) async {
    for (var i = 0; ; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
      final SettingsStore reloaded = (await tester.runAsync(() => SettingsStore.load(file)))!;
      if (reloaded.value.graph == store.value.graph || i >= 500) {
        return reloaded;
      }
    }
  }

  /// Pumps the project window's graph, whose window actions are [actions], above the window, which stays mounted.
  Future<void> pumpGraph(WidgetTester tester, AppWindowActions actions) {
    useShellWindow(tester, const Size(1000, 1100));
    return tester.pumpWidget(
      shellHost(
        Column(
          children: <Widget>[
            Expanded(
              child: AppWindowActionsScope(
                actions: actions,
                child: GraphView(model: model, search: search),
              ),
            ),
            SizedBox(width: 880, height: 580, child: _window()),
          ],
        ),
      ),
    );
  }

  /// Pumps the window, 880 × 580, in the shell host.
  Future<void> _pumpWindow(WidgetTester tester) =>
      tester.pumpWidget(shellHost(Center(child: SizedBox(width: 880, height: 580, child: _window()))));

  Widget _window() => RevsetConfigsWindow(
    key: key,
    settings: store,
    graph: graph,
    windows: windows,
    openUrl: (url) async => urls.add(url),
  );
}

void main() {
  setUpIconRegistry();

  _testWindow('the shown entry is selected; the preview shows the command, "N of M" from the op-pinned count and '
      'Copy copies the shell-quoted command', (tester, rig) async {
    rig.searchSource.count = (e) => RevsetCount(
      n: e == 'description(substring:"fix") & author(substring:"lena")' ? 2 : 0,
      capped: false,
      error: null,
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    expect(rig.state.draft.selected, 'c2');
    const command = "jj log -r 'description(substring:\"fix\") & author(substring:\"lena\")'";
    expect(find.textContaining(command), findsOneWidget);
    expect(find.textContaining('2 of 3 changes match'), findsOneWidget);

    // 80 ms of the 1.2 s go by in the tap.
    await rig.tap(tester, 'revset-configs-copy');
    expect(copied, command);
    await tester.pump(const Duration(milliseconds: 1119));
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Copied'), findsNothing);
    expect(find.text('Copy'), findsOneWidget);
  });

  for (final (String how, Future<void> Function(WidgetTester tester, _Rig rig) change)
      in <(String, Future<void> Function(WidgetTester, _Rig))>[
        ('another configuration', (tester, rig) => rig.tap(tester, 'revset-configs-item-c1')),
        ('an edited rule', (tester, rig) => rig.type(tester, 'revset-configs-rule-0-value', 'fixed')),
      ]) {
    _testWindow('"Copied" goes at once when $how gives the preview another command', (tester, rig) async {
      await rig.setUp(tester, view: const GraphConfigView('c2'));
      await rig.tap(tester, 'revset-configs-copy');
      expect(find.text('Copied'), findsOneWidget);
      await change(tester, rig);
      expect(find.text('Copied'), findsNothing);
      expect(find.text('Copy'), findsOneWidget);
    });
  }

  _testWindow('a count error names jj\'s message and marks the rule whose term holds its span', (tester, rig) async {
    // The span sits inside rule 2's term: `author(…)` after `description(substring:"fix") & `.
    const prefix = 'description(substring:"fix") & ';
    rig.searchSource.count = (e) => const RevsetCount(
      n: 0,
      capped: false,
      error: ZanshinFfiException.withReport(
        'jj.revset_resolution_error',
        'No such author',
        precondition: null,
        warnings: <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: RevsetErrorKind.expression,
          span: RevsetSpan(offset: prefix.length + 2, length: 3),
          symbol: null,
          candidates: <String>[],
        ),
      ),
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));

    expect(find.text('No such author'), findsOneWidget);
    expect(
      <bool>[
        for (final int i in <int>[0, 1]) rig.control<ZsTextField>(tester, 'revset-configs-rule-$i-value').error != null,
      ],
      <bool>[false, true],
    );
    expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-1-value').error, '', reason: 'mark only');
  });

  _testWindow(
    'Story 10.28: the revset chip adds a raw rule with no mode and no Aa; alone its text is the -r verbatim',
    (
      tester,
      rig,
    ) async {
      await rig.setUp(tester, view: const GraphConfigView('c1'));
      await rig.tap(tester, 'revset-configs-rule-0-remove');
      await rig.tap(tester, 'revset-configs-add-revset');
      expect(rig.state.draft.current!.rules.single.fn, RevsetRuleFunction.revset);
      expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value').placeholder, 'trunk()..@');
      await rig.type(tester, 'revset-configs-rule-0-value', 'trunk()..@');

      expect(find.textContaining("❯ jj log -r 'trunk()..@'"), findsOneWidget);
      expect(find.bySemanticsIdentifier('revset-configs-rule-0-mode'), findsNothing);
      expect(find.bySemanticsIdentifier('revset-configs-rule-0-ci'), findsNothing);
    },
  );

  _testWindow('Story 10.28: a raw rule joined with an author rule is grouped inside the shell-quoted -r', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'trunk()..@'));
    await rig.settle(tester);
    expect(find.textContaining("jj log -r '(trunk()..@) & author(substring:\"lena\")'"), findsOneWidget);
  });

  _testWindow("Story 10.28: a count error inside a raw rule's term shows jj's text and its candidates at that row", (
    tester,
    rig,
  ) async {
    rig.searchSource.count = (e) => const RevsetCount(
      n: 0,
      capped: false,
      error: ZanshinFfiException.withReport(
        'jj.revset_parse_error',
        'Function `trunkk` doesn\'t exist',
        precondition: null,
        warnings: <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: RevsetErrorKind.noSuchFunction,
          // Inside `(trunkk())`, the joined raw term.
          span: RevsetSpan(offset: 1, length: 6),
          symbol: 'trunkk',
          candidates: <String>['trunk'],
        ),
      ),
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'trunkk()'));
    await rig.settle(tester);

    expect(
      rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value').error,
      "Function `trunkk` doesn't exist\nDid you mean `trunk`?",
    );
    expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-1-value').error, isNull);
  });

  _testWindow("Story 10.30: a raw rule's syntax error shows the backend's one-liner at the row and in the preview, "
      'and the field marks the span in its own text', (tester, rig) async {
    const pest = ' --> 1:6\n  |\n1 | (a ::: b) & author(substring:"lena")\n  |      ^---\n  |\n  = expected …';
    rig.searchSource.count = (e) => const RevsetCount(
      n: 0,
      capped: false,
      error: ZanshinFfiException.withReport(
        'jj.revset_parse_error',
        pest,
        precondition: null,
        warnings: <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: RevsetErrorKind.syntaxError,
          // `(a ::: b)`: offset 5 is the third colon, a position.
          span: RevsetSpan(offset: 5, length: 0),
          symbol: null,
          candidates: <String>[],
          message: 'Syntax error at 6: expected <EOI>, `|`, `&`, or `~`',
        ),
      ),
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'a ::: b'));
    await rig.settle(tester);

    final ZsTextField field = rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value');
    expect(field.error, 'Syntax error at 6: expected <EOI>, `|`, `&`, or `~`');
    expect(field.errorRange, const TextRange(start: 4, end: 5), reason: 'the field-local char after the position');
    expect(find.text('Syntax error at 6: expected <EOI>, `|`, `&`, or `~`'), findsNWidgets(2), reason: 'row + preview');
    expect(find.textContaining('-->'), findsNothing);
    expect(find.textContaining('^---'), findsNothing);
  });

  _testWindow("another setting's diagram that fails the count: the raw rule and the preview say the reason in words", (
    tester,
    rig,
  ) async {
    rig.searchSource.count = (_) =>
        RevsetCount(n: 0, capped: false, error: ZanshinFfiException('jj.config_error', wideJjError));
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'trunk()..@'));
    await rig.settle(tester);

    expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value').error, wideJjErrorSpoken);
    expect(
      find.descendant(of: find.bySemanticsIdentifier('revset-configs-count'), matching: find.text(wideJjErrorSpoken)),
      findsOneWidget,
    );
  });

  _testWindow("Story 10.30: a ranged span marks exactly its chars in the raw rule's own text", (tester, rig) async {
    // `(all() & trunkk())`: `trunkk` is chars 9..15 of the term, 8..14 of the value.
    rig.searchSource.count = (e) => const RevsetCount(
      n: 0,
      capped: false,
      error: ZanshinFfiException.withReport(
        'jj.revset_parse_error',
        'Function `trunkk` doesn\'t exist',
        precondition: null,
        warnings: <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: RevsetErrorKind.noSuchFunction,
          span: RevsetSpan(offset: 9, length: 6),
          symbol: 'trunkk',
          candidates: <String>['trunk'],
          message: 'Error at 10: Function `trunkk` doesn\'t exist',
        ),
      ),
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'all() & trunkk()'));
    await rig.settle(tester);

    final ZsTextField field = rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value');
    expect(field.errorRange, const TextRange(start: 8, end: 14));
    expect(field.error, "Error at 10: Function `trunkk` doesn't exist\nDid you mean `trunk`?");
  });

  _testWindow("a span on the raw term's wrapper marks nothing in the field; the row still shows the message", (
    tester,
    rig,
  ) async {
    // `(a ::: b)`: offset 0 is the term's opening `(`, outside the value.
    rig.searchSource.count = (e) => const RevsetCount(
      n: 0,
      capped: false,
      error: ZanshinFfiException.withReport(
        'jj.revset_parse_error',
        'x',
        precondition: null,
        warnings: <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: RevsetErrorKind.syntaxError,
          span: RevsetSpan(offset: 0, length: 1),
          symbol: null,
          candidates: <String>[],
          message: 'Syntax error at 1: wrapped',
        ),
      ),
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'a ::: b'));
    await rig.settle(tester);

    final ZsTextField field = rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value');
    expect(field.errorRange, isNull);
    expect(field.error, 'Syntax error at 1: wrapped');
  });

  _testWindow("a mine() row reads the project's user.email", (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c1'));
    expect(find.textContaining('lena@example.org'), findsOneWidget);
    expect(find.textContaining('user.email'), findsOneWidget);
  });

  _testWindow('Apply is disabled until an edit (the default alone counts); Apply on the shown configuration saves '
      'and sends exactly one layout request', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    expect(rig.enabled(tester, 'revset-configs-apply'), isFalse);

    await rig.tap(tester, 'revset-configs-default');
    expect(rig.state.draft.home, 'c2');
    expect(rig.enabled(tester, 'revset-configs-apply'), isTrue);
    await rig.tap(tester, 'revset-configs-default');
    expect(rig.enabled(tester, 'revset-configs-apply'), isFalse, reason: 'back to what is stored');

    final List<GraphRequest> requests = rig.source.requests;
    final int before = requests.length;
    await rig.type(tester, 'revset-configs-rule-1-value', 'ralph');
    expect(rig.enabled(tester, 'revset-configs-apply'), isTrue);
    await rig.tap(tester, 'revset-configs-apply');
    expect(rig.store.value.graph.revsetConfigs[1].rules[1].value, 'ralph');
    expect(requests.length - before, 1);
    expect(requests.last.revset, 'description(substring:"fix") & author(substring:"ralph")');
    expect(rig.enabled(tester, 'revset-configs-apply'), isFalse);
    expect(rig.windows.closed, isEmpty, reason: 'Apply keeps the window');
  });

  _testWindow('OK saves, shows the selected entry in one request and closes; the default shows as the default '
      'search', (tester, rig) async {
    await rig.setUp(tester);
    final List<GraphRequest> requests = rig.source.requests;
    final int before = requests.length;
    await rig.tap(tester, 'revset-configs-item-c1');
    await rig.tap(tester, 'revset-configs-rule-0-not');
    await rig.tap(tester, 'revset-configs-ok');
    expect(requests.length - before, 1);
    expect(requests.last.revset, '~mine()');
    expect(rig.search.view, const GraphConfigView('c1'));
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey]);
    expect(rig.store.value.graph.revsetConfigs.first.rules.single.not, isTrue);
  });

  _testWindow('OK on the default entry shows the default search', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c1'), home: 'c2');
    await rig.tap(tester, 'revset-configs-item-c2');
    await rig.tap(tester, 'revset-configs-ok');
    expect(rig.search.view, GraphShownView.defaultSearch);
    expect(rig.source.requests.last.revset, 'description(substring:"fix") & author(substring:"lena")');
  });

  _testWindow('the list toolbar adds, duplicates, moves and removes; removing the default falls back to jj log and '
      'the shown one to the default search', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'), home: 'c2');
    List<String> names() => <String>[for (final RevsetConfiguration c in rig.state.draft.configs) c.name];

    final RevsetConfigsDraft draft = rig.state.draft;
    await rig.tap(tester, 'revset-configs-add');
    final List<String> namesAfterAdd = names();
    expect(namesAfterAdd, <String>['Mine', 'Lena', 'New configuration']);
    expect(draft.current!.rules.single.fn, RevsetRuleFunction.files);
    await rig.tap(tester, 'revset-configs-up');
    final List<String> namesAfterUp = names();
    expect(namesAfterUp, <String>['Mine', 'New configuration', 'Lena']);
    await rig.tap(tester, 'revset-configs-duplicate');
    final List<String> namesAfterDuplicate = names();
    expect(namesAfterDuplicate, <String>['Mine', 'New configuration', 'New configuration copy', 'Lena']);
    await rig.tap(tester, 'revset-configs-down');
    final List<String> namesAfterDown = names();
    expect(namesAfterDown, <String>['Mine', 'New configuration', 'Lena', 'New configuration copy']);

    await rig.tap(tester, 'revset-configs-item-c2');
    await rig.tap(tester, 'revset-configs-remove');
    expect(draft.home, revsetDefaultLog);
    await rig.tap(tester, 'revset-configs-apply');
    final GraphSettings saved = rig.store.value.graph;
    expect(saved.effectiveRevsetDefault, revsetDefaultLog);
    expect(rig.search.view, GraphShownView.defaultSearch);
    expect(rig.source.requests.last.revset, 'L');
    expect(
      <String>[for (final c in saved.revsetConfigs) c.name],
      <String>[
        'Mine',
        'New configuration',
        'New configuration copy',
      ],
    );
  });

  _testWindow("jj log's switch is locked on while it is the default; the built-ins are read-only", (tester, rig) async {
    await rig.setUp(tester);
    expect(rig.state.draft.selected, revsetDefaultLog);
    expect(rig.enabled(tester, 'revset-configs-default'), isFalse);
    expect(find.text('Used whenever no other configuration is the default'), findsOneWidget);
    expect(find.bySemanticsIdentifier('revset-configs-name'), findsNothing);
    expect(find.textContaining('Built-in · '), findsOneWidget);
  });

  _testWindow('the window shows unsaved edits from an edit of the name until Apply, and until Cancel › Discard', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester);
    bool edited() => rig.windows.isEdited(revsetConfigsWindowKey);
    await rig.tap(tester, 'revset-configs-item-c1');
    expect(edited(), isFalse, reason: 'a selection is no edit');

    await rig.type(tester, 'revset-configs-name', 'Mine, edited');
    expect(edited(), isTrue, reason: 'an edit of the name');
    await rig.tap(tester, 'revset-configs-apply');
    expect(edited(), isFalse, reason: 'applied');

    await rig.type(tester, 'revset-configs-name', 'Mine, again');
    expect(edited(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard edits'));
    await tester.pumpAndSettle();
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey]);
    expect(edited(), isFalse, reason: 'discarded');
  });

  _testWindow('a clean Esc closes without asking; a dirty Esc, ⌘W or red button asks "Discard your edits?": Cancel '
      'keeps the window and the edits, Discard drops them and closes', (tester, rig) async {
    await rig.setUp(tester);
    final RevsetConfigsDraft draft = rig.state.draft;
    final List<String> closed = rig.windows.closed;
    final Finder discardDialog = find.text('Discard your edits?');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await rig.settle(tester);
    expect(closed, <String>[revsetConfigsWindowKey]);
    expect(discardDialog, findsNothing);
    closed.clear();

    await rig.tap(tester, 'revset-configs-item-c1');
    await rig.tap(tester, 'revset-configs-default');
    unawaited(rig.windows.redButton!());
    await tester.pumpAndSettle();
    expect(discardDialog, findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(discardDialog, findsNothing);
    expect(closed, isEmpty);
    expect(draft.dirty, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(discardDialog, findsOneWidget);
    await tester.tap(find.text('Discard edits'));
    await tester.pumpAndSettle();
    expect(closed, <String>[revsetConfigsWindowKey]);
    expect(draft.dirty, isFalse);
    expect(rig.store.value.graph.revsetDefault, revsetDefaultLog, reason: 'nothing was saved');
  });

  _testWindow('while dirty a close guard asks (project close, ⌘Q, switch): Cancel refuses, Discard lets it on; '
      'clean, it asks nothing', (tester, rig) async {
    await rig.setUp(tester);
    final RevsetConfigsDraft draft = rig.state.draft;
    expect(await rig.windows.mayClose(), isTrue);

    await rig.tap(tester, 'revset-configs-add');
    final Future<bool> refused = rig.windows.mayClose();
    await tester.pumpAndSettle();
    expect(rig.windows.activated, <String>[revsetConfigsWindowKey], reason: 'the window comes forward');
    expect(find.text('Discard your edits?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(await refused, isFalse);
    expect(draft.dirty, isTrue);

    final Future<bool> allowed = rig.windows.mayClose();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard edits'));
    await tester.pumpAndSettle();
    expect(await allowed, isTrue);
    expect(draft.dirty, isFalse);
    expect(await rig.windows.mayClose(), isTrue, reason: 'clean again: the guard is gone');
  });

  for (final keeps in <bool>[true, false]) {
    _testWindow('while dirty a project that is created asks once, when it is through: '
        '${keeps ? 'Cancel keeps the draft and lists it' : 'Discard opens it'}', (tester, rig) async {
      await rig.setUp(tester);
      final repos = FakeProjectRepos();
      final registry = ProjectRegistry(rig.store);
      final session = ProjectSession(
        registry: registry,
        repos: repos,
        mayLeave: () => rig.windows.mayClose(kind: LeaveKind.switchProject),
      );
      addTearDown(session.dispose);
      await tester.runAsync(() => session.open('/r/zanshin'));
      await rig.tap(tester, 'revset-configs-add');

      repos.creationGate = Completer<void>();
      ProjectOpenOutcome? outcome;
      unawaited(session.initRepo('/r/new').then((ended) => outcome = ended));
      final Finder question = find.text('Discard your edits?');
      // The session's settings writes are real file IO.
      Future<void> until(ValueGetter<bool> done) async {
        while (!done()) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
          await tester.pumpAndSettle();
        }
      }

      await until(() => repos.log.contains('init /r/new') || question.evaluate().isNotEmpty);
      expect(question, findsNothing, reason: 'it starts without a question');

      repos.creationGate!.complete();
      await until(() => question.evaluate().isNotEmpty || outcome != null);
      expect(question, findsOneWidget);
      await tester.tap(find.text(keeps ? 'Cancel' : 'Discard edits').last);
      await until(() => outcome != null);
      expect(question, findsNothing);
      expect(outcome, keeps ? isA<ProjectAdded>() : isA<ProjectOpened>());
      expect(registry.entry('/r/new'), isNotNull);
      expect(session.current?.path, keeps ? '/r/zanshin' : '/r/new');
      expect(rig.state.draft.dirty, keeps);
    });
  }

  _testWindow('without a project the preview has no count and OK only saves; Revset reference opens jj\'s page', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester, project: false);
    await rig.tap(tester, 'revset-configs-item-c1');
    expect(find.textContaining('changes match'), findsNothing);
    await rig.tap(tester, 'revset-configs-reference');
    expect(rig.urls, <Uri>[Uri.parse('https://docs.jj-vcs.dev/v0.48.0/revsets/')]);
    await rig.tap(tester, 'revset-configs-default');
    await rig.tap(tester, 'revset-configs-ok');
    expect(rig.store.value.graph.revsetDefault, 'c1');
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey]);
  });

  _testWindow('saved configurations and the default survive a restart and read the same in a second repository', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester);
    await rig.tap(tester, 'revset-configs-item-c1');
    await rig.tap(tester, 'revset-configs-default');
    await rig.tap(tester, 'revset-configs-ok');
    final SettingsStore reloaded = await rig.reloadSaved(tester);
    final GraphSettings reloadedGraph = reloaded.value.graph;
    expect(reloadedGraph.revsetConfigs, rig.store.value.graph.revsetConfigs);
    expect(reloadedGraph.revsetDefault, 'c1');

    final second = GraphViewModel();
    final other = GraphSearchController(
      model: second,
      source: FakeGraphSearchSource(),
      store: ProjectSearchStore(reloaded, '/r/other'),
      settings: reloaded,
    );
    addTearDown(() {
      other.dispose();
      second.dispose();
    });
    expect(other.defaultSearch, 'c1');
    expect(other.revset, 'mine()');
  });

  RevsetCount countError(String code, String context, RevsetErrorKind kind, RevsetSpan? span, String? symbol) =>
      RevsetCount(
        n: 0,
        capped: false,
        error: ZanshinFfiException.withReport(
          code,
          context,
          precondition: null,
          warnings: const <ZanshinWarning>[],
          revsetError: RevsetErrorDetail(kind: kind, span: span, symbol: symbol, candidates: const <String>[]),
        ),
      );

  _testWindow("Story 10.28: a spanless resolution error reaches the raw rule naming its symbol, jj's text only", (
    tester,
    rig,
  ) async {
    rig.searchSource.count = (_) => countError(
      'jj.revset_resolution_error',
      'Revision `nosuch` doesn\'t exist',
      RevsetErrorKind.noSuchRevision,
      null,
      'nosuch',
    );
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'trunk()..nosuch'));
    await rig.settle(tester);

    expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value').error, "Revision `nosuch` doesn't exist");
    expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-1-value').error, isNull);
  });

  _testWindow('Story 10.28: an end-of-input parse error marks an alone raw rule', (tester, rig) async {
    rig.searchSource.count = (_) => countError(
      'jj.revset_parse_error',
      'Syntax error',
      RevsetErrorKind.syntaxError,
      const RevsetSpan(offset: 4, length: 0),
      null,
    );
    await rig.setUp(tester, view: const GraphConfigView('c1'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'foo('));
    await rig.settle(tester);

    expect(rig.control<ZsTextField>(tester, 'revset-configs-rule-0-value').error, 'Syntax error');
  });

  _testWindow('Story 10.28: the function select labels revset without parentheses', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    final labels = <RevsetRuleFunction, String>{
      for (final ZsSelectEntry<RevsetRuleFunction> e
          in rig.control<ZsSelect<RevsetRuleFunction>>(tester, 'revset-configs-rule-0-fn').options)
        if (e case final ZsSelectOption<RevsetRuleFunction> o) o.value: o.label,
    };
    expect(labels[RevsetRuleFunction.revset], 'revset');
    expect(labels[RevsetRuleFunction.author], 'author()');
  });

  _testWindow('Story 10.28: a saved raw rule reads back after a reload and searches with its raw expression', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester, view: const GraphConfigView('c1'));
    rig.state.draft.setRule(0, const RevsetRule(fn: RevsetRuleFunction.revset, value: 'conflicts()', not: true));
    await rig.settle(tester);
    await rig.tap(tester, 'revset-configs-default');
    await rig.tap(tester, 'revset-configs-ok');
    final SettingsStore reloaded = await rig.reloadSaved(tester);
    expect(
      reloaded.value.graph.revsetConfigs.first.rules.single,
      const RevsetRule(fn: RevsetRuleFunction.revset, value: 'conflicts()', not: true),
    );
    final second = GraphViewModel();
    final other = GraphSearchController(
      model: second,
      source: FakeGraphSearchSource(),
      store: ProjectSearchStore(reloaded, '/r/other'),
      settings: reloaded,
    );
    addTearDown(() {
      other.dispose();
      second.dispose();
    });
    expect(other.revset, '~(conflicts())');
  });

  String valueOf(WidgetTester tester, String identifier) => tester
      .widget<EditableText>(
        find.descendant(of: find.bySemanticsIdentifier(identifier), matching: find.byType(EditableText)),
      )
      .controller
      .text;

  _testWindow('a value field follows the draft: a function round trip clears it, a Discard restores it', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    expect(valueOf(tester, 'revset-configs-rule-1-value'), 'lena');
    rig.state.draft
      ..setRuleFunction(1, RevsetRuleFunction.mine)
      ..setRuleFunction(1, RevsetRuleFunction.author);
    await rig.settle(tester);
    expect(rig.state.draft.current!.rules[1].value, '');
    expect(valueOf(tester, 'revset-configs-rule-1-value'), '');

    final Future<bool> discarded = rig.windows.mayClose();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard edits'));
    await tester.pumpAndSettle();
    expect(await discarded, isTrue);
    expect(valueOf(tester, 'revset-configs-rule-1-value'), 'lena');
  });

  _testWindow('focus starts on the selected entry; Tab reaches the next one, Space selects it, ↩ there runs OK', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester);
    Element focused() => FocusManager.instance.primaryFocus!.context! as Element;
    bool inEntry(String identifier) =>
        find.bySemanticsIdentifier(identifier).evaluate().any((e) => focused().debugGetDiagnosticChain().contains(e));
    expect(inEntry('revset-configs-item-log'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(inEntry('revset-configs-item-all'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.state.draft.selected, revsetDefaultAll);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(inEntry('revset-configs-item-c1'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey], reason: '↩ on an entry is OK, not a selection');
    expect(rig.search.view, const GraphAllView(), reason: 'OK shows the selected entry, not the focused one');
  });

  _testWindow('the focused entry shows the ring; hover and press fill an entry, the selected one in the accent', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester);
    const log = 'revset-configs-item-log';
    const all = 'revset-configs-item-all';
    const mine = 'revset-configs-item-c1';
    final ZsColors colors = ZsColors.of(tester.element(find.bySemanticsIdentifier(log)));
    Finder within(String identifier, Type type) =>
        find.descendant(of: find.bySemanticsIdentifier(identifier), matching: find.byType(type));
    bool ring(String identifier) => tester.widget<ZsFocusRing>(within(identifier, ZsFocusRing)).visible;
    // The entry's fill: the first box under its ring.
    Color? fill(String identifier) =>
        (tester.widget<DecoratedBox>(within(identifier, DecoratedBox).first).decoration as BoxDecoration).color;

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect((ring(all), ring(log)), (true, false), reason: 'the ring follows the keyboard focus');

    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    final Offset at = tester.getCenter(find.bySemanticsIdentifier(mine));
    await mouse.moveTo(at);
    await tester.pump();
    final (Color? hovered, Color? focused) = (fill(mine), fill(all));
    expect(hovered, colors.flHover);
    expect(focused, const Color(0x00000000), reason: 'the focused entry has no fill');
    await mouse.down(at);
    await tester.pump();
    final Color? pressed = fill(mine);
    expect(pressed, colors.flOn);
    await mouse.up();
    await rig.settle(tester);
    expect(rig.state.draft.selected, 'c1');
    final Color? selected = fill(mine);
    expect(selected, colors.accentSoft);
    await mouse.down(at);
    await tester.pump();
    final Color? selectedPressed = fill(mine);
    expect(selectedPressed, colors.accentSoftHi);
    await mouse.up();
    await rig.settle(tester);
  });

  _testWindow('a click on another entry focuses and selects it; ↩ then runs OK, which shows the clicked entry', (
    tester,
    rig,
  ) async {
    await rig.setUp(tester);
    await rig.tap(tester, 'revset-configs-item-c2');
    expect(rig.state.draft.selected, 'c2');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey]);
    expect(rig.search.view, const GraphConfigView('c2'));
  });

  _testWindow('a click focuses the entry; ↓ moves the focus on from it, Space selects there', (tester, rig) async {
    await rig.setUp(tester);
    Element focused() => FocusManager.instance.primaryFocus!.context! as Element;
    bool inEntry(String identifier) =>
        find.bySemanticsIdentifier(identifier).evaluate().any((e) => focused().debugGetDiagnosticChain().contains(e));

    await rig.tap(tester, 'revset-configs-item-c1');
    expect(inEntry('revset-configs-item-c1'), isTrue);
    expect(rig.state.draft.selected, 'c1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(inEntry('revset-configs-item-c2'), isTrue);
    expect(rig.state.draft.selected, 'c1', reason: 'the arrow keys move the focus, not the selection');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.state.draft.selected, 'c2');
  });

  _testWindow('↩ outside a text field runs OK: one request, the window closes', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    final List<GraphRequest> requests = rig.source.requests;
    final int before = requests.length;
    // Focus on the window itself, outside any field or entry.
    tester
        .widget<Focus>(
          find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'jj log Configurations'),
        )
        .focusNode!
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle(tester);
    expect(requests.length - before, 1);
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey]);
  });

  _testWindow('↩ with the focus on Cancel runs OK; ↩ in a text field does not', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    await rig.tap(tester, 'revset-configs-default');
    expect(rig.state.draft.dirty, isTrue, reason: 'only a dirty draft tells Cancel (it asks) from OK');
    await tester.showKeyboard(
      find.descendant(of: find.bySemanticsIdentifier('revset-configs-name'), matching: find.byType(EditableText)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle(tester);
    expect(rig.windows.closed, isEmpty, reason: '↩ in a text field is not OK');

    await tabTo(tester, 'revset-configs-cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle(tester);
    expect(find.text('Discard edits'), findsNothing, reason: '↩ on Cancel is OK, not Cancel');
    expect(rig.windows.closed, <String>[revsetConfigsWindowKey]);
  });

  _testWindow('a dirty draft survives a project switch; the count follows the new project', (tester, rig) async {
    rig.searchSource.count = (_) => const RevsetCount(n: 2, capped: false, error: null);
    await rig.setUp(tester, view: const GraphConfigView('c2'));
    expect(find.textContaining('2 of 3 changes match'), findsOneWidget);
    await rig.tap(tester, 'revset-configs-default');
    final RevsetConfigsDraft draft = rig.state.draft;
    expect(draft.dirty, isTrue);

    final otherSource = ScriptedGraphSource(
      respond: (_) => handLayout(
        const <(String, int, int)>[('x', 1, 0), ('y', 0, 0)],
        edges: const <(int, int)>[(0, 1)],
        workingCopy: 0,
        operationId: 'op9',
        totalCount: 7,
      ),
    );
    final otherModel = GraphViewModel();
    final otherSearch = GraphSearchController(
      model: otherModel,
      source: FakeGraphSearchSource()..count = (_) => const RevsetCount(n: 5, capped: false, error: null),
      store: MemoryGraphSearchStore(),
      settings: rig.store,
      pause: Duration.zero,
    );
    final otherPreferences = GraphPreferences(rig.store);
    otherModel.init(otherSource, revset: otherSearch.revset);
    rig.graph.value = GraphMenuBinding(model: otherModel, preferences: otherPreferences, search: otherSearch);
    await rig.settle(tester);

    expect(draft.dirty, isTrue);
    expect(draft.selected, 'c2');
    expect(draft.home, 'c2');
    expect(find.textContaining('5 of 7 changes match'), findsOneWidget);

    rig.graph.value = null;
    await tester.pump();
    otherSearch.dispose();
    otherPreferences.dispose();
    otherModel.dispose();
  });

  for (final (GraphShownView view, String home) in <(GraphShownView, String)>[
    (const GraphConfigView('c2'), revsetDefaultLog),
    (GraphShownView.defaultSearch, 'c2'),
  ]) {
    _testWindow("the error card's Edit search brings an open window to the failing configuration and keeps its edits "
        '(shown as ${view.runtimeType})', (tester, rig) async {
      rig.source.respond = (_) => throw const ZanshinFfiException('jj.revset_resolution_error', 'No such author');
      await rig.setUp(tester, view: view, home: home);
      await tester.tap(find.text('Mine'));
      await rig.settle(tester);
      final RevsetConfigsDraft draft = rig.state.draft;
      await rig.type(tester, 'revset-configs-name', 'Mine, edited');
      expect((draft.selected, draft.dirty), ('c1', true));

      final actions = FakeWindowActions();
      await rig.pumpGraph(tester, actions);
      await tester.tap(find.bySemanticsIdentifier('graph.edit-search'));
      await rig.settle(tester);

      expect((draft.selected, actions.configurations), ('c2', 1));
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.bySemanticsIdentifier('revset-configs-name'),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'Lena',
      );
      expect(draft.configs.first.name, 'Mine, edited');
    });
  }

  _testWindow('a window lets go of a search it no longer follows', (tester, rig) async {
    await rig.setUp(tester);
    expect(rig.search.selectConfiguration, isNotNull);
    rig.graph.value = null;
    await tester.pump();
    expect(rig.search.selectConfiguration, isNull);
  });

  _testWindow('the list sections read BUILT-IN and CUSTOM', (tester, rig) async {
    await rig.setUp(tester);
    expect(find.text('BUILT-IN'), findsOneWidget);
    expect(find.text('CUSTOM'), findsOneWidget);
  });

  for (final (bool capped, String shown) in <(bool, String)>[
    (false, '12,345 of 67,890 changes match'),
    (true, '12,345+ of 67,890 changes match'),
  ]) {
    _testWindow('the count and the total read as the search field formats a count (capped: $capped)', (
      tester,
      rig,
    ) async {
      rig.source.respond = (_) => handLayout(
        const <(String, int, int)>[('a', 1, 0), ('b', 0, 0)],
        edges: const <(int, int)>[(0, 1)],
        workingCopy: 0,
        operationId: 'op1',
        totalCount: 67890,
      );
      rig.searchSource.count = (_) => RevsetCount(n: 12345, capped: capped, error: null);
      await rig.setUp(tester, view: const GraphConfigView('c2'));
      expect(find.textContaining(shown), findsOneWidget);
    });
  }

  _testWindow('an unnamed configuration duplicates as "Unnamed copy"', (tester, rig) async {
    await rig.setUp(tester, view: const GraphConfigView('c1'));
    final RevsetConfigsDraft draft = rig.state.draft..edit((c) => c.copyWith(name: ''));
    await rig.settle(tester);
    await rig.tap(tester, 'revset-configs-duplicate');
    expect(draft.current!.name, 'Unnamed copy');
  });
}

/// A widget test body on a fresh [rig].
typedef _WindowBody = Future<void> Function(WidgetTester tester, _Rig rig);

/// A widget test over a fresh [_Rig], which it tears down after [body].
void _testWindow(String description, _WindowBody body) => testWidgets(description, (tester) async {
  final rig = _Rig();
  await body(tester, rig);
  await rig.done(tester);
});
