// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_elevation.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../jj_message.dart';
import '../materials/zs_surface.dart';
import 'zs_change_id.dart';
import 'zs_control_text.dart';
import 'zs_tooltip.dart';

/// The [ZsTooltip]'s bubble, for a layer that places it itself (the graph's affordance tooltips, Story 10.6): it fades
/// in with [animation] and a 2 px drift × `--motion` from the [placement] side, takes no pointer of its own (the host
/// puts it under `IgnorePointer`) and is not in the semantics tree. Its host reports its closing to the shared warm
/// window with [ZsTooltip.markClosed] when the exit starts.
///
/// It is at most 300 wide. A [mono] message with jj's diagram ([JjMessage.hasDiagram]) is as wide as its widest diagram
/// line, from 300 up to 640 and never wider than the window (the overlay the bubble is laid out in) less 8 px on each
/// side: the diagram lines never wrap, so jj's marker stays under the part it marks, and the words wrap at the bubble's
/// width. A diagram line wider than the bubble is cut at its edges, opened with the marker in view as `JjDiagram` opens
/// ([jjMarkerOffset]).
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

  /// How wide a bubble with jj's diagram may grow (DS components/controls/Tooltip.jsx, the layout effect that sets
  /// `--tip-max`).
  static const double _diagramMaxWidth = 640;

  /// The bubble's distance to the window edge (`ZsTooltip`'s placement keeps it).
  static const double _margin = 8;

  /// The padding left and right, and the border.
  static const double _chrome = 16 + 2 * ZsSurface.borderWidth;

  /// The drift of the entrance (DS components/controls/controls.css:54-57).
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
    final double drift = _drift * ZsMotion.of(context).motion;
    final Offset from = switch (placement) {
      ZsTooltipPlacement.below => Offset(0, -drift),
      ZsTooltipPlacement.above => Offset(0, drift),
      ZsTooltipPlacement.right => Offset(-drift, 0),
      ZsTooltipPlacement.left => Offset(drift, 0),
    };
    final JjMessage? jj = mono && changeId == null ? JjMessage(message) : null;
    final JjMessage? drawn = jj != null && jj.hasDiagram ? jj : null;
    return ExcludeSemantics(
      child: Semantics(
        identifier: identifier,
        child: FadeTransition(
          opacity: animation,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, child) => Transform.translate(offset: from * (1 - animation.value), child: child),
            child: drawn == null
                ? _BubbleBox(
                    maxWidth: _maxWidth,
                    child: _BubbleLines(message: message, shortcut: shortcut, cmd: cmd, mono: mono, changeId: changeId),
                  )
                : _DiagramBubble(message: message, diagram: drawn, shortcut: shortcut, cmd: cmd),
          ),
        ),
      ),
    );
  }
}

/// A mono bubble with jj's [diagram] in its [message]: as wide as the widest diagram line, from 300 up to 640 and at
/// most the window (the overlay the bubble is laid out in) less 8 px on each side.
class _DiagramBubble extends StatelessWidget {
  const _DiagramBubble({required this.message, required this.diagram, required this.shortcut, required this.cmd});

  final String message;
  final JjMessage diagram;
  final String? shortcut;
  final String? cmd;

  // The LayoutBuilder sits outside the lines' IntrinsicWidth, which cannot lay one out.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final TextStyle label = DefaultTextStyle.of(context).style.merge(_label(context, mono: true));
      var widest = 0.0;
      for (final JjMessagePart part in diagram.parts) {
        if (part.marker != null) {
          final painter = TextPainter(
            text: TextSpan(text: part.textIn(message), style: label),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          widest = math.max(widest, painter.width);
          painter.dispose();
        }
      }
      final double limit = math.max(
        0,
        math.min(
          math.min(ZsTooltipBubble._diagramMaxWidth, box.maxWidth - 2 * ZsTooltipBubble._margin),
          math.max(ZsTooltipBubble._maxWidth, widest + ZsTooltipBubble._chrome),
        ),
      );
      return _BubbleBox(
        maxWidth: limit,
        child: _BubbleLines(
          message: message,
          shortcut: shortcut,
          cmd: cmd,
          mono: true,
          changeId: null,
          diagram: diagram,
          view: math.max(0, limit - ZsTooltipBubble._chrome),
        ),
      );
    },
  );
}

/// The bubble's label style: jj's text in mono `--fs-sm`, or the sentence 500 `--fs-id`.
TextStyle _label(BuildContext context, {required bool mono}) =>
    (mono ? zsMono(ZsType.fsSm, height: 1.35) : zsSans(ZsType.fsId, weight: FontWeight.w500, height: 1.35)).copyWith(
      color: ZsColors.of(context).text,
    );

/// The bubble's surface around [child], at most [maxWidth] wide.
class _BubbleBox extends StatelessWidget {
  const _BubbleBox({required this.maxWidth, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: ZsSurface(
        fill: colors.tooltipBg,
        border: colors.tooltipBorder,
        shadow: ZsElevation.of(context).shadowTooltip,
        radius: ZsMetrics.of(context).radiusChip,
        padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
        child: child,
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
    this.diagram,
    this.view = 0,
  });

  final String message;
  final String? shortcut;
  final String? cmd;
  final bool mono;
  final ZsChangeId? changeId;

  /// [message] cut into words and diagrams; null for a message without a diagram.
  final JjMessage? diagram;

  /// The width a diagram line shows in.
  final double view;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle monoStyle = zsMono(ZsType.fsSm, height: 1.35);
    final TextStyle label = _label(context, mono: mono);
    final String? shortcut = this.shortcut;
    final String? cmd = this.cmd;
    final ZsChangeId? changeId = this.changeId;
    final JjMessage? diagram = this.diagram;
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
                child: diagram != null
                    ? _BubbleParts(message: message, diagram: diagram, style: label, view: view)
                    : changeId == null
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

/// jj's [message] as its words, which wrap, and its [diagram]'s drawn lines, shown in [view].
class _BubbleParts extends StatelessWidget {
  const _BubbleParts({required this.message, required this.diagram, required this.style, required this.view});

  final String message;
  final JjMessage diagram;
  final TextStyle style;
  final double view;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      for (final JjMessagePart part in diagram.parts)
        if (part.marker case final TextRange marker)
          _BubbleDiagram(text: part.textIn(message), marker: marker, style: style, view: view)
        else
          Text(part.textIn(message), style: style),
    ],
  );
}

/// A diagram's drawn lines, which never wrap: whole when they fit in [view], else cut at its edges and moved so that
/// jj's [marker] shows. Every widget here answers the lines' IntrinsicWidth.
class _BubbleDiagram extends StatelessWidget {
  const _BubbleDiagram({required this.text, required this.marker, required this.style, required this.view});

  final String text;
  final TextRange marker;
  final TextStyle style;
  final double view;

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double width = painter.width;
    final TextBox at = painter
        .getBoxesForSelection(
          TextSelection(baseOffset: marker.start, extentOffset: marker.end),
          boxHeightStyle: BoxHeightStyle.max,
        )
        .first;
    painter.dispose();
    final drawn = Text(text, style: style, softWrap: false);
    if (width <= view) {
      return drawn;
    }
    return SizedBox(
      width: view,
      child: ClipRect(
        child: OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          alignment: Alignment.topLeft,
          maxWidth: double.infinity,
          child: Transform.translate(
            offset: Offset(-jjMarkerOffset(left: at.left, right: at.right, width: width, view: view), 0),
            child: drawn,
          ),
        ),
      ),
    );
  }
}
