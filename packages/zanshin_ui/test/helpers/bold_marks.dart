// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// [span]'s text with every run of weight 700 between asterisks: `*xs*ytzwlp*/1*`. A run counts only when the variable
/// fonts' `wght` axis says 700 too, since `fontWeight` alone does not move it.
String boldMarks(InlineSpan span, [TextStyle base = const TextStyle()]) {
  final out = StringBuffer();
  void visit(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) {
      return;
    }
    final TextStyle style = inherited.merge(span.style);
    if (span.text case final String text when text.isNotEmpty) {
      final bool bold =
          style.fontWeight == FontWeight.w700 &&
          (style.fontVariations ?? const <FontVariation>[]).contains(const FontVariation.weight(700));
      out.write(bold ? '*$text*' : text);
    }
    for (final InlineSpan child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  visit(span, base);
  return '$out';
}
