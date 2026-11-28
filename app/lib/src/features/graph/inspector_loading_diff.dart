// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'inspector_loading_code.dart';

/// The diff pane while `jj show` reads the change (DS components/controls/Skeleton.prompt.md, design sync #38): the
/// diff box's frame with a bar in its header's path, then [InspectorLoadingCode] — one column, or two halves when
/// [sideBySide].
class InspectorLoadingDiff extends StatelessWidget {
  /// The diff pane of the loading inspector.
  const InspectorLoadingDiff({required this.sideBySide, super.key});

  /// Whether the diff shows the two sides beside each other.
  final bool sideBySide;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    // The same frame as InspectorDiffView's, so the box stays put when the diff arrives.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.codeBg,
        border: Border.all(color: colors.flBorder),
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusWell),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 38,
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.flBorder)),
            ),
            child: const FractionallySizedBox(widthFactor: .42, child: ZsSkeleton(height: 8)),
          ),
          // A skeleton never scrolls: the lines are cut off where the box ends.
          Expanded(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              primary: false,
              child: InspectorLoadingCode(sideBySide: sideBySide),
            ),
          ),
        ],
      ),
    );
  }
}
