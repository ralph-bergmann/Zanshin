// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/widgets.dart';

/// Hands [builder] whether the pointer is over its result (`hovered`) and whether the primary button is down on it
/// (`pressed`), for rows and small buttons that paint their own hover and press looks; both end with this element.
///
/// A `MouseRegion` with [cursor] around a `Listener` around the built widget: the primary button's down presses, its
/// up or a cancel releases.
// WHY: a MouseRegion that leaves the tree reports no exit, so the hover and press must live and end with this
// element; a caller-owned listenable would carry them over to whatever takes the row's place.
// ignore: inject_lints/avoid_stateful_widget
class ZsHoverPressBuilder extends StatefulWidget {
  /// Builds the child from its hover and press.
  const ZsHoverPressBuilder({required this.builder, this.cursor = MouseCursor.defer, super.key});

  /// Builds the child for the current hover and press.
  final Widget Function(BuildContext context, {required bool hovered, required bool pressed}) builder;

  /// The cursor over the child.
  final MouseCursor cursor;

  @override
  State<ZsHoverPressBuilder> createState() => _ZsHoverPressBuilderState();
}

class _ZsHoverPressBuilderState extends State<ZsHoverPressBuilder> {
  var _hovered = false;
  var _pressed = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.cursor,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Listener(
      onPointerDown: (event) => event.buttons & kPrimaryButton != 0 ? setState(() => _pressed = true) : null,
      // The pointer's hit path outlives an element removed mid-press.
      onPointerUp: (_) => mounted ? setState(() => _pressed = false) : null,
      onPointerCancel: (_) => mounted ? setState(() => _pressed = false) : null,
      child: widget.builder(context, hovered: _hovered, pressed: _pressed),
    ),
  );
}
