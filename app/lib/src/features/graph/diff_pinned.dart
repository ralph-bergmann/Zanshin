// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Moves [child] right by [controller]'s offset, so it stays at the visible left edge of a horizontal scroll; with
/// [follows] it moves left by the offset instead, as if it scrolled itself (a side-by-side cell's text inside a row
/// that stays in view, Story 10.52). Without [controller] nothing moves.
class DiffPinned extends StatelessWidget {
  /// [child] pinned against [controller]'s scroll, or following it.
  const DiffPinned({required this.controller, required this.child, this.follows = false, super.key});

  /// The horizontal scroll; null when nothing scrolls.
  final ScrollController? controller;

  /// Whether [child] moves with the scroll instead of against it.
  final bool follows;

  /// What moves.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ScrollController? controller = this.controller;
    if (controller == null) {
      return child;
    }
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final double offset = controller.hasClients ? math.max(0, controller.offset) : 0;
        return Transform.translate(offset: Offset(follows ? -offset : offset, 0), child: child);
      },
    );
  }
}
