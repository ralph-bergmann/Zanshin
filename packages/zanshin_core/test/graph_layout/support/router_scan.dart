// SPDX-License-Identifier: MIT

// Checks over a router geometry for the tests and the router CLI: the polyline segments that pass
// through a card that is neither of their ends, and the line gate (the `line gate` group of router_test.dart).

import 'package:zanshin_core/src/graph_layout/route_classes.dart';

/// One polyline segment inside a card that is neither of its edge's ends.
typedef CardHit = ({int edge, int segment, int node, bool vertical});

/// The card hits of [g]: every segment (consecutive points q − 1, q of an edge's polyline) that
/// overlaps a visible card's interior inset by 1 px, the card being neither the edge's parent nor
/// its child. In edge order, then segment, then column, then row.
List<CardHit> cardHits(RouteGeometry g) {
  final hits = <CardHit>[];
  for (var k = 0; k < g.classes.edgeCount; k++) {
    for (int q = g.pointStarts[k] + 1; q < g.pointStarts[k + 1]; q++) {
      _addSegmentHits(hits, g, k, q);
    }
  }
  return hits;
}

/// Tolerance for comparing computed coordinates.
const _eps = 1e-9;

/// The gate's checks that hold on every input: right angles, the ends on their card edges, and a y
/// that never rises along a line. One message per failure.
List<String> polylineFailures(RouteGeometry g) {
  final RouteClasses c = g.classes;
  final fails = <String>[];
  for (var k = 0; k < c.edgeCount; k++) {
    final int start = g.pointStarts[k];
    final int end = g.pointStarts[k + 1];
    final int count = end - start;
    if (count != 2 && count != 4 && count != 6 && count != 8) {
      fails.add('line $k has $count points');
    }
    for (int q = start + 1; q < end; q++) {
      final double dx = g.points[2 * q] - g.points[2 * q - 2];
      final double dy = g.points[2 * q + 1] - g.points[2 * q - 1];
      if (dx.abs() > _eps && dy.abs() > _eps) {
        fails.add('line $k has a slanted run at point ${q - start}');
      }
      if (dy > _eps) {
        fails.add('line $k climbs back down at point ${q - start}');
      }
    }
    _addEndFailures(fails, g, k);
  }
  return fails;
}

/// Every pair of runs of two lines that share a stretch of more than 1 px on one x or one y, not
/// counting two lines of one slot or two lines on one port of one card edge. The all-pairs oracle of
/// `RouteGeometry.sharedStretches`.
int sharedStretchOracle(RouteGeometry g) =>
    _sharedPairs(g, g.verticalXs, g.verticalTops, g.verticalBottoms, g.verticalEdges) +
    _sharedPairs(g, g.horizontalYs, g.horizontalLefts, g.horizontalRights, g.horizontalEdges);

/// The line gate on [g], one message per failure: [polylineFailures];
/// every card hit on a line the router reports; at one card edge two lines on one port only on the
/// fan's overflow or as one shared entry; two lines that both turn within gapY of one card edge never
/// cross; the ports of a card edge other than the centre go, in x order, to non-decreasing columns;
/// and the report of shared stretches equals the all-pairs oracle.
List<String> lineFailures(RouteGeometry g) {
  final RouteClasses c = g.classes;
  final RouteMetrics m = g.metrics;

  final List<String> fails = polylineFailures(g);
  for (final CardHit hit in cardHits(g)) {
    if (g.behindEdges[hit.edge] == 0) {
      fails.add('line ${hit.edge} runs behind card ${hit.node} and is not reported');
    }
  }

  // Per card edge (node, exit or entry) its lines.
  final atEdge = <(int, bool), List<int>>{};
  for (var k = 0; k < c.edgeCount; k++) {
    (atEdge[(c.edgeFroms[k], true)] ??= []).add(k);
    (atEdge[(c.edgeTos[k], false)] ??= []).add(k);
  }
  // The outermost fan slot, where the overflow of a fan lands.
  final double outermost = 24 + ((m.width / 2 - 18 - 24) / 8).floor() * 8;
  for (final MapEntry(key: (int node, bool exit), value: List<int> lines) in atEdge.entries) {
    _addSharedPortFailures(fails, g, node, lines, outermost, exit: exit);
    _addTurnCrossingFailures(fails, g, node, lines, exit: exit);
    _addPortOrderFailures(fails, g, node, lines, exit: exit);
  }

  final int oracle = sharedStretchOracle(g);
  if (oracle != g.sharedStretches) {
    fails.add('sharedStretches is ${g.sharedStretches}, the all-pairs count $oracle');
  }
  return fails;
}

/// Whether a vertical run of [p] crosses a horizontal run of [q] (flat x, y pairs), not just touches it.
bool _crosses(List<double> p, List<double> q) {
  for (var i = 0; i + 3 < p.length; i += 2) {
    if (p[i] != p[i + 2]) {
      continue;
    }
    final double top = p[i + 1] < p[i + 3] ? p[i + 1] : p[i + 3];
    final double bottom = p[i + 1] < p[i + 3] ? p[i + 3] : p[i + 1];
    if (_crossesHorizontal(p[i], top, bottom, q)) {
      return true;
    }
  }
  return false;
}

/// Whether the vertical run at [x] from [top] to [bottom] crosses a horizontal run of [q] (flat x, y
/// pairs), not just touches it.
bool _crossesHorizontal(double x, double top, double bottom, List<double> q) {
  for (var j = 0; j + 3 < q.length; j += 2) {
    final double left = q[j] < q[j + 2] ? q[j] : q[j + 2];
    final double right = q[j] < q[j + 2] ? q[j + 2] : q[j];
    if (q[j + 1] == q[j + 3] && left < x && x < right && top < q[j + 1] && q[j + 1] < bottom) {
      return true;
    }
  }
  return false;
}

/// Card [node]'s top y in [g].
double _cardTop(RouteGeometry g, int node) {
  final RouteClasses c = g.classes;
  final RouteMetrics m = g.metrics;
  return m.pad + (c.maxRow - c.nodeRows[node]) / c.unit * (m.height + m.gapY);
}

/// Card [node]'s left x in [g].
double _cardLeft(RouteGeometry g, int node) {
  final RouteMetrics m = g.metrics;
  return m.pad + g.classes.nodeCols[node] * (m.width + m.gapX);
}

/// Card [node]'s centre x in [g].
double _cardCentre(RouteGeometry g, int node) => _cardLeft(g, node) + g.metrics.width / 2;

/// Edge [k]'s port x on its parent's top edge.
double _exitX(RouteGeometry g, int k) => g.points[2 * g.pointStarts[k]];

/// Edge [k]'s port x on its child's bottom edge.
double _entryX(RouteGeometry g, int k) => g.points[2 * g.pointStarts[k + 1] - 2];

/// Edge [k]'s port x on the card edge [exit] names: the parent's top (true) or the child's bottom.
double _portX(RouteGeometry g, int k, {required bool exit}) => exit ? _exitX(g, k) : _entryX(g, k);

/// Edge [k]'s polyline as flat x, y pairs.
List<double> _linePoints(RouteGeometry g, int k) => g.points.sublist(2 * g.pointStarts[k], 2 * g.pointStarts[k + 1]);

/// Adds to [hits] the cards segment q (points q − 1, q) of edge [k] runs through.
void _addSegmentHits(List<CardHit> hits, RouteGeometry g, int k, int q) {
  final RouteClasses c = g.classes;
  final RouteMetrics m = g.metrics;
  final double w = m.width;
  final double colW = w + m.gapX;
  final double x1 = g.points[2 * q - 2];
  final double y1 = g.points[2 * q - 1];
  final double x2 = g.points[2 * q];
  final double y2 = g.points[2 * q + 1];
  final xa = x1 < x2 ? x1 : x2;
  final xb = x1 < x2 ? x2 : x1;
  final ya = y1 < y2 ? y1 : y2;
  final yb = y1 < y2 ? y2 : y1;
  int colLo = ((xa - w - m.pad) / colW).floor();
  int colHi = ((xb - m.pad) / colW).ceil();
  if (colLo < 0) {
    colLo = 0;
  }
  if (colHi > c.columns - 1) {
    colHi = c.columns - 1;
  }
  for (var col = colLo; col <= colHi; col++) {
    final double ox = m.pad + col * colW;
    if (!(xa < ox + w - 1 && xb > ox + 1)) {
      continue;
    }
    _addColumnHits(hits, g, k, q, col, ya, yb, vertical: x1 == x2);
  }
}

/// Adds to [hits] the cards of column [col], neither end of edge [k], that the y span [ya] .. [yb]
/// of segment q overlaps.
void _addColumnHits(
  List<CardHit> hits,
  RouteGeometry g,
  int k,
  int q,
  int col,
  double ya,
  double yb, {
  required bool vertical,
}) {
  final RouteClasses c = g.classes;
  final double h = g.metrics.height;
  final int from = c.edgeFroms[k];
  final int to = c.edgeTos[k];
  for (int s = c.columnStarts[col]; s < c.columnStarts[col + 1]; s++) {
    final int node = c.columnNodes[s];
    if (node == from || node == to) {
      continue;
    }
    final double oy = _cardTop(g, node);
    if (ya < oy + h - 1 && yb > oy + 1) {
      hits.add((edge: k, segment: q - g.pointStarts[k], node: node, vertical: vertical));
    }
  }
}

/// Whether [x] lies on card [node]'s edge span that ports use (18 px in from each side).
bool _onPortSpan(RouteGeometry g, int node, double x) =>
    _cardLeft(g, node) + 18 - _eps <= x && x <= _cardLeft(g, node) + g.metrics.width - 18 + _eps;

/// Adds the failures of edge [k] whose line does not start on its parent's top edge or does not end
/// on its child's bottom edge.
void _addEndFailures(List<String> fails, RouteGeometry g, int k) {
  final RouteClasses c = g.classes;
  final int start = g.pointStarts[k];
  final int end = g.pointStarts[k + 1];
  final int p = c.edgeFroms[k];
  final int ch = c.edgeTos[k];
  if (!_onPortSpan(g, p, g.points[2 * start]) || (g.points[2 * start + 1] - _cardTop(g, p)).abs() > _eps) {
    fails.add('line $k does not start on its parent\'s top edge');
  }
  if (!_onPortSpan(g, ch, g.points[2 * end - 2]) ||
      (g.points[2 * end - 1] - _cardTop(g, ch) - g.metrics.height).abs() > _eps) {
    fails.add('line $k does not end on its child\'s bottom edge');
  }
}

/// The pairs of runs in [at] / [from] / [to] (one line each, of [edges]) that share a stretch of
/// more than 1 px and are not exempt.
int _sharedPairs(RouteGeometry g, List<double> at, List<double> from, List<double> to, List<int> edges) {
  var count = 0;
  for (var i = 0; i < at.length; i++) {
    for (int j = i + 1; j < at.length; j++) {
      if (at[i] == at[j] &&
          edges[i] != edges[j] &&
          (to[i] < to[j] ? to[i] : to[j]) - (from[i] > from[j] ? from[i] : from[j]) > 1 &&
          !_exemptPair(g, edges[i], edges[j])) {
        count++;
      }
    }
  }
  return count;
}

/// Whether lines [a] and [b] may share a stretch: one slot, or one port of one card edge.
bool _exemptPair(RouteGeometry g, int a, int b) {
  final RouteClasses c = g.classes;
  return c.slots[a] == c.slots[b] ||
      (c.edgeFroms[a] == c.edgeFroms[b] && _exitX(g, a) == _exitX(g, b)) ||
      (c.edgeTos[a] == c.edgeTos[b] && _entryX(g, a) == _entryX(g, b));
}

/// Adds a failure for two of card [node]'s [lines] on one port of the edge [exit] names, unless on
/// the fan's [outermost] overflow slot or, at an entry, as one shared slot.
void _addSharedPortFailures(
  List<String> fails,
  RouteGeometry g,
  int node,
  List<int> lines,
  double outermost, {
  required bool exit,
}) {
  final RouteClasses c = g.classes;
  for (var a = 0; a < lines.length; a++) {
    for (int b = a + 1; b < lines.length; b++) {
      if (_portX(g, lines[a], exit: exit) != _portX(g, lines[b], exit: exit)) {
        continue;
      }
      final bool overflow = ((_portX(g, lines[a], exit: exit) - _cardCentre(g, node)).abs() - outermost).abs() < _eps;
      if (!overflow && (exit || c.slots[lines[a]] != c.slots[lines[b]])) {
        fails.add('lines ${lines[a]} and ${lines[b]} share a port of card $node');
      }
    }
  }
}

/// How far from card edge [exit] names edge [k] turns: its first run at an exit, its last one at an
/// entry.
double _turnReach(RouteGeometry g, int k, {required bool exit}) {
  final List<double> p = _linePoints(g, k);
  return exit ? p[1] - p[3] : p[p.length - 3] - p.last;
}

/// Two of card [node]'s [lines] that both turn within a row gap of the edge [exit] names do not
/// cross.
void _addTurnCrossingFailures(List<String> fails, RouteGeometry g, int node, List<int> lines, {required bool exit}) {
  final List<int> turning = [
    for (final int k in lines)
      if (g.pointStarts[k + 1] - g.pointStarts[k] > 2 && _turnReach(g, k, exit: exit) < g.metrics.gapY) k,
  ];
  for (final a in turning) {
    for (final b in turning) {
      if (a != b && _crosses(_linePoints(g, a), _linePoints(g, b))) {
        fails.add('lines $a and $b of card $node cross');
      }
    }
  }
}

/// The ports of card [node]'s edge [exit] names other than the centre, in x order, go to
/// non-decreasing columns.
void _addPortOrderFailures(List<String> fails, RouteGeometry g, int node, List<int> lines, {required bool exit}) {
  final RouteClasses c = g.classes;
  final ports = <(double, int)>[
    for (final int k in lines)
      if ((_portX(g, k, exit: exit) - _cardCentre(g, node)).abs() > _eps)
        (_portX(g, k, exit: exit), c.nodeCols[exit ? c.edgeTos[k] : c.edgeFroms[k]]),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  for (var i = 1; i < ports.length; i++) {
    if (ports[i - 1].$2 > ports[i].$2) {
      fails.add('the ports of card $node (${exit ? 'top' : 'bottom'}) are not in column order: $ports');
      break;
    }
  }
}
