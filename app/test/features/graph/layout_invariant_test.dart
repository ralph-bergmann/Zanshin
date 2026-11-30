// SPDX-License-Identifier: MIT

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_day_axis.dart';
import 'package:zanshin/src/features/graph/graph_edge_painter.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_metrics.dart';
import 'package:zanshin/src/features/graph/layout_invariant.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/vertical_layout.dart';
import 'package:zanshin_core/zanshin_core.dart' show RouteGeometry;

import '../../../widgetbook/graph/graph_recordings.g.dart';
import '../../../widgetbook/graph/synthetic_layout.dart';
import 'graph_harness.dart';

Set<LayoutInvariant> violated(GraphLayout layout, {VerticalLayout? vertical}) =>
    checkLayoutInvariants(layout, vertical: vertical).map((v) => v.invariant).toSet();

void main() {
  group('(p) every fixture passes the hard invariants', () {
    for (final String name in graphRecordingNames) {
      test(name, () => expect(checkLayoutInvariants(recording(name)), isEmpty));
    }
    for (final int size in syntheticSizes) {
      for (final free in <bool>[false, true]) {
        test('synthetic $size ${free ? 'free' : 'compact'}', () {
          final RecordedGraphLayout layout = syntheticLayout(size, free: free);
          expect(layout.nodeCount, size);
          expect(layout.unit, free ? 16 : 1);
          expect(layout.colCount, greaterThanOrEqualTo(100));
          expect(checkLayoutInvariants(layout), isEmpty);
          final ({bool merge, bool indirect, bool stub}) has = (
            merge: List<int>.generate(layout.edgeCount, (e) => e).any((e) => layout.shapeOf(e) == GraphEdgeShape.merge),
            indirect: List<int>.generate(
              layout.edgeCount,
              (e) => e,
            ).any((e) => layout.kindOf(e) == GraphEdgeKind.indirect),
            stub: List<int>.generate(layout.nodeCount, (i) => i).any(layout.elidedOf),
          );
          expect(has, (merge: true, indirect: true, stub: true));
        });
      }
    }
    test("the catalogue's long history: shortened like the worker's, every day and year labelled", () {
      final RecordedGraphLayout layout = syntheticLayout(1500, free: true, lanes: 6, longGapEvery: 75);
      expect(checkLayoutInvariants(layout), isEmpty);
      final List<int> rows = <int>{for (var i = 0; i < layout.nodeCount; i++) layout.rowOf(i)}.toList()..sort();
      final steps = <int>[for (var k = 1; k < rows.length; k++) rows[k] - rows[k - 1]];
      expect(steps.every((step) => step <= 48), isTrue, reason: 'the 40-pitch quiet stretches are cut');
      final axis = GraphDayAxis.of(layout, UniformRows(layout, GraphMetrics()));
      expect(axis.length, layout.bucketCount, reason: 'no day loses its label in a shortened stretch');
      expect(axis.canvasYears, isNotEmpty, reason: 'the 400-day stretches cross years');
    });

    test('the synthetic generator is deterministic', () {
      final RecordedGraphLayout a = syntheticLayout(10000);
      final RecordedGraphLayout b = syntheticLayout(10000);
      for (var i = 0; i < a.nodeCount; i += 97) {
        expect((b.keyOf(i), b.rowOf(i), b.colOf(i)), (a.keyOf(i), a.rowOf(i), a.colOf(i)));
      }
      expect(b.edgeCount, a.edgeCount);
    });
  });

  group('(p) the checker rejects hand-built violations', () {
    test("two nodes in one (row, col) cell: the prototype's r at 13:59 and k←r at 13:55", () {
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('k', 1, 0), ('r', 1, 0), ('base', 0, 0)],
        edges: const <(int, int)>[(0, 1), (1, 2)],
      );
      expect(violated(layout), contains(LayoutInvariant.noOverlappingCards));
    });

    test('a child placed below its parent', () {
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('child', 0, 0), ('parent', 1, 1)],
        edges: const <(int, int)>[(0, 1)],
      );
      expect(violated(layout), <LayoutInvariant>{LayoutInvariant.childAboveParent});
    });

    test('a duplicate (child, parent) edge', () {
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('child', 1, 0), ('parent', 0, 0)],
        edges: const <(int, int)>[(0, 1), (0, 1)],
      );
      expect(violated(layout), <LayoutInvariant>{LayoutInvariant.noDuplicateEdge});
    });

    test('a dangling edge', () {
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('child', 1, 0), ('parent', 0, 0)],
        edges: const <(int, int)>[(0, 1), (1, 7)],
      );
      expect(violated(layout), <LayoutInvariant>{LayoutInvariant.noDanglingEdge});
    });

    test('a repeated key', () {
      final RecordedGraphLayout layout = handLayout(const <(String, int, int)>[('same', 1, 0), ('same', 0, 0)]);
      expect(violated(layout), <LayoutInvariant>{LayoutInvariant.uniqueKeys});
    });

    test('free cards closer than one pitch in a column', () {
      final RecordedGraphLayout layout = handLayout(const <(String, int, int)>[('a', 20, 0), ('b', 5, 0)], unit: 16);
      expect(violated(layout), <LayoutInvariant>{LayoutInvariant.noOverlappingCards});
      expect(violated(handLayout(const <(String, int, int)>[('a', 21, 0), ('b', 5, 0)], unit: 16)), isEmpty);
    });

    test("free: day buckets that meet, 23:50 and 00:10 in two columns (Story 4.16's day band)", () {
      const day = 86400000;
      // Root 0, A (day 1) and B (day 2) both its children, in two columns.
      RecordedGraphLayout layout(int rowB) => handLayout(
        <(String, int, int)>[('b', rowB, 1), ('a', 16, 0), ('root', 0, 0)],
        edges: const <(int, int)>[(0, 2), (1, 2)],
        unit: 16,
        root: 2,
        buckets: <(int, int, int)>[(day, 16, 16), (2 * day, rowB, rowB)],
      );
      expect(violated(layout(24)), <LayoutInvariant>{LayoutInvariant.dayBandClear});
      expect(violated(layout(32)), isEmpty);
    });

    test('PerNodeTops: overlapping tops in a column, and a child less than a pitch above its parent', () {
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('child', 1, 0), ('parent', 0, 0), ('other', 0, 1)],
        edges: const <(int, int)>[(0, 1)],
      );
      final metrics = GraphMetrics();
      expect(
        violated(layout, vertical: PerNodeTops(layout, metrics, Float64List.fromList(<double>[56, 166, 56]))),
        isEmpty,
      );
      expect(
        violated(layout, vertical: PerNodeTops(layout, metrics, Float64List.fromList(<double>[56, 100, 56]))),
        <LayoutInvariant>{LayoutInvariant.childAboveParent, LayoutInvariant.noOverlappingCards},
      );
    });
  });

  group('route report (Story 10.4)', () {
    RouteGeometry routed(GraphLayout layout) =>
        RouteGeometry.compute(graphRouteClasses(layout), GraphMetrics().routeMetrics);

    for (final String name in graphRecordingNames) {
      final compact = name.split(' ')[1] == 'compact';
      test('$name ${compact ? 'passes the Compact gate' : 'reports without failing'}', () {
        final RouteGeometry g = routed(recording(name));
        final RouteReport report = checkRoutes(g, gate: compact);
        expect(report.passes, isTrue, reason: '$report');
        expect(report.collinear, 0);
        if (compact) {
          expect(report.behindCard + report.behindCardExplained, 0);
        }
      });
    }

    test('a synthetic free layout reports what the router reports without failing', () {
      final RouteGeometry g = routed(syntheticLayout(10000, free: true));
      final RouteReport report = checkRoutes(g, gate: false);
      expect(report.passes, isTrue, reason: '$report');
      expect(report.behindLines, g.behindCards);
      expect(report.sharedStretches, g.sharedStretches);
      expect(report.tightFans, g.tightFans);
      expect(report.behindCard, 0, reason: 'every hit is on a line the router reports');
      // The synthetic columns pack tighter than a branch column would: the count may fall, never rise.
      expect(report.sharedStretches, lessThanOrEqualTo(435));
    });

    test('a line pushed behind a card in Compact fails, its hits explained', () {
      // c (row 11) has 11 parents in its own column: the first enters straight, the other 10 share the gutter on its
      // right over one stretch, so slot 9 (+30 px) runs 2 px inside column 1, behind y. At W 400 the 10 entries fit
      // their side.
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[for (var i = 0; i < 11; i++) ('p$i', i, 0), ('y', 10, 1), ('c', 11, 0)],
        edges: <(int, int)>[(12, 10), for (var i = 0; i < 10; i++) (12, i)],
        parentCounts: <int>[for (var i = 0; i < 12; i++) 0, 11],
      );
      final g = routeGraph(layout, GraphMetrics(cardWidth: 400)) as RouteGeometry;
      final RouteReport report = checkRoutes(g, gate: true);
      expect(report.passes, isFalse);
      expect(report.behindCard, 0, reason: '$report');
      expect(report.behindCardExplained, greaterThan(0));
      expect(report.behindLines, g.behindCards);
      expect(report.collinear, 0);
    });

    RouteReport twoLines(Int32List slots, Int32List froms, Uint8List reported) => checkRouteLines(
      pointStarts: Int32List.fromList(<int>[0, 4, 8]),
      points: Float64List.fromList(<double>[0, 0, 0, -50, 100, -50, 100, -100, 50, 0, 50, -50, 150, -50, 150, -100]),
      edgeFroms: froms,
      edgeTos: Int32List.fromList(<int>[2, 3]),
      slots: slots,
      cardLefts: Float64List(4)..fillRange(0, 4, double.nan),
      cardTops: Float64List(4)..fillRange(0, 4, double.nan),
      cardWidth: 240,
      cardHeight: 62,
      explained: Uint8List(2),
      reportedOverlaps: reported,
      gate: true,
    );

    test('a collinear overlap of unshared lines fails; shared lines may overlap', () {
      final RouteReport unshared = twoLines(
        Int32List.fromList(<int>[0, 1]),
        Int32List.fromList(<int>[0, 1]),
        Uint8List(2),
      );
      expect((unshared.collinear, unshared.passes), (1, false));
      final RouteReport sameSlot = twoLines(
        Int32List.fromList(<int>[0, 0]),
        Int32List.fromList(<int>[0, 1]),
        Uint8List(2),
      );
      expect((sameSlot.collinear, sameSlot.passes), (0, true));
    });

    test('an overlap the router reports for both lines does not count; reported for one line it does', () {
      final slots = Int32List.fromList(<int>[0, 1]);
      final froms = Int32List.fromList(<int>[0, 1]);
      final RouteReport both = twoLines(slots, froms, Uint8List.fromList(<int>[1, 1]));
      expect((both.collinear, both.passes), (0, true));
      final RouteReport one = twoLines(slots, froms, Uint8List.fromList(<int>[1, 0]));
      expect((one.collinear, one.passes), (1, false));
    });

    test('a line over a third card fails the gate explained or not; only the unexplained one counts in behindCard', () {
      // Edge 0 (parent 0, child 1) runs down x = 100 from y = 0 to 300 across node 2's card at (0, 100).
      RouteReport overCard(Uint8List explained) => checkRouteLines(
        pointStarts: Int32List.fromList(<int>[0, 2]),
        points: Float64List.fromList(<double>[100, 0, 100, 300]),
        edgeFroms: Int32List.fromList(<int>[0]),
        edgeTos: Int32List.fromList(<int>[1]),
        slots: Int32List.fromList(<int>[0]),
        cardLefts: Float64List.fromList(<double>[double.nan, double.nan, 0]),
        cardTops: Float64List.fromList(<double>[double.nan, double.nan, 100]),
        cardWidth: 240,
        cardHeight: 62,
        explained: explained,
        reportedOverlaps: Uint8List(1),
        gate: true,
      );
      final RouteReport unexplained = overCard(Uint8List(1));
      expect((unexplained.behindCard, unexplained.behindCardExplained, unexplained.passes), (1, 0, false));
      final RouteReport explained = overCard(Uint8List.fromList(<int>[1]));
      expect((explained.behindCard, explained.behindCardExplained, explained.passes), (0, 1, false));
    });

    test('two lines of one parent leaving one exit point may overlap on the exit stub', () {
      // Both leave (0, 0) and climb to (0, −50) together, then part.
      final RouteReport report = checkRouteLines(
        pointStarts: Int32List.fromList(<int>[0, 4, 8]),
        points: Float64List.fromList(<double>[0, 0, 0, -50, -100, -50, -100, -100, 0, 0, 0, -50, 100, -50, 100, -100]),
        edgeFroms: Int32List.fromList(<int>[0, 0]),
        edgeTos: Int32List.fromList(<int>[1, 2]),
        slots: Int32List.fromList(<int>[0, 1]),
        cardLefts: Float64List(3)..fillRange(0, 3, double.nan),
        cardTops: Float64List(3)..fillRange(0, 3, double.nan),
        cardWidth: 240,
        cardHeight: 62,
        explained: Uint8List(2),
        reportedOverlaps: Uint8List(2),
        gate: true,
      );
      expect((report.collinear, report.passes), (0, true));
    });

    test('two lines reaching one child at one entry point may overlap on the entry stub', () {
      // Both climb from different parents to (0, −100) over their last 50 px together.
      final RouteReport report = checkRouteLines(
        pointStarts: Int32List.fromList(<int>[0, 4, 8]),
        points: Float64List.fromList(<double>[-100, 0, -100, -50, 0, -50, 0, -100, 100, 0, 100, -50, 0, -50, 0, -100]),
        edgeFroms: Int32List.fromList(<int>[1, 2]),
        edgeTos: Int32List.fromList(<int>[0, 0]),
        slots: Int32List.fromList(<int>[0, 1]),
        cardLefts: Float64List(3)..fillRange(0, 3, double.nan),
        cardTops: Float64List(3)..fillRange(0, 3, double.nan),
        cardWidth: 240,
        cardHeight: 62,
        explained: Uint8List(2),
        reportedOverlaps: Uint8List(2),
        gate: true,
      );
      expect((report.collinear, report.passes), (0, true));
    });

    test('a fork over a lower card in the child column passes behind no card', () {
      // p ← x in column 1 at row 1 sits between p (row 0) and its child c (row 2, column 1).
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('p', 0, 0), ('x', 1, 1), ('c', 2, 1)],
        edges: const <(int, int)>[(1, 0), (2, 0)],
        parentCounts: const <int>[0, 1, 1],
      );
      final RouteGeometry g = routed(layout);
      final RouteReport report = checkRoutes(g, gate: true);
      expect(report.behindCard + report.behindCardExplained, 0);
      expect(report.passes, isTrue);
      // The fork climbs x's column for a few pixels beside the line into x: reported, and only that one.
      expect(report.sharedStretches, 1);
    });

    test('an empty layout passes', () {
      expect(checkRoutes(routed(handLayout(const <(String, int, int)>[])), gate: true).passes, isTrue);
    });
  });
}
