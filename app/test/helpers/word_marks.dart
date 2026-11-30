// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/diff_word_marks.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsColors;

/// Every diff line with word marks in the pumped tree (Story 10.32, Story 5.10), by its shown text: its marked runs,
/// each as `-run` (a removed run, `--rem-word-bg`) or `+run` (an added one, `--add-word-bg`). Each line is checked at
/// the paint surface on the way: exactly one block per glyph box of a run in its run's word fill, the paragraph's full
/// height and clipped to it, all painted before the paragraph; its glyphs [ZsColors.text] inside a run, the line's
/// ink outside.
Map<String, List<String>> paintedWordMarks(WidgetTester tester, ZsColors colors) {
  final marked = <String, List<String>>{};
  for (final Element element in find.byType(DiffWordMarks).evaluate()) {
    final marks = element.widget as DiffWordMarks;
    final RenderParagraph paragraph = tester.renderObject(
      find.descendant(of: find.byWidget(marks), matching: find.byType(RichText)),
    );
    final String text = paragraph.text.toPlainText();
    final Color ink = paragraph.text.style!.color!;
    expect(ink, anyOf(colors.add, colors.rem, colors.text, colors.textMuted), reason: text);
    for (final PaintedWordMark mark in marks.marks) {
      expect(mark.color, anyOf(colors.addWordBg, colors.remWordBg), reason: text);
    }
    _expectFillsBeforeGlyphs(element, paragraph, marks.marks, colors);
    _expectGlyphInk(paragraph, marks.marks, ink, colors);
    expect(marked.containsKey(text), isFalse, reason: 'two marked lines read "$text"');
    marked[text] = <String>[
      for (final PaintedWordMark mark in marks.marks)
        '${mark.color == colors.addWordBg ? '+' : '-'}${mark.range.textInside(text)}',
    ];
  }
  return marked;
}

/// The blocks [paragraph] painted at [origin] must fill for [marks]: one per glyph box of a run, the paragraph's full
/// height and clipped to it, in the run's colour as 32 bits.
List<(Rect, int)> _blocks(RenderParagraph paragraph, List<PaintedWordMark> marks, Offset origin) {
  final Rect bounds = origin & paragraph.size;
  // A paint keeps its colour in 32-bit floats: compare it the way the canvas holds it.
  return <(Rect, int)>[
    for (final PaintedWordMark mark in marks)
      for (final TextBox box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: mark.range.start, extentOffset: mark.range.end),
      ))
        (
          Rect.fromLTRB(
            origin.dx + box.left,
            origin.dy,
            origin.dx + box.right,
            origin.dy + paragraph.size.height,
          ).intersect(bounds),
          mark.color.toARGB32(),
        ),
  ]..removeWhere((block) => block.$1.width <= 0);
}

/// Paints [element] and expects exactly the [_blocks] of [marks] in a word fill of [colors], all before [paragraph]'s
/// glyphs.
void _expectFillsBeforeGlyphs(
  Element element,
  RenderParagraph paragraph,
  List<PaintedWordMark> marks,
  ZsColors colors,
) {
  final String text = paragraph.text.toPlainText();
  // Painted away from the origin, so a block that ignores the paint offset fails.
  const origin = Offset(31, 7);
  final List<(Rect, int)> blocks = _blocks(paragraph, marks, origin);
  final canvas = TestRecordingCanvas();
  final context = TestRecordingPaintingContext(canvas);
  element.renderObject!.paint(context, origin);
  context.dispose();
  final calls = <Invocation>[for (final RecordedInvocation call in canvas.invocations) call.invocation];
  final int glyphs = calls.indexWhere((call) => call.memberName == #drawParagraph);
  expect(glyphs, isNonNegative, reason: text);
  final fillColors = <int>{colors.addWordBg.toARGB32(), colors.remWordBg.toARGB32()};
  expect(_fills(calls.take(glyphs), fillColors), blocks, reason: text);
  expect(_fills(calls.skip(glyphs), fillColors), isEmpty, reason: text);
}

/// [paragraph]'s glyphs are [ZsColors.text] of [colors] inside a run of [marks] and [ink] outside.
void _expectGlyphInk(RenderParagraph paragraph, List<PaintedWordMark> marks, Color ink, ZsColors colors) {
  final String text = paragraph.text.toPlainText();
  for (var offset = 0; offset < text.length; offset++) {
    final span = paragraph.text.getSpanForPosition(TextPosition(offset: offset))! as TextSpan;
    final bool inMark = marks.any((mark) => mark.range.start <= offset && offset < mark.range.end);
    expect(span.style?.color ?? ink, inMark ? colors.text : ink, reason: '$text @ $offset');
  }
}

/// The rectangles [part] fills in one of [fillColors], with their colour.
List<(Rect, int)> _fills(Iterable<Invocation> part, Set<int> fillColors) => <(Rect, int)>[
  for (final Invocation call in part)
    if (call.memberName == #drawRect)
      if ((call.positionalArguments[1] as Paint).color.toARGB32() case final int color when fillColors.contains(color))
        (call.positionalArguments.first as Rect, color),
];
