// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'vertical_layout.dart';

const _dayMs = 86400000;

/// The monotone predicate on a y position that `_first` searches for.
typedef _YTest = bool Function(double y);

/// Free's day axis in plane coordinates (Story 10.2): one label per day bucket and a divider between two days, read
/// from the layout's buckets through [VerticalLayout] (design graph-layout.jsx:586-603), with its [years] (Story
/// 10.31). Empty unless the layout is free. A shortened stretch keeps its day and year labels (2026-11-07, no tear).
@immutable
class GraphDayAxis {
  const GraphDayAxis._(this.values, this.labelYs, this.guideYs, this.years);

  /// The axis of [layout] mapped by [vertical]: O(#days).
  factory GraphDayAxis.of(GraphLayout layout, VerticalLayout vertical) {
    final int days = layout.bucketCount;
    if (layout.mode != GraphMode.free || days == 0 || layout.nodeCount == 0) {
      return empty;
    }
    final GraphMetrics metrics = vertical.metrics;
    final double h = metrics.cardHeight;
    final int off = layout.utcOffsetMinutes;
    final int? root = layout.rootIndex;
    final values = <int>[];
    final labelYs = <double>[];
    final guideYs = <double>[];
    final years = <GraphAxisYear>[];
    double last = double.infinity;
    int? prevYear;
    for (var b = 0; b < days; b++) {
      final int value = layout.bucketValueOf(b);
      final int year = graphYearOf(value, utcOffsetMinutes: off);
      final double lo = vertical.topOfRow(layout.bucketFirstRowOf(b));
      final double floor = b > 0
          ? vertical.topOfRow(layout.bucketLastRowOf(b - 1))
          : root != null
          ? vertical.top(root)
          : lo + h + metrics.gapY;
      final double g = (floor + lo + h) / 2;
      final double y = math.min(g, last - minLabelGap);
      if (prevYear != year) {
        years.add(GraphAxisYear(y: y, year: year, below: prevYear));
      }
      values.add(value);
      labelYs.add(y);
      if (b > 0) {
        guideYs.add(g);
      }
      last = y;
      prevYear = year;
    }
    return GraphDayAxis._(
      Int64List.fromList(values),
      Float64List.fromList(labelYs),
      Float64List.fromList(guideYs),
      years,
    );
  }

  /// The least distance between two label centres: a newer label is pushed up to it.
  static const double minLabelGap = 22;

  /// How far above its day's label centre a year's label centre sits (DS graph.css `.zs-year-label`).
  static const double yearRaise = 22;

  /// The axis with no days.
  static final empty = GraphDayAxis._(Int64List(0), Float64List(0), Float64List(0), const <GraphAxisYear>[]);

  static ({int start, int end}) _between(Float64List ys, double top, double bottom) =>
      (start: _first(ys, (y) => y <= bottom), end: _first(ys, (y) => y < top));

  /// The first index of descending [ys] that satisfies the monotone [test].
  static int _first(Float64List ys, _YTest test) {
    var lo = 0;
    int hi = ys.length;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (test(ys[mid])) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    return lo;
  }

  /// Each shown day's bucket value, oldest first.
  final Int64List values;

  /// Each shown day's label centre y, strictly decreasing.
  final Float64List labelYs;

  /// The shown dividers, oldest first (the oldest day has none), decreasing.
  final Float64List guideYs;

  /// Every year boundary, oldest first: the oldest day's year (no [GraphAxisYear.below]) and each change of year.
  final List<GraphAxisYear> years;

  /// The years the canvas labels: where a year begins, none for a one-year history.
  Iterable<GraphAxisYear> get canvasYears => years.where((y) => y.below != null);

  /// The number of shown days.
  int get length => values.length;

  /// The labels whose centre lies in [top]–[bottom]: indices `start` until `end`.
  ({int start, int end}) labelsBetween(double top, double bottom) => _between(labelYs, top, bottom);

  /// The dividers in [top]–[bottom]: [guideYs] indices `start` until `end`.
  ({int start, int end}) guidesBetween(double top, double bottom) => _between(guideYs, top, bottom);
}

/// The label of the day starting at [dayMs] (a local midnight, epoch ms) seen at [nowMs], both read at the layout's
/// fixed offset, in [strings] (Story 10.2; design graph-layout.jsx:36-45): "Today" for today and later, "Yesterday",
/// else the day through `intl` at the strings' locale, `MMMd` ("Sep 23") — on the axis never a year (Story 10.31, DS
/// sync #22: years get labels of their own). A card ([withYear]) keeps `yMMMd` ("Sep 23, 2025") when the year is not
/// the current one: it has no year label beside it.
String graphDayLabel(
  AppLocalizations strings,
  int dayMs, {
  required int nowMs,
  required int utcOffsetMinutes,
  bool withYear = false,
}) {
  final int off = utcOffsetMinutes * 60000;
  final int local = nowMs + off;
  final int today = local - local % _dayMs - off;
  if (dayMs >= today) {
    return strings.dayToday;
  }
  if (dayMs == today - _dayMs) {
    return strings.dayYesterday;
  }
  ensureDateFormatting();
  final day = DateTime.fromMillisecondsSinceEpoch(dayMs + off, isUtc: true);
  final bool year = withYear && day.year != DateTime.fromMillisecondsSinceEpoch(local, isUtc: true).year;
  return (year ? DateFormat.yMMMd(strings.localeName) : DateFormat.MMMd(strings.localeName)).format(day);
}

/// The calendar year of [ms] at the fixed offset [utcOffsetMinutes].
int graphYearOf(int ms, {required int utcOffsetMinutes}) =>
    DateTime.fromMillisecondsSinceEpoch(ms + utcOffsetMinutes * 60000, isUtc: true).year;

/// [year] as a label in [strings]' locale (`intl` `y`), as the day labels are.
String graphYearLabel(AppLocalizations strings, int year) {
  ensureDateFormatting();
  return DateFormat.y(strings.localeName).format(DateTime.utc(year));
}

/// A year boundary of the day axis (Story 10.31, DS `DayAxis years`): at a divider between two days of different
/// years, [year] the newer, [below] the older (null for the oldest day, which opens the history's first year).
@immutable
class GraphAxisYear {
  /// A boundary at [y].
  const GraphAxisYear({required this.y, required this.year, this.below});

  /// The day label's centre y.
  final double y;

  /// The year above the boundary.
  final int year;

  /// The year below it, null at the oldest day.
  final int? below;
}

/// Paints a [GraphDayAxis] through the viewport's hooks (Story 10.2): [paintGuides] as the background hook (behind
/// the edges), [paintLabels] in the overlay hook (above the cards). Paint-only: it adds no hit target and no
/// semantics, and a new [nowMs] needs a new painter, a repaint, never a layout. The owner calls [dispose].
class GraphDayAxisPainter {
  /// A painter of [axis] in [theme]'s day-axis roles and [colors] (years), labelling in [strings] against [nowMs] at
  /// [utcOffsetMinutes].
  GraphDayAxisPainter({
    required this.axis,
    required this.theme,
    required this.strings,
    required this.nowMs,
    required this.utcOffsetMinutes,
    this.colors = ZsColors.night,
  });

  // The dash (DS graph.css:101 `stroke-dasharray: 2 6`).
  static const double _dash = 2;
  static const double _period = 8;

  // The pill (graph.css:103-104): padding 2 × 7, a 1 px border, the column's left edge at inset − 6 plus 2.
  static const double _padX = 7;
  static const double _padY = 2;
  static const double _border = 1;
  static const double _labelLeft = -4;

  // How far a label's pill reaches past its centre, generously: the paint query takes the labels that may show.
  static const double _labelReach = 24;

  /// The axis painted.
  final GraphDayAxis axis;

  /// The labels' words.
  final AppLocalizations strings;

  /// The colours.
  final GraphTheme theme;

  /// The token colours of the years.
  final ZsColors colors;

  /// "Now" for the labels, in epoch ms.
  final int nowMs;

  /// The layout's fixed offset, in minutes.
  final int utcOffsetMinutes;

  final _labels = <int, TextPainter>{};
  final _years = <int, TextPainter>{};

  /// Paints the visible dividers in one `drawRawPoints` call; the dash phase is anchored to plane x 0.
  void paintGuides(PaintingContext context, Offset origin, Rect visible) {
    final (:int start, :int end) = axis.guidesBetween(visible.top, visible.bottom);
    if (start >= end) {
      return;
    }
    final double from = (visible.left / _period).floorToDouble() * _period;
    final int dashes = ((visible.right - from) / _period).ceil();
    final points = Float32List((end - start) * dashes * 4);
    var k = 0;
    for (var b = start; b < end; b++) {
      // A 1 px line on a pixel's centre, so it covers one device row at dpr 1 instead of smearing over two.
      final double y = (origin.dy + axis.guideYs[b]).floorToDouble() + .5;
      for (var d = 0; d < dashes; d++) {
        final double x = origin.dx + from + d * _period;
        points
          ..[k++] = x
          ..[k++] = y
          ..[k++] = x + _dash
          ..[k++] = y;
      }
    }
    context.canvas.drawRawPoints(
      PointMode.lines,
      points,
      Paint()
        ..color = theme.dayGuide
        ..strokeWidth = 1,
    );
  }

  /// Paints the visible labels, sticky at viewport x [leftInset] − 4, each centred on its y: the days and the years
  /// where they begin (Story 10.31).
  void paintLabels(PaintingContext context, Offset origin, Rect visible, {required double leftInset}) {
    final Canvas canvas = context.canvas;
    final double left = (origin.dx + visible.left + leftInset + _labelLeft).roundToDouble();
    final (:int start, :int end) = axis.labelsBetween(visible.top - _labelReach, visible.bottom + _labelReach);
    for (var b = start; b < end; b++) {
      _pill(canvas, _label(b), left, origin.dy + axis.labelYs[b]);
    }
    for (final GraphAxisYear y in axis.canvasYears) {
      final double centre = y.y - GraphDayAxis.yearRaise;
      if (centre < visible.top - _labelReach || centre > visible.bottom + _labelReach) {
        continue;
      }
      final TextPainter text = _year(y.year);
      // At the day label's left: the pill's text starts past its padding and border.
      text.paint(
        canvas,
        Offset(left + _padX + _border, (origin.dy + centre - text.height / 2).roundToDouble()),
      );
    }
  }

  /// Releases the cached text.
  void dispose() {
    for (final text in <TextPainter>[..._labels.values, ..._years.values]) {
      text.dispose();
    }
    _labels.clear();
    _years.clear();
  }

  void _pill(Canvas canvas, TextPainter text, double left, double centre) {
    final double height = text.height + 2 * (_padY + _border);
    final rect = Rect.fromLTWH(left, (centre - height / 2).roundToDouble(), text.width + 2 * (_padX + _border), height);
    final pill = RRect.fromRectAndRadius(rect, Radius.circular(ZsMetrics.standard.radiusTag));
    canvas
      ..drawRRect(pill, Paint()..color = theme.dayLabelFill)
      ..drawRRect(
        pill.deflate(_border / 2),
        Paint()
          ..color = theme.dayLabelBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = _border,
      );
    text.paint(canvas, rect.topLeft + const Offset(_padX + _border, _padY + _border));
  }

  TextPainter _text(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  TextPainter _label(int b) => _labels.putIfAbsent(
    b,
    () => _text(
      graphDayLabel(strings, axis.values[b], nowMs: nowMs, utcOffsetMinutes: utcOffsetMinutes),
      ZsType.id.copyWith(fontSize: ZsType.fsSm, color: theme.dayLabelText),
    ),
  );

  TextPainter _year(int year) => _years.putIfAbsent(
    year,
    () => _text(graphYearLabel(strings, year), graphYearStyle(colors)),
  );
}

/// A year label's style (DS graph.css `.zs-year-label`, float.css `.gmini-year`): 600 `--fs-xs` sans, tracked
/// `--tracking-pill`, line height 1, `--text-muted`.
TextStyle graphYearStyle(ZsColors colors) => ZsType.capsLabel.copyWith(
  height: 1,
  letterSpacing: ZsType.trackingPill * ZsType.fsXs,
  color: colors.textMuted,
);
