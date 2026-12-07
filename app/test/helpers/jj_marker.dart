// SPDX-License-Identifier: MIT

import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The [marker] of a jj diagram inside [box] starts under the start of [faulty], on the line below it, and is in [box]'s
/// visible part: whole, or from its start on when it is wider.
void expectMarkerUnder(WidgetTester tester, {required Finder box, required String marker, required String faulty}) {
  final Finder drawn = find.descendant(
    of: box,
    matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(marker)),
  );
  final RenderParagraph paragraph = tester.renderObject(drawn);
  final String text = paragraph.text.toPlainText();
  final int at = text.indexOf(marker);
  final Offset origin = paragraph.localToGlobal(Offset.zero);
  Rect rectOf(int start, int length) => paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + length),
        boxHeightStyle: BoxHeightStyle.max,
      )
      .first
      .toRect()
      .shift(origin);
  final Rect above = rectOf(text.lastIndexOf(faulty, at), 1);
  final Rect first = rectOf(at, 1);
  expect(first.left, moreOrLessEquals(above.left, epsilon: .01), reason: '$marker under $faulty');
  expect(first.top, moreOrLessEquals(above.bottom, epsilon: 1), reason: '$marker right below $faulty');
  final Rect visible = tester.getRect(box);
  final Rect whole = rectOf(at, marker.length);
  expect(whole.left, greaterThanOrEqualTo(visible.left), reason: "$marker's start is in view");
  expect(
    whole.width <= visible.width ? whole.right : whole.left + visible.width / 2,
    lessThanOrEqualTo(visible.right + .01),
    reason: '$marker in view',
  );
}
