// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'jj_lines.dart';
import 'l10n/strings.dart';

/// The drawn lines of a diagram in a message of jj's, in mono: they never wrap, so jj's [marker] stays under the part it
/// marks. Lines wider than the box scroll sideways, and the box opens with the marker in view.
///
/// VoiceOver: the lines are silent; a box that scrolls has a name.
class JjDiagram extends StatelessWidget {
  /// The diagram [text], drawn in [style].
  const JjDiagram({required this.text, required this.marker, required this.style, super.key});

  /// The drawn lines.
  final InlineSpan text;

  /// Where jj's marker stands in [text].
  final TextRange marker;

  /// The style of [text]; its font is always the mono one.
  final TextStyle style;

  @override
  Widget build(BuildContext context) => JjLines(
    text: text,
    marker: marker,
    style: style.copyWith(fontFamily: ZsType.id.fontFamily, fontFamilyFallback: ZsType.id.fontFamilyFallback),
    label: context.l10n.jjDiagram,
  );
}
