// SPDX-License-Identifier: MIT

// Every graph place that names a commit shows, reads out and copies its change id as `jj log` prints it: the unique
// prefix bold, the rest, then a bold `/n` on a divergent or hidden commit. The layout is the real-shapes recording: the
// change `xsytzwlp` has two visible commits (`/0`, `/1`), `mtvmklpo` a hidden one (`/1`).

import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart';
import 'package:zanshin/src/features/graph/graph_gap_callout.dart';
import 'package:zanshin/src/features/graph/graph_gaps.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/graph_stack_card.dart';
import 'package:zanshin/src/features/graph/graph_stack_popover.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/render_graph_card.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/bold_marks.dart';
import '../../helpers/fake_bookmark_list.dart' show RecordingGraphActions;
import '../../helpers/icon_registry.dart';
import '../../helpers/recorded_fixture_layout.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import 'graph_card_test.dart' as card_test;

const _change = 'xsytzwlpqyyrxxymnunsotsyzwqylrpm';
const _divergent = '6f0da20758eb351bc9bc22c5fd04eb23042f0595';
const _hidden = '5dfa08998d6f89b3578538035980290f950450b1';
const _plain = 'youmxusxxoylmuqpnwzkttrouoqlnkwm';

final _en = AppLocalizationsEn();

void main() {
  setUpIconRegistry();
  late final RecordedGraphLayout shapes = recordedFixtureLayout('real-shapes');
  int nodeOf(String key) => shapes.indexOfKey(key)!;

  testWidgets('the card', (tester) async {
    final controller = GraphCardController(now: 0);
    addTearDown(controller.dispose);
    Future<String> idOf(String key, {bool detailed = true}) async {
      final RenderGraphCard card = await card_test.pumpCard(
        tester,
        shapes,
        controller,
        node: nodeOf(key),
        detailed: detailed,
      );
      return boldMarks(card.debugId);
    }

    expect(await idOf(_divergent), '*xs*ytzwlp*/1*');
    expect(await idOf(_divergent, detailed: false), '*xs*ytz*/1*');
    expect(await idOf(_hidden), '*m*tvmklpo*/1*');
    expect(await idOf(_plain), '*y*oumxusx');
    expect(graphCardLabel(_en, GraphCardData.of(shapes, nodeOf(_divergent)), nowMs: 0), contains('xsytzwlp/1'));
  });

  testWidgets('the stack card and its list', (tester) async {
    final RecordedGraphLayout layout = _stack();
    final controller = GraphCardController(now: 0);
    addTearDown(controller.dispose);
    final int stack = layout.stackNodeOf(0)!;
    final SemanticsHandle semantics = tester.ensureSemantics();
    useShellWindow(tester);
    await tester.pumpWidget(
      shellHost(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 600,
            height: 80,
            child: GraphStackCard(layout: layout, node: stack, controller: controller),
          ),
        ),
      ),
    );
    final RenderGraphStackCard card = tester.renderObject(
      find.descendant(
        of: find.byType(GraphStackCard),
        matching: find.byWidgetPredicate((w) => w is LeafRenderObjectWidget),
      ),
    );
    expect(boldMarks(card.debugRange), '*xs*ytz*/1*‥*xs*ytz*/0*');
    expect(find.bySemanticsLabel(RegExp('xsytz/1‥xsytz/0')), findsOneWidget);
    semantics.dispose();

    await tester.pumpWidget(
      shellHost(
        GraphStackPopover(
          layout: layout,
          node: stack,
          card: const Rect.fromLTWH(100, 100, 240, 62),
          area: Offset.zero & shellWindow,
          controller: controller,
          closing: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(paintedMarks(tester), containsAllInOrder(<String>['*xs*ytzwlp*/0*', '*xs*ytzwlp*/1*']));
  });

  testWidgets('the peek', (tester) async {
    for (final (String key, String marks) in const <(String, String)>[
      (_divergent, '*xs*ytzwlp*/1*'),
      (_plain, '*y*oumxusx'),
    ]) {
      await tester.pumpWidget(
        shellHost(Center(child: GraphPeek(data: GraphCardData.of(shapes, nodeOf(key)), nowMs: 0))),
      );
      expect(paintedMarks(tester), contains(marks));
    }
  });

  testWidgets("the gap callout: the child's row and the hidden parents'", (tester) async {
    final gap = GraphGap(kind: GraphGapKind.missing, node: nodeOf(_divergent), edges: const <int>[], x: 0, y: 0);
    await tester.pumpWidget(
      shellHost(
        Center(
          child: GraphGapCallout(
            layout: shapes,
            gap: gap,
            hidden: graphGapHiddenParents(
              shapes,
              gap,
              (commitId) async => showEntryOf(
                commitId,
                const <(String, String)>[('kkmpptxzrspx', 'c1'), ('zsuskulnrvyr', 'c2')],
                looks: const <(int, int?)>[(1, 2), (3, null)],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      paintedMarks(tester),
      containsAllInOrder(<String>['*xs*ytzwlp*/1*', '*k*kmpptxz*/2*', '*zsu*skuln']),
    );
  });

  group('in the graph', () {
    late GraphViewModel model;

    Future<GraphCardController> pumpView(WidgetTester tester) async {
      useShellWindow(tester, const Size(2600, 1400));
      model = GraphViewModel()..init(ScriptedGraphSource(respond: (_) => shapes), actions: RecordingGraphActions());
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      return tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    }

    Offset centreOf(WidgetTester tester, String key) => tester.getCenter(
      find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key, skipOffstage: false),
    );

    testWidgets("the card menu's head", (tester) async {
      final GraphCardController cards = await pumpView(tester);
      cards.openMenu(_divergent, Rect.fromCenter(center: centreOf(tester, _divergent), width: 1, height: 1));
      await tester.pumpAndSettle();
      expect(paintedMarks(tester, of: find.byType(ZsMenuMaterial)), contains('*xs*ytzwlp*/1*'));
      await finish(tester);
    });

    testWidgets("the name popover's head", (tester) async {
      final GraphCardController cards = await pumpView(tester);
      cards.openBookmarks(_divergent, Rect.fromCenter(center: centreOf(tester, _divergent), width: 1, height: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.bookmarkMenuCreate));
      // The row blinks on a timer, which pumpAndSettle does not wait for.
      await tester.pump(ZsMotion.full.durBlink);
      await tester.pump(ZsMotion.full.durBlink);
      await tester.pumpAndSettle();
      expect(
        paintedMarks(tester, of: find.byKey(const ValueKey<String>('name-sheet-on'))).single,
        startsWith('on *xs*ytzwlp*/1*'),
      );
      await finish(tester);
    });

    testWidgets('the drag ghost', (tester) async {
      await pumpView(tester);
      final Offset from = centreOf(tester, _divergent);
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveBy(const Offset(20, 20));
      await mouse.moveBy(const Offset(20, 20));
      await tester.pump();
      expect(paintedMarks(tester, of: find.byType(ZsDragGhost)), contains('*xs*ytzwlp*/1*'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await mouse.up();
      await tester.pumpAndSettle();
      await finish(tester);
    });
  });

  test('a shown command names the commit as jj log does; the verb runs with the commit id', () {
    for (final (String key, String shown) in const <(String, String)>[
      (_divergent, 'xsytzwlp/1'),
      (_hidden, 'mtvmklpo/1'),
      (_plain, 'youmxusx'),
    ]) {
      final ran = <String>[];
      final ZsMenuItem abandon = graphCardMenuEntries(
        _en,
        shapes,
        nodeOf(key),
        blocked: null,
        run: (action) => ran.add(action.command),
      ).whereType<ZsMenuItem>().singleWhere((item) => item.identifier == 'card-menu-abandon');
      expect(abandon.cmd, 'jj abandon $shown');
      abandon.onSelected!();
      expect(ran, <String>['jj abandon $key']);
    }
  });

  test('Copy › Change id puts the whole id with /n on the clipboard', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final copied = <Object?>[];
    final TestDefaultBinaryMessenger messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map<Object?, Object?>)['text']);
        }
        return null;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    for (final key in <String>[_divergent, _plain]) {
      graphCardMenuEntries(_en, shapes, nodeOf(key), blocked: null, run: (_) {})
          .whereType<ZsMenuItem>()
          .singleWhere((item) => item.identifier == 'card-menu-copy')
          .submenu!
          .whereType<ZsMenuItem>()
          .singleWhere((item) => item.identifier == 'card-menu-copy-change-id')
          .onSelected!();
    }
    await Future<void>.delayed(Duration.zero);
    expect(copied, <String>['$_change/1', _plain]);
  });
}

/// Both commits of the divergent change folded into one stack, the older `/1` below the newer `/0`.
RecordedGraphLayout _stack() => RecordedGraphLayout(
  mode: GraphMode.compact,
  unit: 1,
  rows: 1,
  colCount: 1,
  keys: <String>['b997837fb430b695f9a198632ed8c44458bb28d6', _divergent, graphStackKey(_divergent)],
  changeIds: <String>[_change, _change, graphStackKey(_divergent)],
  changeIdPrefixLengths: Int32List.fromList(<int>[2, 2, 0]),
  changeOffsets: <int?>[0, 1, null],
  flags: Uint8List.fromList(<int>[RecordedGraphLayout.flagDivergent, RecordedGraphLayout.flagDivergent, 0]),
  cols: Int32List.fromList(<int>[-1, -1, 0]),
  nodeRows: Int32List.fromList(<int>[-1, -1, 0]),
  parentCounts: Int32List(3),
  elided: Uint8List(3),
  edgeChildren: Int32List(0),
  edgeParents: Int32List(0),
  edgeKinds: const <GraphEdgeKind>[],
  edgeShapes: const <GraphEdgeShape>[],
  runMembers: <List<int>>[
    <int>[1, 0],
  ],
  runStackNodes: <int?>[2],
);
