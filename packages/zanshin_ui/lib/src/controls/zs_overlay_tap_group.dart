// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// The tap-region group of a surface that closes on a tap outside it, such as a flyout, for the overlays opened from
/// inside it: an overlay lives in the root overlay, outside the surface's region, so its content joins [groupId]
/// through `ZsOverlayTapRegion` and a tap in it counts as inside the surface.
class ZsOverlayTapGroup extends InheritedWidget {
  /// The group [groupId] for the overlays opened inside [child].
  const ZsOverlayTapGroup({required this.groupId, required super.child, super.key});

  /// The group of the nearest surface around [context], or null.
  static Object? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZsOverlayTapGroup>()?.groupId;

  /// The surface's tap-region group.
  final Object groupId;

  @override
  bool updateShouldNotify(ZsOverlayTapGroup oldWidget) => groupId != oldWidget.groupId;
}
