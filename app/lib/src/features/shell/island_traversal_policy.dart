// SPDX-License-Identifier: MIT

import 'dart:math' show max, min;

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/rendering.dart' show RenderSliverMultiBoxAdaptor;
import 'package:flutter/widgets.dart';

/// Tab through an island in the order of its widgets in the tree. [WidgetOrderTraversalPolicy] keeps the order in which
/// the focus nodes were attached, so a row or a panel that came later would be reached last.
class IslandTraversalPolicy extends WidgetOrderTraversalPolicy with RevealedControlsTraversal {
  @override
  Iterable<FocusNode> sortDescendants(Iterable<FocusNode> descendants, FocusNode currentNode) {
    final paths = <Element>{};
    for (final node in descendants) {
      final element = node.context! as Element;
      paths.add(element);
      // An ancestor already in the set has its own ancestors there too.
      element.visitAncestorElements(paths.add);
    }
    final places = <Element, int>{};
    // A lazy list visits its children by index, whenever they were built.
    void visit(Element element) {
      if (paths.contains(element)) {
        places[element] = places.length;
        element.visitChildren(visit);
      }
    }

    visit(WidgetsBinding.instance.rootElement!);
    final List<FocusNode> sorted = descendants.toList();
    mergeSort(sorted, compare: (a, b) => places[a.context]!.compareTo(places[b.context]!));
    return sorted;
  }
}

/// ⇧Tab to controls that are not there yet, so the way back has the stops of the way forward. Into a lazy list it goes
/// to the last stop of the whole list, not of the rows built so far; a list without a stop in the built rows is passed
/// over, as by Tab. Into a control that shows its buttons only while it has the focus, as a list row does, it moves on
/// to the last of them.
mixin RevealedControlsTraversal on FocusTraversalPolicy {
  /// Where the focus waits while a list moves to the stop it goes to.
  final _waiting = <FocusNode>{};

  @override
  bool previous(FocusNode currentNode) {
    // A second press, as of a held key, must not pass over the list that the first one is entering.
    if (_waiting.contains(currentNode)) {
      return true;
    }
    if (!super.previous(currentNode)) {
      return false;
    }
    final SliverMultiBoxAdaptorElement? rows = _rowAround(_next(currentNode))?.rows;
    if (rows != null && rows != _rowAround(currentNode)?.rows) {
      final ScrollPosition list = Scrollable.of(rows).position;
      if (list.extentAfter > 0) {
        // Not on a row: that may leave the tree while the list moves.
        currentNode.requestFocus();
        _enter(rows, from: currentNode, last: rows.childCount - 1, start: list.pixels);
        return true;
      }
    }
    _moveToLastControl();
    return true;
  }

  /// Moves the focus from [from] back to the last stop in [rows] up to the row [last]: from the end of the list, then,
  /// as not every row has a stop, page by page up to the offset [start]. [at] is the offset to look at, null the end.
  void _enter(
    SliverMultiBoxAdaptorElement rows, {
    required FocusNode from,
    required int last,
    required double start,
    double? at,
  }) {
    final ScrollPosition list = Scrollable.of(rows).position;
    list.jumpTo(at ?? list.maxScrollExtent);
    _waiting.add(from);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _waiting.remove(from);
        if (!rows.mounted || !from.hasPrimaryFocus) {
          return;
        }
        // The end is an estimate until the last row is built.
        if (at == null && !_built(rows, last)) {
          _enter(rows, from: from, last: last, start: start);
          return;
        }
        bool moved;
        ({SliverMultiBoxAdaptorElement rows, int index})? row;
        do {
          moved = super.previous(from);
          row = _rowAround(_next(from));
          // The list may have got more rows at its end since.
        } while (moved && row != null && row.rows == rows && row.index > last);
        if (row?.rows != rows && (at == null || at > start)) {
          from.requestFocus();
          _enter(rows, from: from, last: last, start: start, at: max(start, list.pixels - list.viewportDimension));
        } else {
          _moveToLastControl();
        }
      })
      ..scheduleFrame();
  }

  /// Moves the focus on to the last control that the now focused one shows with the next frame.
  void _moveToLastControl() {
    final FocusNode? focused = (FocusManager.instance..applyFocusChangesIfNeeded()).primaryFocus;
    // With buttons already there, ⇧Tab came from the first of them.
    if (focused != null && focused.traversalDescendants.isEmpty) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _focusLastControl(focused))
        ..scheduleFrame();
    }
  }

  /// Moves the focus from [node] to the last control it shows now; not when the focus has left [node] since.
  void _focusLastControl(FocusNode node) {
    final FocusNode? last = node.traversalDescendants.lastOrNull;
    if (node.hasPrimaryFocus && last != null) {
      requestFocusCallback(last, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
  }
}

/// The node that gets the focus next in the scope of [node]: the one just asked for, before the change is applied.
FocusNode? _next(FocusNode node) => node.nearestScope?.focusedChild;

/// The lazy list around [node] and the index of its row there, or null.
({SliverMultiBoxAdaptorElement rows, int index})? _rowAround(FocusNode? node) {
  ({SliverMultiBoxAdaptorElement rows, int index})? row;
  var child = node?.context as Element?;
  child?.visitAncestorElements((element) {
    if (element is SliverMultiBoxAdaptorElement) {
      row = (rows: element, index: child!.slot! as int);
    }
    child = element;
    return row == null;
  });
  return row;
}

/// Whether the row [index] of [rows] is built, or the list has become shorter and its last row is.
bool _built(SliverMultiBoxAdaptorElement rows, int index) {
  final RenderSliverMultiBoxAdaptor sliver = rows.renderObject;
  final RenderBox? last = sliver.lastChild;
  return last == null || sliver.indexOf(last) >= min(index, rows.childCount - 1);
}
