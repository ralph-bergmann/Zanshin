// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/widgets.dart';

/// Builds the child for whether the pointer is over it ([hovered]) and whether it is held down ([pressed]).
typedef ZsHoverPressWidgetBuilder = Widget Function(
  BuildContext context, {
  required bool hovered,
  required bool pressed,
});

/// Hands [builder] whether the pointer is over its result (`hovered`) and whether the primary button is down on it
/// (`pressed`), for rows and small buttons that paint their own hover and press looks; both end with this element.
///
/// A `MouseRegion` with [cursor] around a `Listener` around the built widget: the primary button's down presses, its
/// up or a cancel releases.
///
/// With [onTap], a `GestureDetector` that adds no semantics takes the `Listener`'s place: the tap's down presses, its
/// up or its cancel releases (a pointer that moves past the tap slop cancels it), and a tap calls [onTap]. Keep [onTap]
/// null, or not null, for the element's life: switching swaps that widget, which builds the child's subtree anew.
// WHY: a MouseRegion that leaves the tree reports no exit, so the hover and press must live and end with this
// element; a caller-owned listenable would carry them over to whatever takes the row's place.
// ignore: extra_lints/avoid_stateful_widget
class ZsHoverPressBuilder extends StatefulWidget {
  /// Builds the child from its hover and press.
  const ZsHoverPressBuilder({required this.builder, this.cursor = MouseCursor.defer, this.onTap, super.key});

  /// Builds the child for the current hover and press.
  final ZsHoverPressWidgetBuilder builder;

  /// The cursor over the child.
  final MouseCursor cursor;

  /// Called on a tap; when given, the press follows the tap instead of the primary button.
  final VoidCallback? onTap;

  @override
  State<ZsHoverPressBuilder> createState() => _ZsHoverPressBuilderState();
}

class _ZsHoverPressBuilderState extends State<ZsHoverPressBuilder> {
  // The pointer's hit path outlives an element removed mid-press, and a recognizer that ends while its element leaves
  // the tree still reports the cancel: a release checks that the element is still mounted. Static because
  // `avoid_widget_methods` reports an instance method on a `State`.
  static void _release(_ZsHoverPressBuilderState state) {
    if (state.mounted) {
      state.setState(() => state._pressed = false);
    }
  }

  var _hovered = false;
  var _pressed = false;

  @override
  Widget build(BuildContext context) {
    final Widget child = widget.builder(context, hovered: _hovered, pressed: _pressed);
    return MouseRegion(
      cursor: widget.cursor,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.onTap == null
          ? Listener(
              onPointerDown: (event) => event.buttons & kPrimaryButton != 0 ? setState(() => _pressed = true) : null,
              onPointerUp: (_) => _release(this),
              onPointerCancel: (_) => _release(this),
              child: child,
            )
          : GestureDetector(
              excludeFromSemantics: true,
              onTapDown: (_) => setState(() => _pressed = true),
              onTapUp: (_) => _release(this),
              onTapCancel: () => _release(this),
              onTap: widget.onTap,
              child: child,
            ),
    );
  }
}
