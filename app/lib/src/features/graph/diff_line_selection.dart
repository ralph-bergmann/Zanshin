// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SelectedContent, SelectionRegistrar;
import 'package:flutter/widgets.dart';

import 'diff_selection_scope.dart' show diffLineRegistrarOf;

/// One selectable text of the diff, a line's or a note's: it registers with the `DiffSelectionScope` above, which finds
/// a selected line again by its [text] when the diff's lines change ([diffLineAfter]). Without a scope [child] is plain.
class DiffLineSelection extends StatelessWidget {
  /// [child], which shows [text].
  const DiffLineSelection({required this.text, required this.child, this.right = false, this.change, super.key});

  /// The text as [child] shows it; empty for an empty line, which shows a stand-in.
  final String text;

  /// Whether the text stands on the right side of a side-by-side diff.
  final bool right;

  /// How the whole row copies, for a change row of the unified diff; null: any other text copies as shown.
  final DiffChangeRow? change;

  /// The selectable text.
  final Widget child;

  // The box carries how the row copies now: a change there alone does not register the text anew.
  @override
  Widget build(BuildContext context) => MetaData(
    metaData: change,
    child: Builder(
      builder: (context) {
        final SelectionRegistrar? registrar = diffLineRegistrarOf(context, text: text, right: right);
        return registrar == null ? child : SelectionRegistrarScope(registrar: registrar, child: child);
      },
    ),
  );
}

/// Where the line at [line] in [before] stands in [now], the same lines after a change; null where the texts do not
/// tell. A line above the first change keeps its place and one below the last change its distance from the end, also
/// among lines with the same text. One between them is found when it is the only one there with its text, before and now.
int? diffLineAfter(List<String> before, int line, List<String> now) {
  final int shorter = math.min(before.length, now.length);
  var above = 0;
  while (above < shorter && before[above] == now[above]) {
    above++;
  }
  if (line < above) {
    return line;
  }
  var below = 0;
  while (below < shorter - above && before[before.length - 1 - below] == now[now.length - 1 - below]) {
    below++;
  }
  final int fromEnd = before.length - line;
  if (fromEnd <= below) {
    return now.length - fromEnd;
  }
  // shortcut: a text that occurs several times between two changes loses its selection; compare the lines as a diff
  // does if that matters.
  Iterable<int> placesIn(List<String> lines) => Iterable<int>.generate(
    lines.length - above - below,
    (i) => above + i,
  ).where((at) => lines[at] == before[line]);
  return placesIn(before).length == 1 ? placesIn(now).singleOrNull : null;
}

/// A removed, added or changed row of the unified diff: the run of change rows it is in, and its part of the old and of
/// the new lines, line breaks kept; an added row has no old side, a removed one no new side. jj draws a changed line as
/// one row of old and new words, and may split one line over several rows of a block. A whole block copies as the
/// separate removed and added rows that Inline changes "Never" shows: its old lines, then its new lines. A whole row of a
/// block selected in part copies as its own old, then new lines, which may be parts of lines ([diffRowsText]). A part of
/// a row copies as shown.
typedef DiffChangeRow = ({DiffRowBlock block, String oldSide, String newSide});

/// A run of change rows between other rows of the unified diff.
class DiffRowBlock {
  /// How many rows the block has; the diff counts them as it adds them.
  var count = 0;
}

/// A change row's selected text as shown, with its [block] and sides, and whether the row is selected [whole].
class DiffRowContent extends SelectedContent {
  /// The selection of a row of [block] with [oldSide] and [newSide].
  const DiffRowContent({
    required super.plainText,
    required this.block,
    required this.oldSide,
    required this.newSide,
    required this.whole,
  });

  /// The run of change rows the row is in.
  final DiffRowBlock block;

  /// The row's part of the old lines; see [DiffChangeRow].
  final String oldSide;

  /// The row's part of the new lines; see [DiffChangeRow].
  final String newSide;

  /// Whether the selection holds the whole row.
  final bool whole;
}

/// The copy of whole [rows] of one block, in order; at least one. The whole block gives the lines of their old sides,
/// then the lines of their new sides; a part of the block gives each row's old, then new lines, since one line may run
/// over rows outside the selection, so a line may come out in parts.
String diffRowsText(List<DiffRowContent> rows) {
  List<String> lines(String side) {
    if (side.isEmpty) {
      return const <String>[];
    }
    final String text = side.endsWith('\n') ? side.substring(0, side.length - 1) : side;
    return <String>[
      for (final String line in text.split('\n'))
        if (line.endsWith('\r')) line.substring(0, line.length - 1) else line,
    ];
  }

  String sides(Iterable<DiffRowContent> part) => <String>[
    ...lines(part.map((row) => row.oldSide).join()),
    ...lines(part.map((row) => row.newSide).join()),
  ].join('\n');

  // The rows are consecutive rows of one block, so as many as it has are all of it.
  return rows.length == rows.first.block.count
      ? sides(rows)
      : rows.map((row) => sides(<DiffRowContent>[row])).join('\n');
}
