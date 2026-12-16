// SPDX-License-Identifier: MIT

import 'package:zanshin_core/zanshin_core.dart' show Bookmark, Change, FoundChange, Tag;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId, ZsCommitId;

import 'graph_layout.dart';

/// The change id of [node] in [layout], as every place that names the node shows it.
ZsChangeId graphChangeId(GraphLayout layout, int node) => ZsChangeId(
  layout.changeIdOf(node),
  prefix: layout.changeIdPrefixLengthOf(node),
  offset: layout.changeOffsetOf(node),
);

/// [graphChangeId] as a command shows it. Display only: a verb runs with the layout key, since `/n` moves when the
/// change is edited.
String graphShortId(GraphLayout layout, int node) => graphChangeId(layout, node).short();

/// The layout key of the commit [commitId] of [changeId], as [GraphLayout.keyOf] answers it: the commit id of a
/// divergent or hidden commit, else the change id.
String graphKeyOf(ZsChangeId changeId, String? commitId) =>
    changeId.offset == null ? changeId.id : commitId ?? changeId.id;

/// The key a go-to of the commit [commitId] of [changeId] selects: its card's in [layout]; else its change's card, which
/// a hidden commit (one rewritten since) leads to; without either the key [graphKeyOf] gives it in `all()`.
String graphGoToKey(GraphLayout? layout, ZsChangeId changeId, String? commitId) => <String>[
  ?commitId,
  changeId.id,
].firstWhere((key) => layout?.indexOfKey(key) != null, orElse: () => graphKeyOf(changeId, commitId));

/// The change ids of a [Change] read, as every place that names them shows them.
extension GraphChangeId on Change {
  /// Its own id.
  ZsChangeId get shownId => ZsChangeId(id, prefix: changePrefixLen, offset: changeOffset);

  /// Its parents' ids, in the order of [parents].
  List<ZsChangeId> get shownParents => <ZsChangeId>[
    for (var i = 0; i < parents.length; i++)
      ZsChangeId(
        parents[i],
        prefix: parentPrefixLens.elementAtOrNull(i) ?? 0,
        offset: parentOffsets.elementAtOrNull(i),
      ),
  ];
}

/// The change id of a bookmark's target, as every place that names it shows it.
extension GraphBookmarkTarget on Bookmark {
  /// The target's id; null without a target.
  ZsChangeId? get shownTarget => _target(target, targetPrefixLen, targetOffset);
}

/// The change id of a tag's target, as every place that names it shows it.
extension GraphTagTarget on Tag {
  /// The target's id; null without a target.
  ZsChangeId? get shownTarget => _target(target, targetPrefixLen, targetOffset);
}

/// The ids of a commit `findChanges` found, as every place that names them shows them.
extension GraphFoundId on FoundChange {
  /// Its change id.
  ZsChangeId get shownId => ZsChangeId(changeId, prefix: changePrefixLen, offset: changeOffset);

  /// Its commit id.
  ZsCommitId get shownCommitId => ZsCommitId(commitId, prefix: commitPrefixLen);
}

ZsChangeId? _target(String? id, int prefix, int? offset) =>
    id == null ? null : ZsChangeId(id, prefix: prefix, offset: offset);
