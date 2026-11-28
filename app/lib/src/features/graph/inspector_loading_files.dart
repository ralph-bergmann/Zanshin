// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'inspector_check_gutter.dart';

/// The files pane while `jj show` reads the change (DS components/controls/Skeleton.prompt.md, design sync #38):
/// the "Changes" heading with a bar in the file count's place, then `row` skeletons — flat, or as a [tree] with
/// folder rows (no stat) and files indented like the real rows.
class InspectorLoadingFiles extends StatelessWidget {
  /// The files pane of the loading inspector.
  const InspectorLoadingFiles({required this.tree, required this.checks, super.key});

  /// The height of the heading row once loaded: its file masks button.
  static const _headingHeight = 24.0;

  /// Whether the file list shows folders.
  final bool tree;

  /// Whether the loaded heading will start with the select-all column (a mutable change).
  final bool checks;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The loaded row's height and its first column, so the heading does not move when the files arrive.
        Container(
          height: _headingHeight,
          margin: const EdgeInsets.only(bottom: 8),
          child: Row(
            spacing: 10,
            children: <Widget>[
              if (checks) const SizedBox(width: inspectorCheckGutter),
              Text(
                context.l10n.inspectorChanges,
                style: ZsType.secondary.copyWith(
                  fontSize: ZsType.fsControl,
                  fontWeight: FontWeight.w600,
                  fontVariations: const <FontVariation>[FontVariation.weight(600)],
                  color: colors.text,
                ),
              ),
              const ZsSkeleton(width: 54, height: 8),
            ],
          ),
        ),
        Expanded(child: _Rows(tree: tree)),
      ],
    );
  }
}

/// The skeleton rows, flat or as a [tree]; they never scroll and are cut off where the pane ends.
class _Rows extends StatelessWidget {
  const _Rows({required this.tree});

  /// The flat rows: each row's longest middle bar.
  static const _flat = <double>[150, 110, 175, 95, 135, 120, 160, 100, 140, 85, 170, 125];

  /// The tree rows: depth, middle bar, folder.
  static const _tree = <(int, double, bool)>[
    (0, 80, true),
    (1, 70, true),
    (2, 130, false),
    (2, 110, false),
    (2, 150, false),
    (1, 75, true),
    (2, 120, false),
    (2, 95, false),
    (1, 65, true),
    (2, 140, false),
    (0, 55, true),
    (1, 115, false),
  ];

  /// The tree's indent per level (InspectorFileRow).
  static const _indent = 14.0;

  final bool tree;

  @override
  Widget build(BuildContext context) {
    final double rowHeight = 30 + ZsMetrics.of(context).rowStep;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      primary: false,
      padding: EdgeInsets.zero,
      children: <Widget>[
        if (tree)
          for (final (int depth, double width, bool folder) in _tree)
            Padding(
              padding: EdgeInsets.only(left: depth * _indent),
              child: folder
                  // A folder row: its glyph and a shorter name, no stat.
                  ? SizedBox(
                      height: rowHeight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          spacing: 8,
                          children: <Widget>[
                            const ZsSkeleton(width: 14, height: 12, radius: 3),
                            Flexible(child: ZsSkeleton(width: width, height: 8)),
                          ],
                        ),
                      ),
                    )
                  : ZsSkeleton(kind: ZsSkeletonKind.row, width: width),
            )
        else
          for (final double width in _flat) ZsSkeleton(kind: ZsSkeletonKind.row, width: width),
      ],
    );
  }
}
