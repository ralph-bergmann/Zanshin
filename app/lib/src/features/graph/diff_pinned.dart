// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Moves [child] right by [controller]'s offset, so it stays at the visible left edge of a horizontal scroll. Without
/// [controller] nothing moves.
class DiffPinned extends StatelessWidget {
  /// [child] pinned against [controller]'s scroll.
  const DiffPinned({required this.controller, required this.child, super.key});

  /// The horizontal scroll; null when nothing scrolls.
  final ScrollController? controller;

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
        // A scroll view built after the text attaches the controller later, at its initial offset.
        final double offset = math.max(0, controller.hasClients ? controller.offset : controller.initialScrollOffset);
        return Transform.translate(offset: Offset(offset, 0), child: child);
      },
    );
  }
}
