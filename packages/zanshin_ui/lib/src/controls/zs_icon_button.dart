// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../icons/zanshin_icon.dart';
import 'zs_badge.dart';
import 'zs_button.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';
import 'zs_spinner.dart';
import 'zs_tooltip.dart';

/// A square icon button for island toolbars, the rail and panel close buttons (DS
/// components/actions/IconButton.{d.ts,jsx,prompt.md}; actions.css:34-45): transparent at rest, hover `--fl-hover`,
/// pressed `--fl-on`; [active] (toggled, or its panel open) `--fl-on` → hover `--fl-on-hover` → pressed
/// `--fl-press`, the icon in `--text` from hover on. Under increased contrast an active button adds a 1 px
/// `--border-strong` edge (DS tokens/contrast.css:25).
///
/// [label] is its name and its tooltip (right of the rail button, below otherwise); a [badge] sits on the top-right
/// corner and joins the name ("Fetch, 3"). A Tab stop (the rail's ring inside); Space / ↩. Without [tooltip] it shows
/// no tooltip — the rail's hover preview takes its place (DS ui_kits/desktop/chrome.jsx:152) — and [label] stays
/// its name.
class ZsIconButton extends StatelessWidget implements ZsControl {
  /// An icon button showing [icon], named [label].
  const ZsIconButton({
    required this.icon,
    required this.label,
    this.onPressed,
    this.size = ZsIconButtonSize.md,
    this.active = false,
    this.badge,
    this.busy = false,
    this.disabledReason,
    this.focusNode,
    this.statesController,
    this.identifier,
    this.tooltip = true,
    super.key,
  });

  /// A `ZI` glyph.
  final String icon;

  /// Whether the action runs: a spinner takes the icon's place, presses are ignored and the cursor shows `progress`
  /// (as [ZsButton.busy]).
  final bool busy;

  /// The name, also the tooltip.
  final String label;

  /// Runs on activation; null disables the button.
  final VoidCallback? onPressed;

  /// The size.
  final ZsIconButtonSize size;

  /// Whether it is toggled on or its panel is open (`aria-pressed`).
  final bool active;

  /// A count on the corner (see [ZsBadge.count]); null, 0 and false hide it with its exit.
  final Object? badge;

  /// Why the button is disabled.
  final String? disabledReason;

  /// The button's focus node.
  final FocusNode? focusNode;

  /// A states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  /// Whether [label] shows as a tooltip; false for the rail, whose preview replaces it.
  final bool tooltip;

  bool get _hasBadge => badge != null && badge != false && badge != 0;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final (double side, double radius, ZsIconSize glyph, EdgeInsets badgeAt) = switch (size) {
      // The badge's corner offsets: `top:1px;right:0` · `top:4px;right:3px` · `top:4px;right:4px` (DS
      // components/actions/actions.css:43-45).
      ZsIconButtonSize.sm => (metrics.controlMd, metrics.radiusMd, ZsIconSize.sm, const EdgeInsets.only(top: 1)),
      ZsIconButtonSize.md => (
        metrics.controlLg,
        metrics.radiusCard,
        ZsIconSize.bar,
        const EdgeInsets.only(top: 4, right: 3),
      ),
      ZsIconButtonSize.lg => (
        metrics.chromeRailBtn,
        metrics.radiusRail,
        ZsIconSize.rail,
        const EdgeInsets.only(top: 4, right: 4),
      ),
    };
    final Widget button = ZsControlCore(
      identifier: identifier,
      focusNode: focusNode,
      statesController: statesController,
      onActivate: onPressed,
      enabled: onPressed != null,
      disabledReason: disabledReason,
      busy: busy,
      selected: active,
      semantics: SemanticsProperties(
        button: true,
        // A dot (`true`) has no count to read.
        label: _hasBadge && badge is! bool ? '$label, $badge' : label,
        toggled: active ? true : null,
      ),
      ring: size == ZsIconButtonSize.lg ? ZsRingPlacement.inside : ZsRingPlacement.outside,
      ringRadius: radius,
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        final ZsMotion motion = ZsMotion.of(context);
        final bool contrast = ZsAppearance.of(context).increasedContrast;
        final Color rest = size == ZsIconButtonSize.md ? colors.textMuted : colors.textDim;
        final bool on = status.selected;
        final Color fill = on
            ? (status.pressed ? colors.flPress : (status.hovered ? colors.flOnHover : colors.flOn))
            : (status.pressed ? colors.flOn : (status.hovered ? colors.flHover : zsButtonClear));
        final bool lit = on || status.hovered || status.pressed;
        return ZsLerpBuilder<ZsButtonLook>(
          value: zsButtonFlat(
            fill,
            lit ? colors.text : rest,
            edge: on && contrast ? colors.borderStrong : zsButtonClear,
          ),
          lerp: lerpZsButtonLook,
          duration: status.pressed ? motion.durInstant : motion.durHover,
          curve: motion.easeState,
          builder: (context, look, _) => CustomPaint(
            painter: ZsButtonLookPainter(look, radius),
            child: SizedBox.square(
              dimension: side,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Center(
                    child: busy
                        ? ZsSpinner(size: glyph, color: look.icon)
                        : ZanshinIcon(icon, size: glyph, color: look.icon),
                  ),
                  Positioned(
                    top: badgeAt.top,
                    right: badgeAt.right,
                    child: ZsBadge(count: badge),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (!tooltip) {
      return button;
    }
    return ZsTooltip(
      message: label,
      placement: size == ZsIconButtonSize.lg ? ZsTooltipPlacement.right : ZsTooltipPlacement.below,
      child: button,
    );
  }
}

/// An icon button's size (DS components/actions/IconButton.d.ts).
enum ZsIconButtonSize {
  /// 30 (`--control-md`): a panel's close button; radius `--radius-md`, `--text-dim`, the icon at sm.
  sm,

  /// 36 (`--control-lg`): inside islands; radius `--radius-card`, `--text-muted`, the icon at bar.
  md,

  /// 40 (`--chrome-rail-btn`): the rail; radius `--radius-rail`, `--text-dim`, the icon at rail, the ring inside.
  lg,
}
