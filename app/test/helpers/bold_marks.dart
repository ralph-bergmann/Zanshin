// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// [span]'s text with every run of [weight] between asterisks: `*xs*ytzwlp*/1*`. A run counts only when the variable
/// fonts' `wght` axis says [weight] too, since `fontWeight` alone does not move it.
String boldMarks(InlineSpan span, {FontWeight weight = FontWeight.w700}) {
  final out = StringBuffer();
  void visit(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) {
      return;
    }
    final TextStyle style = inherited.merge(span.style);
    if (span.text case final String text when text.isNotEmpty) {
      final bool bold =
          style.fontWeight == weight &&
          (style.fontVariations ?? const <FontVariation>[]).contains(FontVariation.weight(weight.value.toDouble()));
      out.write(bold ? '*$text*' : text);
    }
    for (final InlineSpan child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  visit(span, const TextStyle());
  return '$out';
}

/// The [boldMarks] of every text painted under [of] (the whole tree by default), in tree order.
List<String> paintedMarks(WidgetTester tester, {Finder? of}) => <String>[
  for (final RichText text in tester.widgetList<RichText>(
    of == null ? find.byType(RichText) : find.descendant(of: of, matching: find.byType(RichText), matchRoot: true),
  ))
    boldMarks(text.text),
];
