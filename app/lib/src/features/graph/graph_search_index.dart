// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import 'graph_actions.dart';
import 'graph_change_id.dart';
import 'graph_content.dart';
import 'graph_layout.dart';
import 'graph_shown_view.dart';

// The graph search's candidates and its suggestions (Story 10.21 item 4; DS design/graph-search.jsx:94-172): the
// index gathers what is in memory — the shown topology, the content cache, the bookmarks and tags, @'s paths and the
// changes `findChanges` found beyond the view — and [suggestGraphSearch] scores and groups the rows as the design does.

/// What the suggestions search (Story 10.21 item 4).
@immutable
class GraphSearchIndex {
  /// An index.
  const GraphSearchIndex({
    this.changes = const <GraphSearchChange>[],
    this.bookmarks = const <GraphSearchRef>[],
    this.tags = const <GraphSearchRef>[],
    this.authors = const <String, String>{},
    this.paths = const <String>[],
    this.userEmail,
  });

  /// The index of [layout] (its non-stack, non-root nodes, their content from [content]), [bookmarks] and [tags]
  /// (each row with a target, once per `name` or `name@remote`; no row of the remote `git`, and no synced remote row —
  /// tracked and where the local ref is — as plain `jj bookmark list` leaves those out), [paths] (@'s files) and the
  /// [found] changes beyond the view.
  factory GraphSearchIndex.build({
    GraphLayout? layout,
    GraphContent? content,
    List<Bookmark> bookmarks = const <Bookmark>[],
    List<Tag> tags = const <Tag>[],
    List<String> paths = const <String>[],
    List<GraphSearchChange> found = const <GraphSearchChange>[],
    String? userEmail,
  }) {
    final Map<String, GraphSearchChange> changes = _shownChanges(layout, content);
    _mergeFound(changes, found);
    final cards = _RefCards(layout);
    return GraphSearchIndex(
      changes: changes.values.toList(),
      bookmarks: _bookmarkRefs(bookmarks, tags, cards),
      tags: _tagRefs(tags, cards),
      authors: _authors(changes.values),
      paths: paths,
      userEmail: userEmail,
    );
  }

  /// [layout]'s non-stack, non-root nodes by key, their content from [content].
  static Map<String, GraphSearchChange> _shownChanges(GraphLayout? layout, GraphContent? content) {
    final changes = <String, GraphSearchChange>{};
    if (layout != null) {
      for (var node = 0; node < layout.nodeCount; node++) {
        if (layout.isStackNode(node) || node == layout.rootIndex) {
          continue;
        }
        final GraphCommitContent? c = content?.of(layout, node) ?? layout.contentOf(node);
        final String key = layout.keyOf(node);
        changes[key] = GraphSearchChange(
          key: key,
          commitId: layout.commitIdOf(node),
          commitPrefixLength: layout.commitIdPrefixLengthOf(node),
          changeId: graphChangeId(layout, node),
          subject: c?.subject,
          authorName: c?.authorName ?? '',
          authorEmail: c?.authorEmail ?? '',
          workingCopy: node == layout.workingCopyIndex,
          timestampMs: layout.timestampOf(node) ?? c?.timestampMs,
        );
      }
    }
    return changes;
  }

  /// Adds the [found] changes into the caller's [changes] map, in place; a shown one keeps its row and takes the found
  /// one's matches.
  static void _mergeFound(Map<String, GraphSearchChange> changes, List<GraphSearchChange> found) {
    for (final change in found) {
      final GraphSearchChange? shown = changes[change.key];
      changes[change.key] = shown == null
          ? change
          : GraphSearchChange(
              key: shown.key,
              commitId: shown.commitId,
              commitPrefixLength: shown.commitPrefixLength,
              changeId: shown.changeId,
              subject: shown.subject ?? change.subject,
              authorName: shown.authorName,
              authorEmail: shown.authorEmail,
              workingCopy: shown.workingCopy,
              timestampMs: shown.timestampMs,
              symbolMatch: change.symbolMatch,
              bodyMatch: change.bodyMatch,
            );
    }
  }

  /// The authors of [changes]: name → the email of its first change.
  static Map<String, String> _authors(Iterable<GraphSearchChange> changes) {
    final authors = <String, String>{};
    for (final change in changes) {
      if (change.authorName.isNotEmpty) {
        authors.putIfAbsent(change.authorName, () => change.authorEmail);
      }
    }
    return authors;
  }

  /// The rows of [bookmarks], each with the tag of [tags] that shares its name.
  static List<GraphSearchRef> _bookmarkRefs(List<Bookmark> bookmarks, List<Tag> tags, _RefCards cards) =>
      _refs(<GraphSearchRef?>[
        for (final Bookmark b in bookmarks)
          if (b.shownTarget case final ZsChangeId target)
            switch (b.kind) {
              RemoteBookmark(:final String remoteName, :final bool tracked) =>
                remoteName == _gitRemote || b.synced
                    ? null
                    : GraphSearchRef(
                        b.name,
                        cards.key(target, b.targetCommitId),
                        changeId: target,
                        remote: remoteName,
                        tracked: tracked,
                        tagTwin: cards.tagTwin(tags, b.name, remoteName),
                      ),
              LocalBookmark() => GraphSearchRef(
                b.name,
                cards.key(target, b.targetCommitId),
                changeId: target,
                tagTwin: cards.tagTwin(tags, b.name, null),
              ),
            },
      ]);

  /// The rows of [tags].
  static List<GraphSearchRef> _tagRefs(List<Tag> tags, _RefCards cards) => _refs(<GraphSearchRef?>[
    for (final Tag t in tags)
      if (t.shownTarget case final ZsChangeId target)
        switch (t.kind) {
          RemoteTag(:final String remoteName, :final bool tracked) =>
            remoteName == _gitRemote || t.synced
                ? null
                : GraphSearchRef(
                    t.name,
                    cards.key(target, t.targetCommitId),
                    changeId: target,
                    remote: remoteName,
                    tracked: tracked,
                  ),
          LocalTag() => GraphSearchRef(t.name, cards.key(target, t.targetCommitId), changeId: target),
        },
  ]);

  /// [refs] without the left-out ones (null), each `display` once.
  static List<GraphSearchRef> _refs(List<GraphSearchRef?> refs) {
    final shown = <String>{};
    return <GraphSearchRef>[
      for (final GraphSearchRef? r in refs)
        if (r != null && shown.add(r.display)) r,
    ];
  }

  /// The changes.
  final List<GraphSearchChange> changes;

  /// The bookmarks.
  final List<GraphSearchRef> bookmarks;

  /// The tags (Story 10.47).
  final List<GraphSearchRef> tags;

  /// The authors: name → email.
  final Map<String, String> authors;

  /// @'s paths.
  final List<String> paths;

  /// `user.email`.
  final String? userEmail;

  /// The change carrying [key], or null.
  GraphSearchChange? change(String key) => changes.where((c) => c.key == key).firstOrNull;
}

/// One change a go-to can reach.
@immutable
class GraphSearchChange {
  /// A change.
  const GraphSearchChange({
    required this.key,
    required this.commitId,
    required this.changeId,
    this.commitPrefixLength = 0,
    this.subject,
    this.authorName = '',
    this.authorEmail = '',
    this.inView = true,
    this.workingCopy = false,
    this.timestampMs,
    this.symbolMatch = false,
    this.bodyMatch = false,
  });

  /// The node key: the change id, or the commit id of a hidden or divergent commit.
  final String key;

  /// The full commit id.
  final String commitId;

  /// The unique prefix length of [commitId]; 0 is unknown.
  final int commitPrefixLength;

  /// The change id, as its row shows it.
  final ZsChangeId changeId;

  /// The description's first line; null while its content is not loaded.
  final String? subject;

  /// The author's name.
  final String authorName;

  /// The author's email.
  final String authorEmail;

  /// Whether the shown layout has it.
  final bool inView;

  /// Whether it is @.
  final bool workingCopy;

  /// The committer timestamp, when known.
  final int? timestampMs;

  /// `findChanges` resolved the input as a revset symbol to it.
  final bool symbolMatch;

  /// `findChanges` found it by its description (subject or body).
  final bool bodyMatch;
}

/// jj's mirror of the colocated Git refs (`default_ignored_remote_name`, `../jj` cli/src/cli_util.rs): not a remote, so
/// its rows are left out, as the Bookmarks view leaves them out.
const _gitRemote = 'git'; // l10n-ignore: jj's remote name

/// The cards of [layout] that refs sit on.
class _RefCards {
  const _RefCards(this.layout);

  final GraphLayout? layout;

  /// [graphGoToKey] in [layout].
  String key(ZsChangeId changeId, String? commitId) => graphGoToKey(layout, changeId, commitId);

  /// The tag of [tags] named [name] on [remote] (null: a local tag), as the Bookmarks view finds it; null without one,
  /// or when it has no target or a conflicted one (jj refuses a conflicted tag as a revision, v0.48.0
  /// `lib/src/revset.rs` `to_resolved_ref`).
  GraphSearchTagTwin? tagTwin(List<Tag> tags, String name, String? remote) {
    for (final tag in tags) {
      final String? tagRemote = switch (tag.kind) {
        RemoteTag(:final String remoteName) => remoteName,
        LocalTag() => null,
      };
      if (tag.name != name || tagRemote != remote) {
        continue;
      }
      final ZsChangeId? changeId = tag.shownTarget;
      return changeId == null || tag.conflicted ? null : (key: key(changeId, tag.targetCommitId), changeId: changeId);
    }
    return null;
  }
}

/// The tag that shares a bookmark's name, which jj reads the name as: the layout `key` of the tag's commit and its
/// change id.
typedef GraphSearchTagTwin = ({String key, ZsChangeId changeId});

/// A bookmark or tag the search can go to: its bare [name], its target's [key] and [changeId], its
/// [remote] (null for the local ref), whether a remote ref is [tracked] and, for a bookmark, its [tagTwin].
@immutable
class GraphSearchRef {
  /// A ref.
  const GraphSearchRef(this.name, this.key, {this.changeId, this.remote, this.tracked = true, this.tagTwin});

  /// The ref's name, without the remote.
  final String name;

  /// The key a go-to of it selects ([graphGoToKey]).
  final String key;

  /// Its target's change id, as its row shows it; null shows [key].
  final ZsChangeId? changeId;

  /// The remote, or null for the local ref.
  final String? remote;

  /// Whether a remote ref is tracked; true for a local one.
  final bool tracked;

  /// The tag of a bookmark's name and remote, where `jj new <name>` starts; null without one, for a conflicted one and
  /// for a tag ref.
  final GraphSearchTagTwin? tagTwin;

  /// How the search shows it: `name`, or `name@remote`.
  String get display => shownRefName(name, remote);

  @override
  int get hashCode => Object.hash(name, key, changeId, remote, tracked, tagTwin);

  @override
  bool operator ==(Object other) =>
      other is GraphSearchRef &&
      other.name == name &&
      other.key == key &&
      other.changeId == changeId &&
      other.remote == remote &&
      other.tracked == tracked &&
      other.tagTwin == tagTwin;

  @override
  String toString() =>
      'GraphSearchRef($display → $key${tracked ? '' : ', untracked'}${tagTwin == null ? '' : ', tag $tagTwin'})';
}

/// How a change row matched.
enum GraphChangeMatch {
  /// Its change id starts with the input.
  id,

  /// Its commit id starts with the input.
  hash,

  /// Its subject contains the input.
  subject,

  /// `findChanges` found it by its description.
  body,

  /// `findChanges` resolved the input to it as a revset symbol.
  symbol,

  /// A Recent go-to.
  recent,
}

/// What a filter row says.
enum GraphFilterRowKind {
  /// An author by name ("you" when the filter is `mine()`).
  author,

  /// "Authors containing …".
  contains,

  /// A file.
  path,

  /// A folder.
  dir,

  /// A glob.
  glob,

  /// "Descriptions containing …".
  description,

  /// A Recent filter.
  recent,
}

/// One suggestion row.
@immutable
sealed class GraphSearchRow {
  const GraphSearchRow({required this.score});

  /// Orders rows and, in Any, the groups.
  final double score;
}

/// A go-to of [change].
final class GraphChangeRow extends GraphSearchRow {
  /// A change row.
  const GraphChangeRow(this.change, this.how, {required super.score, this.match});

  /// The change.
  final GraphSearchChange change;

  /// How it matched.
  final GraphChangeMatch how;

  /// The input's range in the subject (subject matches).
  final (int, int)? match;
}

/// A go-to of the bookmark (or [tag]) [name], on [key].
final class GraphBookmarkRow extends GraphSearchRow {
  /// A bookmark or tag row.
  const GraphBookmarkRow(
    this.name,
    this.key, {
    required super.score,
    this.ref,
    this.tag = false,
    this.change,
    this.match,
  });

  /// The ref's name as shown: `name` or `name@remote`.
  final String name;

  /// Its target's key.
  final String key;

  /// The ref; null for a Recent entry whose ref is gone.
  final GraphSearchRef? ref;

  /// Whether the ref is a tag (Story 10.47).
  final bool tag;

  /// The target, when the index has it.
  final GraphSearchChange? change;

  /// The input's range in [name].
  final (int, int)? match;

  /// The target's change id; the bare [key] for a Recent entry whose ref and change are gone.
  ZsChangeId get changeId => ref?.changeId ?? change?.changeId ?? ZsChangeId(key);

  /// `jj new <name>` (or `<name>@<remote>`): jj resolves the symbol, as the CLI does; null without a [ref].
  GraphNew? get newAction => switch (ref) {
    final GraphSearchRef ref => GraphNew(
      revsets: <String>[
        switch (ref.remote) {
          final String remote => remoteBookmarkSymbol(ref.name, remote),
          null => jjRevsetSymbol(ref.name),
        },
      ],
      // jj reads a name a tag shares as the tag.
      revsetTarget: ref.tagTwin?.key ?? key,
    ),
    null => null,
  };

  /// `jj bookmark|tag track <name>@<remote>` for an untracked remote ref; null otherwise.
  GraphAction? get trackAction => switch (ref) {
    GraphSearchRef(:final String name, :final String remote, tracked: false) =>
      tag ? GraphTagTrack(name, remote) : GraphBookmarkTrack(name, remote),
    _ => null,
  };
}

/// A filter.
final class GraphFilterRow extends GraphSearchRow {
  /// A filter row.
  const GraphFilterRow(this.filter, this.kind, this.text, {required super.score, this.match, this.split = 0});

  /// The filter Enter applies.
  final GraphFilter filter;

  /// What the row says.
  final GraphFilterRowKind kind;

  /// The row's text: a name, a path, the typed value.
  final String text;

  /// The input's range in [text].
  final (int, int)? match;

  /// The text before [split] is dimmed (a path's folders).
  final int split;
}

/// "N more in `scope`": narrows the search to [scope].
final class GraphMoreRow extends GraphSearchRow {
  /// A more row.
  const GraphMoreRow(this.scope, this.count) : super(score: 0);

  /// The scope it narrows to.
  final GraphSearchScope scope;

  /// How many more rows.
  final int count;
}

/// jj's refusal of the input as a revset symbol (an ambiguous prefix), verbatim; Enter does nothing.
final class GraphRefusalRow extends GraphSearchRow {
  /// A refusal.
  const GraphRefusalRow(this.message) : super(score: 200);

  /// jj's message.
  final String message;
}

/// One group of suggestions; [scope] names its label.
@immutable
class GraphSearchGroup {
  /// A group.
  const GraphSearchGroup(this.scope, this.rows, {this.labelled = true});

  /// The scope its rows belong to.
  final GraphSearchScope scope;

  /// The rows.
  final List<GraphSearchRow> rows;

  /// Whether it shows its label.
  final bool labelled;
}

/// The suggestions for one input: [groups], and whether they were [fallback] matches found in any scope.
@immutable
class GraphSuggestions {
  /// Suggestions.
  const GraphSuggestions(this.groups, {this.fallback = false});

  /// The groups.
  final List<GraphSearchGroup> groups;

  /// No match in the scope: these are Any's.
  final bool fallback;

  /// The rows, in order.
  List<GraphSearchRow> get rows => <GraphSearchRow>[for (final GraphSearchGroup g in groups) ...g.rows];
}

/// Any's per-scope limits (SR:157).
const graphSearchAnyLimits = <GraphSearchScope, int>{
  GraphSearchScope.change: 3,
  GraphSearchScope.bookmark: 2,
  GraphSearchScope.tag: 2,
  GraphSearchScope.author: 2,
  GraphSearchScope.file: 3,
  GraphSearchScope.description: 1,
};

/// A single scope's limit (SR:170).
const graphSearchScopeLimit = 8;

/// Description's changes (SR:166-168).
const graphSearchDescriptionChanges = 6;

/// The suggestions for [raw] in [scope] (SR:110-172); with no match in a single scope, Any's, as `GraphSuggestions.fallback`.
GraphSuggestions suggestGraphSearch(GraphSearchIndex index, GraphSearchScope scope, String raw, {String? refusal}) {
  final GraphSuggestions own = _compose(_suggest(index, scope, raw, refusal), scope);
  if (own.groups.isEmpty && scope != GraphSearchScope.any) {
    final GraphSuggestions any = _compose(_suggest(index, GraphSearchScope.any, raw, refusal), GraphSearchScope.any);
    // Any always offers "Descriptions containing …": with nothing else found the scope shows the empty text instead.
    final bool found = any.groups.any((g) => g.scope != GraphSearchScope.description);
    return found ? GraphSuggestions(any.groups, fallback: true) : const GraphSuggestions(<GraphSearchGroup>[]);
  }
  return own;
}

(int, int)? _at(String text, String q, [int from = 0]) {
  final int i = text.toLowerCase().indexOf(q, from);
  return i < 0 ? null : (i, i + q.length);
}

bool _wordAt(String s, int i) => i == 0 || RegExp('[^a-z0-9]', caseSensitive: false).hasMatch(s[i - 1]);

Map<GraphSearchScope, List<GraphSearchRow>> _suggest(
  GraphSearchIndex ix,
  GraphSearchScope scope,
  String raw,
  String? refusal,
) {
  final String v = raw.trim();
  final String q = v.toLowerCase();
  final g = <GraphSearchScope, List<GraphSearchRow>>{
    for (final GraphSearchScope s in graphSearchAnyLimits.keys) s: <GraphSearchRow>[],
  };
  if (q.isEmpty) {
    return g;
  }
  if (_wants(scope, GraphSearchScope.change) || scope == GraphSearchScope.description) {
    _addChangeRows(g[GraphSearchScope.change]!, ix, scope, q, refusal);
  }
  if (_wants(scope, GraphSearchScope.bookmark)) {
    _addRefRows(g[GraphSearchScope.bookmark]!, ix, ix.bookmarks, q, tag: false);
  }
  if (_wants(scope, GraphSearchScope.tag)) {
    _addRefRows(g[GraphSearchScope.tag]!, ix, ix.tags, q, tag: true);
  }
  if (_wants(scope, GraphSearchScope.author)) {
    _addAuthorRows(g[GraphSearchScope.author]!, ix, scope, v, q);
  }
  if (_wants(scope, GraphSearchScope.file)) {
    _addFileRows(g[GraphSearchScope.file]!, ix.paths, v, q);
  }
  if (_wants(scope, GraphSearchScope.description)) {
    g[GraphSearchScope.description]!.add(
      GraphFilterRow(GraphFilter.description(v), GraphFilterRowKind.description, v, score: 24),
    );
  }
  return g;
}

/// Whether a search in [scope] looks for the rows of [s].
bool _wants(GraphSearchScope scope, GraphSearchScope s) => scope == GraphSearchScope.any || scope == s;

/// Adds the change rows matching [q] to [rows]: jj's [refusal] first (not in Description), then the best first.
void _addChangeRows(
  List<GraphSearchRow> rows,
  GraphSearchIndex ix,
  GraphSearchScope scope,
  String q,
  String? refusal,
) {
  if (refusal != null && scope != GraphSearchScope.description) {
    rows.add(GraphRefusalRow(refusal));
  }
  final bool boost = RegExp(r'^[k-z]{3,}$').hasMatch(q) || RegExp(r'^[0-9a-f]{4,}$').hasMatch(q);
  for (final GraphSearchChange c in ix.changes) {
    if (_changeRow(c, q, boost: boost) case final GraphChangeRow row) {
      rows.add(row);
    }
  }
  rows.sort(_byScoreThenNewer);
}

/// [c]'s row when it matches [q], else null; [boost] raises it when the input looks like an id or a hash.
GraphChangeRow? _changeRow(GraphSearchChange c, String q, {required bool boost}) {
  (int, int)? r;
  final GraphChangeMatch how;
  final double score;
  final String subject = c.subject ?? '';
  if (c.changeId.id.startsWith(q)) {
    (how, score) = (GraphChangeMatch.id, 100);
  } else if (q.length >= 3 && c.commitId.startsWith(q)) {
    (how, score) = (GraphChangeMatch.hash, 96);
  } else if ((r = _at(subject, q)) != null) {
    (how, score) = (GraphChangeMatch.subject, _wordAt(subject, r!.$1) ? 58 : 46);
  } else if (c.symbolMatch) {
    (how, score) = (GraphChangeMatch.symbol, 90);
  } else if (c.bodyMatch) {
    (how, score) = (GraphChangeMatch.body, 36);
  } else {
    return null;
  }
  return GraphChangeRow(c, how, match: r, score: score + (boost ? 20 : 0));
}

/// The higher score first; between two change rows of one score, the newer change.
int _byScoreThenNewer(GraphSearchRow a, GraphSearchRow b) {
  final int byScore = b.score.compareTo(a.score);
  if (byScore != 0 || a is! GraphChangeRow || b is! GraphChangeRow) {
    return byScore;
  }
  return (b.change.timestampMs ?? 0).compareTo(a.change.timestampMs ?? 0);
}

/// Adds the rows of the [refs] (bookmarks, or [tag]s) matching [q] to [rows], the best and shortest first.
void _addRefRows(
  List<GraphSearchRow> rows,
  GraphSearchIndex ix,
  List<GraphSearchRef> refs,
  String q, {
  required bool tag,
}) {
  for (final ref in refs) {
    final String name = ref.display;
    final (int, int)? r = _at(name, q);
    if (r != null) {
      final double score = r.$1 == 0 ? 86 : (_wordAt(name, r.$1) ? 74 : 60);
      rows.add(
        GraphBookmarkRow(name, ref.key, ref: ref, tag: tag, change: ix.change(ref.key), match: r, score: score),
      );
    }
  }
  rows.sort((a, b) {
    final int byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : (a as GraphBookmarkRow).name.length.compareTo((b as GraphBookmarkRow).name.length);
  });
}

/// Adds the authors matching [q] to [rows], the best first; in Author, "Authors containing [v]" unless one matched.
void _addAuthorRows(List<GraphSearchRow> rows, GraphSearchIndex ix, GraphSearchScope scope, String v, String q) {
  final String? me = ix.userEmail?.toLowerCase();
  ix.authors.forEach((name, email) {
    final (int, int)? r = _at(name, q);
    if (r != null) {
      final bool mine = me != null && email.toLowerCase() == me;
      rows.add(
        GraphFilterRow(
          mine ? GraphFilter.mine(email) : GraphFilter.author(name),
          GraphFilterRowKind.author,
          name,
          match: r,
          score: _wordAt(name, r.$1) ? 84 : 62,
        ),
      );
    }
  });
  rows.sort((a, b) => b.score.compareTo(a.score));
  if (scope == GraphSearchScope.author && rows.length != 1) {
    rows.add(
      GraphFilterRow(
        GraphFilter.author(v, pattern: RevsetTextPattern.substring, ci: true),
        GraphFilterRowKind.contains,
        v,
        score: 10,
      ),
    );
  }
}

/// Adds the file rows for [q] to [rows]: a glob row for a glob, else @'s folders and [paths] matching it, the best
/// first.
void _addFileRows(List<GraphSearchRow> rows, List<String> paths, String v, String q) {
  if (RegExp('[*?]').hasMatch(q)) {
    rows.add(
      GraphFilterRow(GraphFilter.files(v, pattern: RevsetPathPattern.glob), GraphFilterRowKind.glob, v, score: 90),
    );
    return;
  }
  final bool pathLike = RegExp(r'[/*?]|\.\w+$').hasMatch(q);
  for (final String d in _folders(paths)) {
    if (_fileRow(d, q, dir: true, pathLike: pathLike) case final GraphFilterRow row) {
      rows.add(row);
    }
  }
  for (final p in paths) {
    if (_fileRow(p, q, dir: false, pathLike: pathLike) case final GraphFilterRow row) {
      rows.add(row);
    }
  }
  rows.sort((a, b) => b.score.compareTo(a.score));
}

/// The folders of [paths], each with its trailing `/`, in the order they first appear.
Set<String> _folders(List<String> paths) {
  final dirs = <String>{};
  for (final path in paths) {
    final List<String> seg = path.split('/');
    for (var i = 1; i < seg.length; i++) {
      dirs.add('${seg.sublist(0, i).join('/')}/');
    }
  }
  return dirs;
}

/// The row of the file or folder ([dir]) [p] when it matches [q], else null; [pathLike] raises it when the input
/// looks like a path.
GraphFilterRow? _fileRow(String p, String q, {required bool dir, required bool pathLike}) {
  final int base = (p.endsWith('/') ? p.substring(0, p.length - 1) : p).lastIndexOf('/') + 1;
  final (int, int)? r = _at(p, q, base) ?? _at(p, q);
  if (r == null) {
    return null;
  }
  double score = r.$1 >= base ? (r.$1 == base ? 82 : 64) : (_wordAt(p, r.$1) ? 60 : 48);
  if (dir && r.$1 >= base) {
    score += 4;
  }
  return GraphFilterRow(
    GraphFilter.files(p, pattern: dir ? RevsetPathPattern.prefix : RevsetPathPattern.file),
    dir ? GraphFilterRowKind.dir : GraphFilterRowKind.path,
    p,
    match: r,
    split: base,
    score: score + (pathLike ? 20 : 0) - p.length / 400,
  );
}

GraphSuggestions _compose(Map<GraphSearchScope, List<GraphSearchRow>> g, GraphSearchScope scope) {
  if (scope == GraphSearchScope.any) {
    return _composeAny(g);
  }
  if (scope == GraphSearchScope.description) {
    return _composeDescription(g);
  }
  final List<GraphSearchRow> rows = g[scope]!.take(graphSearchScopeLimit).toList();
  return GraphSuggestions(<GraphSearchGroup>[
    if (rows.isNotEmpty) GraphSearchGroup(scope, rows, labelled: false),
  ]);
}

/// Any's groups: each scope's first rows and a more row, the group with the best first row first.
GraphSuggestions _composeAny(Map<GraphSearchScope, List<GraphSearchRow>> g) {
  final groups = <GraphSearchGroup>[
    for (final MapEntry(key: GraphSearchScope s, value: int limit) in graphSearchAnyLimits.entries)
      if (g[s]! case final List<GraphSearchRow> rows when rows.isNotEmpty)
        GraphSearchGroup(s, <GraphSearchRow>[
          ...rows.take(limit),
          if (rows.length > limit) GraphMoreRow(s, rows.length - limit),
        ]),
  ];
  // Dart's sort is not stable: keep the scope order between equal first scores.
  final order = <GraphSearchGroup, int>{for (var i = 0; i < groups.length; i++) groups[i]: i};
  groups.sort((a, b) {
    final int byScore = b.rows.first.score.compareTo(a.rows.first.score);
    return byScore != 0 ? byScore : order[a]!.compareTo(order[b]!);
  });
  return GraphSuggestions(groups);
}

/// Description's groups: "Descriptions containing …", then the changes whose subject or body matched.
GraphSuggestions _composeDescription(Map<GraphSearchScope, List<GraphSearchRow>> g) {
  final List<GraphSearchRow> changes = g[GraphSearchScope.change]!
      .where((r) => r is GraphChangeRow && (r.how == GraphChangeMatch.subject || r.how == GraphChangeMatch.body))
      .take(graphSearchDescriptionChanges)
      .toList();
  return GraphSuggestions(<GraphSearchGroup>[
    if (g[GraphSearchScope.description]!.isNotEmpty)
      GraphSearchGroup(GraphSearchScope.description, g[GraphSearchScope.description]!, labelled: false),
    if (changes.isNotEmpty) GraphSearchGroup(GraphSearchScope.change, changes),
  ]);
}
