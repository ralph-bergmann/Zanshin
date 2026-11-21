// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'graph_search_controller.dart';

/// `/` outside a text field focuses the graph search with its text selected (Story 10.21 item 2) — not while a modal
/// route covers [child]. ⌘F is the menu bar's Edit › Find alone (Story 10.12): it focuses the search through
/// `GraphMenuBinding.focusSearch`. Put it above the project window's content; key events reach it along the focus
/// chain.
class GraphSearchShortcuts extends StatelessWidget {
  /// The shortcuts of [search] over [child].
  const GraphSearchShortcuts({required this.search, required this.child, super.key});

  /// The search; null (no project open) ignores every key, so the window keeps its tree when one opens.
  final GraphSearchController? search;

  /// The window's content.
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: (_, event) => _slash(event, search, covered: ModalRoute.of(context)?.isCurrent == false),
    child: child,
  );
}

bool _inTextField() =>
    FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;

/// The `/` key of a [GraphSearchShortcuts]: `/` outside a text field focuses [search]'s field, unless [covered] says a
/// modal route covers the shortcuts; a null [search] ignores every key.
KeyEventResult _slash(KeyEvent event, GraphSearchController? search, {required bool covered}) {
  if (event is! KeyDownEvent || covered) {
    return KeyEventResult.ignored;
  }
  final HardwareKeyboard keys = HardwareKeyboard.instance;
  final bool slash =
      (event.character == '/' || event.logicalKey == LogicalKeyboardKey.slash) &&
      !keys.isMetaPressed &&
      !keys.isControlPressed &&
      !keys.isAltPressed &&
      !_inTextField();
  if (slash && (search?.focusField() ?? false)) {
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}
