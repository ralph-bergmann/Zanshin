// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'l10n/strings.dart';

/// The drawn lines of a diagram in a message of jj's, in mono: they never wrap, so jj's [marker] stays under the part it
/// marks. Lines wider than the box scroll sideways, and the box opens with the marker in view.
///
/// VoiceOver: the lines are silent; a box that scrolls has a name.
class JjDiagram extends StatelessWidget {
  /// The diagram [text], drawn in [style].
  const JjDiagram({required this.text, required this.marker, required this.style, super.key});

  /// What stays free beside the marker when the box opens scrolled to it.
  static const double _room = 16;

  /// The drawn lines.
  final InlineSpan text;

  /// Where jj's marker stands in [text].
  final TextRange marker;

  /// The style of [text]; its font is always the mono one.
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final TextStyle mono = DefaultTextStyle.of(context).style
        .merge(style)
        .copyWith(fontFamily: ZsType.id.fontFamily, fontFamilyFallback: ZsType.id.fontFamilyFallback);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(style: mono, children: <InlineSpan>[text]),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final TextBox at = painter
            .getBoxesForSelection(
              TextSelection(baseOffset: marker.start, extentOffset: marker.end),
              boxHeightStyle: BoxHeightStyle.max,
            )
            .first;
        final double hidden = math.max(0, painter.width - box.maxWidth);
        // A marker wider than the box shows its start.
        final double room = math.min(_room, math.max(0, (box.maxWidth - (at.right - at.left)) / 2));
        final double offset = math.min(at.right + room - box.maxWidth, at.left - room).clamp(0, hidden);
        final double below = painter.height - at.bottom;
        painter.dispose();
        return ExcludeSemantics(
          // Only a diagram that scrolls is a Tab stop, which VoiceOver must be able to name.
          excluding: hidden == 0,
          child: _Sideways(
            key: ValueKey<String>(text.toPlainText()),
            offset: offset,
            // The scroll bar lies over the lowest lines.
            bottom: hidden > 0 ? math.max(0, ZsMetrics.of(context).scrollGutter - below) : 0,
            child: ExcludeSemantics(child: Text.rich(text, style: mono, softWrap: false)),
          ),
        );
      },
    );
  }
}

/// [child] in a box that scrolls sideways and opens at [offset], with [bottom] free below it.
// WHY: Flutter needs a State for the ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class _Sideways extends StatefulWidget {
  const _Sideways({required this.offset, required this.bottom, required this.child, super.key});

  final double offset;
  final double bottom;
  final Widget child;

  @override
  State<_Sideways> createState() => _SidewaysState();
}

class _SidewaysState extends State<_Sideways> {
  late final _scroll = ScrollController(initialScrollOffset: widget.offset, keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ZsScrollArea(
    horizontalController: _scroll,
    label: context.l10n.jjDiagram,
    child: SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.only(bottom: widget.bottom),
      child: widget.child,
    ),
  );
}
