// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show Paragraph, PictureRecorder;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_edge_painter.dart';
import 'package:zanshin/src/features/graph/graph_gap_callout.dart';
import 'package:zanshin/src/features/graph/graph_gaps.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_metrics.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart' show GraphFlash, GraphGapTarget;
import 'package:zanshin/src/features/graph/graph_viewport.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/vertical_layout.dart';
import 'package:zanshin_core/zanshin_core.dart' show RouteGeometry;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../../widgetbook/graph/graph_recordings.g.dart';
import '../../../widgetbook/graph/synthetic_layout.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart' show showEntryOf;
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

typedef _Placed = ({GraphLayout layout, RouteGeometry geometry, VerticalLayout rows, GraphGaps gaps});

/// One drawPath call [_LoggingCanvas] recorded.
typedef _PathCall = ({Color color, bool blurred, int contours});

void main() {
  group('placement', () {
    for (final String name in graphRecordings.keys) {
      test('$name: every marker keeps the clearance or is the fallback', () {
        final RecordedGraphLayout layout = recording(name);
        final _Placed p = _place(layout);
        expect(_violations(p), isEmpty);
        final ({int dashed, int ends}) counts = graphGapCounts(layout);
        final List<GraphGap> gaps = p.gaps.gaps;
        expect(gaps.where((g) => !g.isStub), hasLength(counts.dashed));
        expect(gaps.where((g) => g.isStub), hasLength(counts.ends));
      });
    }

    test('the design-default recording: one marker per Indirect edge, one shared marker per hidden merge', () {
      final RecordedGraphLayout layout = recording('design-default free');
      final _Placed p = _place(layout);
      final List<GraphGap> gaps = p.gaps.gaps;
      for (var k = 0; k < layout.edgeCount; k++) {
        if (layout.kindOf(k) == GraphEdgeKind.indirect) {
          final int g = p.gaps.gapOfEdge(k)!;
          expect(gaps[g].edges, contains(k));
          expect(p.gaps.cuts[k], hasLength(1));
        } else {
          expect(p.gaps.gapOfEdge(k), isNull);
        }
      }
      expect(gaps.where((g) => g.kind == GraphGapKind.hiddenMerge), isNotEmpty);
      // The clearance witness is not vacuous: most markers come from the scan.
      final List<GraphGap> indirect = gaps.where((g) => g.kind == GraphGapKind.indirect).toList();
      expect(indirect.where((g) => !g.fallback).length, greaterThan(indirect.length ~/ 2));
      expect(gaps.where((g) => g.isStub), isNotEmpty);
    });

    test('the vertical-run index answers like a scan of every run, on a scale layout and its x/y boundaries', () {
      final RouteGeometry g = _place(syntheticLayout(3000)).geometry;
      final runs = GraphVerticalRuns(g);
      List<int> scan(double x0, double x1, double y0, double y1) => <int>[
        for (var q = 0; q < g.verticalXs.length; q++)
          if (g.verticalXs[q] >= x0 && g.verticalXs[q] <= x1 && g.verticalTops[q] <= y1 && g.verticalBottoms[q] >= y0)
            q,
      ];
      final random = math.Random(11);
      final double width = g.verticalXs.last + 10;
      final double height = g.verticalBottoms.reduce(math.max) + 10;
      var hits = 0;
      for (var i = 0; i < 2000; i++) {
        final double x0 = random.nextDouble() * width;
        final double x1 = x0 + (i.isEven ? 6 : random.nextDouble() * 600);
        final double y0 = random.nextDouble() * height;
        final double y1 = y0 + (i.isEven ? 2 : random.nextDouble() * 400);
        final List<int> expected = scan(x0, x1, y0, y1);
        hits += expected.length;
        expect(runs.overlapping(x0, x1, y0, y1).toList()..sort(), expected);
      }
      // Exactly on a run's x, top and bottom: the bounds are inclusive.
      for (var q = 0; q < g.verticalXs.length; q += 7) {
        final double x = g.verticalXs[q];
        for (final y in <double>[g.verticalTops[q], g.verticalBottoms[q]]) {
          expect(runs.overlapping(x, x, y, y), contains(q));
        }
      }
      expect(hits, greaterThan(0));
    });

    test('a scale layout: 1 000 random windows return exactly the placed gaps they meet', () {
      final RecordedGraphLayout layout = syntheticLayout(10000);
      final _Placed p = _place(layout);
      expect(p.gaps.gaps, isNotEmpty);
      expect(_place(layout).gaps.gaps.map((g) => (g.x, g.y)), p.gaps.gaps.map((g) => (g.x, g.y)));
      final random = math.Random(7);
      final double width = p.rows.metrics.planeWidth(layout.colCount);
      final double height = p.rows.contentHeight;
      for (var i = 0; i < 1000; i++) {
        final window = Rect.fromLTWH(random.nextDouble() * width, random.nextDouble() * height, 800, 600);
        expect(p.gaps.gapsIn(window), <int>[
          for (var g = 0; g < p.gaps.gaps.length; g++)
            if (p.gaps.gaps[g].box.overlaps(window)) g,
        ]);
      }
    });

    test('a straight dashed edge between adjacent rows gets its marker in the middle of the row gap', () {
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[('a', 1, 0), ('b', 0, 0)],
        edges: <(int, int)>[(0, 1)],
        indirect: <int>{0},
        parentCounts: <int>[1, 0],
      );
      final _Placed p = _place(layout);
      final GraphGap gap = p.gaps.gaps.single;
      final GraphMetrics metrics = p.rows.metrics;
      final double bottom = p.rows.top(0) + metrics.cardHeight;
      expect(gap.fallback, isFalse);
      expect(gap.vertical, isTrue);
      expect(gap.y, bottom + metrics.gapY / 2);
    });

    test('a long one-lane history of dashed edges: every marker in the middle of its row gap', () {
      // Every vertical of the lane shares one x: the run lookup must find each edge's neighbours by y, not by scan.
      const n = 3000;
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[for (var i = 0; i < n; i++) ('n$i', n - 1 - i, 0)],
        edges: <(int, int)>[for (var i = 0; i + 1 < n; i++) (i, i + 1)],
        indirect: <int>{for (var i = 0; i + 1 < n; i++) i},
        parentCounts: <int>[for (var i = 0; i + 1 < n; i++) 1, 0],
      );
      final _Placed p = _place(layout);
      expect(p.gaps.gaps, hasLength(n - 1));
      final GraphMetrics metrics = p.rows.metrics;
      for (final GraphGap gap in p.gaps.gaps) {
        expect(gap.fallback, isFalse);
        expect(gap.y, p.rows.top(gap.node) + metrics.cardHeight + metrics.gapY / 2);
      }
    });

    test('a hidden merge gets one shared marker 16–22 px under the card; several real parents never group', () {
      // a has one real parent and two Indirect edges (to b and c); d has two real parents and two Indirect edges.
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[('a', 3, 0), ('d', 3, 2), ('b', 0, 0), ('c', 0, 1)],
        edges: <(int, int)>[(0, 2), (0, 3), (1, 2), (1, 3)],
        indirect: <int>{0, 1, 2, 3},
        parentCounts: <int>[1, 2, 0, 0],
      );
      final _Placed p = _place(layout);
      final List<GraphGap> gaps = p.gaps.gaps;
      final Matcher twoItems = hasLength(2);
      final List<GraphGap> merges = gaps.where((g) => g.kind == GraphGapKind.hiddenMerge).toList();
      expect(merges, hasLength(1));
      expect(merges.single.node, 0);
      expect(merges.single.edges, twoItems);
      final double under = merges.single.y - (p.rows.top(0) + p.rows.metrics.cardHeight);
      expect(under, inInclusiveRange(16, 22));
      expect(gaps.where((g) => g.node == 1), twoItems);
      expect(graphGapCounts(layout).dashed, 3);
    });

    test('with no room anywhere the marker is the middle of the longest free run', () {
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[('a', 1, 0), ('b', 0, 0)],
        edges: <(int, int)>[(0, 1)],
        indirect: <int>{0},
        parentCounts: <int>[1, 0],
      );
      // A clearance of 22 needs more than the 48 px row gap holds; 12 px stay free between the cards' margins.
      final _Placed p = _place(layout, clearance: 22);
      final GraphGap gap = p.gaps.gaps.single;
      expect(gap.fallback, isTrue);
      final GraphMetrics metrics = p.rows.metrics;
      final double bottom = p.rows.top(0) + metrics.cardHeight;
      expect(gap.y, closeTo(bottom + metrics.gapY / 2, .001));
    });
  });

  group('stubs', () {
    RecordedGraphLayout stubbed({required bool parentEdge}) {
      final RecordedGraphLayout base = handLayout(
        <(String, int, int)>[('a', 1, 0), ('b', 0, 0)],
        edges: parentEdge ? <(int, int)>[(0, 1)] : const <(int, int)>[],
        parentCounts: <int>[if (parentEdge) 2 else 1, 0],
      );
      return _withMissing(base, <int>[1, 0]);
    }

    test('a stub\'s hidden parents leave out a divergent parent shown under its commit id', () async {
      // C's parents: the divergent change dv, shown as the card keyed `cdv1`, and a hidden one.
      final GraphLayout layout = handLayout(
        const <(String, int, int)>[('kc', 1, 0), ('cdv1', 0, 0)],
        edges: const <(int, int)>[(0, 1)],
        changeIds: const <String>['kc', 'dv'],
        commitIds: const <String>['ckc', 'cdv1'],
        parentCounts: const <int>[2, 0],
      );
      final List<ZsChangeId> hidden = await graphGapHiddenParents(
        layout,
        const GraphGap(kind: GraphGapKind.missing, node: 0, edges: <int>[], x: 0, y: 0),
        (commitId) async => showEntryOf(
          commitId,
          <(String, String)>[('dv', 'cdv1'), ('hidden0123456789', 'chidden0123456789')],
          looks: <(int, int?)>[(1, 0), (3, 2)],
        ),
      );
      expect(hidden, const <ZsChangeId>[ZsChangeId('hidden0123456789', prefix: 3, offset: 2)]);
    });

    test('a node without a parent edge gets its stub centred, the glyph 16 px under the card, the label right', () {
      final _Placed p = _place(stubbed(parentEdge: false));
      final GraphGap stub = p.gaps.gaps.single;
      final GraphMetrics metrics = p.rows.metrics;
      final double left = metrics.x(0);
      expect(stub.x, left + metrics.cardWidth / 2);
      expect(stub.top, p.rows.top(0) + metrics.cardHeight);
      expect(stub.y - stub.top, 16);
      expect(stub.label, GraphGapLabel.right);
    });

    test('a stub label goes right where free, else left, else it is left out', () {
      // Three Missing edges, no parent edge: centre, +0.28·W, −0.28·W. The centre's both label boxes meet a
      // neighbour stub, the −0.28 one's right box meets the centre.
      final RecordedGraphLayout base = handLayout(<(String, int, int)>[('a', 1, 0), ('b', 0, 0)]);
      final _Placed p = _place(_withMissing(base, <int>[3, 0]));
      final GraphMetrics metrics = p.rows.metrics;
      final double cx = metrics.x(0) + metrics.cardWidth / 2;
      final labels = <int, GraphGapLabel?>{
        for (final GraphGap g in p.gaps.gaps) ((g.x - cx) / metrics.cardWidth * 100).round(): g.label,
      };
      expect(labels, <int, GraphGapLabel?>{0: null, 28: GraphGapLabel.right, -28: GraphGapLabel.left});
    });

    test('beside a parent edge the stub takes the first slot 14 px from every entry port', () {
      final _Placed p = _place(stubbed(parentEdge: true));
      final GraphGap stub = p.gaps.gaps.single;
      final Int32List portStarts = p.geometry.portStarts;
      final ports = <double>[for (int q = portStarts.first; q < portStarts[1]; q++) p.geometry.portXs[q]];
      expect(ports, isNotEmpty);
      for (final port in ports) {
        expect((stub.x - port).abs(), greaterThanOrEqualTo(14));
      }
      final GraphMetrics metrics = p.rows.metrics;
      final double cx = metrics.x(0) + metrics.cardWidth / 2;
      expect(stub.x, cx + .28 * metrics.cardWidth);
    });

    test('a layout whose lowest row holds a stubbed node gets bottomExtra 44', () {
      expect(graphGapsBottomExtraOf(stubbed(parentEdge: false)), 0);
      final RecordedGraphLayout low = _withMissing(
        handLayout(<(String, int, int)>[('a', 1, 0), ('b', 0, 0)], edges: <(int, int)>[(0, 1)]),
        <int>[0, 1],
      );
      expect(graphGapsBottomExtraOf(low), graphGapsBottomExtra);
    });
  });

  group('painting', () {
    test('every Indirect edge carries its `//` and cut, every Missing edge a stub with "~ elided"', () {
      final RecordedGraphLayout layout = recording('design-default free');
      final _Placed p = _place(layout);
      final edges = GraphEdgePainter(
        layout: layout,
        geometry: p.geometry,
        theme: GraphTheme.night,
        gapCuts: p.gaps.cuts,
      );
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      const all = Rect.fromLTWH(0, 0, 100000, 100000);
      final log = <String>[];
      p.gaps.paint(_LoggingCanvas(canvas, log), Offset.zero, all, edges: edges, label: '~ elided');
      recorder.endRecording().dispose();
      final int markers = p.gaps.gaps.length;
      expect(log.where((l) => l == 'line'), hasLength(2 * markers));
      // The cut: each marked edge's stroke breaks around the marker.
      for (final MapEntry<int, List<GraphEdgeCut>> cut in p.gaps.cuts.entries) {
        final Path with_ = edges.strokePath(cut.key, all);
        final Path without = GraphEdgePainter(
          layout: layout,
          geometry: p.geometry,
          theme: GraphTheme.night,
        ).strokePath(cut.key, all);
        final double length = with_.computeMetrics().fold(0, (s, m) => s + m.length);
        final double full = without.computeMetrics().fold(0, (s, m) => s + m.length);
        expect(length, lessThan(full));
      }
    });

    test('states: hover paints --text, @\'s lineage --co, the focus path dims to .28', () {
      // c (@) --dashed--> a.
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[('c', 1, 0), ('a', 0, 0), ('o', 1, 1)],
        edges: <(int, int)>[(0, 1)],
        indirect: <int>{0},
        parentCounts: <int>[1, 0, 0],
        workingCopy: 0,
      );
      final _Placed p = _place(layout);
      final GraphTheme theme = GraphTheme.night;
      final edges = GraphEdgePainter(layout: layout, geometry: p.geometry, theme: theme, gapCuts: p.gaps.cuts);
      Color cutColor({GraphEdgeHighlight highlight = const GraphEdgeHighlight(lineage: false), int? hovered}) {
        final log = <String>[];
        final colors = <Color>[];
        final recorder = PictureRecorder();
        p.gaps.paint(
          _LoggingCanvas(Canvas(recorder), log, colors),
          Offset.zero,
          const Rect.fromLTWH(0, 0, 4000, 4000),
          edges: edges,
          label: '~ elided',
          highlight: highlight,
          hovered: hovered,
        );
        recorder.endRecording().dispose();
        return colors.first;
      }

      expect(cutColor(), isSameColorAs(theme.gapCut));
      expect(cutColor(hovered: 0), isSameColorAs(theme.gapCutHover));
      expect(cutColor(highlight: const GraphEdgeHighlight()), isSameColorAs(theme.lineage));
      final Color dimmed = cutColor(
        highlight: GraphEdgeHighlight(lineage: false, focus: Uint8List.fromList(<int>[0, 0, 1]), dim: 1),
      );
      expect(dimmed.a, closeTo(theme.gapCut.a * .28, 1e-6));
    });

    test('stubs: the dashed lead plain, hovered, in the lineage and dimmed; "~ elided" right or left of the glyph', () {
      // Three Missing edges on @: centre (no label), +0.28·W (label right), −0.28·W (label left).
      final RecordedGraphLayout base = handLayout(<(String, int, int)>[('a', 1, 0), ('b', 0, 0)], workingCopy: 0);
      final _Placed p = _place(_withMissing(base, <int>[3, 0]));
      final List<GraphGap> stubs = p.gaps.gaps;
      expect(stubs.map((g) => g.label), <GraphGapLabel?>[null, GraphGapLabel.right, GraphGapLabel.left]);
      final GraphTheme theme = GraphTheme.night;
      final edges = GraphEdgePainter(layout: p.layout, geometry: p.geometry, theme: theme);
      const origin = Offset(13, 7);
      _LoggingCanvas paint({GraphEdgeHighlight highlight = const GraphEdgeHighlight(lineage: false), int? hovered}) {
        final recorder = PictureRecorder();
        final canvas = _LoggingCanvas(Canvas(recorder), <String>[]);
        p.gaps.paint(
          canvas,
          origin,
          const Rect.fromLTWH(0, 0, 4000, 4000),
          edges: edges,
          label: '~ elided',
          highlight: highlight,
          hovered: hovered,
        );
        recorder.endRecording().dispose();
        return canvas;
      }

      final _LoggingCanvas plain = paint();
      expect(plain.paths.map((l) => l.color), <Matcher>[for (final _ in stubs) isSameColorAs(theme.edge)]);
      expect(plain.paths.map((l) => l.blurred), everyElement(isFalse));
      // The lead's dashes over its 16 − 4 px span, one every dashPeriod.
      expect(plain.paths.map((l) => l.contours), everyElement(((16 - 4) / GraphEdgePainter.dashPeriod).ceil()));
      expect(plain.paragraphs, hasLength(2));
      final [Rect right, Rect left] = plain.paragraphs;
      expect(right.left, closeTo(origin.dx + stubs[1].labelBox!.left, 1e-6));
      expect(right.center.dy, closeTo(origin.dy + stubs[1].y, 1e-6));
      expect(left.right, closeTo(origin.dx + stubs[2].labelBox!.right, 1e-6));
      expect(left.center.dy, closeTo(origin.dy + stubs[2].y, 1e-6));
      expect(paint(hovered: 1).paths.map((l) => l.color), <Matcher>[
        isSameColorAs(theme.edge),
        isSameColorAs(theme.edgeHover),
        isSameColorAs(theme.edge),
      ]);
      expect(paint(highlight: const GraphEdgeHighlight()).paths, <Matcher>[
        for (final _ in stubs) ...<Matcher>[
          _lead(theme.lineageGlow, blurred: true),
          _lead(theme.lineage, blurred: false),
        ],
      ]);
      final dimming = GraphEdgeHighlight(lineage: false, focus: Uint8List.fromList(<int>[0, 1]), dim: 1);
      final _LoggingCanvas dimmed = paint(highlight: dimming);
      expect(dimmed.paths.map((l) => l.color.a), <Matcher>[for (final _ in stubs) closeTo(theme.edge.a * .28, 1e-6)]);
      // A node in the focus set hovers its stubs; the hovered stub is exempt from dimming.
      final focused = GraphEdgeHighlight(lineage: false, focus: Uint8List.fromList(<int>[1, 0]), dim: 1);
      expect(paint(highlight: focused).paths.map((l) => l.color), <Matcher>[
        for (final _ in stubs) isSameColorAs(theme.edgeHover),
      ]);
      final Matcher dimEdge = isSameColorAs(theme.edge.withValues(alpha: theme.edge.a * .28));
      expect(paint(highlight: dimming, hovered: 1).paths.map((l) => l.color), <Matcher>[
        dimEdge,
        isSameColorAs(theme.edgeHover),
        dimEdge,
      ]);
    });
  });

  group('graphGapCalloutPosition', () {
    const area = Rect.fromLTWH(100, 50, 800, 600);
    const size = Size(320, 200);
    test('18 px right of the point and 22 px above it', () {
      expect(graphGapCalloutPosition(const Offset(300, 300), size, area), const Offset(318, 278));
    });
    test('flipped left of the point near the right edge', () {
      expect(graphGapCalloutPosition(const Offset(700, 300), size, area), const Offset(700 - 18 - 320, 278));
    });
    test('shifted inside the area at the left, top and bottom edges', () {
      // Flipped near the right edge of a narrow area, it would leave on the left: clamped to the left edge.
      expect(
        graphGapCalloutPosition(const Offset(300, 300), size, const Rect.fromLTWH(100, 50, 400, 600)).dx,
        100,
      );
      expect(graphGapCalloutPosition(const Offset(300, 60), size, area).dy, 50, reason: 'top');
      expect(graphGapCalloutPosition(const Offset(300, 640), size, area).dy, 650 - 200, reason: 'bottom');
    });
  });

  group('the canvas (callout, pans, flash)', () {
    setUpIconRegistry();

    // c (row 31) --dashed over the empty row 30--> a (row 29) → r28 … r0, all in column 0; s (row 31, column 2) has
    // a Missing parent and no parent edge.
    RecordedGraphLayout tall() => _withMissing(
      handLayout(
        <(String, int, int)>[
          ('c', 31, 0),
          ('s', 31, 2),
          ('a', 29, 0),
          for (var row = 28; row >= 0; row--) ('r$row', row, 0),
        ],
        edges: <(int, int)>[(0, 2), for (var i = 2; i < 31; i++) (i, i + 1)],
        indirect: <int>{0},
        parentCounts: <int>[1, 1, for (var i = 2; i < 32; i++) 1],
        commitIds: <String>['c', 's', 'a', for (var row = 28; row >= 0; row--) 'r$row'],
      ),
      <int>[0, 1, for (var i = 2; i < 32; i++) 0],
    );

    late GraphCardController cards;
    late List<GraphGapTarget> shown;

    Widget canvasOf(
      GraphLayout layout, {
      ValueListenable<GraphFlash?>? flash,
      ZsAppearance appearance = const ZsAppearance(),
      GraphShowChange? showChange,
    }) => shellHost(
      GraphCanvas(
        layout: layout,
        cards: cards,
        flash: flash,
        onShowGap: shown.add,
        showChange:
            showChange ??
            (commitId) async => showEntryOf(commitId, <(String, String)>[('hidden0123456789', 'chidden0123456789')]),
      ),
      appearance: appearance,
    );

    Future<_Placed> pump(
      WidgetTester tester, {
      GraphLayout? layout,
      ValueListenable<GraphFlash?>? flash,
      ZsAppearance appearance = const ZsAppearance(),
      GraphShowChange? showChange,
    }) async {
      useShellWindow(tester, const Size(800, 600));
      final GraphLayout shownLayout = layout ?? tall();
      cards = GraphCardController(now: 0);
      addTearDown(cards.dispose);
      shown = <GraphGapTarget>[];
      await tester.pumpWidget(canvasOf(shownLayout, flash: flash, appearance: appearance, showChange: showChange));
      await tester.pump();
      return _place(shownLayout);
    }

    /// Rests the mouse on [at] until the callout opens.
    Future<void> openAt(WidgetTester tester, TestGesture mouse, Offset at) async {
      await mouse.moveTo(at);
      await tester.pump(const Duration(milliseconds: 390));
      await tester.pump();
      expect(find.byType(GraphGapCallout), findsOneWidget);
    }

    const away = Offset(790, 590);

    Future<TestGesture> mouseAt(WidgetTester tester, Offset at) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: at);
      addTearDown(mouse.removePointer);
      await tester.pump();
      return mouse;
    }

    testWidgets('a band, a marker and a stub open their callout after 380 ms of rest; a quick crossing opens none', (
      tester,
    ) async {
      final _Placed p = await pump(tester);
      final List<GraphGap> gaps = p.gaps.gaps;
      final GraphGap marker = gaps.firstWhere((g) => !g.isStub);
      final GraphGap stub = gaps.firstWhere((g) => g.isStub);
      final Finder callout = find.byType(GraphGapCallout);
      final double cardBottom = p.rows.top(0) + p.rows.metrics.cardHeight;
      // The band: the dashed run far below the marker.
      final band = Offset(marker.x + 3, cardBottom + 100);
      final TestGesture mouse = await mouseAt(tester, const Offset(790, 590));
      var builds = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is GraphCard) {
          builds++;
        }
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);

      for (final at in <Offset>[band, marker.point]) {
        await mouse.moveTo(at);
        await tester.pump(const Duration(milliseconds: 370));
        expect(callout, findsNothing, reason: 'not yet');
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.text('Commits hidden between these changes'), findsOneWidget);
        expect(tester.widget<ZsMenuMaterial>(find.byType(ZsMenuMaterial)).arrow, isFalse);
        // Onto the callout: it stays open.
        await mouse.moveTo(tester.getCenter(callout));
        await tester.pump(const Duration(milliseconds: 400));
        expect(callout, findsOneWidget, reason: 'held while hovered');
        await mouse.moveTo(const Offset(790, 590));
        await tester.pump(const Duration(milliseconds: 170));
        expect(callout, findsOneWidget, reason: 'closes 180 ms after leaving');
        await tester.pump(const Duration(milliseconds: 20));
        expect(callout, findsNothing);
      }
      expect(builds, 0, reason: 'a hover builds no card');

      // A quick crossing.
      await mouse.moveTo(band);
      await tester.pump(const Duration(milliseconds: 100));
      await mouse.moveTo(const Offset(790, 590));
      await tester.pump(const Duration(milliseconds: 600));
      expect(callout, findsNothing);

      // The stub, near the right edge: flipped left of it, its hidden parent read by one show.
      await mouse.moveTo(stub.point);
      await tester.pump(const Duration(milliseconds: 390));
      await tester.pump();
      expect(find.text('History continues outside this revset'), findsOneWidget);
      expect(find.text('parent, not in revset'), findsOneWidget);
      expect(find.text('hidden01'), findsOneWidget, reason: 'max(8) characters, no bold prefix');
      expect(tester.getRect(callout).right, lessThanOrEqualTo(stub.x - 18 + 1e-6));
      await tester.tap(find.text('Show in all()'));
      expect(shown.single.child, 's');
      expect(shown.single.commitId, 's');
      expect(shown.single.missing, isTrue);
      await mouse.moveTo(const Offset(790, 590));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a press on a band still pans', (tester) async {
      final _Placed p = await pump(tester);
      final GraphGap marker = p.gaps.gaps.firstWhere((g) => !g.isStub);
      final double cardBottom = p.rows.top(0) + p.rows.metrics.cardHeight;
      final band = Offset(marker.x + 3, cardBottom + 100);
      final RenderGraphViewport render = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      final double before = render.verticalOffset.pixels;
      expect(before, 0);
      await tester.dragFrom(band, const Offset(0, -120), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      final double panned = render.verticalOffset.pixels;
      expect(panned, greaterThan(50));
    });

    testWidgets('the canvas plane reserves bottomExtra under a stubbed node on the lowest row', (tester) async {
      RecordedGraphLayout two(int missing) => _withMissing(
        handLayout(<(String, int, int)>[('a', 1, 0), ('b', 0, 0)], edges: <(int, int)>[(0, 1)]),
        <int>[0, missing],
      );
      double height() => tester.allRenderObjects.whereType<RenderGraphViewport>().single.contentSize.height;

      await pump(tester, layout: two(0));
      final double plain = height();
      await pump(tester, layout: two(1));
      expect(height(), plain + graphGapsBottomExtra);
    });

    group("a stub's callout finds a parent by its commit id", () {
      // s's Missing parent is a hidden commit `cp0` of the change p, whose other commit `cp1` is shown. With one
      // parent, p's card is keyed by its change id, as jj keys a card that is not divergent; with both commits as
      // parents p is divergent, and jj keys its card by the commit id.
      const p = 'pchangeid0123';
      RecordedGraphLayout stubOverP({required bool parentEdge}) => _withMissing(
        handLayout(
          <(String, int, int)>[('ks', 1, 0), (parentEdge ? 'cp1' : p, 0, 0)],
          edges: parentEdge ? const <(int, int)>[(0, 1)] : const <(int, int)>[],
          parentCounts: <int>[if (parentEdge) 2 else 1, 0],
          changeIds: const <String>['schangeid0123', p],
          commitIds: const <String>['cs1', 'cp1'],
        ),
        const <int>[1, 0],
      );

      /// Opens [layout]'s stub callout with [parents] as `show`'s answer and returns its hidden-parent rows.
      Future<List<String>> rowsOf(WidgetTester tester, GraphLayout layout, List<(String, String)> parents) async {
        final reads = <String>[];
        final _Placed placed = await pump(
          tester,
          layout: layout,
          showChange: (commitId) async {
            reads.add(commitId);
            return showEntryOf(commitId, parents);
          },
        );
        final TestGesture mouse = await mouseAt(tester, away);
        await openAt(tester, mouse, placed.gaps.gaps.firstWhere((g) => g.isStub).point);
        await tester.pump();
        expect(reads, <String>['cs1']);
        final Finder callout = find.byType(GraphGapCallout);
        final int rows = find.descendant(of: callout, matching: find.text('parent, not in revset')).evaluate().length;
        final ids = <String>[
          for (final Element row in find.descendant(of: callout, matching: find.text('pchangei')).evaluate())
            (row.widget as Text).textSpan!.toPlainText(),
        ];
        expect(ids, hasLength(rows), reason: 'one id per row');
        await mouse.moveTo(away);
        await tester.pump(const Duration(seconds: 1));
        return ids;
      }

      testWidgets('a hidden parent whose change is shown elsewhere is listed by its change id', (tester) async {
        expect(
          await rowsOf(tester, stubOverP(parentEdge: false), const <(String, String)>[(p, 'cp0')]),
          <String>['pchangei'],
        );
      });

      testWidgets('of two parents from one change, the shown one is left out and the hidden one listed', (
        tester,
      ) async {
        expect(
          await rowsOf(tester, stubOverP(parentEdge: true), const <(String, String)>[(p, 'cp1'), (p, 'cp0')]),
          <String>['pchangei'],
        );
      });
    });

    testWidgets("a marker's Show in all() names the dashed edge's parent as its target", (tester) async {
      final _Placed p = await pump(tester);
      final TestGesture mouse = await mouseAt(tester, away);
      await openAt(tester, mouse, p.gaps.gaps.firstWhere((g) => !g.isStub).point);
      await tester.tap(find.text('Show in all()'));
      expect(shown.single.child, 'c');
      expect(shown.single.commitId, 'c');
      expect(shown.single.targets, <String>['a']);
      expect(shown.single.missing, isFalse);
      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
      "a gap between collapsed stacks shows in all() by member keys: the child's oldest, the target's newest",
      (
        tester,
      ) async {
        // The stack of m0 (oldest) and m1 at row 2 --dashed--> the stack of a0 (oldest) and a1 at row 0.
        final layout = RecordedGraphLayout(
          mode: GraphMode.compact,
          unit: 1,
          rows: 3,
          colCount: 1,
          keys: <String>['m1', 'm0', 'a1', 'a0', graphStackKey('m0'), graphStackKey('a0')],
          cols: Int32List.fromList(<int>[-1, -1, -1, -1, 0, 0]),
          nodeRows: Int32List.fromList(<int>[-1, -1, -1, -1, 2, 0]),
          parentCounts: Int32List.fromList(<int>[1, 1, 1, 0, 1, 0]),
          elided: Uint8List(6),
          commitIds: const <String>['cm1', 'cm0', 'ca1', 'ca0', 'cs', 'csa'],
          edgeChildren: Int32List.fromList(<int>[4]),
          edgeParents: Int32List.fromList(<int>[5]),
          edgeKinds: const <GraphEdgeKind>[GraphEdgeKind.indirect],
          edgeShapes: const <GraphEdgeShape>[GraphEdgeShape.straight],
          runMembers: <List<int>>[
            <int>[1, 0],
            <int>[3, 2],
          ],
          runStackNodes: <int?>[4, 5],
        );
        final _Placed p = await pump(tester, layout: layout);
        final TestGesture mouse = await mouseAt(tester, away);
        await openAt(tester, mouse, p.gaps.gaps.single.point);
        await tester.tap(find.text('Show in all()'));
        expect(shown.single.child, 'm0');
        expect(shown.single.commitId, 'cm0');
        expect(shown.single.targets, <String>['a1']);
        await mouse.moveTo(away);
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets('an open callout closes on a pan, a new layout and a card menu', (tester) async {
      final _Placed p = await pump(tester);
      final Offset marker = p.gaps.gaps.firstWhere((g) => !g.isStub).point;
      final TestGesture mouse = await mouseAt(tester, away);
      final Finder callout = find.byType(GraphGapCallout);

      await openAt(tester, mouse, marker);
      // On the empty canvas, clear of the callout.
      expect(tester.getRect(callout).contains(const Offset(700, 560)), isFalse);
      await tester.dragFrom(const Offset(700, 560), const Offset(0, -120), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(callout, findsNothing, reason: 'a pan');
      await tester.pumpAndSettle();

      await mouse.moveTo(away);
      await tester.pumpWidget(canvasOf(tall()));
      await tester.pump(const Duration(seconds: 1));
      final Iterable<RenderGraphViewport> viewportsAfterPan = tester.allRenderObjects.whereType<RenderGraphViewport>();
      final RenderGraphViewport render = viewportsAfterPan.single;
      final Offset scrolled = marker - Offset(render.horizontalOffset.pixels, render.verticalOffset.pixels);
      await openAt(tester, mouse, scrolled);
      await tester.pumpWidget(canvasOf(tall()));
      expect(callout, findsNothing, reason: 'a new layout');

      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
      final Iterable<RenderGraphViewport> viewportsAfterLayout = tester.allRenderObjects
          .whereType<RenderGraphViewport>();
      final RenderGraphViewport now = viewportsAfterLayout.single;
      await openAt(tester, mouse, marker - Offset(now.horizontalOffset.pixels, now.verticalOffset.pixels));
      cards.menuOpen.value = 'r0';
      await tester.pump();
      expect(callout, findsNothing, reason: 'a card menu');
      cards.menuOpen.value = null;
      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets("a stub's callout reads jj show once per open, keeps that read while open and drops it on close", (
      tester,
    ) async {
      final firstReads = <String>[];
      final _Placed p = await pump(
        tester,
        showChange: (commitId) async {
          firstReads.add(commitId);
          return showEntryOf(commitId, <(String, String)>[('hidden0123456789', 'chidden0123456789')]);
        },
      );
      final List<GraphGap> gaps = p.gaps.gaps;
      final GraphGap stub = gaps.firstWhere((g) => g.isStub);
      final GraphGap marker = gaps.firstWhere((g) => !g.isStub);
      final Finder callout = find.byType(GraphGapCallout);
      Future<List<ZsChangeId>>? hiddenShown() => tester.widget<GraphGapCallout>(callout).hidden;
      final TestGesture mouse = await mouseAt(tester, away);

      await mouse.moveTo(stub.point);
      await tester.pump(const Duration(milliseconds: 370));
      expect(firstReads, isEmpty, reason: 'nothing is read before the callout opens');
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(firstReads, <String>['s']);
      final Future<List<ZsChangeId>>? hidden = hiddenShown();
      expect(hidden, isNotNull);

      // Another show function while open: the callout keeps its read, nothing is read again.
      final secondReads = <String>[];
      await tester.pumpWidget(
        canvasOf(
          p.layout,
          showChange: (commitId) async {
            secondReads.add(commitId);
            return showEntryOf(commitId, <(String, String)>[('other0123456789', 'cother0123456789')]);
          },
        ),
      );
      await tester.pump();
      expect(hiddenShown(), same(hidden));
      expect(find.text('hidden01'), findsOneWidget);
      expect(firstReads, <String>['s']);
      expect(secondReads, isEmpty);

      // Closed, then opened again: a new read with the current show function.
      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
      expect(callout, findsNothing);
      await openAt(tester, mouse, stub.point);
      expect(secondReads, <String>['s']);
      expect(firstReads, <String>['s']);
      expect(hiddenShown(), isNot(same(hidden)));
      await tester.pump();
      expect(find.text('other012'), findsOneWidget);

      // A marker's callout reads nothing.
      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
      await openAt(tester, mouse, marker.point);
      expect(hiddenShown(), isNull);
      expect(secondReads, <String>['s']);
      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('while a new layout is still being routed, a hover finds no gap of the old one', (tester) async {
      final _Placed p = await pump(tester);
      final Offset marker = p.gaps.gaps.firstWhere((g) => !g.isStub).point;
      final TestGesture mouse = await mouseAt(tester, away);
      // Above routeSyncNodeLimit: the route runs on another isolate and has not completed in fake time.
      await tester.pumpWidget(canvasOf(syntheticLayout(25000)));
      await mouse.moveTo(marker);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.byType(GraphGapCallout), findsNothing);
      expect(tester.takeException(), isNull);
      await mouse.moveTo(away);
      await tester.pump(const Duration(seconds: 1));
    });

    for (final reduce in <bool>[false, true]) {
      testWidgets('the flash: 2 px + 6 px rings, held for 35 % of 2.4 s, then fading (reduce motion $reduce)', (
        tester,
      ) async {
        final flash = ValueNotifier<GraphFlash?>(null);
        addTearDown(flash.dispose);
        await pump(
          tester,
          flash: flash,
          appearance: ZsAppearance(reduceMotion: reduce),
        );
        flash.value = const GraphFlash(<String>{'c', 'a'}, 1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        List<RRect> rings() {
          final found = <RRect>[];
          expect(
            tester.allRenderObjects.whereType<RenderGraphViewport>().single,
            paints..everything((method, args) {
              if (method == #drawDRRect) {
                found.add(args.first as RRect);
              }
              return true;
            }),
          );
          return found;
        }

        final List<RRect> held = rings();
        expect(held.map((r) => (r.width - 240) / 2), <double>[6, 2, 6, 2], reason: 'held: two cards, two rings');
        await tester.pump(const Duration(milliseconds: 1400));
        final List<RRect> fading = rings();
        final spreads = <double>[for (final RRect r in fading) (r.width - 240) / 2];
        expect(spreads, hasLength(4));
        if (reduce) {
          expect(spreads, <double>[6, 2, 6, 2], reason: 'a fixed size under reduce motion');
        } else {
          expect(spreads.first, lessThan(6));
        }
        await tester.pumpAndSettle();
        expect(rings(), isEmpty);
      });
    }
  });
}

_Placed _place(GraphLayout layout, {GraphMetrics? metrics, double clearance = 12}) {
  final GraphMetrics m = metrics ?? GraphMetrics();
  final rows = UniformRows(layout, m, bottomExtra: graphGapsBottomExtraOf(layout));
  final geometry = RouteGeometry.compute(graphRouteClasses(layout), m.routeMetrics);
  return (
    layout: layout,
    geometry: geometry,
    rows: rows,
    gaps: GraphGaps.compute(layout: layout, geometry: geometry, rows: rows, clearance: clearance),
  );
}

/// [edge]'s polyline points without repeats.
List<Offset> _polyline(RouteGeometry g, int edge) {
  final out = <Offset>[];
  for (int q = g.pointStarts[edge]; q < g.pointStarts[edge + 1]; q++) {
    final p = Offset(g.points[2 * q], g.points[2 * q + 1]);
    if (out.isEmpty || out.last != p) {
      out.add(p);
    }
  }
  return out;
}

/// Checks every scanned marker's clearance by brute force (independent of the placement's indexes): its centre keeps
/// clearance + 4 (the cut's half length) of line to every card on its run, every bend, every crossing or junction of
/// another edge, and every earlier mark within the clearance across; and no other edge shares its run there.
List<String> _violations(_Placed p) {
  final GraphLayout layout = p.layout;
  final RouteGeometry g = p.geometry;
  final out = <String>[];
  final List<GraphGap> gaps = p.gaps.gaps;
  final lines = <List<Offset>>[for (var k = 0; k < layout.edgeCount; k++) _polyline(g, k)];
  for (var i = 0; i < gaps.length; i++) {
    final GraphGap gap = gaps[i];
    if (gap.isStub || gap.kind == GraphGapKind.hiddenMerge || gap.fallback) {
      continue;
    }
    final int edge = gap.edges.single;
    final int seg = _segmentOf(lines[edge], gap.point);
    if (seg < 0) {
      out.add('gap $i is off its edge');
      continue;
    }
    _GapCheck(p, lines: lines, i: i, edge: edge, seg: seg, out: out).run();
  }
  return out;
}

/// The last segment of [line] that holds [at], or -1.
int _segmentOf(List<Offset> line, Offset at) {
  var seg = -1;
  for (var s = 0; s + 1 < line.length; s++) {
    final Rect r = Rect.fromPoints(line[s], line[s + 1]).inflate(.01);
    if (r.contains(at)) {
      seg = s;
    }
  }
  return seg;
}

/// The checks of one scanned marker, gap [_i] on segment [_a]–[_b] of [_edge]: each adds its violations to [_out].
class _GapCheck {
  _GapCheck(
    this._p, {
    required this._lines,
    required this._i,
    required this._edge,
    required int seg,
    required this._out,
  }) : _clearance = _p.gaps.clearance,
       _at = _p.gaps.gaps[_i].point,
       _a = _lines[_edge][seg],
       _b = _lines[_edge][seg + 1],
       _horizontal = _lines[_edge][seg].dy == _lines[_edge][seg + 1].dy;

  final _Placed _p;
  final List<List<Offset>> _lines;
  final int _i;
  final int _edge;
  final List<String> _out;
  final double _clearance;
  final Offset _at;
  final Offset _a;
  final Offset _b;
  final bool _horizontal;

  /// Runs the checks: the segment's ends, the cards, the other edges, then the earlier marks.
  void run() {
    final double c = _clearance;
    if (_along(_a) < c + 4 || _along(_b) < c + 4) {
      _out.add('gap $_i sits ${math.min(_along(_a), _along(_b))} from its segment end');
    }
    for (var n = 0; n < _p.layout.nodeCount; n++) {
      _checkCard(n);
    }
    for (var k = 0; k < _p.layout.edgeCount; k++) {
      if (k == _edge) {
        continue;
      }
      final List<Offset> other = _lines[k];
      for (var s = 0; s + 1 < other.length; s++) {
        _checkRun(k, from: other[s], to: other[s + 1]);
      }
    }
    for (var j = 0; j < _i; j++) {
      final Offset q = _p.gaps.gaps[j].point;
      final double toMark = _along(q);
      if (_across(q) <= c && toMark < 3) {
        _out.add('gap $_i sits $toMark from mark $j');
      }
    }
  }

  /// The distance of [q] from the marker across its run.
  double _across(Offset q) => _horizontal ? (q.dy - _at.dy).abs() : (q.dx - _at.dx).abs();

  /// The distance of [q] from the marker along its run.
  double _along(Offset q) => _horizontal ? (q.dx - _at.dx).abs() : (q.dy - _at.dy).abs();

  /// Card [n] keeps clearance + 4 of line to the marker when it lies on the marker's run.
  void _checkCard(int n) {
    final GraphLayout layout = _p.layout;
    if (layout.rowOf(n) < 0) {
      return;
    }
    final GraphMetrics metrics = _p.rows.metrics;
    final card = Rect.fromLTWH(metrics.x(layout.colOf(n)), _p.rows.top(n), metrics.cardWidth, metrics.cardHeight);
    final lane = _horizontal
        ? Rect.fromLTRB(card.left, _at.dy - 6, card.right, _at.dy + 6)
        : Rect.fromLTRB(_at.dx - 6, card.top, _at.dx + 6, card.bottom);
    if (!card.overlaps(lane)) {
      return;
    }
    final double gapToCard = _horizontal
        ? math.max(card.left - _at.dx, _at.dx - card.right)
        : math.max(card.top - _at.dy, _at.dy - card.bottom);
    if (gapToCard < _clearance + 4) {
      _out.add('gap $_i sits $gapToCard from card $n');
    }
  }

  /// A crossing or a T junction of edge [k]'s run [from]–[to] on the marker's run keeps clearance + 4 to the marker.
  void _checkCrossing(int k, {required Offset from, required Offset to}) {
    final x = _horizontal ? Offset(from.dx, _at.dy) : Offset(_at.dx, from.dy);
    final Rect run = Rect.fromPoints(from, to).inflate(1);
    final Rect mine = Rect.fromPoints(_a, _b).inflate(1);
    final double toCrossing = _along(x);
    if (run.contains(x) && mine.contains(x) && toCrossing < _clearance + 4) {
      _out.add('gap $_i sits $toCrossing from a crossing with edge $k');
    }
  }

  /// Edge [k]'s run [from]–[to] crosses the marker's run at a distance, or does not share it at the marker.
  void _checkRun(int k, {required Offset from, required Offset to}) {
    final oh = from.dy == to.dy;
    if (oh != _horizontal) {
      _checkCrossing(k, from: from, to: to);
    } else if (_across(from) <= 3) {
      _checkShared(k, from: from, to: to);
    }
  }

  /// Edge [k]'s run [from]–[to], parallel and next to the marker's run, does not reach the marker.
  void _checkShared(int k, {required Offset from, required Offset to}) {
    final double lo = _horizontal ? math.min(from.dx, to.dx) : math.min(from.dy, to.dy);
    final double hi = _horizontal ? math.max(from.dx, to.dx) : math.max(from.dy, to.dy);
    final double pos = _horizontal ? _at.dx : _at.dy;
    if (pos >= lo - 5 && pos <= hi + 5) {
      _out.add('gap $_i sits on a run shared with edge $k');
    }
  }
}

/// [base] with [missing] Missing parents per node.
RecordedGraphLayout _withMissing(RecordedGraphLayout base, List<int> missing) => RecordedGraphLayout(
  mode: base.mode,
  unit: base.unit,
  rows: base.rows,
  colCount: base.colCount,
  keys: <String>[for (var i = 0; i < base.nodeCount; i++) base.keyOf(i)],
  cols: Int32List.fromList(<int>[for (var i = 0; i < base.nodeCount; i++) base.colOf(i)]),
  nodeRows: Int32List.fromList(<int>[for (var i = 0; i < base.nodeCount; i++) base.rowOf(i)]),
  parentCounts: Int32List.fromList(<int>[for (var i = 0; i < base.nodeCount; i++) base.parentCountOf(i)]),
  elided: Uint8List.fromList(missing),
  edgeChildren: Int32List.fromList(<int>[for (var k = 0; k < base.edgeCount; k++) base.childOf(k)]),
  edgeParents: Int32List.fromList(<int>[for (var k = 0; k < base.edgeCount; k++) base.parentOf(k)]),
  edgeKinds: <GraphEdgeKind>[for (var k = 0; k < base.edgeCount; k++) base.kindOf(k)],
  edgeShapes: <GraphEdgeShape>[for (var k = 0; k < base.edgeCount; k++) base.shapeOf(k)],
  workingCopyIndex: base.workingCopyIndex,
  changeIds: <String>[for (var i = 0; i < base.nodeCount; i++) base.changeIdOf(i)],
  commitIds: <String>[for (var i = 0; i < base.nodeCount; i++) base.commitIdOf(i)],
);

/// Matches a stub lead [_LoggingCanvas.paths] recorded in [color], [blurred] or not.
Matcher _lead(Color color, {required bool blurred}) =>
    isA<_PathCall>().having((l) => l.color, 'color', isSameColorAs(color)).having((l) => l.blurred, 'blurred', blurred);

/// A canvas that logs the drawLine calls the marks make, and records the paths and paragraphs the stubs paint.
class _LoggingCanvas implements Canvas {
  _LoggingCanvas(this._inner, this._log, [this._colors]);

  final Canvas _inner;
  final List<String> _log;
  final List<Color>? _colors;

  /// Each drawPath's colour, whether it is blurred and its contour count, in paint order.
  final paths = <_PathCall>[];

  /// Each drawParagraph's box: its offset and its intrinsic width and height, in paint order.
  final paragraphs = <Rect>[];

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    _log.add('line');
    _colors?.add(paint.color);
    _inner.drawLine(p1, p2, paint);
  }

  @override
  void drawPath(Path path, Paint paint) {
    paths.add((color: paint.color, blurred: paint.maskFilter != null, contours: path.computeMetrics().length));
    _inner.drawPath(path, paint);
  }

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) {
    paragraphs.add(offset & Size(paragraph.maxIntrinsicWidth, paragraph.height));
    _inner.drawParagraph(paragraph, offset);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
