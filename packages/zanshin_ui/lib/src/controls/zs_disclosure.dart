// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_control_text.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';
import 'zs_text_rung.dart';

/// A disclosure row that opens a section (DS components/controls/Disclosure.{d.ts,jsx,prompt.md};
/// controls.css:108-118): a 30 px header, padding 0 8 0 6, gap 6, radius `--radius-md`, 600 `--fs-md` in
/// `--text-muted` — hover `--fl-hover` with `--text`, pressed `--fl-on` — with an sm chevron in `--text-dim` that turns
/// 90° on `--dur-expand` / `--ease-glide`, the label, and a mono [meta] in `--text-faint` at the end (stepping up a
/// rung on the fill). The body's height follows on `--dur-expand` / glide (it jumps under reduce motion) while its
/// opacity fades on `--dur-panel` / `--ease-state`; it is clipped while it moves, and a closed body is hidden from
/// VoiceOver.
///
/// The ring sits inside the header. Space / ↩ toggle (inside a sheet, dialog or form with a default button ↩ runs
/// that default), → opens, ← closes, each through [onToggle]; the disclosure shows what [open] says. VoiceOver: a
/// button, expanded or collapsed.
class ZsDisclosure extends StatelessWidget implements ZsControl {
  /// A disclosure labelled [label] over [child].
  const ZsDisclosure({
    required this.label,
    required this.child,
    required this.open,
    this.onToggle,
    this.meta,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// `min-height:30px` (DS components/controls/controls.css:110).
  static const double _header = 30;

  /// The header's label.
  final String label;

  /// The section.
  final Widget child;

  /// Whether the section is open.
  final bool open;

  /// Called with the new state; null leaves the disclosure as it is.
  final ValueChanged<bool>? onToggle;

  /// A count at the end of the header, mono.
  final String? meta;

  /// A states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final Widget header = ZsControlCore(
      identifier: identifier,
      statesController: statesController,
      onActivate: () => onToggle?.call(!open),
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.arrowRight): VoidCallbackIntent(
          () => open ? null : onToggle?.call(true),
        ),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): VoidCallbackIntent(
          () => open ? onToggle?.call(false) : null,
        ),
      },
      actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
      semantics: SemanticsProperties(button: true, expanded: open, label: label, value: meta),
      ring: ZsRingPlacement.inside,
      ringRadius: metrics.radiusMd,
      builder: (context, status) =>
          _DisclosureHeader(disclosure: this, status: status, radius: metrics.radiusMd, motion: motion),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        header,
        _DisclosureBody(open: open, motion: motion, child: child),
      ],
    );
  }
}

/// [disclosure]'s header for [status]: its fill and label colour fade between the states.
class _DisclosureHeader extends StatelessWidget {
  const _DisclosureHeader({required this.disclosure, required this.status, required this.radius, required this.motion});

  final ZsDisclosure disclosure;
  final ZsControlStatus status;
  final double radius;
  final ZsMotion motion;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final rung = ZsTextRung.of(colors, hovered: status.hovered, raised: status.pressed);
    final bool lit = status.hovered || status.pressed;
    const clear = Color(0x00000000);
    return ZsLerpBuilder<(Color, Color)>(
      value: (
        status.pressed ? colors.flOn : (status.hovered ? colors.flHover : clear),
        lit ? colors.text : colors.textMuted,
      ),
      lerp: (a, b, t) => (Color.lerp(a.$1, b.$1, t)!, Color.lerp(a.$2, b.$2, t)!),
      duration: status.pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, look, _) => DecoratedBox(
        decoration: BoxDecoration(color: look.$1, borderRadius: BorderRadius.circular(radius)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: ZsDisclosure._header),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
            child: _DisclosureRow(
              disclosure: disclosure,
              text: look.$2,
              chevronColor: colors.textDim,
              metaColor: rung.faint,
              motion: motion,
            ),
          ),
        ),
      ),
    );
  }
}

/// [disclosure]'s header row: the turning chevron, the label in [text] and the mono meta in [metaColor].
class _DisclosureRow extends StatelessWidget {
  const _DisclosureRow({
    required this.disclosure,
    required this.text,
    required this.chevronColor,
    required this.metaColor,
    required this.motion,
  });

  final ZsDisclosure disclosure;
  final Color text;
  final Color chevronColor;
  final Color metaColor;
  final ZsMotion motion;

  @override
  Widget build(BuildContext context) {
    final String? meta = disclosure.meta;
    return Row(
      spacing: 6,
      children: <Widget>[
        ZsLerpBuilder<double>(
          value: disclosure.open ? 1 : 0,
          lerp: (a, b, t) => a + (b - a) * t,
          duration: motion.durExpand,
          curve: motion.easeGlide,
          builder: (context, turn, child) => Transform.rotate(angle: turn * math.pi / 2, child: child),
          child: ZanshinIcon(ZI.chevronRight, size: ZsIconSize.sm, color: chevronColor),
        ),
        Expanded(
          child: Text(
            disclosure.label,
            style: zsSans(ZsType.fsMd, weight: FontWeight.w600, height: ZsType.lhSnug).copyWith(color: text),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (meta != null) Text(meta, style: zsMono(ZsType.fsSm).copyWith(color: metaColor)),
      ],
    );
  }
}

/// The section [child]: its height follows [open] on `--dur-expand`, its opacity on `--dur-panel`; hidden from
/// VoiceOver and focus while closed.
class _DisclosureBody extends StatelessWidget {
  const _DisclosureBody({required this.open, required this.motion, required this.child});

  final bool open;
  final ZsMotion motion;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !open,
    child: ZsLerpBuilder<double>(
      value: open ? 1 : 0,
      lerp: (a, b, t) => a + (b - a) * t,
      duration: motion.durPanel,
      curve: motion.easeState,
      builder: (context, opacity, child) => Opacity(opacity: opacity, child: child),
      child: ZsLerpBuilder<double>(
        value: open ? 1 : 0,
        lerp: (a, b, t) => a + (b - a) * t,
        duration: motion.durExpand,
        curve: motion.easeGlide,
        builder: (context, height, child) => ClipRect(
          child: Align(alignment: Alignment.topCenter, heightFactor: height, child: child),
        ),
        child: ExcludeFocus(excluding: !open, child: child),
      ),
    ),
  );
}
