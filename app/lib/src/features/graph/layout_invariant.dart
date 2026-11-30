// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart' show RouteClasses, RouteGeometry, RouteMetrics;

import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'vertical_layout.dart';

/// A hard invariant every fixture passes (Story 10.1 item 14).
enum LayoutInvariant {
  /// Node keys are unique.
  uniqueKeys,

  /// Every edge references existing nodes.
  noDanglingEdge,

  /// No (child, parent) pair appears twice.
  noDuplicateEdge,

  /// Every child sits at least one pitch above each parent: rowOf(child) ≥ rowOf(parent) + U.
  childAboveParent,

  /// No two cards in one column overlap: in the row modes no two nodes closer than one pitch (at U = 1, no shared
  /// (row, col) cell); for [PerNodeTops], no vertical overlap.
  noOverlappingCards,

  /// Free's day band is card-free (Story 4.16): consecutive buckets keep one pitch, bucketLastRowOf(b − 1) + U ≤
  /// bucketFirstRowOf(b). Checked in the row model only (not for [PerNodeTops]).
  dayBandClear,
}

/// One violated invariant, with what violates it.
@immutable
class LayoutViolation {
  /// Creates a violation.
  const LayoutViolation(this.invariant, this.message);

  /// The violated invariant.
  final LayoutInvariant invariant;

  /// What violates it.
  final String message;

  @override
  String toString() => '${invariant.name}: $message';
}

/// The hard invariants [layout] violates (test/debug only; a violation is an engine or recording bug, never patched
/// in the view). With a [vertical] [PerNodeTops], the card checks use its pixel tops instead of the rows. Folded stack
/// members (Story 10.17) have no card and are skipped by the card checks.
List<LayoutViolation> checkLayoutInvariants(GraphLayout layout, {VerticalLayout? vertical}) {
  final violations = <LayoutViolation>[];
  final PerNodeTops? tops = vertical is PerNodeTops ? vertical : null;
  _checkKeys(layout, violations);
  _checkEdges(layout, tops, violations);
  _checkColumns(layout, tops, violations);
  if (tops == null && layout.mode == GraphMode.free) {
    _checkDayBands(layout, violations);
  }
  return violations;
}

/// What the router's lines do against the cards and each other (Story 10.4): the route report of this checker.
@immutable
class RouteReport {
  /// Creates a report.
  const RouteReport({
    required this.behindCard,
    required this.behindCardExplained,
    required this.collinear,
    required this.behindLines,
    required this.sharedStretches,
    required this.tightFans,
    required this.gate,
  });

  /// Segments behind a card that is not one of their edge's endpoints, on edges the router does not report.
  final int behindCard;

  /// Such segments on edges the router reports (`behindEdges`).
  final int behindCardExplained;

  /// Collinear overlaps (> 1 px) between segments of two lines the router neither shares nor reports.
  final int collinear;

  /// The router's `behindCards`.
  final int behindLines;

  /// The router's `sharedStretches`.
  final int sharedStretches;

  /// The router's `tightFans`.
  final int tightFans;

  /// Whether a behind-card hit fails the report (Compact); otherwise hits are only counted (Free).
  final bool gate;

  /// No collinear overlap and, under [gate], no behind-card hit at all.
  bool get passes => collinear == 0 && (!gate || behindCard + behindCardExplained == 0);

  @override
  String toString() =>
      'RouteReport(behindCard: $behindCard, explained: $behindCardExplained, collinear: $collinear, '
      'behindLines: $behindLines, sharedStretches: $sharedStretches, tightFans: $tightFans, gate: $gate)';
}

/// One axis-parallel segment of an edge's polyline: the fixed coordinate `at` and the range `from`–`to` it covers.
typedef _Segment = ({int edge, double at, double from, double to});

/// The route report of raw polylines (test/debug only): per edge its points (`pointStarts`, `points` as x, y pairs,
/// from the parent), its parent, child and entry slot; per node its card's left and top (NaN for a hidden node) at
/// [cardWidth] × [cardHeight]; per edge whether the router reports it behind a card ([explained]) and in an overlap
/// ([reportedOverlaps]). A segment is behind a card when it overlaps the card's interior by more than 0.5 px and the
/// card is not one of its edge's endpoints. Two lines are shared (the router overlaps them) when they enter by one
/// slot, reach one child at one entry point, or leave one parent at one exit point; an overlap of two lines the router
/// reports does not count either.
RouteReport checkRouteLines({
  required Int32List pointStarts,
  required Float64List points,
  required Int32List edgeFroms,
  required Int32List edgeTos,
  required Int32List slots,
  required Float64List cardLefts,
  required Float64List cardTops,
  required double cardWidth,
  required double cardHeight,
  required Uint8List explained,
  required Uint8List reportedOverlaps,
  required bool gate,
  int behindLines = 0,
  int sharedStretches = 0,
  int tightFans = 0,
}) {
  final check = _RouteCheck(
    pointStarts: pointStarts,
    points: points,
    edgeFroms: edgeFroms,
    edgeTos: edgeTos,
    slots: slots,
    cardTops: cardTops,
    cardWidth: cardWidth,
    cardHeight: cardHeight,
    explained: explained,
    reportedOverlaps: reportedOverlaps,
    columns: _cardColumns(cardLefts, cardTops),
  );
  for (var k = 0; k < edgeFroms.length; k++) {
    for (int q = pointStarts[k] + 1; q < pointStarts[k + 1]; q++) {
      check.addSegment(k, q);
    }
  }
  return RouteReport(
    behindCard: check.hits,
    behindCardExplained: check.explainedHits,
    collinear: check.overlaps(check.horizontals) + check.overlaps(check.verticals),
    behindLines: behindLines,
    sharedStretches: sharedStretches,
    tightFans: tightFans,
    gate: gate,
  );
}

/// The route report of [geometry] (test/debug only): the cards at the router's own positions, an edge explained when
/// the router reports it (`behindEdges`), an overlap reported when both lines carry `sharedEdges`. [gate] is Compact.
RouteReport checkRoutes(RouteGeometry geometry, {required bool gate}) {
  final RouteClasses classes = geometry.classes;
  final int n = classes.nodeRows.length;
  final RouteMetrics metrics = geometry.metrics;
  final double pitch = metrics.height + metrics.gapY;
  final double colW = metrics.width + metrics.gapX;
  final double pad = metrics.pad;
  final lefts = Float64List(n);
  final tops = Float64List(n);
  for (var i = 0; i < n; i++) {
    final int row = classes.nodeRows[i];
    lefts[i] = row < 0 ? double.nan : pad + classes.nodeCols[i] * colW;
    tops[i] = row < 0 ? double.nan : pad + (classes.maxRow - row) / classes.unit * pitch;
  }
  return checkRouteLines(
    pointStarts: geometry.pointStarts,
    points: geometry.points,
    edgeFroms: classes.edgeFroms,
    edgeTos: classes.edgeTos,
    slots: classes.slots,
    cardLefts: lefts,
    cardTops: tops,
    cardWidth: metrics.width,
    cardHeight: metrics.height,
    explained: geometry.behindEdges,
    reportedOverlaps: geometry.sharedEdges,
    gate: gate,
    behindLines: geometry.behindCards,
    sharedStretches: geometry.sharedStretches,
    tightFans: geometry.tightFans,
  );
}

/// Adds a violation for each node whose key is not unique.
void _checkKeys(GraphLayout layout, List<LayoutViolation> violations) {
  for (var i = 0; i < layout.nodeCount; i++) {
    final String key = layout.keyOf(i);
    if (layout.indexOfKey(key) != i) {
      violations.add(LayoutViolation(LayoutInvariant.uniqueKeys, 'key $key is not unique (node $i)'));
    }
  }
}

/// Adds a violation for each dangling or repeated edge and each child not a pitch above its parent, by the rows or
/// by [tops]' pixel tops.
void _checkEdges(GraphLayout layout, PerNodeTops? tops, List<LayoutViolation> violations) {
  final int n = layout.nodeCount;
  final pairs = <(int, int)>{};
  for (var e = 0; e < layout.edgeCount; e++) {
    final int child = layout.childOf(e);
    final int parent = layout.parentOf(e);
    if (child < 0 || child >= n || parent < 0 || parent >= n) {
      violations.add(LayoutViolation(LayoutInvariant.noDanglingEdge, 'edge $e ($child ← $parent) leaves the layout'));
      continue;
    }
    if (!pairs.add((child, parent))) {
      violations.add(LayoutViolation(LayoutInvariant.noDuplicateEdge, 'edge $e repeats ($child ← $parent)'));
    }
    if (!_childAbove(layout, tops, child, parent)) {
      violations.add(
        LayoutViolation(
          LayoutInvariant.childAboveParent,
          'edge $e: child ${layout.keyOf(child)} is not a pitch above parent ${layout.keyOf(parent)}',
        ),
      );
    }
  }
}

/// Whether [child] sits at least one pitch above [parent], by the rows or by [tops]' pixel tops.
bool _childAbove(GraphLayout layout, PerNodeTops? tops, int child, int parent) {
  if (tops == null) {
    return layout.rowOf(child) >= layout.rowOf(parent) + layout.unit;
  }
  final GraphMetrics metrics = tops.metrics;
  return tops.top(child) + metrics.cardHeight + metrics.gapY <= tops.top(parent);
}

/// Adds a violation for each two consecutive cards of a column closer than one pitch, by the rows or by [tops]'
/// pixel tops; a folded stack member has no card.
void _checkColumns(GraphLayout layout, PerNodeTops? tops, List<LayoutViolation> violations) {
  final int u = layout.unit;
  final byCol = <int, List<int>>{};
  for (var i = 0; i < layout.nodeCount; i++) {
    if (!layout.isFolded(i)) {
      (byCol[layout.colOf(i)] ??= <int>[]).add(i);
    }
  }
  for (final MapEntry<int, List<int>>(key: col, value: nodes) in byCol.entries) {
    if (tops == null) {
      nodes.sort((a, b) => layout.rowOf(a).compareTo(layout.rowOf(b)));
    } else {
      nodes.sort((a, b) => tops.top(a).compareTo(tops.top(b)));
    }
    for (var k = 1; k < nodes.length; k++) {
      final int a = nodes[k - 1];
      final int b = nodes[k];
      final bool apart = tops == null
          ? layout.rowOf(b) - layout.rowOf(a) >= u
          : tops.top(b) - tops.top(a) >= tops.metrics.cardHeight;
      if (!apart) {
        violations.add(
          LayoutViolation(
            LayoutInvariant.noOverlappingCards,
            'column $col: ${layout.keyOf(a)} and ${layout.keyOf(b)} overlap',
          ),
        );
      }
    }
  }
}

/// Adds a violation for each day bucket less than a pitch above the one before it.
void _checkDayBands(GraphLayout layout, List<LayoutViolation> violations) {
  for (var b = 1; b < layout.bucketCount; b++) {
    if (layout.bucketLastRowOf(b - 1) + layout.unit > layout.bucketFirstRowOf(b)) {
      violations.add(
        LayoutViolation(LayoutInvariant.dayBandClear, 'day bucket $b is less than a pitch above bucket ${b - 1}'),
      );
    }
  }
}

/// The shown cards per column (by left edge, NaN for a hidden node), each column by top.
Map<double, List<int>> _cardColumns(Float64List cardLefts, Float64List cardTops) {
  final columns = <double, List<int>>{};
  for (var i = 0; i < cardLefts.length; i++) {
    if (!cardLefts[i].isNaN) {
      (columns[cardLefts[i]] ??= <int>[]).add(i);
    }
  }
  for (final List<int> nodes in columns.values) {
    nodes.sort((a, b) => cardTops[a].compareTo(cardTops[b]));
  }
  return columns;
}

/// The state of one [checkRouteLines] pass: its input, the segments split by axis and the behind-card hits.
class _RouteCheck {
  _RouteCheck({
    required this.pointStarts,
    required this.points,
    required this.edgeFroms,
    required this.edgeTos,
    required this.slots,
    required this.cardTops,
    required this.cardWidth,
    required this.cardHeight,
    required this.explained,
    required this.reportedOverlaps,
    required this.columns,
  });

  static const _inset = .5;

  final Int32List pointStarts;
  final Float64List points;
  final Int32List edgeFroms;
  final Int32List edgeTos;
  final Int32List slots;
  final Float64List cardTops;
  final double cardWidth;
  final double cardHeight;
  final Uint8List explained;
  final Uint8List reportedOverlaps;
  final Map<double, List<int>> columns;
  final horizontals = <_Segment>[];
  final verticals = <_Segment>[];
  var hits = 0;
  var explainedHits = 0;

  /// Files the segment of edge [k] that ends at point [q] by its axis and counts it when it runs behind a card; a
  /// zero-length segment is skipped.
  void addSegment(int k, int q) {
    final double x1 = points[2 * q - 2];
    final double y1 = points[2 * q - 1];
    final double x2 = points[2 * q];
    final double y2 = points[2 * q + 1];
    if (x1 == x2 && y1 == y2) {
      return;
    }
    final horizontal = y1 == y2;
    final _Segment segment = horizontal
        ? (edge: k, at: y1, from: math.min(x1, x2), to: math.max(x1, x2))
        : (edge: k, at: x1, from: math.min(y1, y2), to: math.max(y1, y2));
    (horizontal ? horizontals : verticals).add(segment);
    if (_behind(segment, horizontal: horizontal)) {
      if (explained[k] != 0) {
        explainedHits++;
      } else {
        hits++;
      }
    }
  }

  /// The collinear overlaps among [segments]: segments on one line (to 1e-6 px), swept by their start.
  int overlaps(List<_Segment> segments) {
    final lines = <int, List<_Segment>>{};
    for (final s in segments) {
      (lines[(s.at * 1e6).round()] ??= <_Segment>[]).add(s);
    }
    var count = 0;
    for (final List<_Segment> line in lines.values) {
      line.sort((a, b) => a.from.compareTo(b.from));
      for (var i = 0; i < line.length; i++) {
        for (int j = i + 1; j < line.length && line[j].from < line[i].to - 1; j++) {
          final double overlap = math.min(line[i].to, line[j].to) - line[j].from;
          if (overlap > 1 && line[i].edge != line[j].edge && !_shared(line[i].edge, line[j].edge)) {
            count++;
          }
        }
      }
    }
    return count;
  }

  /// Whether [s] overlaps the interior of a card that is not one of its edge's endpoints.
  bool _behind(_Segment s, {required bool horizontal}) {
    final int parent = edgeFroms[s.edge];
    final int child = edgeTos[s.edge];
    for (final MapEntry(key: double left, value: List<int> nodes) in columns.entries) {
      final double l = left + _inset;
      final double r = left + cardWidth - _inset;
      if (horizontal ? math.max(s.from, l) >= math.min(s.to, r) : (s.at <= l || s.at >= r)) {
        continue;
      }
      if (_behindColumn(s, nodes, horizontal: horizontal, parent: parent, child: child)) {
        return true;
      }
    }
    return false;
  }

  /// Whether [s], which meets the column of [nodes] across, overlaps the interior of one of its cards other than
  /// [parent] and [child].
  bool _behindColumn(
    _Segment s,
    List<int> nodes, {
    required bool horizontal,
    required int parent,
    required int child,
  }) {
    // Cards whose interior's y-range meets the segment's: top in (lowest, highest).
    final double lowest = (horizontal ? s.at : s.from) - cardHeight + _inset;
    final double highest = (horizontal ? s.at : s.to) - _inset;
    var lo = 0;
    int hi = nodes.length;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (cardTops[nodes[mid]] > lowest) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    for (var q = lo; q < nodes.length && cardTops[nodes[q]] < highest; q++) {
      final int node = nodes[q];
      if (node != parent && node != child) {
        return true;
      }
    }
    return false;
  }

  /// Whether the router overlaps the lines of edges [a] and [b]: one slot, one parent at one exit point, one child at
  /// one entry point, or both reported.
  bool _shared(int a, int b) =>
      slots[a] == slots[b] ||
      edgeFroms[a] == edgeFroms[b] &&
          points[2 * pointStarts[a]] == points[2 * pointStarts[b]] &&
          points[2 * pointStarts[a] + 1] == points[2 * pointStarts[b] + 1] ||
      edgeTos[a] == edgeTos[b] &&
          points[2 * pointStarts[a + 1] - 2] == points[2 * pointStarts[b + 1] - 2] &&
          points[2 * pointStarts[a + 1] - 1] == points[2 * pointStarts[b + 1] - 1] ||
      reportedOverlaps[a] != 0 && reportedOverlaps[b] != 0;
}
