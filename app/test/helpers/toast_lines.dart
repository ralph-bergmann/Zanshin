// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// The laid-out text of the one toast on screen.
RenderParagraph toastParagraph(WidgetTester tester) => tester.renderObject(
  find.descendant(of: find.byType(ZsToast), matching: find.byType(RichText)).first,
);

/// The lines of its message that the one toast on screen draws. A line that the toast's end cuts counts whole.
String toastDrawnLines(WidgetTester tester) {
  final RenderParagraph paragraph = toastParagraph(tester);
  final drawn = <String>[];
  var start = 0;
  for (final String line in paragraph.text.toPlainText().split('\n')) {
    final selection = TextSelection(baseOffset: start, extentOffset: start + line.length);
    if (paragraph.getBoxesForSelection(selection).isNotEmpty) {
      drawn.add(line);
    }
    start += line.length + 1;
  }
  return drawn.join('\n');
}

/// Every line of the one toast on screen is painted inside it; the message's plain text alone does not show that.
void expectToastLinesPainted(WidgetTester tester) {
  final Finder toast = find.byType(ZsToast);
  final RenderParagraph paragraph = toastParagraph(tester);
  expect(paragraph.didExceedMaxLines, isFalse);
  final Rect pill = tester.getRect(toast);
  final Offset origin = paragraph.localToGlobal(Offset.zero);
  var start = 0;
  for (final String line in tester.widget<ZsToast>(toast).message.toPlainText().split('\n')) {
    final List<TextBox> boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + line.length),
    );
    // An empty line paints nothing.
    expect(boxes, line.isEmpty ? isEmpty : isNotEmpty, reason: line);
    for (final box in boxes) {
      final Rect painted = box.toRect().shift(origin);
      expect(pill.expandToInclude(painted), pill, reason: line);
    }
    start += line.length + 1;
  }
}
