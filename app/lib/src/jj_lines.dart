// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Lines of jj's that never wrap. Lines wider than the box scroll sideways together; the box opens at their start, or
/// with the [marker] in view.
///
/// VoiceOver: the lines are silent, so the caller says them; a box that scrolls is named [label].
class JjLines extends StatelessWidget {
  /// The lines of [text], drawn in [style].
  const JjLines({required this.text, required this.style, required this.label, this.marker, super.key});

  /// The drawn lines.
  final InlineSpan text;

  /// The style of [text].
  final TextStyle style;

  /// VoiceOver's name for the box while it scrolls.
  final String label;

  /// The part of [text] to open at; null to open at the start.
  final TextRange? marker;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = DefaultTextStyle.of(context).style.merge(this.style);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(style: style, children: <InlineSpan>[text]),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final double hidden = math.max(0, painter.width - box.maxWidth);
        double offset = 0;
        // The scroll bar must not cover the marker, so what is drawn below the marker counts as free room for the bar.
        // Without a marker the bar must not cover any line, so nothing counts.
        double below = 0;
        if (marker case final TextRange marker) {
          final TextBox at = painter
              .getBoxesForSelection(
                TextSelection(baseOffset: marker.start, extentOffset: marker.end),
                boxHeightStyle: BoxHeightStyle.max,
              )
              .first;
          offset = jjMarkerOffset(left: at.left, right: at.right, width: painter.width, view: box.maxWidth);
          below = painter.height - at.bottom;
        }
        painter.dispose();
        return ExcludeSemantics(
          // Only a box that scrolls is a Tab stop, which VoiceOver must be able to name.
          excluding: hidden == 0,
          child: _Sideways(
            key: ValueKey<String>(text.toPlainText()),
            label: label,
            offset: offset,
            bottom: hidden > 0 ? math.max(0, ZsMetrics.of(context).scrollGutter - below) : 0,
            child: ExcludeSemantics(child: Text.rich(text, style: style, softWrap: false)),
          ),
        );
      },
    );
  }
}

/// [child] in a box named [label] that scrolls sideways and opens at [offset], with [bottom] free below it.
// WHY: Flutter needs a State for the ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class _Sideways extends StatefulWidget {
  const _Sideways({
    required this.label,
    required this.offset,
    required this.bottom,
    required this.child,
    super.key,
  });

  final String label;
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
    label: widget.label,
    child: SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.only(bottom: widget.bottom),
      child: widget.child,
    ),
  );
}
