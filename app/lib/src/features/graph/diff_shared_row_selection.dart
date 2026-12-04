// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SelectedContent, SelectedContentRange;
import 'package:flutter/widgets.dart';

/// A changed line that the unified diff shows as one row of old and new words, as jj draws it. Selected whole, it
/// copies as its [oldLine], then its [newLine], one per line: the same text as the separate removed and added rows
/// that Inline changes "Never" shows. A part of it copies as shown.
// WHY: Flutter needs a State for the selection delegate it owns.
// ignore: extra_lints/avoid_stateful_widget
class DiffSharedRowSelection extends StatefulWidget {
  /// The row's text [child], copied whole as [oldLine] and [newLine].
  const DiffSharedRowSelection({required this.oldLine, required this.newLine, required this.child, super.key});

  /// The line's old version.
  final String oldLine;

  /// The line's new version.
  final String newLine;

  /// The row's text.
  final Widget child;

  @override
  State<DiffSharedRowSelection> createState() => _DiffSharedRowSelectionState();
}

class _DiffSharedRowSelectionState extends State<DiffSharedRowSelection> {
  final _delegate = _SharedRowDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _delegate.copied = '${widget.oldLine}\n${widget.newLine}';
    return SelectionContainer(delegate: _delegate, child: widget.child);
  }
}

class _SharedRowDelegate extends StaticSelectionContainerDelegate {
  var copied = '';

  @override
  SelectedContent? getSelectedContent() {
    final SelectedContent? content = super.getSelectedContent();
    final SelectedContentRange? range = getSelection();
    final bool whole =
        range != null &&
        math.min(range.startOffset, range.endOffset) == 0 &&
        math.max(range.startOffset, range.endOffset) == contentLength;
    return content != null && whole ? SelectedContent(plainText: copied) : content;
  }
}
