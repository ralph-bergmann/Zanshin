// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_elevation.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../materials/zs_surface.dart';
import '../zs_strings.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';
import 'zs_menu_anchor.dart';
import 'zs_spinner.dart';
import 'zs_tooltip.dart';

// The menu button builds the button's own look through its private constructor.
part 'zs_menu_button.dart';
// The split button shares the button's look and painter.
part 'zs_split_button.dart';

/// A text button for commands (DS components/actions/Button.{d.ts,jsx,prompt.md}; actions.css:1-32): 30 high
/// (`--control-md`; lg 44), padding 0 12 (lg 0 16 0 13), gap 7 (lg 8), radius `--radius-btn` (lg `--radius-island`),
/// `--type-control` (lg at `--fs-base`); the icon sits before the label at md (lg at lg).
///
/// Rest → hover → pressed is one fill step each, the press instant, no shrink; every colour fades on `--dur-hover`
/// and the press appears at once (DS readme.md:102). The gold [ZsButtonVariant.primary] and the red
/// [ZsButtonVariant.destructive] step fill and inset 1 px ring together; the large primary lays the gold over the
/// island glass (`--fl-bg` with `--glass-blur`) and `--fl-shadow` (DS components/actions/actions.css:16-18). Under
/// increased contrast every other variant adds a 1 px `--border-strong` edge (DS tokens/contrast.css:23); the gold
/// stays in an inactive window.
///
/// [iconOnly] makes it square with [label] as its name and tooltip. [busy] puts a spinner in the icon slot and keeps the
/// label; the width holds with an [icon], and without one the button grows by the spinner and its gap. It ignores
/// presses and shows the `progress` cursor. A Tab stop; Space presses it, the press showing while held; ↩ presses it
/// too, except inside a sheet, dialog or form with a default button (a `ZsDefaultButtonScope`), where ↩ runs that
/// default. VoiceOver: a button with [semanticLabel], else [label]; busy reads "busy"; disabled with a reason reads the
/// reason.
class ZsButton extends StatelessWidget implements ZsControl {
  /// A button labelled [label].
  const ZsButton({
    required this.label,
    this.onPressed,
    this.variant = ZsButtonVariant.quiet,
    this.size = ZsButtonSize.sm,
    this.icon,
    this.iconColor,
    this.iconOnly = false,
    this.busy = false,
    this.disabledReason,
    this.semanticLabel,
    this.focusNode,
    this.statesController,
    this.identifier,
    super.key,
  }) : assert(!iconOnly || icon != null, 'An icon-only button needs an icon.'),
       _chevron = false,
       _active = false;

  /// [ZsMenuButton]'s button: the label (or, [iconOnly], the icon) followed by the menu's chevron.
  const ZsButton._withChevron({
    required this.label,
    required this.onPressed,
    required this.variant,
    required this.size,
    required this.icon,
    required this.iconOnly,
    required this._active,
    required this.disabledReason,
    required this.focusNode,
    required this.statesController,
    required this.identifier,
  }) : busy = false,
       iconColor = null,
       semanticLabel = null,
       _chevron = true;

  /// The verb, in sentence case; the name and tooltip of an icon-only button.
  final String label;

  /// Runs on activation; null disables the button.
  final VoidCallback? onPressed;

  /// The look.
  final ZsButtonVariant variant;

  /// The size.
  final ZsButtonSize size;

  /// A `ZI` glyph before the label.
  final String? icon;

  /// The [icon]'s colour in place of the variant's (the `--add` check of a "Copied" state); a disabled or busy button
  /// keeps its own look.
  final Color? iconColor;

  /// Whether the button shows only its [icon], square.
  final bool iconOnly;

  /// Whether the action runs.
  final bool busy;

  /// Why the button is disabled.
  final String? disabledReason;

  /// The name VoiceOver reads in place of [label], when the short label alone would not say what the button does.
  final String? semanticLabel;

  /// The button's focus node.
  final FocusNode? focusNode;

  /// A states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  /// Whether a `chevron-down` follows the label ([ZsMenuButton]).
  final bool _chevron;

  /// Whether an icon-only menu button's glyph is `--accent` ([ZsMenuButton.active]).
  final bool _active;

  bool get _large => size == ZsButtonSize.lg;

  /// The large primary paints glass.
  bool get _glass => _large && variant == ZsButtonVariant.primary;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final double radius = _large ? metrics.radiusIsland : metrics.radiusBtn;
    final Widget button = ZsControlCore(
      identifier: identifier,
      focusNode: focusNode,
      statesController: statesController,
      onActivate: onPressed,
      enabled: onPressed != null,
      disabledReason: disabledReason,
      busy: busy,
      semantics: SemanticsProperties(button: true, label: semanticLabel ?? label),
      ring: ZsRingPlacement.outside,
      ringRadius: radius,
      // The large primary paints glass: an Opacity above it would drop the blur.
      dimThroughFade: _glass,
      builder: (context, status) => _ButtonFace(button: this, status: status, metrics: metrics, radius: radius),
    );
    return iconOnly ? ZsTooltip(message: label, child: button) : button;
  }
}

/// A text button's look (DS components/actions/Button.d.ts; actions.css:4-32).
enum ZsButtonVariant {
  /// The quiet default: `--fl-hover` → `--fl-on` → `--fl-press`, `--text-muted` turning `--text` (the DS's
  /// "default").
  quiet,

  /// Transparent, `--text-dim`: hover `--fl-hover`, pressed `--fl-on`.
  ghost,

  /// Quiet until hover, then a red tint with red text, never a solid red fill: `--danger-hover` → `--danger-press`.
  danger,

  /// The confirmation's filled red button, the primary's build in red (`--destructive-*`); its icon in `--rem`.
  destructive,

  /// The gold primary, the one main action of a view (`--primary-*`; DS readme.md:143).
  primary,
}

/// A text button's size (DS components/actions/Button.d.ts).
enum ZsButtonSize {
  /// 30 (`--control-md`): inspector, dialogs, settings.
  sm,

  /// The same 30; kept for the DS's existing calls.
  md,

  /// 44 (`--control-xl`): the top bar's one primary action, radius `--radius-island`, `--fs-base`.
  lg,
}

/// The fills, ring and colours a button paints in one state.
typedef ZsButtonLook = ({Color fillA, Color fillB, Color ring, Color edge, Color text, Color icon});

/// The look [t] of the way from [a] to [b].
ZsButtonLook lerpZsButtonLook(ZsButtonLook a, ZsButtonLook b, double t) => (
  fillA: Color.lerp(a.fillA, b.fillA, t)!,
  fillB: Color.lerp(a.fillB, b.fillB, t)!,
  ring: Color.lerp(a.ring, b.ring, t)!,
  edge: Color.lerp(a.edge, b.edge, t)!,
  text: Color.lerp(a.text, b.text, t)!,
  icon: Color.lerp(a.icon, b.icon, t)!,
);

/// No colour: a fill, ring or edge a button does not paint.
const zsButtonClear = Color(0x00000000);

/// A flat look: one fill, the [text] colour for the icon too.
ZsButtonLook zsButtonFlat(Color fill, Color text, {Color edge = zsButtonClear}) =>
    (fillA: fill, fillB: fill, ring: zsButtonClear, edge: edge, text: text, icon: text);

/// Paints a control's fill — a solid colour, or the 180° two-stop gradient of the gold and red builds — and its inset
/// 1 px ring and edge (`box-shadow: inset 0 0 0 1px`).
class ZsButtonLookPainter extends CustomPainter {
  ZsButtonLookPainter(this.look, this.radius);

  final ZsButtonLook look;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(box, Radius.circular(radius.clamp(0, size.shortestSide / 2)));
    final fill = Paint();
    if (look.fillA == look.fillB) {
      fill.color = look.fillA;
    } else {
      fill.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[look.fillA, look.fillB],
      ).createShader(box);
    }
    canvas.drawRRect(rrect, fill);
    for (final line in <Color>[look.ring, look.edge]) {
      if (line.a > 0) {
        canvas.drawDRRect(rrect, rrect.deflate(1), Paint()..color = line);
      }
    }
  }

  @override
  bool shouldRepaint(ZsButtonLookPainter oldDelegate) => oldDelegate.look != look || oldDelegate.radius != radius;
}

ZsButtonLook _buttonLook(ZsColors c, ZsControlStatus s, ZsButtonVariant variant, {required bool contrast}) {
  final Color edge = contrast ? c.borderStrong : zsButtonClear;
  return switch (variant) {
    ZsButtonVariant.quiet => _quietLook(c, s, edge),
    ZsButtonVariant.ghost => _ghostLook(c, s, edge),
    ZsButtonVariant.danger => _dangerLook(c, s, edge),
    ZsButtonVariant.primary => _primaryLook(c, s),
    ZsButtonVariant.destructive => _destructiveLook(c, s),
  };
}

ZsButtonLook _quietLook(ZsColors c, ZsControlStatus s, Color edge) {
  final bool hover = s.hovered;
  final bool press = s.pressed;
  return zsButtonFlat(
    press ? c.flPress : (hover ? c.flOn : c.flHover),
    hover || press ? c.text : c.textMuted,
    edge: edge,
  );
}

ZsButtonLook _ghostLook(ZsColors c, ZsControlStatus s, Color edge) {
  final bool hover = s.hovered;
  final bool press = s.pressed;
  return zsButtonFlat(
    press ? c.flOn : (hover ? c.flHover : zsButtonClear),
    hover || press ? c.text : c.textDim,
    edge: edge,
  );
}

ZsButtonLook _dangerLook(ZsColors c, ZsControlStatus s, Color edge) {
  final bool hover = s.hovered;
  final bool press = s.pressed;
  return zsButtonFlat(
    press ? c.dangerPress : (hover ? c.dangerHover : zsButtonClear),
    hover || press ? c.rem : c.textDim,
    edge: edge,
  );
}

ZsButtonLook _primaryLook(ZsColors c, ZsControlStatus s) {
  final bool hover = s.hovered;
  final bool press = s.pressed;
  return (
    fillA: press ? c.primaryFillAPress : (hover ? c.primaryFillAHover : c.primaryFillA),
    fillB: press ? c.primaryFillBPress : (hover ? c.primaryFillBHover : c.primaryFillB),
    ring: hover || press ? c.primaryRingHover : c.primaryRing,
    edge: zsButtonClear,
    text: c.text,
    icon: c.primaryIcon,
  );
}

ZsButtonLook _destructiveLook(ZsColors c, ZsControlStatus s) {
  final bool hover = s.hovered;
  final bool press = s.pressed;
  return (
    fillA: press ? c.destructiveFillAPress : (hover ? c.destructiveFillAHover : c.destructiveFillA),
    fillB: press ? c.destructiveFillBPress : (hover ? c.destructiveFillBHover : c.destructiveFillB),
    ring: hover || press ? c.destructiveRingHover : c.destructiveRing,
    edge: zsButtonClear,
    text: c.text,
    icon: c.rem,
  );
}

/// The painted face of [button] for [status].
class _ButtonFace extends StatelessWidget {
  const _ButtonFace({required this.button, required this.status, required this.metrics, required this.radius});

  final ZsButton button;
  final ZsControlStatus status;
  final ZsMetrics metrics;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool contrast = ZsAppearance.of(context).increasedContrast;
    return ZsLerpBuilder<ZsButtonLook>(
      value: _buttonLook(colors, status, button.variant, contrast: contrast),
      lerp: lerpZsButtonLook,
      duration: status.pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, look, _) =>
          _ButtonPainted(button: button, status: status, look: look, metrics: metrics, radius: radius, colors: colors),
    );
  }
}

/// [button]'s content painted in [look]; the large primary laid over the island glass.
class _ButtonPainted extends StatelessWidget {
  const _ButtonPainted({
    required this.button,
    required this.status,
    required this.look,
    required this.metrics,
    required this.radius,
    required this.colors,
  });

  final ZsButton button;
  final ZsControlStatus status;
  final ZsButtonLook look;
  final ZsMetrics metrics;
  final double radius;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final Widget painted = CustomPaint(
      painter: ZsButtonLookPainter(look, radius),
      child: _ButtonContent(button: button, status: status, look: look, metrics: metrics, accent: colors.accent),
    );
    if (!button._glass) {
      return painted;
    }
    final ZsElevation elevation = ZsElevation.of(context);
    return ZsSurface(
      fill: colors.flBg,
      shadow: elevation.flShadow,
      radius: radius,
      filter: elevation.glassBlur,
      // The surface shows the arrow; the button's own cursor (progress while busy) must win inside it.
      child: MouseRegion(cursor: button.busy ? SystemMouseCursors.progress : SystemMouseCursors.basic, child: painted),
    );
  }
}

/// [button]'s icon, label and chevron in [look]: the icon-only menu button, the square icon button or the label row.
class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.button,
    required this.status,
    required this.look,
    required this.metrics,
    required this.accent,
  });

  final ZsButton button;
  final ZsControlStatus status;
  final ZsButtonLook look;
  final ZsMetrics metrics;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final bool busy = button.busy;
    final bool large = button._large;
    final double height = large ? metrics.controlXl : metrics.controlMd;
    final ZsIconSize iconSize = large ? ZsIconSize.lg : ZsIconSize.md;
    final String? glyph = button.icon;
    final Color iconInk = busy || status.disabled ? look.icon : (button.iconColor ?? look.icon);
    final Widget? mark = busy
        ? ZsSpinner(size: iconSize, color: iconInk)
        : (glyph == null ? null : ZanshinIcon(glyph, size: iconSize, color: iconInk));
    final Color textColor = look.text;
    final Widget chevron = ZanshinIcon(
      ZI.chevronDown,
      size: ZsIconSize.sm,
      color: textColor.withValues(alpha: textColor.a * .75),
    );
    if (button.iconOnly && button._chevron) {
      // The icon-only menu button: 26 high, padding 0 5 0 6, the glyph and the chevron 2 apart (DS
      // components/actions/actions.css `.zs-menubtn.is-icon`).
      return SizedBox(
        height: metrics.controlSm,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 5, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: <Widget>[
              ZanshinIcon(
                button.icon!,
                size: ZsIconSize.md,
                color: button._active && button.onPressed != null ? accent : look.icon,
              ),
              chevron,
            ],
          ),
        ),
      );
    }
    if (button.iconOnly) {
      return SizedBox.square(
        dimension: height,
        child: Center(child: mark),
      );
    }
    return _ButtonLabelRow(button: button, mark: mark, textColor: textColor, chevron: chevron, height: height);
  }
}

/// [button]'s label row: [mark], the label in [textColor] and, for a menu button, [chevron].
class _ButtonLabelRow extends StatelessWidget {
  const _ButtonLabelRow({
    required this.button,
    required this.mark,
    required this.textColor,
    required this.chevron,
    required this.height,
  });

  final ZsButton button;
  final Widget? mark;
  final Color textColor;
  final Widget chevron;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bool large = button._large;
    final bool withChevron = button._chevron;
    final Widget? mark = this.mark;
    final double gap = large ? 8 : 7;
    // The menu's chevron sits 5 after the label and 4 nearer the edge (DS actions.css `.zs-menubtn>span{gap:5px}`,
    // `.zs-btn.zs-menubtn{padding-right:8px}`).
    final double chevronPull = withChevron ? 4 : 0;
    return SizedBox(
      height: height,
      child: Padding(
        // `padding:0 12px` (lg `0 16px 0 13px`; DS components/actions/actions.css:4, :8).
        padding: large
            ? EdgeInsets.fromLTRB(13, 0, 16 - chevronPull, 0)
            : EdgeInsets.fromLTRB(12, 0, 12 - chevronPull, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (mark != null) ...<Widget>[mark, SizedBox(width: gap)],
            Text(
              button.label,
              style: ZsType.control.copyWith(
                color: textColor,
                fontSize: large ? ZsType.fsBase : null,
              ),
              softWrap: false,
            ),
            if (withChevron) ...<Widget>[const SizedBox(width: 5), chevron],
          ],
        ),
      ),
    );
  }
}
