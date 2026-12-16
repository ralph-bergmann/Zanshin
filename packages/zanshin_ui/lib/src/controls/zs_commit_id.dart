// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'zs_change_id.dart';

/// A commit id as every place shows it that names a commit by 8 characters: the unique prefix bold, then the rest.
///
/// It is drawn by [ZsChangeId], so its length and its prefix follow the same rules as the change id's beside it. The
/// toasts and the Push window name a commit by 12 characters, as jj's `commit_id.short()` does, and jj's own sentences
/// show as jj wrote them; they do not use this.
@immutable
final class ZsCommitId {
  /// The full commit [id] with its unique [prefix] length.
  const ZsCommitId(this.id, {this.prefix = 0});

  /// The full commit id (hex).
  final String id;

  /// The length of jj's shortest unique prefix; 0 when it is unknown.
  final int prefix;

  @override
  int get hashCode => Object.hash(id, prefix);

  ZsChangeId get _drawn => ZsChangeId(id, prefix: prefix);

  @override
  bool operator ==(Object other) => other is ZsCommitId && other.id == id && other.prefix == prefix;

  /// The id as shown: max([prefix], 8) characters. For a spoken label, which carries no weight.
  String short() => _drawn.short();

  /// [short] in [style], the prefix in weight 700 and [strong]. Without a known prefix nothing stands out.
  TextSpan span(TextStyle style, {required Color strong}) => _drawn.span(style, strong: strong);

  @override
  String toString() => short();
}
