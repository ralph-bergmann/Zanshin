// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';

/// The funnel in a file list's header: the `filter` glyph and, while [active] entries are ticked, their
/// number; 24 high, padding 0 6, radius 7, `--text-dim`, `--accent` while any is ticked, hover or [open] `--fl-hover`
/// with `--text`.
class FileMasksButton extends StatelessWidget {
  /// The funnel showing [active].
  const FileMasksButton({required this.active, required this.open, required this.onPressed, super.key});

  /// How many entries are ticked.
  final int active;

  /// Whether the popover is open.
  final bool open;

  /// Opens or closes the popover.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String tooltip = active > 0 ? strings.fileMasksButtonActiveTooltip(active) : strings.fileMasksButtonTooltip;
    return ZsTooltip(
      message: tooltip,
      child: ZsControlCore(
        identifier: 'inspector-file-masks',
        onActivate: onPressed,
        ring: ZsRingPlacement.inside,
        ringRadius: 7,
        semantics: SemanticsProperties(button: true, expanded: open, label: tooltip),
        builder: (context, status) {
          final ZsColors colors = ZsColors.of(context);
          final bool lit = open || status.hovered;
          final Color ink = lit ? colors.text : (active > 0 ? colors.accent : colors.textDim);
          return Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: lit ? colors.flHover : colors.flHover.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 3,
              children: <Widget>[
                ZanshinIcon(ZI.filter, size: ZsIconSize.md, color: ink),
                if (active > 0)
                  Text(
                    '$active',
                    style: ZsType.secondary.copyWith(
                      fontSize: ZsType.fsSm,
                      fontWeight: FontWeight.w600,
                      fontVariations: const <FontVariation>[FontVariation.weight(600)],
                      color: ink,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
