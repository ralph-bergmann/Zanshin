// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SelectedContent, SelectedContentRange;
import 'package:flutter/widgets.dart';

/// A removed, added or changed row of the unified diff; jj draws a changed line as one row of old and new words, and
/// may split one line over several rows of a [block]. A whole block copies as the separate removed and added rows that
/// Inline changes "Never" shows: its old lines, then its new lines. A whole row of a block selected in part copies as
/// its own old, then new lines, which may be parts of lines ([diffRowsText]). A part of a row copies as shown.
// WHY: Flutter needs a State for the selection delegate it owns.
// ignore: extra_lints/avoid_stateful_widget
class DiffChangeRowSelection extends StatefulWidget {
  /// The row's text [child] in its [block], with its [oldSide] and [newSide] for a copy of the whole row.
  const DiffChangeRowSelection({
    required this.block,
    required this.oldSide,
    required this.newSide,
    required this.child,
    super.key,
  });

  /// The run of change rows the row is in.
  final DiffRowBlock block;

  /// The row's part of the old lines, line break kept; empty for an added row.
  final String oldSide;

  /// The row's part of the new lines, line break kept; empty for a removed row.
  final String newSide;

  /// The row's text.
  final Widget child;

  @override
  State<DiffChangeRowSelection> createState() => _DiffChangeRowSelectionState();
}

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

  /// See [DiffChangeRowSelection.block].
  final DiffRowBlock block;

  /// See [DiffChangeRowSelection.oldSide].
  final String oldSide;

  /// See [DiffChangeRowSelection.newSide].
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

class _DiffChangeRowSelectionState extends State<DiffChangeRowSelection> {
  final _delegate = _ChangeRowDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _delegate.row = widget;
    return SelectionContainer(delegate: _delegate, child: widget.child);
  }
}

class _ChangeRowDelegate extends StaticSelectionContainerDelegate {
  late DiffChangeRowSelection row;

  @override
  SelectedContent? getSelectedContent() {
    final SelectedContent? content = super.getSelectedContent();
    if (content == null) {
      return null;
    }
    final SelectedContentRange? range = getSelection();
    return DiffRowContent(
      plainText: content.plainText,
      block: row.block,
      oldSide: row.oldSide,
      newSide: row.newSide,
      whole:
          range != null &&
          math.min(range.startOffset, range.endOffset) == 0 &&
          math.max(range.startOffset, range.endOffset) == contentLength,
    );
  }
}
