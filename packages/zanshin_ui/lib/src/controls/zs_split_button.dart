// SPDX-License-Identifier: MIT

part of 'zs_button.dart';

/// A button whose label runs a command and whose divided chevron opens the alternatives (DS
/// components/actions/SplitButton.{d.ts,jsx,prompt.md}; actions.css `.zs-splitbtn`). Buttons that look the same work
/// the same: a split button runs its label, a [ZsMenuButton] only opens a menu.
///
/// One shape in the [variant]'s rest fill and ring ([ZsButtonVariant.quiet] or [ZsButtonVariant.primary]); a 1 px
/// divider inset 7 top and bottom (`--fl-border`; the primary's gold at 45 %). Each part is its own control — Tab stop,
/// hover, pressed, focus ring inside, disabled — and paints its half's step: quiet `--fl-on` / `--fl-press`, primary
/// gold at 16 % / 28 %. The chevron (`chevron-down` 12; gold on the primary) opens a [ZsMenuAnchor] of [entries] on a
/// click, Space or ↩, placed by the anchor's rules. Inside a sheet, dialog or form with a default button ↩ runs that
/// default on either part.
///
/// [onPressed] null or a [disabledReason] disables the label; a [menuDisabledReason] disables the chevron. [tooltip]
/// (with the jj [cmd]) is the label's tooltip. VoiceOver: the label is a button named [label], the chevron a button
/// named "More [label] actions"; [identifier] marks the label, `<identifier>-more` the chevron.
class ZsSplitButton extends StatelessWidget implements ZsControl {
  /// A split button labelled [label] whose chevron opens [entries].
  const ZsSplitButton({
    required this.label,
    required this.entries,
    required this.controller,
    this.onPressed,
    this.variant = ZsButtonVariant.quiet,
    this.size = ZsSplitButtonSize.md,
    this.disabledReason,
    this.menuDisabledReason,
    this.tooltip,
    this.cmd,
    this.maxWidth = 360,
    this.statesController,
    this.menuStatesController,
    this.identifier,
    super.key,
  }) : assert(
         variant == ZsButtonVariant.quiet || variant == ZsButtonVariant.primary,
         'A split button is quiet or primary.',
       );

  /// The command the label runs, in sentence case.
  final String label;

  /// The alternatives the chevron opens.
  final List<ZsMenuEntry> entries;

  /// The menu's controller, which the caller creates and disposes.
  final ZsMenuController controller;

  /// Runs on the label's activation; null disables the label.
  final VoidCallback? onPressed;

  /// The look: quiet or primary.
  final ZsButtonVariant variant;

  /// The size.
  final ZsSplitButtonSize size;

  /// Why the label is disabled.
  final String? disabledReason;

  /// Why the chevron is disabled.
  final String? menuDisabledReason;

  /// The label's tooltip.
  final String? tooltip;

  /// The jj command under the [tooltip].
  final String? cmd;

  /// The widest the menu grows by its content ([ZsMenuAnchor.maxWidth]).
  final double maxWidth;

  /// The label's states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  /// The chevron's states controller.
  final WidgetStatesController? menuStatesController;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) => ZsMenuAnchor(
    entries: entries,
    controller: controller,
    maxWidth: maxWidth,
    builder: (context, controller) => _SplitShape(button: this, controller: controller),
  );
}

/// A split button's size (DS components/actions/SplitButton.d.ts).
enum ZsSplitButtonSize {
  /// 30 (`--control-md`): padding 0 12, the chevron 0 7, radius `--radius-btn`, `--type-control`.
  md,

  /// 26 (`--control-sm`): padding 0 10, the chevron 0 6, radius 8, 12 px.
  sm,
}

/// [button]'s shape: the label part, the divider and the chevron part, which opens [controller]'s menu.
class _SplitShape extends StatelessWidget {
  const _SplitShape({required this.button, required this.controller});

  final ZsSplitButton button;
  final ZsMenuController controller;

  @override
  Widget build(BuildContext context) {
    final String label = button.label;
    final String? disabledReason = button.disabledReason;
    final String? identifier = button.identifier;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final small = button.size == ZsSplitButtonSize.sm;
    final primary = button.variant == ZsButtonVariant.primary;
    final bool contrast = ZsAppearance.of(context).increasedContrast;
    final double radius = small ? 8 : metrics.radiusBtn;
    final ZsButtonLook rest = _splitRestLook(colors, primary: primary, contrast: contrast);
    Widget labelPart = _SplitPart(
      button: button,
      leading: true,
      radius: radius,
      onActivate: disabledReason == null ? button.onPressed : null,
      disabledReason: disabledReason,
      semanticLabel: label,
      identifier: identifier,
      states: button.statesController,
    );
    final String? tip = button.tooltip;
    if (tip != null) {
      labelPart = ZsTooltip(message: tip, cmd: button.cmd, child: labelPart);
    }
    final Color gold = colors.gold;
    return CustomPaint(
      painter: ZsButtonLookPainter(rest, radius),
      child: SizedBox(
        height: small ? metrics.controlSm : metrics.controlMd,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            labelPart,
            _SplitDivider(color: primary ? gold.withValues(alpha: gold.a * .45) : colors.flBorder),
            _SplitChevron(button: button, controller: controller, radius: radius),
          ],
        ),
      ),
    );
  }
}

/// [button]'s chevron part, which opens [controller]'s menu, with its "More … actions" tooltip while enabled.
class _SplitChevron extends StatelessWidget {
  const _SplitChevron({required this.button, required this.controller, required this.radius});

  final ZsSplitButton button;
  final ZsMenuController controller;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final String? menuDisabledReason = button.menuDisabledReason;
    final String? identifier = button.identifier;
    final String more = zsStrings(context).splitButtonMore(button.label);
    final Widget chevron = _SplitPart(
      button: button,
      leading: false,
      radius: radius,
      onActivate: menuDisabledReason == null ? controller.open : null,
      disabledReason: menuDisabledReason,
      semanticLabel: more,
      identifier: identifier == null ? null : '$identifier-more',
      states: button.menuStatesController,
    );
    return menuDisabledReason == null ? ZsTooltip(message: more, child: chevron) : chevron;
  }
}

/// A split button's rest fill and ring: the gold primary, or the quiet `--fl-hover` with its contrast edge.
ZsButtonLook _splitRestLook(ZsColors colors, {required bool primary, required bool contrast}) => primary
    ? (
        fillA: colors.primaryFillA,
        fillB: colors.primaryFillB,
        ring: colors.primaryRing,
        edge: zsButtonClear,
        text: colors.text,
        icon: colors.primaryIcon,
      )
    : zsButtonFlat(colors.flHover, colors.textMuted, edge: contrast ? colors.borderStrong : zsButtonClear);

/// The 1 px divider between a split button's parts, inset 7 top and bottom.
class _SplitDivider extends StatelessWidget {
  const _SplitDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: SizedBox(
      width: 1,
      child: ColoredBox(color: color),
    ),
  );
}

/// One part of [button]: its own control, painting its half's hover and press step over the shape; the [leading] part
/// shows the label, the other the chevron.
class _SplitPart extends StatelessWidget {
  const _SplitPart({
    required this.button,
    required this.leading,
    required this.radius,
    required this.onActivate,
    required this.disabledReason,
    required this.semanticLabel,
    required this.identifier,
    required this.states,
  });

  final ZsSplitButton button;
  final bool leading;
  final double radius;
  final VoidCallback? onActivate;
  final String? disabledReason;
  final String semanticLabel;
  final String? identifier;
  final WidgetStatesController? states;

  @override
  Widget build(BuildContext context) => ZsControlCore(
    identifier: identifier,
    statesController: states,
    onActivate: onActivate,
    enabled: onActivate != null,
    disabledReason: disabledReason,
    semantics: SemanticsProperties(button: true, label: semanticLabel),
    // shortcut: the ring takes the shape's radius on all four corners, where the CSS outline squares the divider
    // side; give ZsFocusRing per-corner radii if that shows.
    ring: ZsRingPlacement.inside,
    ringRadius: radius,
    builder: (context, status) => _SplitPartFace(button: button, leading: leading, radius: radius, status: status),
  );
}

/// The fill of a split button's part for [status]: quiet `--fl-on` / `--fl-press`, primary gold at 16 % / 28 %.
Color _splitPartFill(ZsColors colors, ZsControlStatus status, {required bool primary}) {
  final Color gold = colors.gold;
  if (primary) {
    return status.pressed
        ? gold.withValues(alpha: gold.a * .28)
        : (status.hovered ? gold.withValues(alpha: gold.a * .16) : zsButtonClear);
  }
  return status.pressed ? colors.flPress : (status.hovered ? colors.flOn : zsButtonClear);
}

/// The face of one part of [button] for [status], fading between its looks.
class _SplitPartFace extends StatelessWidget {
  const _SplitPartFace({required this.button, required this.leading, required this.radius, required this.status});

  final ZsSplitButton button;
  final bool leading;
  final double radius;
  final ZsControlStatus status;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final primary = button.variant == ZsButtonVariant.primary;
    // Keyboard focus brightens the text only; the fill stays the hover's and the press's (DS actions.css:68).
    final bool lit = status.hovered || status.pressed || status.focusVisible;
    return ZsLerpBuilder<ZsButtonLook>(
      value: zsButtonFlat(
        _splitPartFill(colors, status, primary: primary),
        primary || lit ? colors.text : colors.textMuted,
      ),
      lerp: lerpZsButtonLook,
      duration: status.pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, look, _) =>
          _SplitPartContent(button: button, leading: leading, radius: radius, look: look, gold: colors.gold),
    );
  }
}

/// One part of [button] painted in [look]: the [leading] part's label, or the chevron.
class _SplitPartContent extends StatelessWidget {
  const _SplitPartContent({
    required this.button,
    required this.leading,
    required this.radius,
    required this.look,
    required this.gold,
  });

  final ZsSplitButton button;
  final bool leading;
  final double radius;
  final ZsButtonLook look;
  final Color gold;

  @override
  Widget build(BuildContext context) {
    final primary = button.variant == ZsButtonVariant.primary;
    final small = button.size == ZsSplitButtonSize.sm;
    final Color color = look.text;
    return CustomPaint(
      painter: _HalfPainter(look.fillA, radius, leading: leading),
      child: leading
          ? Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 10 : 12),
              child: Center(
                widthFactor: 1,
                child: Text(
                  button.label,
                  style: ZsType.control.copyWith(color: color, fontSize: small ? ZsType.fsMd : null),
                  softWrap: false,
                ),
              ),
            )
          : Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 6 : 7),
              child: Center(
                widthFactor: 1,
                child: ZanshinIcon(
                  ZI.chevronDown,
                  size: ZsIconSize.sm,
                  color: primary ? gold : color.withValues(alpha: color.a * .8),
                ),
              ),
            ),
    );
  }
}

/// Fills a split button's part, rounded on its outer side only.
class _HalfPainter extends CustomPainter {
  _HalfPainter(this.color, this.radius, {required this.leading});

  final Color color;
  final double radius;
  final bool leading;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) {
      return;
    }
    final corner = Radius.circular(radius.clamp(0, size.shortestSide / 2));
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Offset.zero & size,
        topLeft: leading ? corner : Radius.zero,
        bottomLeft: leading ? corner : Radius.zero,
        topRight: leading ? Radius.zero : corner,
        bottomRight: leading ? Radius.zero : corner,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_HalfPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius || oldDelegate.leading != leading;
}
