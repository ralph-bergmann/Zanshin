// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'diff_selection_scope.dart';

/// The diff's lines inside its scroll views, each text in a `DiffLineSelection`: [child]'s box carries the selection
/// edges of the [DiffSelectionScope] above. A text without a `DiffLineSelection`, such as a line number, is not
/// selectable. Without a scope [child] is plain.
class DiffSelectionContent extends StatelessWidget {
  /// The selectable lines [child].
  const DiffSelectionContent({required this.child, super.key});

  /// The lines.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ({Key content, ValueListenable<bool?> startsLeft})? scope = diffSelectionOf(context);
    return scope == null ? child : KeyedSubtree(key: scope.content, child: child);
  }
}
