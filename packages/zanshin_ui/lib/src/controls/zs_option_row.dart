// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_type.dart';
import 'zs_control.dart';
import 'zs_control_text.dart';

/// A 36 px option row (DS components/surfaces/surfaces.css:12): the label left, its control right, gap 12, padding
/// 0 8, radius `--radius-md`, `--fs-control` in `--text-muted`.
class ZsOptionRow extends StatelessWidget implements ZsControl {
  /// A row labelled [label] holding [child].
  const ZsOptionRow({required this.label, required this.child, this.identifier, super.key});

  /// `min-height:36px` (DS components/surfaces/surfaces.css:12).
  static const double _minHeight = 36;

  /// The setting's name.
  final String label;

  /// The control (a switch, a segmented control, a slider).
  final Widget child;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: _minHeight + ZsMetrics.of(context).rowStep),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          spacing: 12,
          children: <Widget>[
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: zsSans(
                    ZsType.fsControl,
                    height: ZsType.lhSnug,
                  ).copyWith(color: ZsColors.of(context).textMuted),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    ),
  );
}
