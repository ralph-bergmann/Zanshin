// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart' show revsetStringLiteral;

/// One computed layout of a revset (Story 10.1 item 2), read only through accessors so the backing store can be
/// swapped (10.12). Consumers add accessors, never backing objects.
///
/// Rows are in units of 1/[unit] pitch, row 0 is the oldest (at the bottom). A node's key is its change id, or its
/// commit id when the commit is hidden or divergent; the one synthetic key is a stack node's, [graphStackKey] of its
/// run's oldest member (never a jj id). Edges are ordered by child, then by the parent's position, so [parentEdges] is
/// a contiguous range.
///
/// **Stacks (Story 10.17, docs/graph-layout.md §4.8):** a grouped layout has [runCount] linear runs; a collapsed run's
/// members are [isFolded] (they stay in the node index, with `rowOf` and `colOf` −1, and are never laid out) and its
/// [stackNodeOf] node stands in for them. [shownCount] excludes the stack nodes, so folded members count as shown.
abstract class GraphLayout {
  /// Abstract constructor for implementers.
  const GraphLayout();

  /// The layout mode.
  GraphMode get mode;

  /// U: rows are in units of 1/U pitch.
  int get unit;

  /// Max row + U; 0 when empty.
  int get rows;

  /// The number of columns; 0 when empty.
  int get colCount;

  /// The number of nodes.
  int get nodeCount;

  /// The number of layout edges.
  int get edgeCount;

  /// The number of time buckets.
  int get bucketCount;

  /// The fixed UTC offset, in minutes, the day buckets were cut at.
  int get utcOffsetMinutes;

  /// The `root()` commit, when it is in the layout.
  int? get rootIndex;

  /// This workspace's `@`, when it is in the layout.
  int? get workingCopyIndex;

  /// The number of commits shown.
  int get shownCount;

  /// `|all()|`, when the source provides it.
  int? get totalCount;

  /// The operation the layout was computed at, when the source carries it.
  String? get operationId;

  /// This workspace's name, when the source carries it.
  String? get workspaceName;

  /// Identifies this layout: two layouts with one version are the same layout (the delegate's `shouldRebuild`), so a
  /// version must be unique across every [GraphLayout] implementation, not only within one.
  int get version;

  /// The number of linear runs (Story 10.17); 0 in an ungrouped layout.
  int get runCount => 0;

  /// The key of [node].
  String keyOf(int node);

  /// The node carrying [key], or null.
  int? indexOfKey(String key);

  /// The column of [node].
  int colOf(int node);

  /// The row of [node], in 1/U pitch units.
  int rowOf(int node);

  /// The committer timestamp of [node] in epoch ms, when the source carries one.
  int? timestampOf(int node);

  /// The commit's real parent count, Missing parents included (not the edge count).
  int parentCountOf(int node);

  /// Whether [node] has a Missing parent (an elided stub).
  bool elidedOf(int node);

  /// The number of Missing parents of [node] (one end stub each, Story 10.19); a stack node's are its oldest
  /// member's.
  int missingCountOf(int node);

  /// The child node of [edge].
  int childOf(int edge);

  /// The parent node of [edge].
  int parentOf(int edge);

  /// The kind of [edge].
  GraphEdgeKind kindOf(int edge);

  /// The route class of [edge].
  GraphEdgeShape shapeOf(int edge);

  /// The edges whose child is [node]: edge indices `start` until `end`.
  ({int start, int end}) parentEdges(int node);

  /// The edges whose parent is [node]: slots `start` until `end` for [childEdgeAt].
  ({int start, int end}) childEdges(int node);

  /// The edge at [slot] of a [childEdges] range.
  int childEdgeAt(int slot);

  /// The kind of [bucket].
  GraphBucketKind bucketKindOf(int bucket);

  /// The value of [bucket] (for a day, its local-midnight instant in epoch ms).
  int bucketValueOf(int bucket);

  /// The first row of [bucket], in 1/U pitch units.
  int bucketFirstRowOf(int bucket);

  /// The last row of [bucket], in 1/U pitch units.
  int bucketLastRowOf(int bucket);

  /// The full change id of [node] (jj's `change_id()`, in jj's reverse-hex letters).
  String changeIdOf(int node);

  /// The full commit id of [node] (jj's `commit_id()`): the key content is cached and loaded by (Story 10.11).
  String commitIdOf(int node);

  /// The node of the commit [commitId], or null. A divergent change has a node per commit, so only the commit id finds
  /// the one a ref or a parent names.
  int? indexOfCommitId(String commitId) {
    for (var node = 0; node < nodeCount; node++) {
      if (!isStackNode(node) && commitIdOf(node) == commitId) {
        return node;
      }
    }
    return null;
  }

  /// The length of [node]'s shortest unique change-id prefix (jj's `shortest()`, commit_templater.rs:2295-2302 @
  /// v0.46.0, which honours `revsets.short-prefixes`).
  int changeIdPrefixLengthOf(int node);

  /// The length of [node]'s shortest unique commit-id prefix; 0 when the source carries none (the recordings).
  int commitIdPrefixLengthOf(int node) => 0;

  /// jj's `change_offset()` of [node]; non-null only when it is hidden or divergent (templates.toml
  /// `format_change_offset` @ v0.46.0).
  int? changeOffsetOf(int node);

  /// Whether [node] is in `immutable()` (the root included).
  bool isImmutable(int node);

  /// Whether [node] is hidden (jj's `hidden()`).
  bool isHidden(int node);

  /// Whether [node] is divergent (jj's `divergent()`).
  bool isDivergent(int node);

  /// The bookmarks on [node], in jj's order (`bookmarks()`).
  List<GraphRef> refsOf(int node);

  /// The tags on [node], in jj's order (`tags()`): kept apart from [refsOf] so every bookmark consumer stays
  /// bookmark-only (Story 10.45).
  List<GraphRef> tagsOf(int node) => const <GraphRef>[];

  /// The workspace names whose working copy is [node] (jj's `working_copies()`): empty with at most one workspace
  /// (commit_templater.rs:1491-1503 @ v0.46.0).
  List<String> workingCopiesOf(int node);

  /// [node]'s content, null until it is loaded.
  GraphCommitContent? contentOf(int node);

  /// [run]'s members as node indices, oldest first (the engine's order).
  List<int> runMembersOf(int run) => throw RangeError.range(run, 0, runCount - 1, 'run');

  /// [run]'s stack node, or null while it is expanded.
  int? stackNodeOf(int run) => null;

  /// The run [node] is a member or the stack node of, or null.
  int? runOf(int node) => null;

  /// Whether [node] is a stack node.
  bool isStackNode(int node) {
    final int? run = runOf(node);
    return run != null && stackNodeOf(run) == node;
  }

  /// Whether [node] is a member of a collapsed run: it has no position and is never laid out.
  bool isFolded(int node) {
    final int? run = runOf(node);
    final int? stack = run == null ? null : stackNodeOf(run);
    return stack != null && stack != node;
  }

  /// Where [key] is shown: its node, or a folded member's stack node; null when the key is absent.
  int? placeOfKey(String key) {
    final int? node = indexOfKey(key);
    if (node == null || !isFolded(node)) {
      return node;
    }
    return stackNodeOf(runOf(node)!);
  }
}

/// How a layout spaces its rows (docs/graph-layout.md §4.2): `free` follows compressed commit time (U = 16, the
/// default), `compact` the dependency depth (U = 1).
enum GraphMode {
  /// Rows in 1/16 pitch units, from commit time.
  free,

  /// One row per pitch, from dependency depth.
  compact,
}

/// jj's edge kinds that the layout keeps; Missing parents are not layout edges ([GraphLayout.elidedOf]).
enum GraphEdgeKind {
  /// The parent is the commit's real parent.
  direct,

  /// The parent is an ancestor reached through commits outside the revset.
  indirect,
}

/// An edge's route class (docs/graph-layout.md §3 `route`).
enum GraphEdgeShape {
  /// Parent and child share the lane.
  straight,

  /// The child joins a second (or later) parent's lane.
  merge,

  /// The child leaves its parent's lane.
  branchOff,
}

/// A time bucket's kind; the decided modes emit day buckets only (`free`).
enum GraphBucketKind {
  /// A calendar day; its value is the local-midnight instant in epoch ms.
  day,
}

// `identifier`, dsl/src/revset.pest:24-29 @ v0.48.0: `identifier_part ~ (("." | "-"+ | "+") ~ identifier_part)*`.
final _identifier = RegExp(r'^[\p{XID_Continue}_*/]+(?:(?:\.|-+|\+)[\p{XID_Continue}_*/]+)*$', unicode: true);

/// The bookmark, tag or other [name] as a symbol in a command or a revset, as `jj bookmark list` prints it
/// (`format_symbol`, dsl/src/revset_parser.rs:727 @ v0.48.0): plain when it is a revset `identifier`, otherwise quoted
/// by [revsetStringLiteral]. A remote ref takes `remoteBookmarkSymbol`.
String jjRevsetSymbol(String name) => _identifier.hasMatch(name) ? name : revsetStringLiteral(name);

// core/src/ref_name.rs `is_safe_identifier` @ v0.46.0: split on `.`, `-`, `+`; every part non-empty ASCII
// alphanumerics, `_` and `/`.
final _safeRefPart = RegExp(r'^[A-Za-z0-9_/]+$');

/// [name] as jj prints a ref or workspace name (`RefName::as_symbol()`'s Display, core/src/ref_name.rs @ v0.46.0):
/// plain when `is_safe_identifier` holds, otherwise quoted by [revsetStringLiteral].
String jjRefSymbol(String name) =>
    name.split(RegExp('[.+-]')).every(_safeRefPart.hasMatch) ? name : revsetStringLiteral(name);

/// The bookmark or tag [name] on [remote] as jj prints it (`RemoteRefSymbol`'s Display, core/src/ref_name.rs @ v0.48.0):
/// each part quoted on its own, as [jjRefSymbol] does. For jj's output only: a command takes `remoteBookmarkSymbol`, a
/// revset, which leaves more names plain.
String jjRemoteRefSymbol(String name, String remote) => '${jjRefSymbol(name)}@${jjRefSymbol(remote)}';

/// The bookmark or tag [name], on [remote] when it is a remote one, as the interface shows and speaks it: without the
/// quotes jj's syntax needs. A command or a revset takes `remoteBookmarkSymbol` or [jjRevsetSymbol].
String shownRefName(String name, String? remote) => '$name${shownRefRemote(remote)}';

/// The [remote] part of [shownRefName], for a place that styles it apart; empty for a local ref.
String shownRefRemote(String? remote) => remote == null ? '' : '@$remote'; // l10n-ignore: jj's symbol

// A quoted part of `jjRemoteRefSymbol`.
final _quotedPart = RegExp(r'"((?:[^"\\]|\\.)*)"');

/// [shownRefName] of a remote ref known only as jj prints it ([jjRemoteRefSymbol]). Git allows no control character in a
/// ref, so `\"` and `\\` are the only escapes.
String shownRefSymbol(String symbol) => symbol.replaceAllMapped(
  _quotedPart,
  (quoted) => quoted[1]!.replaceAllMapped(RegExp(r'\\(.)'), (escaped) => escaped[1]!),
);

// One ref symbol and nothing else: a name, with a remote or without, each part plain or quoted.
final _oneRefSymbol = RegExp(
  r'^(?:"(?:[^"\\]|\\.)*"|[\p{XID_Continue}_*/.+-]+)(?:@(?:"(?:[^"\\]|\\.)*"|[\p{XID_Continue}_*/.+-]+))?$',
  unicode: true,
);

/// [revset] as the interface shows it: a single bookmark or tag as [shownRefSymbol] does, any other text as it is, since
/// its quotes say where a name ends.
String shownRevset(String revset) => _oneRefSymbol.hasMatch(revset) ? shownRefSymbol(revset) : revset;

/// `remoteBookmarkSymbol` of a remote ref known only as jj prints it ([jjRemoteRefSymbol]), whose rule for plain names
/// is the stricter one.
String commandRefSymbol(String symbol) =>
    symbol.replaceAllMapped(_quotedPart, (quoted) => jjRevsetSymbol(shownRefSymbol(quoted[0]!)));

/// A bookmark ref on a commit, a view fact (Story 10.3): jj's `CommitRef` (commit_templater.rs @ v0.46.0).
@immutable
class GraphRef {
  /// A ref [name], on [remote] when it is a remote-tracking ref.
  const GraphRef(this.name, {this.remote, this.synced = true, this.conflicted = false});

  /// The bookmark's name.
  final String name;

  /// The remote, or null for a local ref.
  final String? remote;

  /// Whether a local ref is in sync with its tracked remotes.
  final bool synced;

  /// Whether the ref's target is conflicted.
  final bool conflicted;

  /// The ref as the card names it: [shownRefName], then jj's mark: `??` when conflicted, else `*` for an unsynced local
  /// ref (`impl Template for Rc<CommitRef>`, commit_templater.rs @ v0.46.0).
  String get display {
    final sigil = conflicted
        ? '??'
        : remote == null && !synced
        ? '*'
        : '';
    return '${shownRefName(name, remote)}$sigil';
  }

  @override
  int get hashCode => Object.hash(name, remote, synced, conflicted);

  @override
  bool operator ==(Object other) =>
      other is GraphRef &&
      other.name == name &&
      other.remote == remote &&
      other.synced == synced &&
      other.conflicted == conflicted;

  @override
  String toString() => 'GraphRef($display)';
}

/// A commit's content (Story 10.3), loaded lazily (10.11): null until it is.
@immutable
class GraphCommitContent {
  /// The content of one commit.
  const GraphCommitContent({
    required this.subject,
    this.description = '',
    this.authorName = '',
    this.authorEmail = '',
    this.empty = false,
    this.conflict = false,
    this.timestampMs,
  });

  /// The description's first line, `''` when the description is empty (jj's `description.first_line()`).
  final String subject;

  /// The full description (jj's `description`), `''` when it is empty; the peek shows it below [subject].
  final String description;

  /// The author's name.
  final String authorName;

  /// The author's email.
  final String authorEmail;

  /// Whether the change is empty (jj's `empty()`).
  final bool empty;

  /// Whether the commit has a conflict (jj's `conflict()`).
  final bool conflict;

  /// The committer timestamp in epoch ms, when the content carries one: the card's date when the layout has none
  /// (Story 10.11).
  final int? timestampMs;
}

var _nextLayoutVersion = 0;

/// The next [GraphLayout.version]: one counter for every implementation, so versions stay unique across them.
int nextGraphLayoutVersion() => _nextLayoutVersion++;

/// A CSR index over a layout's edges (Story 10.12, shared by every implementation): the edges whose child is a node
/// (`parentStart[i] ..< parentStart[i + 1]`, edges ordered by child) and the edges whose parent is a node
/// (`childEdges[childStart[i] ..< childStart[i + 1]]`).
@immutable
class GraphEdgeIndex {
  const GraphEdgeIndex._(this.parentStart, this.childStart, this.childEdges);

  /// Indexes [edgeChildren] / [edgeParents] (one entry per edge, ordered by child ascending) over [n] nodes. A dangling
  /// end is left out of the index, so the invariant checker can report it instead of a RangeError.
  factory GraphEdgeIndex.build(List<int> edgeChildren, List<int> edgeParents, int n) {
    final int e = edgeChildren.length;
    bool valid(int node) => node >= 0 && node < n;
    final parentStart = Int32List(n + 1);
    final childStart = Int32List(n + 1);
    for (var k = 0; k < e; k++) {
      assert(k == 0 || edgeChildren[k - 1] <= edgeChildren[k], 'edges must be ordered by child');
      if (valid(edgeChildren[k])) {
        parentStart[edgeChildren[k] + 1]++;
      }
      if (valid(edgeParents[k])) {
        childStart[edgeParents[k] + 1]++;
      }
    }
    for (var i = 0; i < n; i++) {
      parentStart[i + 1] += parentStart[i];
      childStart[i + 1] += childStart[i];
    }
    final childEdges = Int32List(childStart[n]);
    final fill = Int32List.fromList(childStart.sublist(0, n));
    for (var k = 0; k < e; k++) {
      if (valid(edgeParents[k])) {
        childEdges[fill[edgeParents[k]]++] = k;
      }
    }
    return GraphEdgeIndex._(parentStart, childStart, childEdges);
  }

  /// n + 1 offsets into the edges, by child.
  final Int32List parentStart;

  /// n + 1 offsets into [childEdges], by parent.
  final Int32List childStart;

  /// The edges grouped by parent.
  final Int32List childEdges;

  /// The edges whose child is [node].
  ({int start, int end}) parentEdges(int node) => (start: parentStart[node], end: parentStart[node + 1]);

  /// The [childEdges] slots of the edges whose parent is [node].
  ({int start, int end}) childEdgeRange(int node) => (start: childStart[node], end: childStart[node + 1]);
}

/// A stack node's key (Story 10.17): `stack:` and its run's oldest member key, never a jj id.
String graphStackKey(String oldestMemberKey) => 'stack:$oldestMemberKey';

/// The member of [run] a stack toggle keeps in place (Story 10.17): the oldest in compact (where the stack sits at its
/// oldest member's row), the newest in free (where it keeps its newest member's time).
String graphStackAnchorKey(GraphLayout layout, int run) {
  final List<int> members = layout.runMembersOf(run);
  return layout.keyOf(layout.mode == GraphMode.compact ? members.first : members.last);
}

/// The view's options (Story 10.1 item 2); every field is a knob of the catalogue's Graph folder.
@immutable
class GraphViewOptions {
  /// Creates options; the defaults are the design's.
  const GraphViewOptions({
    this.layout = GraphMode.free,
    this.detailedCards = true,
    this.cardWidth = 240,
  });

  /// The layout mode.
  final GraphMode layout;

  /// Detailed (62 px) or compact (40 px) cards.
  final bool detailedCards;

  /// The card width, 160–400 (`GraphMetrics` clamps it).
  final double cardWidth;

  @override
  int get hashCode => Object.hash(layout, detailedCards, cardWidth);

  /// These options with the given fields replaced.
  GraphViewOptions copyWith({GraphMode? layout, bool? detailedCards, double? cardWidth}) => GraphViewOptions(
    layout: layout ?? this.layout,
    detailedCards: detailedCards ?? this.detailedCards,
    cardWidth: cardWidth ?? this.cardWidth,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GraphViewOptions &&
          other.layout == layout &&
          other.detailedCards == detailedCards &&
          other.cardWidth == cardWidth;
}
