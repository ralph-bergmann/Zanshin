// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

/// A part of the old graph while the load's [error] stands: dimmed, and out of reach for pointer and keyboard.
class GraphBehindError extends StatelessWidget {
  /// [child], dimmed and blocked unless [error] is null.
  const GraphBehindError({required this.error, required this.child, super.key});

  /// What the graph's last load failed with.
  final ZanshinFfiException? error;

  /// The part of the graph.
  final Widget child;

  // The same widgets with and without an error, so [child] keeps its state.
  @override
  Widget build(BuildContext context) {
    final failed = error != null;
    return IgnorePointer(
      ignoring: failed,
      child: ExcludeFocus(
        excluding: failed,
        child: Opacity(opacity: failed ? ZsMetrics.of(context).disabledOpacity : 1, child: child),
      ),
    );
  }
}
