// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_control_text.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';
import 'zs_text_rung.dart';

/// The popover's way out (DS components/surfaces/Popover.jsx:30-39; surfaces.css:49-54): a 36 px row, the label
/// left in `--text-muted`, the [action] (`--fs-md`, `--text-dim`) and a [shortcut] (`--text-faint`) right — a
/// shortcut only when the row does exactly what it does. Hover `--fl-hover` with `--text`, pressed `--fl-on`; the
/// right side's text steps up a rung on the fill; the focus ring sits inside the row.
class ZsOptionLink extends StatelessWidget implements ZsControl {
  /// A row labelled [label].
  const ZsOptionLink({
    required this.label,
    this.action,
    this.shortcut,
    this.onPressed,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// `min-height:36px` (DS components/surfaces/surfaces.css:50).
  static const double _minHeight = 36;

  /// Where it leads.
  final String label;

  /// The right side ("Settings…").
  final String? action;

  /// A plain-text shortcut ("⌘,").
  final String? shortcut;

  /// Runs on activation.
  final VoidCallback? onPressed;

  /// A states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final double radius = ZsMetrics.of(context).radiusMd;
    return ZsControlCore(
      identifier: identifier,
      statesController: statesController,
      onActivate: onPressed,
      enabled: onPressed != null,
      semantics: SemanticsProperties(button: true, label: label),
      ring: ZsRingPlacement.inside,
      ringRadius: radius,
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        final ZsMotion motion = ZsMotion.of(context);
        final rung = ZsTextRung.of(colors, hovered: status.hovered, raised: status.pressed);
        final bool lit = status.hovered || status.pressed;
        const clear = Color(0x00000000);
        final String? action = this.action;
        final String? shortcut = this.shortcut;
        final TextStyle sansMd = zsSans(ZsType.fsMd);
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
              constraints: BoxConstraints(minHeight: _minHeight + ZsMetrics.of(context).rowStep),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  spacing: 12,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        label,
                        style: zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: look.$2),
                      ),
                    ),
                    if (action != null || shortcut != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: <Widget>[
                          if (action != null) Text(action, style: sansMd.copyWith(color: rung.dim)),
                          if (shortcut != null) Text(shortcut, style: sansMd.copyWith(color: rung.faint)),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
