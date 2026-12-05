// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart' show SelectionRegistrar;
import 'package:flutter/widgets.dart';

import 'diff_selection_scope.dart';

/// The diff's lines inside its scroll views: their text registers with the [DiffSelectionScope] above, and [child]'s
/// box carries the selection edges (Story 10.52). Without a scope [child] is plain.
class DiffSelectionContent extends StatelessWidget {
  /// The selectable lines [child].
  const DiffSelectionContent({required this.child, super.key});

  /// The lines.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ({SelectionRegistrar registrar, SelectionRegistrar right, Key content, ValueListenable<bool?> startsLeft})?
    scope = diffSelectionOf(context);
    if (scope == null) {
      return child;
    }
    return SelectionRegistrarScope(
      registrar: scope.registrar,
      child: KeyedSubtree(key: scope.content, child: child),
    );
  }
}
