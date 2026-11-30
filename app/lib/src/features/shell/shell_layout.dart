// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'graph_insets.dart';

/// The width model of the project window (decisions 16.22, 16.23; epics.md Story 11.3 item 11, :12044-12056): from
/// the window width and the remembered widths, the effective widths of the pinned panel and the inspector, whether
/// the pinned panel collapses, the [GraphInsets] and the limits of the two resize edges.
///
/// **Remembered and effective.** The user's remembered widths (clamped only to their minimums, inspector 380,
/// panel 240; there is no maximum) are what the user dragged; the effective widths are what the window allows. A narrow window never
/// changes the remembered ones.
///
/// **The collapse rule.** With r the right side (the effective inspector + 24 while the inspector is open, else the
/// minimap column, its card + 24 (158 with the 134 px card), while a minimap shows, else 12) and need(p, r) = 88 + p + r + 320 the window width a panel p
/// needs beside it: when the remembered widths do not fit, the inspector shrinks first, down to 380, then the panel,
/// down to 240; when even those do not fit, the pinned panel collapses — its pin stays, the left inset falls back to
/// 76 — and it returns at its remembered width once need(remembered panel, 404 or the right side) fits. The inspector
/// then grows back toward its remembered width (decision 16.42 (a)). Unpinning clears the collapse.
///
/// With 300 / 460, pinned, the inspector open: 1192 both fit; down to 1112 the inspector shrinks to 380; down to 1052
/// the panel shrinks to 240; below 1052 the panel collapses; widening, it returns at 1112.
///
/// **Limits.** A drag stops where 320 px of graph would remain: the panel at max(240, W − 88 − r − 320), the
/// inspector at max(380, W − left inset − 24 − 320) (DS components/surfaces/ResizeEdge.prompt.md:5;
/// the panel's limit is Claude's proposal, r5out resize).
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
  /// layout's [collapsed].
  factory ShellLayout.resolve({
    required double windowWidth,
    required ZsMetrics metrics,
    required bool pinned,
    required bool inspectorOpen,
    required double minimapWidth,
    required double rememberedPanel,
    required double rememberedInspector,
    required bool wasCollapsed,
  }) {
    final w = windowWidth;
    final double rp = math.max(rememberedPanel, metrics.panelWMin);
    final double ri = math.max(rememberedInspector, metrics.inspectorWMin);
    // The rail column and its gap: 76 + 12 (DS tokens/spacing.css:32, :40).
    final double railSide = metrics.chromeLeft + metrics.chromeInset;
    final double graph = metrics.graphMinW;
    final double withoutInspector = minimapWidth > 0 ? minimapWidth + _minimapGaps : metrics.chromeInset;
    double rightSide(double inspector) => inspectorOpen ? inspector + _inspectorGap : withoutInspector;
    // The inspector without a pinned panel beside it: everything left of it but the rail and 320 of graph.
    final double alone = math.min(ri, math.max(metrics.inspectorWMin, w - metrics.chromeLeft - _inspectorGap - graph));

    final (:bool collapsed, :double panel, :double inspector) = pinned
        ? _pinnedWidths(
            windowWidth: w,
            metrics: metrics,
            inspectorOpen: inspectorOpen,
            wasCollapsed: wasCollapsed,
            rememberedPanel: rp,
            rememberedInspector: ri,
            alone: alone,
            railSide: railSide,
            withoutInspector: withoutInspector,
          )
        : (collapsed: false, panel: rp, inspector: alone);
    final bool showsPanel = pinned && !collapsed;
    final double left = showsPanel ? railSide + panel : metrics.chromeLeft;
    final double right = rightSide(inspector);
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
      panelMax: math.max(metrics.panelWMin, w - railSide - right - graph),
      inspectorMax: math.max(metrics.inspectorWMin, w - left - _inspectorGap - graph),
    );
  }

  /// The inspector's right inset beyond its width: 12 to the window edge and the 12 gap (DS
  /// ui_kits/desktop/app.jsx:168, `insW + EDGE * 2`).
  static const double _inspectorGap = 24;

  /// The minimap column's two 12 px gaps beside the card (DS ui_kits/desktop/app.jsx:6, :168, `MINI + EDGE`): 158
  /// with the 134 px card.
  static const double _minimapGaps = 24;

  /// With a pinned panel: whether it collapses, and the effective panel and inspector widths by the collapse rule.
  ///
  /// [rememberedPanel] and [rememberedInspector] are already clamped to their minimums; [alone] is the inspector's
  /// width without a panel beside it, [railSide] the rail column and its gap, [withoutInspector] the right side while
  /// the inspector is closed.
  static ({bool collapsed, double panel, double inspector}) _pinnedWidths({
    required double windowWidth,
    required ZsMetrics metrics,
    required bool inspectorOpen,
    required bool wasCollapsed,
    required double rememberedPanel,
    required double rememberedInspector,
    required double alone,
    required double railSide,
    required double withoutInspector,
  }) {
    final double graph = metrics.graphMinW;
    double need(double panel, double right) => railSide + panel + right + graph;
    final double minRight = inspectorOpen ? metrics.inspectorWMin + _inspectorGap : withoutInspector;
    final bool collapsed = wasCollapsed
        ? need(rememberedPanel, minRight) > windowWidth
        : need(metrics.panelWMin, minRight) > windowWidth;
    if (collapsed) {
      // The flyout covers the graph: without a maximum width it leaves 320 of the window beside the rail, its gap
      // and the inset (an open inspector is not subtracted).
      return (
        collapsed: true,
        panel: math.max(
          metrics.panelWMin,
          math.min(rememberedPanel, windowWidth - railSide - metrics.chromeInset - graph),
        ),
        inspector: alone,
      );
    }
    if (!inspectorOpen) {
      return (
        collapsed: false,
        panel: math.min(rememberedPanel, windowWidth - railSide - withoutInspector - graph),
        inspector: rememberedInspector,
      );
    }
    if (need(rememberedPanel, rememberedInspector + _inspectorGap) <= windowWidth) {
      return (collapsed: false, panel: rememberedPanel, inspector: rememberedInspector);
    }
    final double shrunk = windowWidth - railSide - rememberedPanel - _inspectorGap - graph;
    return shrunk >= metrics.inspectorWMin
        ? (collapsed: false, panel: rememberedPanel, inspector: shrunk)
        : (
            collapsed: false,
            panel: windowWidth - railSide - metrics.inspectorWMin - _inspectorGap - graph,
            inspector: metrics.inspectorWMin,
          );
  }

  /// The pinned panel's effective width (its remembered width, clamped, while it is not pinned).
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
