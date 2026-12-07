// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show RouteGeometry;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'graph_behind_error.dart';
import 'graph_card.dart' show graphLocalDay;
import 'graph_day_axis.dart';
import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'graph_view_model.dart';
import 'minimap_raster_input.dart';
import 'vertical_layout.dart';

/// The minimap (Story 10.16; design graph-view.jsx:440-541, DS ui_kits/desktop/kit.css:155-172): the whole graph in
/// dots on a glass card, the day labels left of [minimapSplit], the viewport band, @ and the selection, and the
/// current-day pill at the band's centre.
///
/// The dots and dotted edges are rasterised once per layout, card size, strip size and theme by [rasterMinimap] through
/// [runRaster] (another isolate by default; one raster in flight, the latest key re-rastered once after it) and
/// painted inside their own `RepaintBoundary`; scrolling, hover and the selection repaint only the overlay. A press or
/// drag jumps the graph vertically (nothing is selected); the wheel and trackpad over it scroll both axes; all of it
/// feeds the shell's calm scrolling.
// WHY: the decoded raster images, the text painters and the hover and press must go with the minimap's element; an
// owner above it would keep them while the minimap is hidden and across a project's reset, and would keep a stale
// hover when the minimap leaves under the pointer.
// ignore: extra_lints/avoid_stateful_widget
class GraphMinimap extends StatefulWidget {
  /// The minimap of [model]'s canvas.
  const GraphMinimap({required this.model, this.runRaster = _isolateRaster, super.key});

  /// The graph's view model: the canvas's [GraphViewModel.minimapSource], the selection and "now".
  final GraphViewModel model;

  /// Runs a raster; tests pass a synchronous one.
  final MinimapRasterRunner runRaster;

  @override
  State<GraphMinimap> createState() => _GraphMinimapState();
}

// The design's constants (graph-view.jsx `minimapSize`, sync #22; DS ui_kits/desktop/kit.css:155-172), CSS px.

/// The strip's inset in the card (kit.css:157, `inset:12px 8px`).
const minimapStripInset = EdgeInsets.symmetric(vertical: 12, horizontal: 8);

/// The split between the day labels (left) and the graph's dots (right) (`MINI_SPLIT`).
const double minimapSplit = 58;

/// The largest x scale (`MINI_KX`): one column ≈ 12 px.
const _kxMax = 0.04;

/// The graph part's padding on either side (`MINI_PAD`).
const double _pad = 8;

/// The graph part's least and largest width (`MINI_GW_MIN`, `MINI_GW_MAX`).
const double _graphMin = 60;
const double _graphMax = 160;

/// The least height of one pitch on the strip (`MINI_MIN_PITCH`): a taller history scrolls the minimap.
const double minimapMinPitch = 2;

/// The minimap's size for a graph whose laid-out card centres span `span` px in x (Story 10.31, design graph-view.jsx
/// `minimapSize`): the graph part [graph] = clamp(span · 0.04 + 16, 60, 160), the [strip] = 58 + graph, the [card] =
/// strip + 16 and the x scale [kx] (0.04, less once the graph part is full).
@immutable
class MinimapSize {
  /// The size for [span].
  factory MinimapSize.of(double span) {
    final double graph = (span * _kxMax + 2 * _pad).clamp(_graphMin, _graphMax);
    final double strip = minimapSplit + graph;
    return MinimapSize._(graph, strip, span > 0 ? math.min(_kxMax, (graph - 2 * _pad) / span) : 0);
  }

  const MinimapSize._(this.graph, this.strip, this.kx);

  /// The graph part's width.
  final double graph;

  /// The strip's width.
  final double strip;

  /// The x scale.
  final double kx;

  /// The card's width.
  double get card => strip + 2 * _pad;
}

/// The card width without a graph: the token `--minimap-w` (134).
final double minimapDefaultCardWidth = MinimapSize.of(0).card;

/// What the canvas hands the minimap (Story 10.16): its layout, rows, metrics, route geometry (null while routing),
/// insets and scroll controllers.
@immutable
class GraphMinimapFrame {
  /// A frame of one canvas build.
  const GraphMinimapFrame({
    required this.layout,
    required this.rows,
    required this.metrics,
    required this.geometry,
    required this.insets,
    required this.vertical,
    required this.horizontal,
  });

  /// The layout shown.
  final GraphLayout layout;

  /// The canvas's rows.
  final VerticalLayout rows;

  /// The card size.
  final GraphMetrics metrics;

  /// The router's geometry, null while it is being routed.
  final RouteGeometry? geometry;

  /// The plane's live margins.
  final EdgeInsets insets;

  /// The canvas's vertical scroll controller.
  final ScrollController vertical;

  /// The canvas's horizontal scroll controller.
  final ScrollController horizontal;

  @override
  int get hashCode => Object.hash(
    identityHashCode(layout),
    identityHashCode(rows),
    metrics,
    identityHashCode(geometry),
    insets,
    identityHashCode(vertical),
    identityHashCode(horizontal),
  );

  @override
  bool operator ==(Object other) =>
      other is GraphMinimapFrame &&
      identical(other.layout, layout) &&
      identical(other.rows, rows) &&
      other.metrics == metrics &&
      identical(other.geometry, geometry) &&
      other.insets == insets &&
      identical(other.vertical, vertical) &&
      identical(other.horizontal, horizontal);
}

/// The canvas's current [GraphMinimapFrame] for the minimap in the shell's sibling slot (Story 10.16): the canvas
/// [publish]es after each build that changed it, and [retract]s on dispose.
class GraphMinimapSource extends ChangeNotifier {
  final _cardWidth = ValueNotifier<double>(minimapDefaultCardWidth);

  GraphMinimapFrame? _frame;
  var _disposed = false;

  // The x extent of the laid-out nodes' centres, per layout and metrics.
  GraphLayout? _extentLayout;
  GraphMetrics? _extentMetrics;
  (double, double) _extent = (0, 0);

  /// The current frame, null without a canvas.
  GraphMinimapFrame? get frame => _frame;

  /// The min and max centre x of the current frame's laid-out nodes; (0, 0) without any.
  (double, double) get extent => _extent;

  /// The minimap card's width for the current frame (Story 10.31): it follows the columns; [minimapDefaultCardWidth]
  /// without a frame. Notifies only when it changes.
  ValueListenable<double> get cardWidth => _cardWidth;

  /// Makes [frame] current; notifies only when it changed.
  void publish(GraphMinimapFrame frame) {
    if (_disposed || frame == _frame) {
      return;
    }
    _frame = frame;
    if (!identical(_extentLayout, frame.layout) || _extentMetrics != frame.metrics) {
      _extentLayout = frame.layout;
      _extentMetrics = frame.metrics;
      _extent = _extentOf(frame.layout, frame.metrics);
    }
    final (double x0, double x1) = _extent;
    // Published after the canvas's build: the shell rebuilds on the next frame.
    _cardWidth.value = MinimapSize.of(x1 - x0).card;
    notifyListeners();
  }

  /// Drops the frame of the canvas scrolled by [vertical], if it is still the current one. Called from the canvas's
  /// dispose, so its listeners hear it after a microtask, never while the tree is locked.
  void retract(ScrollController vertical) {
    if (_disposed || !identical(_frame?.vertical, vertical)) {
      return;
    }
    _frame = null;
    scheduleMicrotask(() {
      if (!_disposed) {
        _cardWidth.value = minimapDefaultCardWidth;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    // The model that owns it outlives the project in the kept messages; the canvas retracts too late.
    _frame = null;
    _extentLayout = null;
    _cardWidth.dispose();
    super.dispose();
  }
}

/// A year boundary on the minimap in plane coordinates (Story 10.31): at `y`, `year` above it and `below` under it
/// (null at the history's oldest day, which opens its first year).
typedef MinimapYear = ({double y, int year, int? below});

/// The minimap's day labels in plane coordinates, ascending y (Story 10.16), with the year boundaries (ascending y,
/// Story 10.31).
@immutable
class MinimapLabels {
  /// Labels at [ys] reading [texts].
  const MinimapLabels(
    this.ys,
    this.texts, {
    required this.free,
    this.years = const <MinimapYear>[],
    this.nowYear,
    this.yearTexts = const <int, String>{},
  });

  /// No labels.
  static const empty = MinimapLabels(<double>[], <String>[], free: false);

  /// Each year of [years] as its label text.
  final Map<int, String> yearTexts;

  /// The year boundaries, ascending y: the topmost first.
  final List<MinimapYear> years;

  /// The current year at the layout's offset; a history that lies in it alone gets no sticky header.
  final int? nowYear;

  /// Each label's centre y in plane coordinates, ascending.
  final List<double> ys;

  /// Each label's text.
  final List<String> texts;

  /// Whether these are Free's day buckets (a day's label sits at its bottom) rather than Compact's rows.
  final bool free;

  /// The number of labels.
  int get length => ys.length;
}

/// The minimap's day labels of [layout] mapped by [rows] (graph-view.jsx:445-459):
/// - **Free:** one label per [GraphDayAxis] day at its label y, reading [graphDayLabel] of the bucket; the axis's year
///   boundaries (Story 10.31);
/// - **Compact:** per row the newest timestamp of its laid-out nodes (the root and nodes without one left out); a row
///   gets a label at its card centre only when its day ([graphLocalDay]) is older than the last label's; a year
///   boundary midway between two labels of different years.
MinimapLabels minimapLabels(
  GraphLayout layout,
  VerticalLayout rows, {
  required AppLocalizations strings,
  required int nowMs,
}) {
  final int nowYear = graphYearOf(nowMs, utcOffsetMinutes: layout.utcOffsetMinutes);
  if (layout.mode == GraphMode.free) {
    return _freeLabels(layout, rows, strings, nowMs: nowMs, nowYear: nowYear);
  }
  return _compactLabels(layout, rows, strings, nowMs: nowMs, nowYear: nowYear);
}

/// The day the minimap names at plane y [planeY] (graph-view.jsx:495-499): Free, the first label at or below
/// `planeY − 1`, else the last; Compact, the last label at or above `planeY + 1`, else the first. Null without labels.
String? minimapDayAt(MinimapLabels labels, double planeY) {
  if (labels.length == 0) {
    return null;
  }
  final List<String> texts = labels.texts;
  if (labels.free) {
    for (var i = 0; i < labels.length; i++) {
      if (labels.ys[i] >= planeY - 1) {
        return texts[i];
      }
    }
    return texts.last;
  }
  String pick = texts.first;
  for (var i = 0; i < labels.length && labels.ys[i] <= planeY + 1; i++) {
    pick = texts[i];
  }
  return pick;
}

/// Runs [rasterMinimap] somewhere; the default is another isolate.
typedef MinimapRasterRunner = Future<Uint8List> Function(MinimapRasterInput input);

/// The raster input of [frame] on a strip [stripHeight] CSS px tall at [dpr] (Story 10.16): the laid-out nodes' plane
/// centres (x the card's centre, y `rows.top + cardHeight / 2`), the route polylines (none while
/// [GraphMinimapFrame.geometry] is null), the plane → device map and the colours [faint] (the out layer), [text] (the
/// in layer's nodes) and [muted] (its edges), each 0xAARRGGBB. The raster is the strip's width and covers the content
/// window [windowTop] (content px) down [windowHeight] (default the strip's height) — Story 10.31: a history taller
/// than the strip rasters at most three strip heights around the visible part.
MinimapRasterInput minimapRasterInput(
  GraphMinimapFrame frame,
  double stripHeight,
  double dpr, {
  required int faint,
  required int text,
  required int muted,
  double windowTop = 0,
  double? windowHeight,
}) {
  final GraphLayout layout = frame.layout;
  final GraphMetrics metrics = frame.metrics;
  final VerticalLayout rows = frame.rows;
  final mapping = MinimapMapping.of(frame, stripHeight, _extentOf(layout, metrics));
  final nodes = <int>[
    for (var node = 0; node < layout.nodeCount; node++)
      if (_laidOut(layout, node)) node,
  ];
  final xs = Float64List(nodes.length);
  final ys = Float64List(nodes.length);
  final stacks = Uint8List(nodes.length);
  for (var i = 0; i < nodes.length; i++) {
    final int node = nodes[i];
    xs[i] = metrics.x(layout.colOf(node)) + metrics.cardWidth / 2;
    ys[i] = rows.top(node) + metrics.cardHeight / 2;
    stacks[i] = layout.isStackNode(node) ? 1 : 0;
  }
  final (Int32List edgeStarts, Float64List edgePoints) = _centredEdges(frame);
  return MinimapRasterInput(
    nodeXs: xs,
    nodeYs: ys,
    nodeStacks: stacks,
    edgeStarts: edgeStarts,
    edgePoints: edgePoints,
    ax: dpr * (mapping.strip - 4 - mapping.x1 * mapping.kx),
    bx: dpr * mapping.kx,
    ay: dpr * (mapping.top * mapping.k - windowTop),
    by: dpr * mapping.k,
    dpr: dpr,
    width: (mapping.strip * dpr).round(),
    height: ((windowHeight ?? stripHeight) * dpr).round(),
    outNode: faint,
    outEdge: faint,
    inNode: text,
    inEdge: muted,
  );
}

/// The plane → strip map of one frame and strip height (graph-view.jsx `GraphMinimap`, sync #22): x through
/// [MinimapSize], y at `k = max(stripH / total, 2 / pitch)`; content [over] the strip's height scrolls by [msOf].
@immutable
class MinimapMapping {
  const MinimapMapping._(this.k, this.kx, this.x1, this.top, this.strip, this.stripHeight, this.over);

  /// [frame]'s map onto a strip [stripHeight] tall, with the laid-out nodes' centre x [extent] (min, max).
  factory MinimapMapping.of(GraphMinimapFrame frame, double stripHeight, (double, double) extent) {
    final (double x0, double x1) = extent;
    final size = MinimapSize.of(x1 - x0);
    final EdgeInsets insets = frame.insets;
    final double total = math.max(1, frame.rows.contentHeight + insets.top + insets.bottom);
    final GraphMetrics metrics = frame.metrics;
    final double pitch = metrics.cardHeight + metrics.gapY;
    final double k = math.max(stripHeight / total, minimapMinPitch / pitch);
    final double over = math.max(0, total * k - stripHeight);
    return MinimapMapping._(k, size.kx, x1, insets.top, size.strip, stripHeight, over);
  }

  /// Strip px per plane px in y.
  final double k;

  /// Strip px per plane px in x.
  final double kx;

  /// The rightmost centre x.
  final double x1;

  /// The plane's top inset.
  final double top;

  /// The strip's width.
  final double strip;

  /// The strip's height.
  final double stripHeight;

  /// How far the content overflows the strip: the minimap's scroll range.
  final double over;

  /// The content's height on the strip.
  double get contentHeight => stripHeight + over;

  @override
  int get hashCode => Object.hash(k, kx, x1, top, strip, stripHeight, over);

  /// The strip x of plane x [x].
  double mx(double x) => strip - 4 - (x1 - x) * kx;

  /// The content y of plane y [y]; the strip y is this less [msOf].
  double my(double y) => (y + top) * k;

  /// The plane y of strip y [sy] at scroll offset [ms].
  double planeY(double sy, double ms) => (sy + ms) / math.max(k, 1e-6) - top;

  /// The minimap's scroll offset at the canvas's [position]: 0 at the top to [over] at the bottom, in proportion.
  double msOf(ScrollPosition position) {
    if (over == 0 || !position.hasPixels || !position.hasContentDimensions) {
      return 0;
    }
    return over * (position.pixels / math.max(1, position.maxScrollExtent)).clamp(0, 1);
  }

  @override
  bool operator ==(Object other) =>
      other is MinimapMapping &&
      other.k == k &&
      other.kx == kx &&
      other.x1 == x1 &&
      other.top == top &&
      other.strip == strip &&
      other.stripHeight == stripHeight &&
      other.over == over;
}

/// The canvas scroll offset for a press at strip y [sy] while the minimap stood at scroll offset [ms], dragged [dy]
/// since (Story 10.31, graph-view.jsx `jump`): the band centres on what the strip showed under the press — the day
/// its hover pill names (Ralph 2026-11-07: a click on "Aug 6" went to March) — `(pixels + c0) · k = sy + ms` with
/// `c0 = top + (viewport − top − bottom) / 2`; a drag then moves the band with the pointer, `k − over / range` strip
/// px per canvas px as the strip scrolls along. Clamped to the scroll range.
double minimapJumpTarget(
  MinimapMapping mapping,
  double sy, {
  required double ms,
  required double viewport,
  required double maxScrollExtent,
  required EdgeInsets insets,
  double dy = 0,
}) {
  final double range = math.max(1, maxScrollExtent);
  final double c0 = insets.top + (viewport - insets.top - insets.bottom) / 2;
  final double target =
      (sy + ms) / math.max(mapping.k, 1e-6) - c0 + dy / math.max(mapping.k - mapping.over / range, 1e-6);
  return target.clamp(0, math.max(0, maxScrollExtent));
}

Future<Uint8List> _isolateRaster(MinimapRasterInput input) => Isolate.run(() => rasterMinimap(input));

/// [day]'s minimap label in [layout]'s time zone.
String _dayLabel(GraphLayout layout, AppLocalizations strings, {required int day, required int nowMs}) =>
    graphDayLabel(strings, day, nowMs: nowMs, utcOffsetMinutes: layout.utcOffsetMinutes);

/// Each year of [years] (above and below each boundary) as its label text.
Map<int, String> _yearTexts(AppLocalizations strings, List<MinimapYear> years) => <int, String>{
  for (final MinimapYear y in years) ...<int, String>{
    y.year: graphYearLabel(strings, y.year),
    if (y.below case final int below) below: graphYearLabel(strings, below),
  },
};

/// Free's minimap labels: one per [GraphDayAxis] day at its label y, with the axis's year boundaries.
MinimapLabels _freeLabels(
  GraphLayout layout,
  VerticalLayout rows,
  AppLocalizations strings, {
  required int nowMs,
  required int nowYear,
}) {
  final axis = GraphDayAxis.of(layout, rows);
  final years = <MinimapYear>[
    for (final GraphAxisYear y in axis.years.reversed) (y: y.y, year: y.year, below: y.below),
  ];
  // The axis lists its days oldest first (y decreasing); the minimap reads them top-down.
  return MinimapLabels(
    <double>[for (int b = axis.length - 1; b >= 0; b--) axis.labelYs[b]],
    <String>[for (int b = axis.length - 1; b >= 0; b--) _dayLabel(layout, strings, day: axis.values[b], nowMs: nowMs)],
    free: true,
    years: years,
    nowYear: nowYear,
    yearTexts: _yearTexts(strings, years),
  );
}

/// Compact's minimap labels: a row's card centre when its newest day is older than the last label's, and a year
/// boundary midway between two labels of different years.
MinimapLabels _compactLabels(
  GraphLayout layout,
  VerticalLayout rows,
  AppLocalizations strings, {
  required int nowMs,
  required int nowYear,
}) {
  final int offset = layout.utcOffsetMinutes;
  final Map<int, int> newest = _newestPerRow(layout);
  // A higher row lies higher up: descending rows are ascending y.
  final List<int> order = newest.keys.toList()..sort((a, b) => b.compareTo(a));
  final ys = <double>[];
  final texts = <String>[];
  final labelYears = <int>[];
  double last = double.infinity;
  final double half = rows.metrics.cardHeight / 2;
  for (final row in order) {
    final int day = graphLocalDay(newest[row]!, utcOffsetMinutes: offset);
    if (day < last) {
      last = day.toDouble();
      ys.add(rows.topOfRow(row) + half);
      texts.add(_dayLabel(layout, strings, day: day, nowMs: nowMs));
      labelYears.add(graphYearOf(day, utcOffsetMinutes: offset));
    }
  }
  final years = <MinimapYear>[
    for (var i = 1; i < ys.length; i++)
      if (labelYears[i] != labelYears[i - 1])
        (y: (ys[i - 1] + ys[i]) / 2, year: labelYears[i - 1], below: labelYears[i]),
    if (ys.isNotEmpty) (y: ys.last, year: labelYears.last, below: null),
  ];
  return MinimapLabels(ys, texts, free: false, years: years, nowYear: nowYear, yearTexts: _yearTexts(strings, years));
}

/// Per row of [layout], the newest timestamp of its laid-out nodes (the root and nodes without one left out).
Map<int, int> _newestPerRow(GraphLayout layout) {
  final int? root = layout.rootIndex;
  final newest = <int, int>{};
  for (var node = 0; node < layout.nodeCount; node++) {
    final int row = layout.rowOf(node);
    final int? ts = layout.timestampOf(node);
    if (row < 0 || layout.isFolded(node) || node == root || ts == null) {
      continue;
    }
    final int? seen = newest[row];
    if (seen == null || ts > seen) {
      newest[row] = ts;
    }
  }
  return newest;
}

/// The minimap's scroll offset for [frame] under [mapping]: 0 while the canvas has no position.
double _msOf(GraphMinimapFrame frame, MinimapMapping mapping) {
  final ScrollController vertical = frame.vertical;
  return vertical.hasClients ? mapping.msOf(vertical.position) : 0;
}

/// Whether [node] has a place on the plane (not a folded stack member).
bool _laidOut(GraphLayout layout, int node) => layout.rowOf(node) >= 0 && !layout.isFolded(node);

/// The min and max centre x of [layout]'s laid-out nodes; (0, 0) without any.
(double, double) _extentOf(GraphLayout layout, GraphMetrics metrics) {
  double x0 = double.infinity;
  double x1 = double.negativeInfinity;
  for (var node = 0; node < layout.nodeCount; node++) {
    if (_laidOut(layout, node)) {
      final double x = metrics.x(layout.colOf(node)) + metrics.cardWidth / 2;
      x0 = math.min(x0, x);
      x1 = math.max(x1, x);
    }
  }
  return x0.isFinite ? (x0, x1) : (0, 0);
}

/// The raster's key: a change re-rasters (Story 10.16); [windowTop] and [windowHeight] are the content window it
/// covers (Story 10.31), [width] × [height] its device pixels.
@immutable
class _RasterKey {
  const _RasterKey(
    this.frame,
    this.top,
    this.bottom,
    this.stripHeight,
    this.windowTop,
    this.windowHeight,
    this.width,
    this.height,
    this.dpr,
    this.colors,
  );

  final GraphMinimapFrame frame;
  final double top;
  final double bottom;
  final double stripHeight;
  final double windowTop;
  final double windowHeight;
  final int width;
  final int height;
  final double dpr;
  final (int, int, int) colors;

  @override
  int get hashCode => Object.hash(
    identityHashCode(frame.layout),
    identityHashCode(frame.rows),
    frame.metrics,
    identityHashCode(frame.geometry),
    top,
    bottom,
    stripHeight,
    windowTop,
    windowHeight,
    width,
    height,
    dpr,
    colors,
  );

  @override
  bool operator ==(Object other) {
    if (other is! _RasterKey) {
      return false;
    }
    final GraphMinimapFrame otherFrame = other.frame;
    return identical(otherFrame.layout, frame.layout) &&
        identical(otherFrame.rows, frame.rows) &&
        otherFrame.metrics == frame.metrics &&
        identical(otherFrame.geometry, frame.geometry) &&
        other.top == top &&
        other.bottom == bottom &&
        other.stripHeight == stripHeight &&
        other.windowTop == windowTop &&
        other.windowHeight == windowHeight &&
        other.width == width &&
        other.height == height &&
        other.dpr == dpr &&
        other.colors == colors;
  }
}

enum _Text { label, pill, hoverPill, year }

class _GraphMinimapState extends State<GraphMinimap> {
  final _view = _MinimapController();

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => _MinimapCard(view: _view, model: widget.model, runRaster: widget.runRaster),
  );
}

/// What the minimap owns beside its model: the hover, the press a drag moves from, the raster window, the labels, the
/// raster requests and images, and the text painters. The strip's build hands in the canvas's [source] and, with
/// [request], the raster runner; the shell comes in with each pointer event. It notifies where the minimap used to
/// rebuild.
class _MinimapController extends ChangeNotifier {
  static Future<ui.Image> _image(Uint8List pixels, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(pixels, width, height, ui.PixelFormat.rgba8888, completer.complete);
    return completer.future;
  }

  static void _scrollBy(ScrollController controller, double delta) {
    if (delta == 0 || !controller.hasClients) {
      return;
    }
    final ScrollPosition position = controller.position;
    controller.jumpTo((position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  /// The strip y the pointer hovers, null while it is elsewhere or a button is down.
  final hover = ValueNotifier<double?>(null);

  // The text painters, per text and kind, kept while the colours stay.
  final _texts = <String, TextPainter>{};

  /// The height of the strip the last build laid out; the pointer handlers read their events against it.
  double stripHeight = 0;

  /// The canvas's source the strip last laid out; the pointer and scroll handlers read their frame from it.
  late GraphMinimapSource source;

  // The raster runner the raster continuations start the next raster with; the last one handed in.
  late MinimapRasterRunner _runRaster;

  // The press a drag moves from: where it was and the minimap's scroll offset then; null while no button is down.
  ({double sy, double ms})? _press;

  // The content window the raster covers (Story 10.31), per mapping; the canvas controller watched for leaving it.
  MinimapMapping? _windowMapping;
  double _windowTop = 0;
  double _windowHeight = 0;
  ScrollController? _watched;

  // The labels, per rows, "now" and strings.
  VerticalLayout? _labelRows;
  int? _labelNow;
  AppLocalizations? _labelStrings;
  MinimapLabels _labels = MinimapLabels.empty;

  // The raster: the wanted key and its input, the last one rastered, one in flight, the images shown.
  ({_RasterKey key, ValueGetter<MinimapRasterInput> input})? _wanted;
  _RasterKey? _done;
  var _running = false;
  ui.Image? _out;
  ui.Image? _in;
  _RasterKey? _shown;

  // The colours [_texts] were laid out with.
  ZsColors? _textColors;

  // A raster or a decode may still finish after the controller is disposed.
  var _disposed = false;

  /// The outer raster layer shown.
  ui.Image? get outLayer => _out;

  /// The inner raster layer shown.
  ui.Image? get inLayer => _in;

  /// The key of the raster shown.
  _RasterKey? get shown => _shown;

  /// The text painter for [text] of [kind] in [colors], cached while the colours stay.
  TextPainter textPainter(String text, _Text kind, ZsColors colors) {
    if (!identical(_textColors, colors)) {
      _clearTexts();
      _textColors = colors;
    }
    return _texts.putIfAbsent('${kind.index}:$text', () {
      final TextStyle style = switch (kind) {
        _Text.label => ZsType.id.copyWith(fontSize: ZsType.fsXs, color: colors.textDim),
        _Text.pill => ZsType.id.copyWith(
          fontWeight: FontWeight.w600,
          fontVariations: const <ui.FontVariation>[ui.FontVariation.weight(600)],
          color: colors.text,
        ),
        _Text.hoverPill => ZsType.id.copyWith(color: colors.textMuted),
        _Text.year => graphYearStyle(colors),
      };
      return TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    });
  }

  /// Watches [controller] for a scroll that leaves the raster window.
  void watch(ScrollController controller) {
    if (identical(_watched, controller)) {
      return;
    }
    _watched?.removeListener(_scrolled);
    _watched = controller..addListener(_scrolled);
  }

  /// The day labels of [frame] in [strings] at [nowMs], recomputed when the rows, "now" or the strings change.
  MinimapLabels labelsOf(GraphMinimapFrame frame, AppLocalizations strings, int nowMs) {
    if (!identical(_labelRows, frame.rows) || _labelNow != nowMs || !identical(_labelStrings, strings)) {
      _labelRows = frame.rows;
      _labelNow = nowMs;
      _labelStrings = strings;
      _labels = minimapLabels(frame.layout, frame.rows, strings: strings, nowMs: nowMs);
    }
    return _labels;
  }

  /// Asks for the raster of [frame] under [mapping] at [dpr] in [colors] through [runRaster], unless it is the one
  /// already wanted.
  void request(
    GraphMinimapFrame frame,
    MinimapMapping mapping,
    double dpr,
    ZsColors colors,
    MinimapRasterRunner runRaster,
  ) {
    _runRaster = runRaster;
    final (double windowTop, double windowHeight) = _windowFor(mapping, _msOf(frame, mapping));
    final int width = (mapping.strip * dpr).round();
    final int height = (windowHeight * dpr).round();
    if (width <= 0 || height <= 0) {
      return;
    }
    final (int, int, int) ink = (colors.textFaint.toARGB32(), colors.text.toARGB32(), colors.textMuted.toARGB32());
    final EdgeInsets insets = frame.insets;
    final key = _RasterKey(
      frame,
      insets.top,
      insets.bottom,
      mapping.stripHeight,
      windowTop,
      windowHeight,
      width,
      height,
      dpr,
      ink,
    );
    if (key == _wanted?.key) {
      return;
    }
    _wanted = (
      key: key,
      input: () => minimapRasterInput(
        frame,
        mapping.stripHeight,
        dpr,
        faint: ink.$1,
        text: ink.$2,
        muted: ink.$3,
        windowTop: windowTop,
        windowHeight: windowHeight,
      ),
    );
    _pump();
  }

  /// The pointer moved over the strip: the hover follows it while no button is down.
  void hovered(PointerHoverEvent event) {
    if (_press == null) {
      hover.value = event.localPosition.dy;
    }
  }

  /// The pointer left the strip.
  void exited(PointerExitEvent _) => hover.value = null;

  /// A primary press jumps the graph to what it points at; the [shell]'s calm scrolling hears it.
  void pointerDown(PointerDownEvent event, ShellController? shell) {
    if (event.buttons & kPrimaryButton == 0) {
      return;
    }
    final ({double sy, double ms}) press = _pressAt(event.localPosition.dy, stripHeight);
    _press = press;
    hover.value = null;
    shell?.reportUserScroll(40);
    _jump(press, 0, stripHeight);
  }

  /// A drag moves the jump with the pointer; the [shell]'s calm scrolling hears it.
  void pointerMove(PointerMoveEvent event, ShellController? shell) {
    if (_press case final press?) {
      shell?.reportUserScroll(40);
      _jump(press, event.localPosition.dy - press.sy, stripHeight);
    }
  }

  /// The press ended or was cancelled.
  void pointerEnd(PointerEvent _) => _press = null;

  /// The wheel over the strip scrolls both axes of the graph; the [shell]'s calm scrolling hears it.
  void pointerSignal(PointerSignalEvent event, ShellController? shell) {
    if (event is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (event) => _scroll((event as PointerScrollEvent).scrollDelta, shell),
      );
    }
  }

  /// The trackpad over the strip scrolls both axes of the graph; the [shell]'s calm scrolling hears it.
  void panZoomUpdate(PointerPanZoomUpdateEvent event, ShellController? shell) => _scroll(-event.panDelta, shell);

  @override
  void dispose() {
    _disposed = true;
    _watched?.removeListener(_scrolled);
    hover.dispose();
    _out?.dispose();
    _in?.dispose();
    _clearTexts();
    super.dispose();
  }

  void _clearTexts() {
    for (final TextPainter painter in _texts.values) {
      painter.dispose();
    }
    _texts.clear();
  }

  /// The content window to raster for [mapping] at scroll offset [ms]: the whole strip while nothing overflows, else
  /// at most three strip heights around the visible strip; re-centred once the visible strip comes within half a
  /// strip height of an edge that is not the content's, so a fast scroll finds the next raster ready.
  (double, double) _windowFor(MinimapMapping mapping, double ms) {
    final double h = mapping.stripHeight;
    final double height = mapping.over == 0 ? h : math.min(mapping.contentHeight, 3 * h);
    if (mapping == _windowMapping && _windowHeight == height && _comfortable(mapping, ms)) {
      return (_windowTop, _windowHeight);
    }
    _windowMapping = mapping;
    _windowHeight = height;
    _windowTop = mapping.over == 0 ? 0 : (ms - h).clamp(0, mapping.contentHeight - height);
    return (_windowTop, _windowHeight);
  }

  /// Whether the visible strip at [ms] keeps half a strip height from each window edge that is not the content's.
  bool _comfortable(MinimapMapping mapping, double ms) {
    final double margin = mapping.stripHeight / 2;
    final double bottom = _windowTop + _windowHeight;
    final bool top = _windowTop <= .5 || ms >= _windowTop + margin;
    final bool end = bottom >= mapping.contentHeight - .5 || ms + mapping.stripHeight <= bottom - margin;
    return top && end;
  }

  void _scrolled() {
    final MinimapMapping? mapping = _windowMapping;
    final GraphMinimapFrame? frame = source.frame;
    if (mapping == null || frame == null || mapping.over == 0) {
      return;
    }
    if (!_comfortable(mapping, _msOf(frame, mapping))) {
      notifyListeners();
    }
  }

  void _pump() {
    final ({_RasterKey key, ValueGetter<MinimapRasterInput> input})? wanted = _wanted;
    if (_running || wanted == null || wanted.key == _done) {
      return;
    }
    _running = true;
    final _RasterKey key = wanted.key;
    unawaited(
      _runRaster(wanted.input()).then(
        (bytes) => _rastered(key, bytes),
        onError: (Object error, StackTrace stack) {
          _running = false;
          _done = key; // Not retried: the same input fails again.
          FlutterError.reportError(
            FlutterErrorDetails(exception: error, stack: stack, library: 'zanshin minimap'),
          );
          // A newer key requested meanwhile still rasters.
          if (!_disposed) {
            _pump();
          }
        },
      ),
    );
  }

  void _rastered(_RasterKey key, Uint8List bytes) {
    _running = false;
    if (_disposed) {
      return;
    }
    // A superseded result is dropped; the latest key rasters once now.
    if (key == _wanted?.key) {
      _done = key;
      unawaited(_decode(key, bytes));
    }
    _pump();
  }

  Future<void> _decode(_RasterKey key, Uint8List bytes) async {
    final int n = key.width * key.height * 4;
    final List<ui.Image> images = await Future.wait(<Future<ui.Image>>[
      _image(Uint8List.sublistView(bytes, 0, n), key.width, key.height),
      _image(Uint8List.sublistView(bytes, n, 2 * n), key.width, key.height),
    ]);
    if (_disposed || key != _done) {
      for (final image in images) {
        image.dispose();
      }
      return;
    }
    _out?.dispose();
    _in?.dispose();
    _out = images.first;
    _in = images[1];
    _shown = key;
    notifyListeners();
  }

  /// The press at strip y [sy] of a strip [stripHeight] tall, with the minimap's scroll offset at the event.
  ({double sy, double ms}) _pressAt(double sy, double stripHeight) {
    final GraphMinimapFrame? frame = source.frame;
    return (sy: sy, ms: frame == null ? 0 : _msOf(frame, MinimapMapping.of(frame, stripHeight, source.extent)));
  }

  /// Jumps the graph to what [press] pointed at, dragged [dy] since ([minimapJumpTarget]), on a strip [stripHeight]
  /// tall, read against the frame current at the event (a scroll may have changed the insets since the last build).
  void _jump(({double sy, double ms}) press, double dy, double stripHeight) {
    final GraphMinimapFrame? frame = source.frame;
    if (frame == null) {
      return;
    }
    final ScrollController vertical = frame.vertical;
    if (!vertical.hasClients) {
      return;
    }
    final ScrollPosition position = vertical.position;
    vertical.jumpTo(
      minimapJumpTarget(
        MinimapMapping.of(frame, stripHeight, source.extent),
        press.sy,
        ms: press.ms,
        viewport: position.viewportDimension,
        maxScrollExtent: position.maxScrollExtent,
        insets: frame.insets,
        dy: dy,
      ),
    );
  }

  void _scroll(Offset delta, ShellController? shell) {
    final GraphMinimapFrame? frame = source.frame;
    if (frame == null) {
      return;
    }
    _scrollBy(frame.horizontal, delta.dx);
    _scrollBy(frame.vertical, delta.dy);
    shell?.reportUserScroll(delta.dx.abs() + delta.dy.abs());
  }
}

/// The glass card with the strip and, above the clipping glass, the day pills.
class _MinimapCard extends StatelessWidget {
  const _MinimapCard({required this.view, required this.model, required this.runRaster});

  final _MinimapController view;
  final GraphViewModel model;
  final MinimapRasterRunner runRaster;

  @override
  Widget build(BuildContext context) {
    final listenable = Listenable.merge(<Listenable>[model, model.now, model.minimapSource]);
    return Semantics(
      container: true,
      label: context.l10n.graphMinimap,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          ZsGlass(
            fill: ZsGlassFill.strong,
            blur: ZsGlassBlur.strong,
            radius: ZsMetrics.of(context).radiusIsland,
            child: Padding(
              // The strip's inset counts from the card's outer edge; the glass lays its child out inside its border.
              padding: minimapStripInset - const EdgeInsets.all(ZsSurface.borderWidth),
              child: ListenableBuilder(
                listenable: listenable,
                // Inside the glass: an opacity above it would switch its blur off.
                builder: (context, _) => GraphBehindError(
                  error: model.error,
                  child: LayoutBuilder(
                    builder: (context, constraints) =>
                        _MinimapStrip(view: view, model: model, runRaster: runRaster, size: constraints.biggest),
                  ),
                ),
              ),
            ),
          ),
          // The day pills above the clipping glass, on the strip's own coordinates.
          Positioned.fill(
            child: IgnorePointer(
              child: Padding(
                padding: minimapStripInset,
                child: ListenableBuilder(
                  listenable: listenable,
                  builder: (context, _) => GraphBehindError(
                    error: model.error,
                    child: LayoutBuilder(
                      builder: (context, constraints) =>
                          _MinimapPills(view: view, model: model, size: constraints.biggest),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The day pills on the strip's coordinates.
class _MinimapPills extends StatelessWidget {
  const _MinimapPills({required this.view, required this.model, required this.size});

  final _MinimapController view;
  final GraphViewModel model;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final GraphMinimapSource source = model.minimapSource;
    final GraphMinimapFrame? frame = source.frame;
    if (frame == null || size.isEmpty) {
      return const SizedBox.expand();
    }
    final ZsColors colors = ZsColors.of(context);
    return CustomPaint(
      size: size,
      painter: _OverlayPainter(
        frame: frame,
        mapping: MinimapMapping.of(frame, size.height, source.extent),
        inLayer: null,
        raster: null,
        labels: view.labelsOf(frame, context.l10n, model.now.value),
        selected: null,
        workingCopy: null,
        hover: view.hover,
        colors: colors,
        text: (text, kind) => view.textPainter(text, kind, colors),
        pills: true,
      ),
    );
  }
}

/// The strip: the band, the raster, the overlay and the pointer handling.
class _MinimapStrip extends StatelessWidget {
  const _MinimapStrip({required this.view, required this.model, required this.runRaster, required this.size});

  final _MinimapController view;
  final GraphViewModel model;
  final MinimapRasterRunner runRaster;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final GraphMinimapSource source = view.source = model.minimapSource;
    final GraphMinimapFrame? frame = source.frame;
    if (frame == null || size.isEmpty) {
      return const SizedBox.expand();
    }
    final ZsColors colors = ZsColors.of(context);
    final mapping = MinimapMapping.of(frame, size.height, source.extent);
    view
      ..stripHeight = size.height
      ..watch(frame.vertical)
      ..request(frame, mapping, MediaQuery.devicePixelRatioOf(context), colors, runRaster);
    final MinimapLabels labels = view.labelsOf(frame, context.l10n, model.now.value);
    final GraphLayout layout = frame.layout;
    final String? selected = model.selected;
    final int? at = layout.workingCopyIndex;
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onHover: view.hovered,
      onExit: view.exited,
      child: _StripListener(
        view: view,
        child: CustomPaint(
          size: size,
          painter: _BandPainter(frame: frame, mapping: mapping, color: colors.flHover),
          foregroundPainter: _OverlayPainter(
            frame: frame,
            mapping: mapping,
            inLayer: view.inLayer,
            raster: view.shown,
            labels: labels,
            selected: selected == null ? null : layout.placeOfKey(selected),
            workingCopy: at == null ? null : layout.placeOfKey(layout.keyOf(at)),
            hover: view.hover,
            colors: colors,
            text: (text, kind) => view.textPainter(text, kind, colors),
          ),
          child: RepaintBoundary(
            child: CustomPaint(
              size: size,
              painter: _RasterPainter(view.outLayer, raster: view.shown, frame: frame, mapping: mapping),
            ),
          ),
        ),
      ),
    );
  }
}

/// The strip's pointer handling: press, drag, release, wheel and trackpad scroll, routed to [view].
class _StripListener extends StatelessWidget {
  const _StripListener({required this.view, required this.child});

  final _MinimapController view;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) => view.pointerDown(event, ShellScope.maybeOf(context)),
    onPointerMove: (event) => view.pointerMove(event, ShellScope.maybeOf(context)),
    onPointerUp: view.pointerEnd,
    onPointerCancel: view.pointerEnd,
    onPointerSignal: (event) => view.pointerSignal(event, ShellScope.maybeOf(context)),
    onPointerPanZoomUpdate: (event) => view.panZoomUpdate(event, ShellScope.maybeOf(context)),
    child: child,
  );
}

/// [frame]'s route polylines (CSR offsets, x/y pairs) with each end carried on to its card's centre. The router runs
/// a line from the parent's top edge to the child's bottom edge; the minimap draws a card as a dot at its centre, and a
/// stretched strip would open a gap of half a card on either side of every dot (design sync #22).
(Int32List, Float64List) _centredEdges(GraphMinimapFrame frame) {
  final RouteGeometry? geometry = frame.geometry;
  if (geometry == null) {
    return (Int32List(1), Float64List(0));
  }
  final GraphLayout layout = frame.layout;
  final GraphMetrics metrics = frame.metrics;
  final int edges = math.min(geometry.pointStarts.length - 1, layout.edgeCount);
  final starts = Int32List(edges + 1);
  final points = <double>[];
  void centre(int node) => points
    ..add(metrics.x(layout.colOf(node)) + metrics.cardWidth / 2)
    ..add(frame.rows.top(node) + metrics.cardHeight / 2);
  for (var e = 0; e < edges; e++) {
    final int from = geometry.pointStarts[e];
    final int to = geometry.pointStarts[e + 1];
    final int parent = layout.parentOf(e);
    final int child = layout.childOf(e);
    final bool ends = to > from && _laidOut(layout, parent) && _laidOut(layout, child);
    if (ends) {
      centre(parent);
    }
    points.addAll(geometry.points.sublist(2 * from, 2 * to));
    if (ends) {
      centre(child);
    }
    starts[e + 1] = points.length ~/ 2;
  }
  return (starts, Float64List.fromList(points));
}

/// The band's top and bottom in strip px with the minimap's scroll offset (graph-view.jsx `vTop`, `vBot`, `ms`), or
/// null while the canvas has no scroll position.
({double top, double bottom, double ms})? _bandOf(GraphMinimapFrame frame, MinimapMapping mapping) {
  final ScrollController vertical = frame.vertical;
  if (!vertical.hasClients) {
    return null;
  }
  final ScrollPosition position = vertical.position;
  if (!position.hasPixels || !position.hasViewportDimension) {
    return null;
  }
  final double offset = position.pixels;
  final double ms = mapping.msOf(position);
  final EdgeInsets insets = frame.insets;
  return (
    top: (offset + insets.top) * mapping.k - ms,
    bottom: (offset + position.viewportDimension - insets.bottom) * mapping.k - ms,
    ms: ms,
  );
}

/// The viewport band (kit.css:166): `--fl-hover`, r 4, under the dots.
class _BandPainter extends CustomPainter {
  _BandPainter({required this.frame, required this.mapping, required this.color}) : super(repaint: frame.vertical);

  final GraphMinimapFrame frame;
  final MinimapMapping mapping;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ({double top, double bottom, double ms})? band = _bandOf(frame, mapping);
    if (band == null) {
      return;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          minimapSplit + 2,
          band.top,
          mapping.strip - minimapSplit + 2,
          math.max(4, band.bottom - band.top),
        ),
        const Radius.circular(4),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BandPainter old) => old.frame != frame || old.mapping != mapping || old.color != color;
}

/// Where a raster covering [raster]'s window lands on the strip at scroll offset [ms]; the whole strip without a key.
Rect _rasterRect(_RasterKey? raster, MinimapMapping mapping, double ms, Size size) => raster == null
    ? Offset.zero & size
    : Rect.fromLTWH(0, raster.windowTop - ms, raster.width / raster.dpr, raster.windowHeight);

/// The out layer (kit.css:163, `.zk-mini-g{opacity:.6}`): the raster at 60 %, moved with the minimap's scroll offset
/// (Story 10.31).
class _RasterPainter extends CustomPainter {
  _RasterPainter(this.image, {required this.raster, required this.frame, required this.mapping})
    : super(repaint: mapping.over == 0 ? null : frame.vertical);

  final ui.Image? image;
  final _RasterKey? raster;
  final GraphMinimapFrame frame;
  final MinimapMapping mapping;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? image = this.image;
    if (image == null) {
      return;
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      _rasterRect(raster, mapping, _msOf(frame, mapping), size),
      Paint()
        ..color = const Color.fromRGBO(0, 0, 0, .6)
        ..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_RasterPainter old) =>
      !identical(old.image, image) || old.raster != raster || old.mapping != mapping || old.frame != frame;
}

/// A laid-out painter for [text] in the style of [kind].
typedef _TextOf = TextPainter Function(String text, _Text kind);

/// Everything above the out layer (graph-view.jsx:494-537; kit.css:163-172): the in layer clipped to the band, the
/// selection and @ dots, the hover line, the connector, the day labels and the pills.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.frame,
    required this.mapping,
    required this.inLayer,
    required this.raster,
    required this.labels,
    required this.selected,
    required this.workingCopy,
    required this.hover,
    required this.colors,
    required this.text,
    this.pills = false,
  }) : super(repaint: Listenable.merge(<Listenable>[frame.vertical, hover]));

  // The sticky header's height and the gap a year keeps from the day labels (graph-view.jsx, sync #22).
  static const double _stickyHeight = 22;
  static const double _yearClear = 16;

  /// Paints only the day pills — in their own layer above the glass card, which clips, so a pill wider than the label
  /// column ("Yesterday") reaches out of the card to the left (Story 10.31 item 6, Ralph 2026-11-07); else everything
  /// but the pills.
  final bool pills;

  final GraphMinimapFrame frame;
  final MinimapMapping mapping;
  final ui.Image? inLayer;
  final _RasterKey? raster;
  final MinimapLabels labels;
  final int? selected;
  final int? workingCopy;
  final ValueListenable<double?> hover;
  final ZsColors colors;
  final _TextOf text;

  @override
  void paint(Canvas canvas, Size size) {
    final ({double top, double bottom, double ms})? band = _bandOf(frame, mapping);
    if (band == null) {
      return;
    }
    final double vTop = band.top;
    final double vBot = band.bottom;
    final double ms = band.ms;
    final double strip = mapping.strip;
    final double cy = (vTop + vBot) / 2;
    if (pills) {
      _pills(canvas, cy, ms);
      return;
    }
    _paintInLayer(canvas, size, vTop, vBot, ms);
    _mark(canvas, selected, colors.accentLine, ms);
    _mark(canvas, workingCopy, colors.co, ms);
    final double? hov = hover.value;
    if (hov != null) {
      _paintHoverLine(canvas, hov);
    }
    canvas.drawLine(
      Offset(minimapSplit, cy),
      Offset(strip, cy),
      Paint()
        ..color = colors.atChrome
        ..strokeWidth = 1,
    );
    // The years (Story 10.31): each boundary heads the section below it with the older year; the top section's year
    // sticks as a header — none when the whole history lies in this year.
    final years = <({double sy, int year})>[
      for (final MinimapYear y in labels.years)
        if (y.below != null) (sy: mapping.my(y.y) - ms, year: y.below!),
    ];
    final int? sticky = _stickyYear(years);
    _paintDayLabels(canvas, cy, ms, hov, sticky);
    for (final y in years) {
      if (y.sy > _stickyHeight && y.sy < size.height - 4) {
        final TextPainter painter = text(labels.yearTexts[y.year]!, _Text.year);
        painter.paint(canvas, Offset(minimapSplit - 4 - painter.width, y.sy + 3));
      }
    }
    if (sticky != null) {
      _paintSticky(canvas, sticky);
    }
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.frame != frame ||
      old.mapping != mapping ||
      !identical(old.inLayer, inLayer) ||
      old.raster != raster ||
      !identical(old.labels, labels) ||
      old.selected != selected ||
      old.workingCopy != workingCopy ||
      old.pills != pills ||
      !identical(old.colors, colors);

  /// The in layer clipped to the band from [vTop] to [vBot] at minimap scroll offset [ms].
  void _paintInLayer(Canvas canvas, Size size, double vTop, double vBot, double ms) {
    final ui.Image? image = inLayer;
    if (image != null && vBot > vTop) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(-8, vTop, size.width + 16, vBot))
        ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          _rasterRect(raster, mapping, ms, size),
          Paint()..filterQuality = FilterQuality.low,
        )
        ..restore();
    }
  }

  /// The dashed hover line at strip y [hov].
  void _paintHoverLine(Canvas canvas, double hov) {
    final double strip = mapping.strip;
    final dash = Paint()
      ..color = colors.textDim
      ..strokeWidth = 1;
    for (double x = minimapSplit; x < strip; x += 4) {
      canvas.drawLine(Offset(x, hov), Offset(math.min(x + 2, strip), hov), dash);
    }
  }

  /// The year the sticky header shows for the boundaries [years] (strip y, the year below): the last one under the
  /// header, else the top section's year unless the whole history lies in this year; null for none.
  int? _stickyYear(List<({double sy, int year})> years) {
    int? sticky;
    for (final y in years) {
      if (y.sy <= _stickyHeight) {
        sticky = y.year;
      }
    }
    final int? firstYear = labels.years.firstOrNull?.year;
    if (sticky == null && firstYear != null && (years.isNotEmpty || firstYear != labels.nowYear)) {
      sticky = firstYear;
    }
    return sticky;
  }

  /// The day labels, thinned in content y, except those the band's centre [cy], the hover line [hov] or the
  /// [sticky] header cover; [ms] is the minimap's scroll offset.
  void _paintDayLabels(Canvas canvas, double cy, double ms, double? hov, int? sticky) {
    final List<MinimapYear> labelYears = labels.years;
    // The labels are thinned in content y, so scrolling never trades a label for its neighbour (Ralph 2026-11-07);
    // the pill, the hover line and the sticky year only hide the ones they cover.
    double last = double.negativeInfinity;
    for (var i = 0; i < labels.length; i++) {
      final double y = mapping.my(labels.ys[i]);
      final double sy = y - ms;
      // Content y, not strip y: a label exactly _yearClear from a year would flip with the scroll's rounding.
      if (y - last < 18 ||
          labelYears.any((year) => year.below != null && (mapping.my(year.y) - y).abs() < _yearClear)) {
        continue;
      }
      last = y;
      if ((sy - cy).abs() < 15 || (hov != null && (sy - hov).abs() < 13) || (sticky != null && sy < _stickyHeight)) {
        continue;
      }
      final TextPainter painter = text(labels.texts[i], _Text.label);
      painter.paint(canvas, Offset(minimapSplit - 4 - painter.width, sy - painter.height / 2));
    }
  }

  /// The sticky year header for [sticky] at the strip's top, faded in from its left.
  void _paintSticky(Canvas canvas, int sticky) {
    final TextPainter painter = text(labels.yearTexts[sticky]!, _Text.year);
    const double right = minimapSplit - 4;
    final rect = Rect.fromLTRB(right - painter.width - 8, 0, right, painter.height + 6);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.topLeft + const Offset(8, 0), <Color>[
          colors.flBgSolid.withValues(alpha: 0),
          colors.flBgSolid,
        ]),
    );
    painter.paint(canvas, Offset(right - painter.width, 3));
  }

  void _pills(Canvas canvas, double cy, double ms) {
    final double? hov = hover.value;
    if (hov != null) {
      final String? day = minimapDayAt(labels, mapping.planeY(hov, ms));
      if (day != null) {
        _pill(canvas, day, hov, hovered: true);
      }
    }
    final String? day = minimapDayAt(labels, mapping.planeY(cy, ms));
    if (day != null) {
      _pill(canvas, day, cy, hovered: false);
    }
  }

  void _mark(Canvas canvas, int? node, Color color, double ms) {
    if (node == null) {
      return;
    }
    final GraphLayout layout = frame.layout;
    final GraphMetrics metrics = frame.metrics;
    if (layout.rowOf(node) < 0) {
      return;
    }
    final double x = mapping.mx(metrics.x(layout.colOf(node)) + metrics.cardWidth / 2);
    final double y = mapping.my(frame.rows.top(node) + metrics.cardHeight / 2) - ms;
    canvas.drawCircle(Offset(x, y), 3.2, Paint()..color = color);
  }

  /// A pill (kit.css:171-172): padding 3/9, a 1 px border, fully rounded, its right edge at [minimapSplit] and
  /// centred on [y]; the current-day pill with its shadow.
  void _pill(Canvas canvas, String day, double y, {required bool hovered}) {
    final TextPainter painter = text(day, hovered ? _Text.hoverPill : _Text.pill);
    final double width = painter.width + 2 * 9 + 2;
    final double height = painter.height + 2 * 3 + 2;
    final rect = Rect.fromLTWH(minimapSplit - width, y - height / 2, width, height);
    final pill = RRect.fromRectAndRadius(rect, Radius.circular(height / 2));
    if (!hovered) {
      const shadow = BoxShadow(color: Color(0x80000000), offset: Offset(0, 4), blurRadius: 14, spreadRadius: -4);
      canvas.drawRRect(pill.shift(shadow.offset).inflate(shadow.spreadRadius), shadow.toPaint());
    }
    canvas
      ..drawRRect(pill, Paint()..color = colors.flBgSolid)
      ..drawRRect(
        pill.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = hovered ? colors.borderStrong : colors.atChrome,
      );
    painter.paint(canvas, Offset(rect.left + 1 + 9, rect.top + 1 + 3));
  }
}
