// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'graph_insets.dart';

/// The width model of the project window (decisions 16.22, 16.23; DS components/surfaces/ResizeEdge.prompt.md): from
/// the window width, the remembered widths and the widths on screen, the effective widths of the pinned panel and the
/// inspector, whether the pinned panel collapses, the [GraphInsets] and the limits of the two resize edges.
///
/// **Remembered and effective.** The user's remembered widths (clamped only to their minimums, inspector 380,
/// panel 240; there is no maximum) change only by a drag, reset or key step on their own edge; the effective widths
/// are what the window allows. A narrow window never changes the remembered ones. The effective widths of the
/// previous layout (`shown`) are state of their own: a resize or a drag starts from them. Without them (a new window,
/// an inspector that opens beside a pinned panel, a panel pinned beside the open inspector) the layout starts from the
/// remembered widths.
///
/// **Both sides shown** (a pinned panel beside the open inspector), with A = W − 88 − 24 − 320 the room they share:
/// - The side whose edge set its remembered width (`resized`) keeps it, up to A minus the other side's minimum; the
///   other side takes what is left, between its minimum and its remembered width. A drag that widens one side takes
///   the room from the graph down to 320, then from the other side down to its minimum; that side grows back toward
///   its remembered width when the dragged side narrows again.
/// - A window resize changes both in proportion: narrowing, to the room each has above its minimum; widening, to the
///   room each has below its remembered width. Both reach their minimums together where the panel collapses. The
///   widths are exact, not rounded, so a resize in one direction in small steps ends where one jump ends; the
///   remembered widths are whole points (the controller's setters round them).
///
/// **The collapse rule.** With r the right side (the effective inspector + 24 while the inspector is open, else the
/// minimap column, its card + 24 (158 with the 134 px card), while a minimap shows, else 12) and
/// need(p, r) = 88 + p + r + 320 the window width a panel p needs beside it: when even need(240, 404 or the right
/// side) does not fit, the pinned panel collapses — its pin stays, the left inset falls back to 76 — and it returns
/// at its remembered width once need(remembered panel, 404 or the right side) fits; the inspector takes what is left
/// and grows back from there (decision 16.42 (a)). Unpinning clears the collapse.
///
/// With 300 / 460, pinned, the inspector open: 1192 both fit; at 1122 270 / 420; at 1052 240 / 380; below 1052 the
/// panel collapses; widening, it returns at 1112 at 300 beside an inspector of 380.
///
/// **Closing inspector, unpinning panel.** While a panel is pinned, a closed inspector keeps the width it showed last;
/// an unpinned panel keeps the width it showed last; so their exits do not jump. The island that stays takes its own
/// width at once.
///
/// **Limits.** A drag stops where 320 px of graph would remain, the other side counted at its minimum while both
/// show: the panel at max(240, W − 88 − 404 − 320), the inspector at max(380, W − 88 − 240 − 24 − 320); otherwise
/// the panel at max(240, W − 88 − r − 320), the inspector at max(380, W − left inset − 24 − 320).
@immutable
class ShellLayout {
  /// A resolved layout; [ShellLayout.resolve] computes one.
  const ShellLayout({
    required this.panelWidth,
    required this.inspectorWidth,
    required this.collapsed,
    required this.insets,
    required this.panelMax,
    required this.inspectorMax,
  });

  /// The layout of a [windowWidth] wide window in [metrics] (`fullScreen` moves the top inset).
  ///
  /// [pinned] whether a panel is pinned, [inspectorOpen] whether the inspector shows, [minimapWidth] the minimap's
  /// card width while the minimap slot holds a minimap, else 0 (Story 10.31: it follows the graph's columns),
  /// [rememberedPanel] and [rememberedInspector] the user's widths (clamped here), [wasCollapsed] the previous
  /// layout's [collapsed], [shown] the previous layout's [panelWidth] and [inspectorWidth] (null to start from the
  /// remembered widths), [resized] the side whose remembered width its edge changed since the previous layout.
  factory ShellLayout.resolve({
    required double windowWidth,
    required ZsMetrics metrics,
    required bool pinned,
    required bool inspectorOpen,
    required double minimapWidth,
    required double rememberedPanel,
    required double rememberedInspector,
    required bool wasCollapsed,
    ({double panel, double inspector})? shown,
    ShellSide? resized,
  }) {
    final w = windowWidth;
    // The rail column and its gap: 76 + 12 (DS tokens/spacing.css:32, :40).
    final double railSide = metrics.chromeLeft + metrics.chromeInset;
    final double graph = metrics.graphMinW;
    final double withoutInspector = minimapWidth > 0 ? minimapWidth + _minimapGaps : metrics.chromeInset;
    final (:bool collapsed, :double panel, :double inspector) = _widths(
      windowWidth: w,
      metrics: metrics,
      pinned: pinned,
      inspectorOpen: inspectorOpen,
      wasCollapsed: wasCollapsed,
      remembered: (panel: rememberedPanel, inspector: rememberedInspector),
      withoutInspector: withoutInspector,
      shown: shown,
      resized: resized,
    );
    final bool showsPanel = pinned && !collapsed;
    final double left = showsPanel ? railSide + panel : metrics.chromeLeft;
    final double right = inspectorOpen ? inspector + _inspectorGap : withoutInspector;
    // While both show, each edge's limit counts the other side at its minimum: that side gives way to a drag.
    final bool both = showsPanel && inspectorOpen;
    final double limitLeft = both ? railSide + metrics.panelWMin : left;
    final double limitRight = both ? metrics.inspectorWMin + _inspectorGap : right;
    return ShellLayout(
      panelWidth: panel,
      inspectorWidth: inspector,
      collapsed: collapsed,
      insets: GraphInsets(
        top: metrics.chromeTop,
        left: left,
        right: right,
        bottom: metrics.chromeInset,
        inspectorWidth: inspectorOpen ? inspector : 0,
        minimapWidth: math.max(0, minimapWidth),
      ),
      panelMax: math.max(metrics.panelWMin, w - railSide - limitRight - graph),
      inspectorMax: math.max(metrics.inspectorWMin, w - limitLeft - _inspectorGap - graph),
    );
  }

  /// The inspector's right inset beyond its width: 12 to the window edge and the 12 gap (DS
  /// ui_kits/desktop/app.jsx:168, `insW + EDGE * 2`).
  static const double _inspectorGap = 24;

  /// The minimap column's two 12 px gaps beside the card (DS ui_kits/desktop/app.jsx:6, :168, `MINI + EDGE`): 158
  /// with the 134 px card.
  static const double _minimapGaps = 24;

  /// Whether a pinned panel collapses, and the effective panel and inspector widths by the collapse rule and, while
  /// both show, by [_sharedWidths].
  ///
  /// [remembered] is clamped here to the minimums; [withoutInspector] is the right side while the inspector is
  /// closed; the other inputs are [ShellLayout.resolve]'s.
  static ({bool collapsed, double panel, double inspector}) _widths({
    required double windowWidth,
    required ZsMetrics metrics,
    required bool pinned,
    required bool inspectorOpen,
    required bool wasCollapsed,
    required ({double panel, double inspector}) remembered,
    required double withoutInspector,
    required ({double panel, double inspector})? shown,
    required ShellSide? resized,
  }) {
    final w = windowWidth;
    final double rp = math.max(remembered.panel, metrics.panelWMin);
    final double ri = math.max(remembered.inspector, metrics.inspectorWMin);
    final double railSide = metrics.chromeLeft + metrics.chromeInset;
    final double graph = metrics.graphMinW;
    // The inspector without a pinned panel beside it: everything left of it but the rail and 320 of graph.
    final double alone = math.min(ri, math.max(metrics.inspectorWMin, w - metrics.chromeLeft - _inspectorGap - graph));
    if (!pinned) {
      // An unpinning panel exits at the width it showed.
      return (collapsed: false, panel: shown?.panel ?? rp, inspector: alone);
    }
    double need(double panel, double right) => railSide + panel + right + graph;
    final double minRight = inspectorOpen ? metrics.inspectorWMin + _inspectorGap : withoutInspector;
    final bool collapsed = need(wasCollapsed ? rp : metrics.panelWMin, minRight) > w;
    if (collapsed) {
      // The flyout covers the graph: without a maximum width it leaves 320 of the window beside the rail, its gap
      // and the inset (an open inspector is not subtracted).
      return (
        collapsed: true,
        panel: math.max(metrics.panelWMin, math.min(rp, w - railSide - metrics.chromeInset - graph)),
        inspector: alone,
      );
    }
    if (!inspectorOpen) {
      return (
        collapsed: false,
        panel: math.min(rp, w - railSide - withoutInspector - graph),
        // A closing inspector exits at the width it showed.
        inspector: shown?.inspector ?? ri,
      );
    }
    final (:double panel, :double inspector) = _sharedWidths(
      room: w - railSide - _inspectorGap - graph,
      metrics: metrics,
      remembered: (panel: rp, inspector: ri),
      shown: shown,
      // The return from a collapse brings the panel back at its remembered width.
      fixed: resized ?? (wasCollapsed ? ShellSide.panel : null),
    );
    return (collapsed: false, panel: panel, inspector: inspector);
  }

  /// The panel's and the inspector's widths while both show and share [room] (the window less the rail column, the
  /// inspector's gap and 320 of graph, at least both minimums); see the class doc.
  ///
  /// The [fixed] side keeps its remembered width as far as the other side's minimum allows, the other takes what is
  /// left up to its remembered width. Without one, the widths start from [shown] and move in proportion.
  static ({double panel, double inspector}) _sharedWidths({
    required double room,
    required ZsMetrics metrics,
    required ({double panel, double inspector}) remembered,
    required ({double panel, double inspector})? shown,
    required ShellSide? fixed,
  }) {
    final (panel: double rememberedPanel, inspector: double rememberedInspector) = remembered;
    final double panelMin = metrics.panelWMin;
    final double inspectorMin = metrics.inspectorWMin;
    switch (fixed) {
      case ShellSide.panel:
        final double panel = rememberedPanel.clamp(panelMin, room - inspectorMin);
        return (panel: panel, inspector: (room - panel).clamp(inspectorMin, rememberedInspector));
      case ShellSide.inspector:
        final double inspector = rememberedInspector.clamp(inspectorMin, room - panelMin);
        return (panel: (room - inspector).clamp(panelMin, rememberedPanel), inspector: inspector);
      case null:
    }
    // The minimums exactly: chained proportional steps would miss them by a few ulps.
    if (room <= panelMin + inspectorMin) {
      return (panel: panelMin, inspector: inspectorMin);
    }
    final double panel = (shown?.panel ?? rememberedPanel).clamp(panelMin, rememberedPanel);
    final double inspector = (shown?.inspector ?? rememberedInspector).clamp(inspectorMin, rememberedInspector);
    final double excess = panel + inspector - room;
    // Narrowing, each side gives up its share of the room above its minimum; widening, each fills its share of the
    // room below its remembered width, so both reach their minimums together and their remembered widths together.
    final double panelRoom = excess > 0 ? panel - panelMin : rememberedPanel - panel;
    final double inspectorRoom = excess > 0 ? inspector - inspectorMin : rememberedInspector - inspector;
    final double total = panelRoom + inspectorRoom;
    if (excess == 0 || total <= 0) {
      return (panel: panel, inspector: inspector);
    }
    final double t = math.min(1, -excess / total);
    // Not rounded: each layout starts from the last, and a rounded split would make a live resize end elsewhere
    // than a jump.
    return (panel: panel + panelRoom * t, inspector: inspector + inspectorRoom * t);
  }

  /// The pinned panel's effective width. While no panel is pinned, the width it showed last, else its remembered
  /// width, clamped: only the exiting panel reads it then.
  final double panelWidth;

  /// The inspector's effective width.
  final double inspectorWidth;

  /// Whether a pinned panel has no room and collapsed, keeping its pin.
  final bool collapsed;

  /// What the chrome covers.
  final GraphInsets insets;

  /// The panel edge's drag limit.
  final double panelMax;

  /// The inspector edge's drag limit.
  final double inspectorMax;

  @override
  int get hashCode => Object.hash(panelWidth, inspectorWidth, collapsed, insets, panelMax, inspectorMax);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShellLayout &&
          other.panelWidth == panelWidth &&
          other.inspectorWidth == inspectorWidth &&
          other.collapsed == collapsed &&
          other.insets == insets &&
          other.panelMax == panelMax &&
          other.inspectorMax == inspectorMax;

  @override
  String toString() =>
      'ShellLayout(panel: $panelWidth, inspector: $inspectorWidth, collapsed: $collapsed, $insets, panelMax: '
      '$panelMax, inspectorMax: $inspectorMax)';
}

/// A side of the graph with a resizable island: the pinned panel or the inspector.
enum ShellSide {
  /// The pinned panel, left of the graph.
  panel,

  /// The inspector, right of the graph.
  inspector,
}
