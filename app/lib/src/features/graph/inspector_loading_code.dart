// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Code-line skeletons in the diff box while a diff loads (DS components/controls/Skeleton.prompt.md, design sync
/// #38): a bar in the number column, then the line's bar, indented — one column, or two halves when [sideBySide].
/// It takes its own height, so a bounded box clips it and an unbounded one grows to it.
class InspectorLoadingCode extends StatelessWidget {
  /// The code lines of a loading diff.
  const InspectorLoadingCode({required this.sideBySide, super.key});

  /// The lines: indent level and the bar's share of the column; null leaves a blank line between hunks.
  static const _lines = <(int, double)?>[
    (0, .54),
    (1, .38),
    (1, .46),
    (1, .62),
    (2, .70),
    (1, .22),
    (1, .40),
    (0, .12),
    null,
    (0, .76),
    (1, .44),
    (1, .60),
    (0, .08),
    null,
    (0, .50),
    (1, .66),
  ];

  /// The lines side by side: each side as in [_lines], null for a side without a line (added or removed only).
  static const _pairs = <((int, double)?, (int, double)?)?>[
    ((0, .54), (0, .54)),
    ((1, .38), (1, .38)),
    ((1, .46), (1, .58)),
    (null, (1, .62)),
    (null, (2, .70)),
    ((1, .22), (1, .22)),
    ((1, .40), (1, .40)),
    ((0, .12), (0, .12)),
    null,
    ((0, .76), (0, .76)),
    ((1, .44), null),
    (null, (1, .60)),
    ((0, .08), (0, .08)),
    null,
    ((0, .50), (0, .50)),
    ((1, .66), (1, .66)),
  ];

  /// A code line's height.
  static const _height = 20.0;

  /// Whether the diff shows the two sides beside each other.
  final bool sideBySide;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (sideBySide)
            for (final ((int, double)?, (int, double)?)? pair in _pairs)
              SizedBox(
                height: _height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(right: BorderSide(color: colors.flBorder)),
                        ),
                        child: _Line(line: pair?.$1),
                      ),
                    ),
                    Expanded(child: _Line(line: pair?.$2)),
                  ],
                ),
              )
          else
            for (final (int, double)? line in _lines)
              SizedBox(
                height: _height,
                child: _Line(line: line),
              ),
        ],
      ),
    );
  }
}

/// One code line: a bar in the number column, then the line's bar, indented; empty for a null [line].
class _Line extends StatelessWidget {
  const _Line({required this.line});

  final (int, double)? line;

  @override
  Widget build(BuildContext context) {
    final (int, double)? line = this.line;
    if (line == null) {
      return const SizedBox.shrink();
    }
    final (int indent, double share) = line;
    return Row(
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: ZsSkeleton(width: 16, height: 8),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: indent * 16.0, right: 12),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: share,
              child: const ZsSkeleton(height: 8),
            ),
          ),
        ),
      ],
    );
  }
}
