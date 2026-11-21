// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// A menu head's change id (decision 16.35): max(jj's unique prefix, 8) characters, the prefix bold, one `Text.rich`.
class GraphMenuId extends StatelessWidget {
  /// The id of [changeId] with its unique [prefix] length.
  const GraphMenuId({required this.changeId, required this.prefix, super.key});

  /// The full change id.
  final String changeId;

  /// jj's shortest unique prefix length.
  final int prefix;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final int bold = prefix.clamp(0, changeId.length);
    final int shown = (bold > 8 ? bold : 8).clamp(0, changeId.length);
    final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textFaint);
    return Text.rich(
      TextSpan(
        style: style,
        children: <InlineSpan>[
          TextSpan(
            text: changeId.substring(0, bold),
            style: style.copyWith(
              fontWeight: FontWeight.w600,
              fontVariations: const <FontVariation>[FontVariation.weight(600)],
              color: colors.text,
            ),
          ),
          TextSpan(text: changeId.substring(bold, shown)),
        ],
      ),
      maxLines: 1,
    );
  }
}
