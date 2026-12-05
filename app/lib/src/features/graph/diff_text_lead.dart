// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// A line's region whose text shows from [inset] in [child]: unified the pinned group, side by side the whole cell.
/// Scrolled sideways, the text left of [inset] is hidden under the pinned group (unified) or clipped by the cell (side
/// by side): a selection that starts on [child] left of [inset] starts at [inset], at the first character shown
/// (`DiffSelectionScope`), so its start holds no hidden character.
class DiffTextLead extends StatelessWidget {
  /// [child], its line's text shown from [inset].
  const DiffTextLead({required this.inset, required this.child, super.key});

  /// Where in [child] the line's text shows, from its left edge.
  final double inset;

  /// The region a selection start left of [inset] is moved out of.
  final Widget child;

  // Translucent: the region stays in the hit path whichever of its parts is hit, its blanks included.
  @override
  Widget build(BuildContext context) => MetaData(metaData: this, behavior: HitTestBehavior.translucent, child: child);
}
