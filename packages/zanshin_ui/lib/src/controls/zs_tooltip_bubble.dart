// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_elevation.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../materials/zs_surface.dart';
import 'zs_change_id.dart';
import 'zs_control_text.dart';
import 'zs_tooltip.dart';

/// The [ZsTooltip]'s bubble, for a layer that places it itself (the graph's affordance tooltips, Story 10.6): it fades
/// in with [animation] and a 2 px drift × `--motion` from the [placement] side, takes no pointer of its own (the host
/// puts it under `IgnorePointer`) and is not in the semantics tree. Its host reports its closing to the shared warm
/// window with [ZsTooltip.markClosed] when the exit starts.
class ZsTooltipBubble extends StatelessWidget {
  /// A bubble showing [message].
  const ZsTooltipBubble({
    required this.animation,
    required this.message,
    this.cmd,
    this.shortcut,
    this.placement = ZsTooltipPlacement.below,
    this.mono = false,
    this.identifier,
    this.changeId,
    super.key,
  });

  /// `max-width:300px` (DS components/controls/controls.css:38).
  static const double _maxWidth = 300;

  /// The drift of the entrance (DS components/controls/controls.css:47-50).
  static const double _drift = 2;

  /// The entrance (forward) and exit (reverse).
  final Animation<double> animation;

  /// The label.
  final String message;

  /// The exact jj command, in mono on the second line.
  final String? cmd;

  /// A plain-text shortcut right of the label.
  final String? shortcut;

  /// The side the bubble sits on; the drift comes from it.
  final ZsTooltipPlacement placement;

  /// The [message] in mono `--fs-sm`, as jj prints it.
  final bool mono;

  /// The bubble's identifier.
  final String? identifier;

  /// A change id that [message] names as [ZsChangeId.short]; it shows with its bold parts.
  final ZsChangeId? changeId;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final double drift = _drift * ZsMotion.of(context).motion;
    final Offset from = switch (placement) {
      ZsTooltipPlacement.below => Offset(0, -drift),
      ZsTooltipPlacement.above => Offset(0, drift),
      ZsTooltipPlacement.right => Offset(-drift, 0),
      ZsTooltipPlacement.left => Offset(drift, 0),
    };
    return ExcludeSemantics(
      child: Semantics(
        identifier: identifier,
        child: FadeTransition(
          opacity: animation,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, child) => Transform.translate(offset: from * (1 - animation.value), child: child),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxWidth),
              child: ZsSurface(
                fill: colors.tooltipBg,
                border: colors.tooltipBorder,
                shadow: ZsElevation.of(context).shadowTooltip,
                radius: ZsMetrics.of(context).radiusChip,
                padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
                child: _BubbleLines(message: message, shortcut: shortcut, cmd: cmd, mono: mono, changeId: changeId),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bubble's label with its shortcut, and the command under it.
class _BubbleLines extends StatelessWidget {
  const _BubbleLines({
    required this.message,
    required this.shortcut,
    required this.cmd,
    required this.mono,
    required this.changeId,
  });

  final String message;
  final String? shortcut;
  final String? cmd;
  final bool mono;
  final ZsChangeId? changeId;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle monoStyle = zsMono(ZsType.fsSm, height: 1.35);
    final TextStyle label = (mono ? monoStyle : zsSans(ZsType.fsId, weight: FontWeight.w500, height: 1.35)).copyWith(
      color: colors.text,
    );
    final String? shortcut = this.shortcut;
    final String? cmd = this.cmd;
    final ZsChangeId? changeId = this.changeId;
    // `width:max-content` with `.zs-tip-l{justify-content:space-between}`: the bubble is as wide as its widest line,
    // and the shortcut keeps to its right edge (DS components/controls/controls.css:38, :44).
    return IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 14,
            children: <Widget>[
              Flexible(
                child: changeId == null
                    ? Text(message, style: label)
                    : Text.rich(
                        changeId.within(
                          message,
                          zsMono(ZsType.fsId, height: 1.35).copyWith(color: colors.text),
                          strong: colors.text,
                        ),
                        style: label,
                      ),
              ),
              if (shortcut != null)
                Text(
                  shortcut,
                  style: zsWeighted(label, FontWeight.w400).copyWith(color: colors.textDim),
                  softWrap: false,
                ),
            ],
          ),
          if (cmd != null) Text(cmd, style: monoStyle.copyWith(color: colors.textDim), softWrap: false),
        ],
      ),
    );
  }
}
