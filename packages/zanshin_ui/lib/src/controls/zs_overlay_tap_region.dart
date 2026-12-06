// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'zs_overlay_tap_group.dart';

/// An overlay's [child] inside a tap region of the inherited [ZsOverlayTapGroup], if any: a tap in it is inside that
/// surface too. The overlay's own region inside keeps its own group and outside-tap handling.
class ZsOverlayTapRegion extends StatelessWidget {
  /// The overlay content [child]; the group is read at [from] when given, else where the overlay is built.
  const ZsOverlayTapRegion({required this.child, this.from, super.key});

  /// The overlay's content.
  final Widget child;

  /// The context the overlay was opened from, for an overlay built in a context that does not inherit from it (a
  /// text field's context menu, built in its overlay entry's own context).
  final BuildContext? from;

  @override
  Widget build(BuildContext context) {
    final BuildContext? from = this.from;
    final Object? group = from == null
        ? ZsOverlayTapGroup.maybeOf(context)
        : from.getInheritedWidgetOfExactType<ZsOverlayTapGroup>()?.groupId;
    return group == null ? child : TapRegion(groupId: group, child: child);
  }
}
