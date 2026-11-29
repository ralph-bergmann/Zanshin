// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// [text] with the input's [match] underlined in the accent line and the text before [split] dimmed to [dimColor]:
/// the graph search's highlight, shared with the move picker (Story 10.46). One line in [style], cut with an ellipsis.
class GraphSearchHighlight extends StatelessWidget {
  /// The highlight of [match] in [text].
  const GraphSearchHighlight(this.text, this.match, this.style, {this.split = 0, this.dimColor, super.key});

  /// The text shown.
  final String text;

  /// The matched range of [text], start inclusive, end exclusive; null highlights nothing.
  final (int, int)? match;

  /// The text's style.
  final TextStyle style;

  /// Where the dimmed start of [text] ends.
  final int split;

  /// The colour of the dimmed start.
  final Color? dimColor;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final (int, int)? match = this.match;
    final List<int> cuts = <int>{
      0,
      split,
      if (match != null) ...<int>[match.$1, match.$2],
      text.length,
    }.toList()..sort();
    final spans = <TextSpan>[];
    for (var i = 0; i + 1 < cuts.length; i++) {
      final int a = cuts[i];
      final int b = cuts[i + 1];
      if (a == b || a < 0 || b > text.length) {
        continue;
      }
      TextStyle part = style;
      if (a < split) {
        part = part.copyWith(color: dimColor);
      }
      if (match != null && a >= match.$1 && b <= match.$2) {
        part = part.copyWith(
          fontWeight: FontWeight.w600,
          fontVariations: const <FontVariation>[FontVariation.weight(600)],
          color: colors.text,
          decoration: TextDecoration.underline,
          decorationColor: colors.accentLine,
          decorationThickness: 1.5,
        );
      }
      spans.add(TextSpan(text: text.substring(a, b), style: part));
    }
    return Text.rich(TextSpan(children: spans), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false);
  }
}
