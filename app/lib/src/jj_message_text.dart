// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show JjMessage, JjMessagePart;

import 'jj_diagram.dart';

/// A text of jj's, whole: a diagram in it scrolls sideways, so its marker stays under the part it marks, and the words
/// around it wrap. A text without a diagram is a plain [Text].
///
/// VoiceOver: one text, with a diagram [JjMessage.spoken]. The label joins the node around it, as a [Text]'s does, so a
/// live region around it announces it.
class JjMessageText extends StatelessWidget {
  /// [text] in [style], or [span], which is [text] with its styles.
  const JjMessageText(this.text, {required this.style, this.span, this.words, super.key});

  /// The text.
  final String text;

  /// The style of the words; a diagram takes it in mono.
  final TextStyle style;

  /// [text] with the styles of its pieces, made of [TextSpan]s only; null for one style.
  final TextSpan? span;

  /// Draws the words around a diagram, for words with controls in them; it says nothing but the controls. Null for the
  /// silent words alone.
  final JjWordsBuilder? words;

  @override
  Widget build(BuildContext context) {
    final message = JjMessage(text);
    final TextSpan? span = this.span;
    if (!message.hasDiagram) {
      return span == null ? Text(text, style: style) : Text.rich(span, style: style);
    }
    final TextSpan whole = span ?? TextSpan(text: text);
    return Semantics(
      label: message.spoken,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final JjMessagePart part in message.parts)
            if (part.marker case final TextRange marker)
              JjDiagram(text: _slice(whole, part), marker: marker, style: style)
            else
              words?.call(_slice(whole, part)) ?? ExcludeSemantics(child: Text.rich(_slice(whole, part), style: style)),
        ],
      ),
    );
  }
}

/// Draws [words] of a message in the styles they have there.
typedef JjWordsBuilder = Widget Function(TextSpan words);

/// The [part] of [message], each piece in the style it has there.
TextSpan _slice(TextSpan message, JjMessagePart part) {
  var at = 0;
  TextSpan cut(TextSpan span) {
    final String text = span.text ?? '';
    final from = at;
    at += text.length;
    // A piece that is not cut stays what it is: it can be more than its text and style.
    if (span.children == null && from >= part.start && at <= part.end) {
      return span;
    }
    return TextSpan(
      text: text.substring((part.start - from).clamp(0, text.length), (part.end - from).clamp(0, text.length)),
      style: span.style,
      children: <InlineSpan>[
        for (final InlineSpan child in span.children ?? const <InlineSpan>[]) cut(child as TextSpan),
      ],
    );
  }

  return cut(message);
}
