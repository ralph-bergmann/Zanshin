// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'zs_menu_material.dart';

/// The callout (DS components/surfaces/Callout.jsx; surfaces.css:16-24): [child] on the menu material, with the arrow
/// on its left edge that points at what it belongs to. Without [arrow] it stands inline, a hint inside a form.
class ZsCallout extends StatelessWidget {
  /// The callout around [child].
  const ZsCallout({required this.child, this.arrow = true, super.key});

  /// Whether the arrow shows (the DS's `arrow`, default on; off is `.no-arrow`).
  final bool arrow;

  /// The callout's body.
  final Widget child;

  @override
  Widget build(BuildContext context) => ZsMenuMaterial(arrow: arrow, child: child);
}
