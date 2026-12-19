// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// A line's region whose text shows from [inset] to [trailing] before its right edge in [child], the span of its text
/// slot: unified the whole row, side by side the whole cell. Scrolled sideways, the text outside that span is clipped by
/// the slot: a selection edge or a word click on [child] outside the span moves to the span's nearest edge, at the
/// first or last character shown (`DiffSelectionScope`), so the selection holds no character hidden at that edge; a
/// word click selects nothing while none of the text shows. A line click anywhere on [child] selects the whole line,
/// its hidden text included. While the scroll is past its left end, the text and the span start right of [inset] by
/// the overscroll.
class DiffTextLead extends StatelessWidget {
  /// [child], its line's text shown from [inset] to [trailing] before its right edge.
  const DiffTextLead({required this.inset, required this.child, this.trailing = 0, super.key});

  /// Where in [child] the line's text starts to show, from its left edge.
  final double inset;

  /// Where in [child] the line's text stops showing, from its right edge.
  final double trailing;

  /// The region whose clicks belong to the line, and out of which an edge or a word click beside the shown span moves.
  final Widget child;

  // Translucent: the region stays in the hit path whichever of its parts is hit, its blanks included.
  @override
  Widget build(BuildContext context) => MetaData(metaData: this, behavior: HitTestBehavior.translucent, child: child);
}
