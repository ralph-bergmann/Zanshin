// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';

import '../graph/graph_layout.dart' show jjRefSymbol;
import '../shell/shell_ref.dart';
import 'list_model.dart';

/// Where the names of bookmarks and tags in a text lead: to what a click on the ref's row in its panel does.
class RefLinks {
  /// The links into [bookmarks] and [tags], two lists over one graph.
  RefLinks({required this.bookmarks, required this.tags});

  /// The Bookmarks panel's list.
  final ListModel bookmarks;

  /// The Tags panel's list.
  final ListModel tags;

  /// Notifies when [pickOf] may answer differently. The graph is in it because the lists say nothing when only its load
  /// fails or its working copy turns stale.
  late final changes = Listenable.merge(<Listenable>[bookmarks, tags, bookmarks.graph]);

  /// Picks [ref]'s row as it is now; null while the panel's row would do nothing, or there is none.
  VoidCallback? pickOf(ShellRef ref) {
    final ListModel list = switch (ref.kind) {
      RefKind.bookmark => bookmarks,
      RefKind.tag => tags,
    };
    final BookmarkRow? row = list.rows.where((row) => _names(ref, row)).firstOrNull;
    return row == null || !row.pickable || list.pickBlocked(row) ? null : () => list.pick(row);
  }
}

bool _names(ShellRef ref, BookmarkRow row) {
  final String name = row.bookmark.name;
  final String? remote = row.remote;
  return switch (ref.symbol) {
    null => name == ref.name && remote == ref.remote,
    final String symbol => remote != null && '${jjRefSymbol(name)}@${jjRefSymbol(remote)}' == symbol,
  };
}
