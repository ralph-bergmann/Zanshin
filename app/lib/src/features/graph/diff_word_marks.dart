// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderParagraph, RenderProxyBox, TextSelection;
import 'package:flutter/widgets.dart';

/// One painted word mark: a range of the paragraph's text and its fill.
typedef PaintedWordMark = ({TextRange range, Color color});

/// Paints [marks], ranges of the text of the paragraph below it (a [Text], behind the proxies a `SelectionArea` adds),
/// each as blocks of its colour the paragraph's full height under its glyphs' boxes, clipped to itself — then the
/// paragraph. Painted under it, the paragraph's selection highlight lies over a mark (Story 10.32; DS content.css
/// `.w`). A changed line carries marks of both colours (Story 5.10).
class DiffWordMarks extends SingleChildRenderObjectWidget {
  /// [marks] under [child].
  const DiffWordMarks({required this.marks, required Widget super.child, super.key});

  /// The marked ranges of the paragraph's text and their fills.
  final List<PaintedWordMark> marks;

  @override
  RenderDiffWordMarks createRenderObject(BuildContext context) => RenderDiffWordMarks(marks: marks);

  @override
  void updateRenderObject(BuildContext context, RenderDiffWordMarks renderObject) => renderObject.marks = marks;
}

/// [DiffWordMarks]'s render box.
class RenderDiffWordMarks extends RenderProxyBox {
  /// A box painting [marks] under its paragraph.
  RenderDiffWordMarks({required this._marks});
  List<PaintedWordMark> _marks;

  /// The marked ranges of the paragraph's text and their fills.
  List<PaintedWordMark> get marks => _marks;
  set marks(List<PaintedWordMark> value) {
    if (!listEquals(value, _marks)) {
      _marks = value;
      markNeedsPaint();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    RenderObject? node = child;
    while (node is RenderProxyBox) {
      node = node.child;
    }
    if (node is RenderParagraph) {
      // A proxy lays its child out at its own origin, so the paragraph's boxes are this box's coordinates.
      final Rect bounds = offset & size;
      for (final (:TextRange range, :Color color) in _marks) {
        final paint = Paint()..color = color;
        for (final TextBox box in node.getBoxesForSelection(
          TextSelection(baseOffset: range.start, extentOffset: range.end),
        )) {
          final Rect block = Rect.fromLTRB(
            offset.dx + box.left,
            bounds.top,
            offset.dx + box.right,
            bounds.bottom,
          ).intersect(bounds);
          if (block.width > 0) {
            context.canvas.drawRect(block, paint);
          }
        }
      }
    }
    super.paint(context, offset);
  }
}
