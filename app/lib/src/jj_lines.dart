// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/services.dart' show KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Lines of jj's that never wrap. Lines wider than the box scroll sideways together; the box opens at their start, or
/// with the [marker] in view.
///
/// VoiceOver: the lines are silent, so the caller says them, unless a [child] does; a box that scrolls is named [label].
class JjLines extends StatelessWidget {
  /// The lines of [text], drawn in [style].
  const JjLines({required this.text, required this.style, required this.label, this.marker, this.child, super.key});

  /// The drawn lines.
  final InlineSpan text;

  /// The style of [text].
  final TextStyle style;

  /// VoiceOver's name for the box while it scrolls.
  final String label;

  /// The part of [text] to open at; null to open at the start.
  final TextRange? marker;

  /// Draws and says [text], for lines with controls in them; null for the silent text alone.
  final Widget? child;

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
          excluding: hidden == 0 && child == null,
          child: _Sideways(
            key: ValueKey<String>(text.toPlainText()),
            label: hidden == 0 ? null : label,
            offset: offset,
            bottom: hidden > 0 ? math.max(0, ZsMetrics.of(context).scrollGutter - below) : 0,
            child: child ?? ExcludeSemantics(child: Text.rich(text, style: style, softWrap: false)),
          ),
        );
      },
    );
  }
}

/// [child] in a box, named [label] if any, that scrolls sideways and opens at [offset], with [bottom] free below it.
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

  final String? label;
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
      // With a control in the lines the area is no Tab stop and leaves the keys to it: without this, text beside the
      // control could stay cut for the keyboard.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        // The area's own node says whether the box has the focus.
        includeSemantics: false,
        onKeyEvent: (_, event) => _sideways(_scroll, event),
        child: widget.child,
      ),
    ),
  );
}

/// Scrolls [scroll] on ← and →, as far as a [ZsScrollArea] does.
KeyEventResult _sideways(ScrollController scroll, KeyEvent event) {
  final double by = switch (event.logicalKey) {
    LogicalKeyboardKey.arrowLeft => -40,
    LogicalKeyboardKey.arrowRight => 40,
    _ => 0,
  };
  final ScrollPosition position = scroll.position;
  if (by == 0 || event is KeyUpEvent || position.maxScrollExtent == 0) {
    return KeyEventResult.ignored;
  }
  scroll.jumpTo(clampDouble(position.pixels + by, position.minScrollExtent, position.maxScrollExtent));
  return KeyEventResult.handled;
}
