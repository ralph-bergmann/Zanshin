// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show TextRange;

/// A text of jj's, cut into its words and the diagrams its parsers draw: the source line and, under the faulty part, a
/// marker such as `^---`.
///
/// Only a diagram's gutter lines (spaces, a line number, `|`) count as drawn, because only their columns must line up.
/// The ` --> 1:6` above them and the `= expected …` below are words.
class JjMessage {
  /// The parts of [text].
  factory JjMessage(String text) {
    final parts = <JjMessagePart>[];
    var from = 0;
    for (final RegExpMatch run in _gutterLines.allMatches(text)) {
      final String drawn = run[0]!;
      final RegExpMatch? marker = _marker.firstMatch(drawn);
      if (marker == null) {
        continue;
      }
      if (run.start > from) {
        parts.add(JjMessagePart._(from, run.start - 1));
      }
      final int at = marker.start + marker[1]!.length;
      final int end = drawn.endsWith('\n') ? run.end - 1 : run.end;
      parts.add(
        JjMessagePart._(
          run.start,
          end,
          marker: TextRange(start: at, end: at + marker[2]!.length),
        ),
      );
      from = end + 1;
    }
    if (parts.isEmpty) {
      return JjMessage._(<JjMessagePart>[JjMessagePart._(0, text.length)], spoken: text, reason: text);
    }
    var below = '';
    if (from <= text.length) {
      parts.add(JjMessagePart._(from, text.length));
      below = _sentences(text.substring(from).split('\n'));
    }
    final String spoken = _sentences(<String>[
      for (final part in parts)
        if (part.marker == null) ...part.textIn(text).split('\n'),
    ]);
    return JjMessage._(parts, spoken: spoken, reason: below.isEmpty ? spoken : below);
  }

  const JjMessage._(this.parts, {required this.spoken, required this.reason});

  static final _gutterLines = RegExp(r'(?:^ *\d* \|(?: [^\n]*)?(?:\n|$))+', multiLine: true);
  static final _marker = RegExp(r'^( +\|[ \t]+)(\^[-^]*)[ \t\r]*$', multiLine: true);

  /// The parts in order; the line break between two of them belongs to neither.
  final List<JjMessagePart> parts;

  /// What VoiceOver says: the text as it is, or with a diagram only its words, each reason once.
  final String spoken;

  /// What a view with little room shows: the words below the last diagram, where jj names the root cause; [spoken] when
  /// there are none or jj drew no diagram.
  final String reason;

  /// Whether jj drew a diagram.
  bool get hasDiagram => parts.any((part) => part.marker != null);
}

/// Some lines of a jj message: words, or with a [marker] a diagram's drawn lines.
class JjMessagePart {
  const JjMessagePart._(this.start, this.end, {this.marker});

  /// Where the part starts in the message.
  final int start;

  /// Where it ends, before the line break that follows.
  final int end;

  /// Where jj's marker stands in the part; null for words.
  final TextRange? marker;

  /// The part cut out of its [message].
  String textIn(String message) => message.substring(start, end);
}

/// How far a diagram [width] wide moves left in a view [view] wide so that jj's marker, from [left] to [right], shows
/// with up to 16 px free beside it; a marker wider than the view shows its start.
double jjMarkerOffset({required double left, required double right, required double width, required double view}) {
  final double room = math.min(16, math.max(0, (view - (right - left)) / 2));
  return math.min(right + room - view, left - room).clamp(0, math.max(0, width - view));
}

final _position = RegExp(r'\s*--> (?:.*:)?\d+:\d+\s*$');
final _reasonSign = RegExp(r'^\s*= ');
final _causeNumber = RegExp(r'^\d+:(?: |$)');
final _punctuation = RegExp(r'[.!?:;,]$');

/// [lines] as sentences, without what jj writes only for the diagram or to count the causes.
String _sentences(List<String> lines) {
  final sentences = <String>[];
  final said = <String>[];
  for (final line in lines) {
    final String words = line
        .replaceFirst(_position, '')
        .replaceFirst(_reasonSign, '')
        .replaceFirst(_causeNumber, '')
        .trim();
    // jj says a cause's reason in the line above the cause too.
    final bool repeated = said.any((earlier) => earlier == words || earlier.endsWith(' $words'));
    if (words.isEmpty || words == 'Caused by:' || repeated) {
      continue;
    }
    said.add(words);
    sentences.add('${words[0].toUpperCase()}${words.substring(1)}${_punctuation.hasMatch(words) ? '' : '.'}');
  }
  return sentences.join(' ');
}
