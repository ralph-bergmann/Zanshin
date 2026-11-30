// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_view_model.dart';

/// The "@ Working copy" locator (Story 10.6 item 6; DS components/actions/AtPill.*, actions.css:47-54): a 36 px
/// (`--control-lg`) glass pill with the `--at-chrome-edge` border, padding 0 12 0 9, gap 8 — the @ badge, "Working
/// copy" in `--type-control` and `ZI.arrowUp` in `--text-dim`, turned toward @ on `--dur-toggle` / glide (× `--motion`).
/// A click, ↩ or Space runs [onPressed]; its tooltip names ⇧⌘J; VoiceOver reads "Working copy, below" (or above, left,
/// right).
class AtPill extends StatelessWidget {
  /// A pill pointing [direction].
  const AtPill({required this.direction, required this.onPressed, super.key});

  static double _turns(GraphDirection direction) => switch (direction) {
    GraphDirection.up => 0,
    GraphDirection.right => .25,
    GraphDirection.down => .5,
    GraphDirection.left => .75,
  };

  /// Where @ lies.
  final GraphDirection direction;

  /// Scrolls to @.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final metrics = ZsMetrics.of(context);
    return ZsTooltip(
      message: strings.atPillTooltip,
      shortcut: '⇧⌘J',
      placement: ZsTooltipPlacement.above,
      child: ZsControlCore(
        identifier: 'graph.at-pill',
        onActivate: onPressed,
        semantics: SemanticsProperties(button: true, label: strings.atPillSemantics(direction.name)),
        ring: ZsRingPlacement.outside,
        ringRadius: metrics.controlLg / 2,
        builder: (context, status) =>
            _AtPillFace(status: status, metrics: metrics, strings: strings, turns: _turns(direction)),
      ),
    );
  }
}

/// The pill's look in [status]: the surface, the @ badge, the label and the arrow turned by [turns].
class _AtPillFace extends StatelessWidget {
  const _AtPillFace({required this.status, required this.metrics, required this.strings, required this.turns});

  final ZsControlStatus status;
  final ZsMetrics metrics;
  final AppLocalizations strings;
  final double turns;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsElevation elevation = ZsElevation.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final GraphTheme graph = GraphTheme.of(context);
    final Color fill = status.pressed
        ? Color.alphaBlend(colors.flOn, colors.flBg)
        : status.hovered
        ? Color.alphaBlend(colors.flHover, colors.flBg)
        : colors.flBg;
    return SizedBox(
      height: metrics.controlLg,
      child: ZsSurface(
        fill: fill,
        sheen: colors.flSheen,
        border: colors.atChromeEdge,
        shadow: elevation.flShadow,
        filter: elevation.glassBlur,
        radius: metrics.radiusPill,
        padding: const EdgeInsets.only(left: 9, right: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: <Widget>[
            _AtBadge(metrics: metrics, graph: graph),
            Text(strings.atPillLabel, style: ZsType.control.copyWith(color: colors.text)),
            AnimatedRotation(
              turns: turns,
              duration: motion.motion == 0 ? Duration.zero : motion.durToggle,
              curve: motion.easeGlide,
              child: ZanshinIcon(ZI.arrowUp, size: ZsIconSize.md, color: colors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

/// The @ badge at the pill's start: "@" on the graph's badge fill.
class _AtBadge extends StatelessWidget {
  const _AtBadge({required this.metrics, required this.graph});

  final ZsMetrics metrics;
  final GraphTheme graph;

  @override
  Widget build(BuildContext context) => Container(
    height: 16,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: graph.atBadgeFill, borderRadius: BorderRadius.circular(metrics.radiusXs)),
    child: Text(
      '@',
      style: ZsType.id.copyWith(
        fontSize: ZsType.fsSm,
        height: 1,
        fontWeight: FontWeight.w700,
        fontVariations: const <FontVariation>[FontVariation.weight(700)],
        color: graph.atBadgeText,
      ),
    ),
  );
}
