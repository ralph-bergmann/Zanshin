// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_type.dart';
import 'zs_control_text.dart';

/// A change id as jj prints it (DS components/graph/ChangeId.prompt.md; `format_short_change_id_with_change_offset`,
/// `cli/src/config/templates.toml` @ v0.48.0): the unique prefix bold, the rest, then `/n` bold when the commit is
/// divergent or hidden.
///
/// The one place that cuts, styles, reads out and copies a change id, so that no two places of the app show the same
/// commit differently.
@immutable
final class ZsChangeId {
  /// The full change [id] with its unique [prefix] length and its [offset].
  const ZsChangeId(this.id, {this.prefix = 0, this.offset});

  /// How many characters every place but a card shows at least.
  static const length = 8;

  /// How many characters a card shows at least.
  static const cardLength = 5;

  /// The full change id (jj's reverse hex).
  final String id;

  /// The length of jj's shortest unique prefix; 0 when it is unknown.
  final int prefix;

  /// jj's change offset, only for a divergent or hidden commit; 0 is the change's newest commit.
  final int? offset;

  @override
  int get hashCode => Object.hash(id, prefix, offset);

  /// The id to copy or to type after `-r`: whole, with `/n`.
  String get full => '$id$_suffix';

  String get _suffix => offset == null ? '' : '/$offset';

  @override
  bool operator ==(Object other) =>
      other is ZsChangeId && other.id == id && other.prefix == prefix && other.offset == offset;

  /// The id as shown: max([prefix], [length]) characters, then `/n`. For a command, a label and the menu bar, which
  /// carry no weight.
  String short([int length = ZsChangeId.length]) => '${id.substring(0, _shown(length))}$_suffix';

  /// [short] in [style], the prefix and `/n` in weight 700 and [strong]. Without a known prefix nothing stands out.
  TextSpan span(TextStyle style, {required Color strong, int length = ZsChangeId.length}) {
    final int bold = math.min(prefix, id.length);
    if (bold == 0) {
      return TextSpan(text: short(length), style: style);
    }
    final TextStyle boldStyle = zsWeighted(style, FontWeight.w700).copyWith(color: strong);
    return TextSpan(
      style: style,
      children: <InlineSpan>[
        TextSpan(text: id.substring(0, bold), style: boldStyle),
        if (_shown(length) > bold) TextSpan(text: id.substring(bold, _shown(length))),
        if (offset != null) TextSpan(text: _suffix, style: boldStyle),
      ],
    );
  }

  /// [sentence], a localized text that names this id as [short], with the id as its [span]. A sentence that does not
  /// name it stays as it is.
  TextSpan within(String sentence, TextStyle style, {required Color strong}) {
    final String shown = short();
    // The last one: a name before the id in the sentence may hold the same text.
    final int at = shown.isEmpty ? -1 : sentence.lastIndexOf(shown);
    if (at < 0) {
      return TextSpan(text: sentence);
    }
    return TextSpan(
      children: <InlineSpan>[
        TextSpan(text: sentence.substring(0, at)),
        span(style, strong: strong),
        TextSpan(text: sentence.substring(at + shown.length)),
      ],
    );
  }

  @override
  String toString() => short();

  int _shown(int length) => math.min(id.length, math.max(prefix, length));
}

/// A [ZsChangeId] on one line. VoiceOver reads the id as painted.
class ZsChangeIdText extends StatelessWidget {
  /// [changeId] in [style], the prefix and `/n` in [strong].
  const ZsChangeIdText(this.changeId, {this.style, this.strong, super.key});

  /// The id shown.
  final ZsChangeId changeId;

  /// The style of the part that is not bold; null is `--type-id` in `--text-faint`.
  final TextStyle? style;

  /// The colour of the bold parts; null is `--text`.
  final Color? strong;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Text.rich(
      changeId.span(style ?? ZsType.id.copyWith(color: colors.textFaint), strong: strong ?? colors.text),
      maxLines: 1,
      softWrap: false,
    );
  }
}
