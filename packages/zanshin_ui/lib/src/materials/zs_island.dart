// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_metrics.dart';
import 'zs_glass.dart';

/// The floating glass container: everything over the graph sits on one (DS components/surfaces/Island.jsx:3).
///
/// Islands sit 12 px from the window edge and from each other and never nest (DS
/// components/surfaces/Island.prompt.md:13); 11.3 places them.
class ZsIsland extends StatelessWidget {
  /// An island of [shape] around [child].
  const ZsIsland({required this.child, this.shape = ZsIslandShape.bar, super.key});

  /// The island's shape.
  final ZsIslandShape shape;

  /// The island's content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return switch (shape) {
      ZsIslandShape.bar => SizedBox(
        height: metrics.chromeH,
        child: ZsGlass(
          radius: metrics.radiusIsland,
          // `padding:0 4px` (DS components/surfaces/surfaces.css:3).
          padding: const EdgeInsets.symmetric(horizontal: 4),
          // `align-items:center` (DS components/surfaces/surfaces.css:2).
          child: Align(alignment: AlignmentDirectional.centerStart, widthFactor: 1, child: child),
        ),
      ),
      // `padding:5px` (DS components/surfaces/surfaces.css:5).
      ZsIslandShape.rail => ZsGlass(radius: metrics.radiusPanel, padding: const EdgeInsets.all(5), child: child),
      ZsIslandShape.panel => ZsGlass(
        fill: ZsGlassFill.strong,
        blur: ZsGlassBlur.strong,
        radius: metrics.radiusPanel,
        clip: true,
        child: child,
      ),
      ZsIslandShape.free => ZsGlass(radius: metrics.radiusIsland, child: child),
    };
  }
}

/// The island shapes (DS components/surfaces/Island.jsx:4; surfaces.css:2-5).
///
/// Each carries the DS's [gap] between an island's controls; an island takes one child and its consumer lays the
/// controls out with that gap (Claude's proposal).
enum ZsIslandShape {
  /// A top-bar island: 44 px high (`--chrome-h`), padding 0 4, radius `--radius-island` (DS
  /// components/surfaces/surfaces.css:2-3).
  bar(gap: 2),

  /// The rail: padding 5, radius `--radius-panel` (DS components/surfaces/surfaces.css:5).
  rail(gap: 4),

  /// The inspector and the pinned panels: strong glass, radius `--radius-panel`, clipped (DS
  /// components/surfaces/surfaces.css:4).
  panel(gap: 0),

  /// No preset geometry: radius `--radius-island` (DS components/surfaces/Island.jsx:4; surfaces.css:2).
  free(gap: 2);

  const ZsIslandShape({required this.gap});

  /// The gap between the island's controls (DS components/surfaces/surfaces.css:2, :4, :5).
  final double gap;
}
