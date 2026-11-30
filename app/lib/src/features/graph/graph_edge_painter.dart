// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:zanshin_core/zanshin_core.dart'
    show RouteBridges, RouteClasses, RouteGeometry, RouteMetrics, routeSyncNodeLimit;
import 'package:zanshin_ui/zanshin_ui.dart';

import 'graph_layout.dart';
import 'graph_metrics.dart';

// The graph's edge layer (Story 10.4): the line router's polylines (docs/graph-layout.md §14) stroked with rounded
// corners, dashed Indirect edges, bridges, the @ lineage, hover and dim. The view computes no route.
//
// Edge identity: an edge is its index within one layout; across layouts it is (child key, parent key).

/// Paints one layout's edges from one [RouteGeometry] through the viewport's `paintEdges` hook (Story 10.4), behind the
/// cards. Per painter it builds @'s lineage (O(n + E)) and an index of the edges' bounds (O(E log E)); per paint it
/// strokes only the edges whose bounds meet the visible window (+ 8 px), cuts the window's bridges into them, and
/// issues one `drawPath` per non-empty group (the lineage two: its glow and its stroke). New inputs need a new
/// painter, a repaint, never a layout.
class GraphEdgePainter {
  /// A painter of [geometry] (the router's output for [layout]) in [theme]'s edge roles.
  GraphEdgePainter({
    required this.layout,
    required this.geometry,
    required this.theme,
    this.gapCuts = const <int, List<GraphEdgeCut>>{},
  }) : assert(geometry.classes.edgeCount == layout.edgeCount, 'the geometry is not of this layout') {
    _indexBounds();
    _indexOrder();
    _markLineage();
  }

  // DS graph.css:65-69 and GraphEdge.d.ts: widths, the dash (3 on, 5 off), the dim, the corner radius. Public for the
  // gap marks (Story 10.19), which follow their edges.

  /// A line's width.
  static const lineWidth = 1.5;

  /// The @ lineage's width.
  static const lineageWidth = 2.25;

  /// The lineage glow's blur sigma.
  static const double glowSigma = 2;

  /// A dash's length.
  static const double dashOn = 3;

  /// The dash period (3 on, 5 off).
  static const double dashPeriod = 8;

  /// How much a dimmed line fades: opacity 1 − [dimDrop]·dim.
  static const dimDrop = .72;
  static const double _radius = 10;

  /// A gap marker's cut's half length along its run (Story 10.19: 8 px along).
  static const double gapCutHalf = 4;

  /// The paint query's margin around the visible window (the glow and the cuts reach past a line).
  static const double _margin = 8;

  /// A bridge's half width along its run (docs/graph-layout.md §14.4).
  static const double _cutHalf = 6;

  /// The bounds index's block size.
  static const _block = 64;

  static bool _near(Float64List p, int start, int end, Offset point, double t2) {
    for (int q = start + 1; q < end; q++) {
      final double x1 = p[2 * q - 2];
      final double y1 = p[2 * q - 1];
      final double x2 = p[2 * q];
      final double y2 = p[2 * q + 1];
      final double dx = point.dx - point.dx.clamp(math.min(x1, x2), math.max(x1, x2));
      final double dy = point.dy - point.dy.clamp(math.min(y1, y2), math.max(y1, y2));
      if (dx * dx + dy * dy <= t2) {
        return true;
      }
    }
    return false;
  }

  /// The first [fraction] of [path]'s length, its contours in order.
  // shortcut: a dashed edge's fraction is of its dashes near the window, not of its whole length; fine for a born
  // change's short edges, measure the full polyline if a long dashed edge ever draws in.
  static Path _prefix(Path path, double fraction) {
    final List<PathMetric> metrics = path.computeMetrics().toList();
    double left = fraction * metrics.fold(0.0, (sum, metric) => sum + metric.length);
    final out = Path();
    for (final metric in metrics) {
      if (left <= 0) {
        break;
      }
      out.addPath(metric.extractPath(0, math.min(left, metric.length)), Offset.zero);
      left -= metric.length;
    }
    return out;
  }

  /// Adds the arc-length piece [a]–[b] of [metric] to [into], minus [holes] (sorted by start).
  static void _addPiece(Path into, PathMetric metric, List<(double, double)> holes, double a, double b) {
    var from = a;
    for (final (double start, double end) in holes) {
      if (end <= from) {
        continue;
      }
      if (start >= b) {
        break;
      }
      if (start > from) {
        into.addPath(metric.extractPath(from, start), Offset.zero);
      }
      from = math.max(from, end);
      if (from >= b) {
        return;
      }
    }
    into.addPath(metric.extractPath(from, b), Offset.zero);
  }

  /// A butt-capped stroke of [color] and [width]; a [dimmed] one fades to [fade] of its alpha.
  static Paint _strokePaint(Color color, double width, double fade, {bool dimmed = false}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt
    ..strokeWidth = width
    ..color = dimmed ? color.withValues(alpha: color.a * fade) : color;

  /// The layout painted.
  final GraphLayout layout;

  /// The router's output for [layout].
  final RouteGeometry geometry;

  /// The colours.
  final GraphTheme theme;

  /// Per dashed edge, the points of its gap markers (Story 10.19): each breaks the line [gapCutHalf] either side.
  final Map<int, List<GraphEdgeCut>> gapCuts;

  /// Per edge: left, top, right, bottom of its polyline.
  late final Float64List _bounds;

  /// Edges by ascending top, their tops, and each block's largest bottom.
  late final Int32List _order;
  late final Float64List _tops;
  late final Float64List _blockBottoms;

  /// Per edge, 1 when Indirect (dashed).
  late final Uint8List _dashed;

  /// Per node, 1 when it is @ or one of its ancestors over the layout edges.
  late final Uint8List _lineage;

  /// Whether [node] is in @'s lineage (@ included).
  bool inLineage(int node) => _lineage[node] != 0;

  /// [edge]'s path: [graphRoundedPath] of its polyline, from its parent end.
  Path edgePath(int edge) =>
      graphRoundedPath(geometry.points, geometry.pointStarts[edge], geometry.pointStarts[edge + 1]);

  /// [edge]'s style under [highlight] (design graph-view.jsx:1104-1108).
  GraphEdgeStyle classify(int edge, GraphEdgeHighlight highlight) {
    final RouteClasses classes = geometry.classes;
    final int parent = classes.edgeFroms[edge];
    final int child = classes.edgeTos[edge];
    final bool lineage = highlight.lineage && _lineage[parent] != 0 && _lineage[child] != 0;
    final Uint8List? focus = highlight.focus;
    final int? hovered = highlight.hoveredNode;
    final bool hover = focus != null
        ? focus[parent] != 0 && focus[child] != 0
        : hovered != null && (parent == hovered || child == hovered);
    return (
      tone: lineage
          ? GraphEdgeTone.lineage
          : hover
          ? GraphEdgeTone.hovered
          : GraphEdgeTone.normal,
      dimmed: focus != null && !hover,
    );
  }

  /// The edges a paint of [window] strokes: those whose bounds meet [window] grown by 8 px, ascending.
  List<int> edgesIn(Rect window) => _query(window.inflate(_margin));

  /// Per edge, the cuts of the bridges whose crossing lies in [window] grown by 6 px (one `RouteGeometry.bridges`
  /// query); each bridge cuts the edge that breaks.
  Map<int, List<GraphEdgeCut>> cutsIn(Rect window) {
    final Rect grown = window.inflate(_cutHalf);
    final RouteBridges bridges = geometry.bridges(grown.left, grown.top, grown.right, grown.bottom);
    final out = <int, List<GraphEdgeCut>>{};
    for (var i = 0; i < bridges.length; i++) {
      final vertical = bridges.verticalBreaks[i] != 0;
      final int edge = vertical ? bridges.verticalEdges[i] : bridges.horizontalEdges[i];
      (out[edge] ??= <GraphEdgeCut>[]).add((x: bridges.xs[i], y: bridges.ys[i], vertical: vertical));
    }
    return out;
  }

  /// The edges whose polyline (unrounded) lies within [tolerance] of [point] (plane coordinates), ascending.
  List<int> edgesAt(Offset point, {double tolerance = 4}) {
    final Int32List starts = geometry.pointStarts;
    final Float64List p = geometry.points;
    final double t2 = tolerance * tolerance;
    return <int>[
      for (final int k in _query(Rect.fromCenter(center: point, width: 2 * tolerance, height: 2 * tolerance)))
        if (_near(p, starts[k], starts[k + 1], point, t2)) k,
    ];
  }

  /// [edge]'s stroked geometry for a paint of [window]: its rounded path, dashed when Indirect (3 on, 5 off from the
  /// parent end; only the dashes near [window]), with [cuts] removed in arc length, minus [shift].
  @visibleForTesting
  Path strokePath(int edge, Rect window, {List<GraphEdgeCut>? cuts, Offset shift = Offset.zero}) {
    final out = Path();
    _addStroke(out, edge, window.inflate(_margin), cuts, shift.dx, shift.dy);
    return out;
  }

  /// Paints the edges visible in [visible] (plane coordinates) at [origin] (where the plane's (0, 0) paints): normal,
  /// normal dimmed, hovered, lineage, lineage dimmed, one path each.
  ///
  /// Story 10.20: [only] paints just those edges, [except] all but those; [drawn] (0–1) paints each edge's stroke up to
  /// that part of its length, from its parent end.
  void paint(
    PaintingContext context,
    Offset origin,
    Rect visible, {
    GraphEdgeHighlight highlight = const GraphEdgeHighlight(),
    Set<int>? only,
    Set<int>? except,
    double drawn = 1,
  }) {
    final edges = <int>[
      if (drawn > 0)
        for (final int k in edgesIn(visible))
          if ((only == null || only.contains(k)) && (except == null || !except.contains(k))) k,
    ];
    if (edges.isEmpty) {
      return;
    }
    final List<Path?> groups = _groupStrokes(edges, visible, highlight, drawn);
    final double fade = 1 - dimDrop * highlight.dim.clamp(0, 1);
    final Canvas canvas = context.canvas
      ..save()
      ..translate(origin.dx + visible.left, origin.dy + visible.top);
    for (var g = 0; g < groups.length; g++) {
      final Path? path = groups[g];
      if (path != null) {
        _drawGroup(canvas, path, g, fade);
      }
    }
    canvas.restore();
  }

  /// The edges whose bounds meet [rect] (closed), ascending.
  List<int> _query(Rect rect) {
    // The number of edges whose top is ≤ rect.bottom.
    var lo = 0;
    int hi = _tops.length;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (_tops[mid] <= rect.bottom) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final upto = lo;
    final out = <int>[];
    for (var b = 0; b * _block < upto; b++) {
      if (_blockBottoms[b] < rect.top) {
        continue;
      }
      final int end = math.min(upto, (b + 1) * _block);
      for (int q = b * _block; q < end; q++) {
        final int k = _order[q];
        if (_bounds[4 * k + 3] >= rect.top && _bounds[4 * k] <= rect.right && _bounds[4 * k + 2] >= rect.left) {
          out.add(k);
        }
      }
    }
    return out..sort();
  }

  void _addStroke(Path into, int edge, Rect clip, List<GraphEdgeCut>? cuts, double dx, double dy) {
    final Float64List p = _distinct(geometry.points, geometry.pointStarts[edge], geometry.pointStarts[edge + 1]);
    final Path path = _rounded(p, _radius, dx, dy);
    final dashed = _dashed[edge] != 0;
    if (!dashed && cuts == null) {
      into.addPath(path, Offset.zero);
      return;
    }
    final PathMetric? metric = path.computeMetrics().firstOrNull;
    if (metric == null) {
      return;
    }
    final double total = metric.length;
    final arc = _Arc(p, _radius);
    final holes = <(double, double)>[
      for (final GraphEdgeCut cut in cuts ?? const <GraphEdgeCut>[]) ?arc.cut(cut, _cutHalf),
      for (final GraphEdgeCut cut in gapCuts[edge] ?? const <GraphEdgeCut>[]) ?arc.cut(cut, gapCutHalf),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (!dashed) {
      _addPiece(into, metric, holes, 0, total);
      return;
    }
    final (double lo, double hi) = arc.visible(clip);
    for (double at = (lo / dashPeriod).floorToDouble() * dashPeriod; at < math.min(hi, total); at += dashPeriod) {
      _addPiece(into, metric, holes, at, math.min(at + dashOn, total));
    }
  }

  /// Draws tone group [group]'s [path] on [canvas]: a line, or the lineage's glow and stroke; [fade] dims the dimmed
  /// groups.
  void _drawGroup(Canvas canvas, Path path, int group, double fade) {
    switch (group) {
      case 0 || 1:
        canvas.drawPath(path, _strokePaint(theme.edge, lineWidth, fade, dimmed: group == 1));
      case 2:
        canvas.drawPath(path, _strokePaint(theme.edgeHover, lineWidth, fade));
      default:
        canvas
          ..drawPath(
            path,
            _strokePaint(theme.lineageGlow, lineageWidth, fade, dimmed: group == 4)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, glowSigma),
          )
          ..drawPath(path, _strokePaint(theme.lineage, lineageWidth, fade, dimmed: group == 4));
    }
  }

  /// Per tone group (normal, normal dimmed, hovered, lineage, lineage dimmed), the strokes of [edges] for a paint of
  /// [visible], relative to its corner; a group without an edge stays null.
  List<Path?> _groupStrokes(List<int> edges, Rect visible, GraphEdgeHighlight highlight, double drawn) {
    final Map<int, List<GraphEdgeCut>> cuts = cutsIn(visible);
    final Rect clip = visible.inflate(_margin);
    // Paths relative to the window's corner, so a far plane position keeps its float precision.
    final double dx = visible.left;
    final double dy = visible.top;
    final groups = List<Path?>.filled(5, null);
    for (final k in edges) {
      final (:GraphEdgeTone tone, :bool dimmed) = classify(k, highlight);
      final int group = switch (tone) {
        GraphEdgeTone.normal => dimmed ? 1 : 0,
        GraphEdgeTone.hovered => 2,
        GraphEdgeTone.lineage => dimmed ? 4 : 3,
      };
      if (drawn >= 1) {
        _addStroke(groups[group] ??= Path(), k, clip, cuts[k], dx, dy);
      } else {
        final stroke = Path();
        _addStroke(stroke, k, clip, cuts[k], dx, dy);
        (groups[group] ??= Path()).addPath(_prefix(stroke, drawn), Offset.zero);
      }
    }
    return groups;
  }

  /// Fills [_bounds] with each edge's polyline bounds and [_dashed] with its Indirect flag.
  void _indexBounds() {
    final int e = layout.edgeCount;
    final Int32List starts = geometry.pointStarts;
    final Float64List points = geometry.points;
    _bounds = Float64List(4 * e);
    _dashed = Uint8List(e);
    for (var k = 0; k < e; k++) {
      double left = double.infinity;
      double top = double.infinity;
      double right = double.negativeInfinity;
      double bottom = double.negativeInfinity;
      for (int q = starts[k]; q < starts[k + 1]; q++) {
        left = math.min(left, points[2 * q]);
        right = math.max(right, points[2 * q]);
        top = math.min(top, points[2 * q + 1]);
        bottom = math.max(bottom, points[2 * q + 1]);
      }
      _bounds
        ..[4 * k] = left
        ..[4 * k + 1] = top
        ..[4 * k + 2] = right
        ..[4 * k + 3] = bottom;
      _dashed[k] = layout.kindOf(k) == GraphEdgeKind.indirect ? 1 : 0;
    }
  }

  /// Fills [_order], [_tops] and [_blockBottoms] from [_bounds]: the edges by ascending top, and each block's largest
  /// bottom.
  void _indexOrder() {
    final int e = layout.edgeCount;
    final order = List<int>.generate(e, (k) => k)..sort((a, b) => _bounds[4 * a + 1].compareTo(_bounds[4 * b + 1]));
    _order = Int32List.fromList(order);
    _tops = Float64List(e);
    _blockBottoms = Float64List((e + _block - 1) ~/ _block)
      ..fillRange(0, (e + _block - 1) ~/ _block, double.negativeInfinity);
    for (var q = 0; q < e; q++) {
      final int k = order[q];
      _tops[q] = _bounds[4 * k + 1];
      _blockBottoms[q ~/ _block] = math.max(_blockBottoms[q ~/ _block], _bounds[4 * k + 3]);
    }
  }

  /// Fills [_lineage]: @ and every ancestor of it over the layout edges.
  void _markLineage() {
    _lineage = Uint8List(layout.nodeCount);
    final int? at = layout.workingCopyIndex;
    if (at == null) {
      return;
    }
    _lineage[at] = 1;
    final stack = <int>[at];
    while (stack.isNotEmpty) {
      final (:int start, :int end) = layout.parentEdges(stack.removeLast());
      for (var k = start; k < end; k++) {
        final int parent = layout.parentOf(k);
        if (_lineage[parent] == 0) {
          _lineage[parent] = 1;
          stack.add(parent);
        }
      }
    }
  }
}

/// The router's class-stage input, read from a [GraphLayout]'s accessors into typed arrays.
typedef _RouteInput = ({
  Int32List rows,
  Int32List cols,
  int unit,
  Int32List froms,
  Int32List tos,
  Uint8List kinds,
  Int32List parentCounts,
});

/// The router's per-layout stage for [layout] (once per layout; a card-size change keeps it).
RouteClasses graphRouteClasses(GraphLayout layout) => _classesOf(_routeInput(layout));

/// The router's geometry for [layout] at [metrics], reusing [classes] (from this layout) when given. Synchronous up to
/// [routeSyncNodeLimit] nodes; above it both stages run in `Isolate.run` over typed arrays (docs/graph-layout.md
/// §14.5), and the result's `classes` is a copy of [classes].
FutureOr<RouteGeometry> routeGraph(GraphLayout layout, GraphMetrics metrics, {RouteClasses? classes}) {
  final RouteMetrics route = metrics.routeMetrics;
  if (layout.nodeCount <= routeSyncNodeLimit) {
    return RouteGeometry.compute(classes ?? graphRouteClasses(layout), route);
  }
  if (classes != null) {
    return Isolate.run(() => RouteGeometry.compute(classes, route));
  }
  final _RouteInput input = _routeInput(layout);
  return Isolate.run(() => _geometryOf(input, route));
}

/// The polyline of points `start` until `end` of [points] (x, y pairs; point q at `points[2q]`) as an orthogonal path
/// with rounded corners (DS GraphEdge.jsx:42-53): consecutive equal points dropped, every inner bend a quadratic
/// corner with radius min([radius], half of each adjacent segment) and its control point at the bend. It starts at the
/// first point (an edge's parent end). [shift] is subtracted from every point, so a path near a far plane position
/// keeps its float precision.
Path graphRoundedPath(Float64List points, int start, int end, {double radius = 10, Offset shift = Offset.zero}) =>
    _rounded(_distinct(points, start, end), radius, shift.dx, shift.dy);

_RouteInput _routeInput(GraphLayout layout) {
  final int n = layout.nodeCount;
  final int e = layout.edgeCount;
  final rows = Int32List(n);
  final cols = Int32List(n);
  final parentCounts = Int32List(n);
  for (var i = 0; i < n; i++) {
    rows[i] = layout.rowOf(i);
    cols[i] = layout.colOf(i);
    parentCounts[i] = layout.parentCountOf(i);
  }
  final froms = Int32List(e);
  final tos = Int32List(e);
  final kinds = Uint8List(e);
  for (var k = 0; k < e; k++) {
    froms[k] = layout.parentOf(k);
    tos[k] = layout.childOf(k);
    // GraphGridView's codes: 0 Direct, 1 Indirect.
    kinds[k] = layout.kindOf(k) == GraphEdgeKind.indirect ? 1 : 0;
  }
  return (
    rows: rows,
    cols: cols,
    unit: layout.unit,
    froms: froms,
    tos: tos,
    kinds: kinds,
    parentCounts: parentCounts,
  );
}

RouteClasses _classesOf(_RouteInput input) => RouteClasses.compute(
  nodeRows: input.rows,
  nodeCols: input.cols,
  unit: input.unit,
  edgeFroms: input.froms,
  edgeTos: input.tos,
  edgeKinds: input.kinds,
  parentCounts: input.parentCounts,
);

/// One view's current route (Story 10.4): the per-layout stage kept per layout, the geometry per metrics. [geometryFor]
/// answers at once up to [routeSyncNodeLimit] nodes; above it it starts [routeGraph] on another isolate, answers null
/// until that completes, then calls [onRouted]. A result superseded by a newer request, or arriving after [dispose],
/// is dropped.
class GraphRouteCache {
  /// A cache that calls [onRouted] when an asynchronous route becomes current.
  GraphRouteCache({required this.onRouted});

  /// Called when an asynchronous route becomes current (the owner repaints).
  final VoidCallback onRouted;
  final _inFlight = <Future<void>>{};

  RouteGeometry? _geometry;
  GraphLayout? _layout;
  GraphMetrics? _metrics;
  (GraphLayout, GraphMetrics)? _routing;
  var _disposed = false;

  /// [layout]'s geometry at [metrics], or null while it is being routed.
  RouteGeometry? geometryFor(GraphLayout layout, GraphMetrics metrics) {
    if (identical(_layout, layout) && _metrics == metrics) {
      return _geometry;
    }
    final (GraphLayout, GraphMetrics)? routing = _routing;
    if (routing != null && identical(routing.$1, layout) && routing.$2 == metrics) {
      return null;
    }
    _routing = (layout, metrics);
    final RouteClasses? classes = identical(_layout, layout) ? _geometry?.classes : null;
    final FutureOr<RouteGeometry> result = routeGraph(layout, metrics, classes: classes);
    if (result is RouteGeometry) {
      _accept(layout, metrics, result);
      return result;
    }
    bool current() {
      final (GraphLayout, GraphMetrics)? routing = _routing;
      return routing != null && identical(routing.$1, layout) && routing.$2 == metrics;
    }

    late final Future<void> done;
    done = result
        .then(
          (geometry) {
            if (_disposed || !current()) {
              return;
            }
            _accept(layout, metrics, geometry);
            onRouted();
          },
          onError: (Object error, StackTrace stack) {
            // A failed route is no longer in flight; a later request may retry it.
            if (current()) {
              _routing = null;
            }
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stack,
                library: 'graph edges',
                context: ErrorDescription('while routing the graph'),
              ),
            );
          },
        )
        .whenComplete(() => _inFlight.remove(done));
    _inFlight.add(done);
    return null;
  }

  /// Completes when every route in flight has completed (accepted or dropped).
  @visibleForTesting
  Future<void> settled() => Future.wait(_inFlight.toList());

  /// Drops every later result.
  void dispose() => _disposed = true;

  void _accept(GraphLayout layout, GraphMetrics metrics, RouteGeometry geometry) {
    _geometry = geometry;
    _layout = layout;
    _metrics = metrics;
    _routing = null;
  }
}

RouteGeometry _geometryOf(_RouteInput input, RouteMetrics metrics) => RouteGeometry.compute(_classesOf(input), metrics);

/// The points `start` until `end` of [points] (point q at `points[2q]`, `points[2q + 1]`) without consecutive equal
/// points.
Float64List _distinct(Float64List points, int start, int end) {
  final out = Float64List(2 * (end - start));
  var m = 0;
  for (var q = start; q < end; q++) {
    final double x = points[2 * q];
    final double y = points[2 * q + 1];
    if (m == 0 || x != out[2 * m - 2] || y != out[2 * m - 1]) {
      out[2 * m] = x;
      out[2 * m + 1] = y;
      m++;
    }
  }
  return Float64List.sublistView(out, 0, 2 * m);
}

/// A corner's radius (DS GraphEdge.jsx:47-48): at most [radius], at most half of each adjacent segment.
double _cornerRadius(double radius, double l1, double l2) => math.min(radius, math.min(l1 / 2, l2 / 2));

Path _rounded(Float64List p, double radius, double dx, double dy) {
  final path = Path();
  final int m = p.length ~/ 2;
  if (m == 0) {
    return path;
  }
  path.moveTo(p.first - dx, p[1] - dy);
  for (var i = 1; i < m - 1; i++) {
    final double x0 = p[2 * i - 2];
    final double y0 = p[2 * i - 1];
    final double x1 = p[2 * i];
    final double y1 = p[2 * i + 1];
    final double x2 = p[2 * i + 2];
    final double y2 = p[2 * i + 3];
    final double l1 = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
    final double l2 = math.sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1));
    final double r = _cornerRadius(radius, l1, l2);
    path
      ..lineTo(x1 - (x1 - x0) / l1 * r - dx, y1 - (y1 - y0) / l1 * r - dy)
      ..quadraticBezierTo(x1 - dx, y1 - dy, x1 + (x2 - x1) / l2 * r - dx, y1 + (y2 - y1) / l2 * r - dy);
  }
  return path..lineTo(p[2 * m - 2] - dx, p[2 * m - 1] - dy);
}

/// An edge's colour (design graph-view.jsx:1104-1108): lineage beats hovered beats normal.
enum GraphEdgeTone {
  /// `--edge`.
  normal,

  /// `--edge-hov`: touches the hovered node, or lies inside the focus set.
  hovered,

  /// `--co` with its glow: both ends in @'s lineage.
  lineage,
}

/// An edge's paint style: its [GraphEdgeTone] and whether it is dimmed (focus path on, not hovered).
typedef GraphEdgeStyle = ({GraphEdgeTone tone, bool dimmed});

/// Where a bridge breaks an edge (Story 10.4): the crossing point (`x`, `y`) in plane coordinates, and whether the cut
/// runs along this edge's vertical run (`vertical`) or its horizontal run.
typedef GraphEdgeCut = ({double x, double y, bool vertical});

/// The highlight state the edges are painted in.
@immutable
class GraphEdgeHighlight {
  /// No hover, focus path off, nothing dimmed, lineage on.
  const GraphEdgeHighlight({this.hoveredNode, this.focus, this.dim = 0, this.lineage = true});

  /// The hovered node, or null.
  final int? hoveredNode;

  /// The focus set, one byte per node (non-zero = in it), or null when the focus path is off (10.6 computes it).
  final Uint8List? focus;

  /// The dim progress in [0, 1]: the owner's 160 ms fade (10.6); a dimmed line paints at opacity 1 − .72·[dim].
  final double dim;

  /// Whether @'s lineage is highlighted.
  final bool lineage;
}

/// One edge's deduplicated polyline and the map from its arc length to its rounded path's arc length: identity on the
/// straight parts, linear inside each corner, whose length is Skia's own (so `extractPath` lands where it should).
final class _Arc {
  _Arc(this.p, double radius) {
    final int m = p.length ~/ 2;
    _s = Float64List(m);
    for (var i = 1; i < m; i++) {
      _s[i] = _s[i - 1] + _length(i);
    }
    var u = 0.0;
    var s = 0.0;
    _knotS.add(0);
    _knotU.add(0);
    for (var i = 1; i < m - 1; i++) {
      final double l1 = _length(i);
      final double l2 = _length(i + 1);
      final double r = _cornerRadius(radius, l1, l2);
      final double x = p[2 * i];
      final double y = p[2 * i + 1];
      final double corner =
          (Path()
                ..moveTo((p[2 * i - 2] - x) / l1 * r, (p[2 * i - 1] - y) / l1 * r)
                ..quadraticBezierTo(0, 0, (p[2 * i + 2] - x) / l2 * r, (p[2 * i + 3] - y) / l2 * r))
              .computeMetrics()
              .first
              .length;
      u += _s[i] - r - s;
      s = _s[i] - r;
      _knotS.add(s);
      _knotU.add(u);
      u += corner;
      s = _s[i] + r;
      _knotS.add(s);
      _knotU.add(u);
    }
  }

  final Float64List p;
  late final Float64List _s;
  final _knotS = <double>[];
  final _knotU = <double>[];

  /// The start of the polyline arc-length range [visible] collects; scratch state written only by [visible] and its
  /// [_clipSegment].
  double _lo = 0;

  /// The end of the polyline arc-length range [visible] collects; scratch state written only by [visible] and its
  /// [_clipSegment].
  double _hi = 0;

  /// The rounded path's arc length at the polyline's arc length [s].
  double map(double s) {
    var j = 0;
    while (j + 1 < _knotS.length && _knotS[j + 1] <= s) {
      j++;
    }
    if (j + 1 == _knotS.length || _knotS[j + 1] == _knotS[j]) {
      return _knotU[j] + (s - _knotS[j]);
    }
    final double t = (s - _knotS[j]) / (_knotS[j + 1] - _knotS[j]);
    return _knotU[j] + t * (_knotU[j + 1] - _knotU[j]);
  }

  /// The rounded arc-length interval [cut] removes ([half] either side of the crossing along its run), or null when
  /// no run of this polyline carries it.
  (double, double)? cut(GraphEdgeCut cut, double half) {
    for (var i = 1; i < p.length ~/ 2; i++) {
      final double x1 = p[2 * i - 2];
      final double y1 = p[2 * i - 1];
      final double x2 = p[2 * i];
      final double y2 = p[2 * i + 1];
      final double along;
      if (cut.vertical) {
        if (x1 != x2 || x1 != cut.x || cut.y <= math.min(y1, y2) || cut.y >= math.max(y1, y2)) {
          continue;
        }
        along = (cut.y - y1).abs();
      } else {
        if (y1 != y2 || y1 != cut.y || cut.x <= math.min(x1, x2) || cut.x >= math.max(x1, x2)) {
          continue;
        }
        along = (cut.x - x1).abs();
      }
      final double at = _s[i - 1] + along;
      return (map(at - half), map(at + half));
    }
    return null;
  }

  /// The rounded arc-length range of the parts of the polyline inside [rect] ((0, 0) when none).
  (double, double) visible(Rect rect) {
    _lo = double.infinity;
    _hi = double.negativeInfinity;
    for (var i = 1; i < p.length ~/ 2; i++) {
      _clipSegment(i, rect);
    }
    return _lo > _hi ? (0, 0) : (map(_lo), map(_hi));
  }

  /// Widens [_lo]–[_hi] to the polyline arc length of segment [i]'s part inside [rect].
  void _clipSegment(int i, Rect rect) {
    final double x1 = p[2 * i - 2];
    final double y1 = p[2 * i - 1];
    final double x2 = p[2 * i];
    final double y2 = p[2 * i + 1];
    // An axis-parallel segment: clip its moving coordinate to the rect, after checking the fixed one.
    final horizontal = y1 == y2;
    final fixed = horizontal ? y1 : x1;
    if (horizontal ? (fixed < rect.top || fixed > rect.bottom) : (fixed < rect.left || fixed > rect.right)) {
      return;
    }
    final a = horizontal ? x1 : y1;
    final b = horizontal ? x2 : y2;
    final double min = horizontal ? rect.left : rect.top;
    final double max = horizontal ? rect.right : rect.bottom;
    if (math.max(a, b) < min || math.min(a, b) > max) {
      return;
    }
    final double from = a.clamp(min, max);
    final double to = b.clamp(min, max);
    final double s1 = _s[i - 1] + (from - a).abs();
    final double s2 = _s[i - 1] + (to - a).abs();
    _lo = math.min(_lo, math.min(s1, s2));
    _hi = math.max(_hi, math.max(s1, s2));
  }

  double _length(int i) {
    final double dx = p[2 * i] - p[2 * i - 2];
    final double dy = p[2 * i + 1] - p[2 * i - 1];
    return math.sqrt(dx * dx + dy * dy);
  }
}
