// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart' show mergeSort;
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

/// ⇧Tab into a control that shows its buttons only while it has the focus, as a list row does: the focus moves on to the
/// last of them, so the way back has the stops of the way forward.
mixin RevealedControlsTraversal on FocusTraversalPolicy {
  @override
  bool previous(FocusNode currentNode) {
    if (!super.previous(currentNode)) {
      return false;
    }
    final FocusNode? focused = (FocusManager.instance..applyFocusChangesIfNeeded()).primaryFocus;
    // With buttons already there, ⇧Tab came from the first of them.
    if (focused != null && focused.traversalDescendants.isEmpty) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _focusLastControl(focused))
        ..scheduleFrame();
    }
    return true;
  }

  /// Moves the focus from [node] to the last control it shows now; not when the focus has left [node] since.
  void _focusLastControl(FocusNode node) {
    final FocusNode? last = node.traversalDescendants.lastOrNull;
    if (node.hasPrimaryFocus && last != null) {
      requestFocusCallback(last, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
  }
}
