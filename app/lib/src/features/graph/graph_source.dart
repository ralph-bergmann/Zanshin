// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../projects/project_repos.dart';
import '../projects/projects_environment.dart';
import 'backend_graph_layout.dart';
import 'graph_actions.dart';
import 'graph_content.dart' show GraphContentFetch;
import 'graph_layout.dart';

final _log = Logger('zanshin.graph');

/// What the graph reads (Story 10.5 item 1). A failed call throws [ZanshinFfiException].
abstract interface class GraphSource {
  /// The repository's watcher events.
  Stream<RepoEvent> get events;

  /// Lays out [request].
  Future<GraphLoad> layout(GraphRequest request);

  /// The content of [commitIds], read at [operationId] (the layout's, pinning the page; Story 10.11), keyed by commit
  /// id. An id the source cannot read is left out.
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds);

  /// The effective `jj log` defaults.
  Future<LogDefaults> logDefaults();

  /// `jj workspace update-stale` (Story 9.23).
  Future<StaleRecovery> updateStale();

  /// `jj show <commitId>` (Story 9.6): a gap's real parents (Story 10.19).
  Future<ShowEntry> show(String commitId);

  /// `RepoHandle.findChanges`: at most [limit] commits [expression] denotes at [since], as they are at [operationId];
  /// what a toast names after its verb.
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  });
}

/// Answers a layout [request] with its layout; tests and the catalogue pass one in place of the worker.
typedef GraphLayoutReply = GraphLayout Function(GraphRequest request);

/// One layout request (Story 10.5 item 2): the revset and the view's mode, plus the jj parameters passed through
/// explicitly (FR-JJ-17) — `prioritize` and `shortPrefixes` pre-filled from `logDefaults()`, `anchors` from
/// zanshin_core's [defaultGraphAnchors] — and the stack state (10.17). It carries no card size and no "now".
@immutable
class GraphRequest {
  /// A request for [revset].
  const GraphRequest({
    required this.revset,
    required this.prioritize,
    required this.shortPrefixes,
    required this.anchors,
    required this.utcOffsetMin,
    this.mode = GraphMode.free,
    this.stacks = false,
    this.expandedKeys = const <String>{},
    this.collapsedKeys = const <String>{},
    this.keepOpenKeys = const <String>{},
  });

  /// The revset shown.
  final String revset;

  /// The layout mode.
  final GraphMode mode;

  /// `revsets.log-graph-prioritize`.
  final String prioritize;

  /// `revsets.short-prefixes`.
  final String shortPrefixes;

  /// The priority anchors.
  final List<String> anchors;

  /// The fixed UTC offset, in minutes, the day buckets are cut at.
  final int utcOffsetMin;

  /// Whether linear runs group into stacks (10.17).
  final bool stacks;

  /// The stacks the user expanded.
  final Set<String> expandedKeys;

  /// The stacks the user collapsed.
  final Set<String> collapsedKeys;

  /// The keys whose stack stays open: the selection and a pending reveal target.
  final Set<String> keepOpenKeys;

  @override
  int get hashCode => Object.hash(
    revset,
    mode,
    prioritize,
    shortPrefixes,
    Object.hashAll(anchors),
    utcOffsetMin,
    stacks,
    Object.hashAllUnordered(expandedKeys),
    Object.hashAllUnordered(collapsedKeys),
    Object.hashAllUnordered(keepOpenKeys),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GraphRequest &&
          other.revset == revset &&
          other.mode == mode &&
          other.prioritize == prioritize &&
          other.shortPrefixes == shortPrefixes &&
          listEquals(other.anchors, anchors) &&
          other.utcOffsetMin == utcOffsetMin &&
          other.stacks == stacks &&
          setEquals(other.expandedKeys, expandedKeys) &&
          setEquals(other.collapsedKeys, collapsedKeys) &&
          setEquals(other.keepOpenKeys, keepOpenKeys);

  @override
  String toString() => 'GraphRequest($revset, ${mode.name}, keepOpen: $keepOpenKeys)';
}

/// The user's stack toggles of one repository (Story 10.17): the runs expanded and collapsed, each by its oldest
/// member's key. A run neither names shows the engine's default.
@immutable
class GraphStackToggles {
  /// The toggles; empty by default.
  const GraphStackToggles({this.expanded = const <String>{}, this.collapsed = const <String>{}});

  /// The runs the user expanded.
  final Set<String> expanded;

  /// The runs the user collapsed.
  final Set<String> collapsed;

  @override
  int get hashCode => Object.hash(Object.hashAllUnordered(expanded), Object.hashAllUnordered(collapsed));

  @override
  bool operator ==(Object other) =>
      other is GraphStackToggles && setEquals(other.expanded, expanded) && setEquals(other.collapsed, collapsed);
}

/// Where one repository's [GraphStackToggles] persist (Story 10.17); it notifies when they change, by anyone (Story
/// 10.37: the cleanup and Settings' reset write them too).
abstract interface class GraphStackStore implements Listenable {
  /// The stored toggles, each set oldest first.
  GraphStackToggles load();

  /// Stores [toggles] (each set oldest first; the store may keep only the newest); a failed write keeps them for the
  /// session.
  void save(GraphStackToggles toggles);
}

/// What one layout call returned: the [layout], the call's [warnings] in the CLI's print order, and its pre-verb
/// snapshot report.
@immutable
class GraphLoad {
  /// A load of [layout].
  const GraphLoad(this.layout, {this.warnings = const <ZanshinWarning>[], this.precondition});

  /// The layout.
  final GraphLayout layout;

  /// The call's warnings.
  final List<ZanshinWarning> warnings;

  /// The call's snapshot report, when it ran one.
  final Precondition? precondition;
}

/// What the inspector reads (Story 10.8). A failed call throws [ZanshinFfiException].
abstract interface class GraphDetails {
  /// `jj show <commitId>`: the change's full metadata and its file changes (it snapshots first, as the CLI does).
  Future<ShowEntry> show(String commitId);

  /// The previews of the verbs on [changeId] (`RepoHandle.changeActions`): what each would do, or why it would refuse.
  Future<ChangeActions> changeActions(String changeId);

  /// `jj diff -r <commitId>` as data (Story 10.24): [paths] limits it to those prefixes (empty: every path), [summary]
  /// drops the hunks but keeps the counts and fingerprints, [whitespace] is `-b` / `-w` (Story 10.33). A commit id
  /// reaches a hidden or divergent commit too.
  Future<Diff> diff(
    String commitId, {
    List<String> paths = const [],
    bool summary = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  });

  /// The unchanged lines of [path] in `jj diff -r <commitId>` at [whitespace] whose left number − 1 lies in [start] to
  /// [end] (0-based, half-open), as the diff prints them as context (Story 10.43): what a gap row opens.
  Future<List<HunkLine>> diffLines(
    String commitId, {
    required String path,
    required int start,
    required int end,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  });

  /// What [squash] would ask its editor for (Story 9.15): the combined description, or null. Its paths arm only: a
  /// hunk selection never empties its source, so jj never combines (Story 10.27).
  Future<SquashPlan> squashPlan(GraphSquash squash);

  /// `diff.color-words.context` as `jj diff` in the workspace reads it ([readWorkspaceDiffContext]).
  Future<DiffContext> diffContext();

  /// `jj config set --user diff.color-words.context [lines]` ([writeDiffContext]); the config write reloads the diff.
  Future<void> setDiffContext(int lines);

  /// `jj config get split.legacy-bookmark-behavior` in the workspace: whether `jj split` moves the
  /// change's bookmarks to the rest (jj's default, true); null when the value is no boolean.
  Future<bool?> splitLegacyBookmarks();
}

/// [GraphDetails] over an open [ProjectRepo]'s handle, the config through [_environment] for the workspace at [root].
class RepoGraphDetails implements GraphDetails {
  /// The details of [_repo], open at [root].
  RepoGraphDetails(this._repo, this._environment, {required this.root});

  final ProjectRepo _repo;
  final ProjectsEnvironment _environment;

  /// The workspace's root folder.
  final String root;

  @override
  Future<DiffContext> diffContext() => readWorkspaceDiffContext(_environment, root);

  @override
  Future<void> setDiffContext(int lines) => writeDiffContext(_environment, lines);

  @override
  Future<bool?> splitLegacyBookmarks() async {
    final String? value = await _environment.configGet(
      'split.legacy-bookmark-behavior', // l10n-ignore: jj config key
      workspaceRoot: root,
    );
    final bool? legacy = switch (value) {
      'true' => true, // l10n-ignore: TOML boolean
      'false' => false, // l10n-ignore: TOML boolean
      _ => null,
    };
    if (legacy == null) {
      _log.warning('split.legacy-bookmark-behavior is no boolean');
    }
    return legacy;
  }

  @override
  Future<ShowEntry> show(String commitId) async => (await _repo.handle.show(revset: commitId)).single;

  @override
  Future<ChangeActions> changeActions(String changeId) => _repo.handle.changeActions(changeId);

  @override
  Future<Diff> diff(
    String commitId, {
    List<String> paths = const [],
    bool summary = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) => _repo.handle.diff(revision: commitId, paths: paths, summary: summary, whitespace: whitespace);

  @override
  Future<List<HunkLine>> diffLines(
    String commitId, {
    required String path,
    required int start,
    required int end,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) => _repo.handle.diffLines(revision: commitId, path: path, start: start, end: end, whitespace: whitespace);

  @override
  Future<SquashPlan> squashPlan(GraphSquash squash) => _repo.handle.squashPlan(
    revision: squash.revision,
    from: squash.from,
    into: squash.into,
    paths: squash.paths,
    exactPaths: true,
    message: squash.message,
    useDestinationMessage: squash.useDestinationMessage,
    keepEmptied: squash.keepEmptied,
  );
}

/// [GraphSource] over an open [ProjectRepo] (`ProjectSession.repo`, Story 10.12): the worker's layout
/// (`RepoHandle.graphLayout`, read as a [BackendGraphLayout]), the card content (`commitContents` at the layout's
/// operation), its handle's events, `logDefaults` and `workspaceUpdateStale`.
class RepoGraphSource implements GraphSource {
  /// The source of [_repo].
  RepoGraphSource(this._repo);

  final ProjectRepo _repo;

  // The operations the landed layouts' revsets brought in, by operation: content reads pass them along. Kept per
  // operation (never cleared), so a dropped later reply or another revset at that operation loses none.
  // shortcut: unbounded — one small set per operation in a session; bound it if sessions grow past that.
  final _extraOperationIds = <String, Set<String>>{};

  @override
  Stream<RepoEvent> get events => _repo.events;

  @override
  Future<GraphLoad> layout(GraphRequest request) async {
    final RepoHandle handle = _repo.handle;
    final ({GraphTopologyView topology, GraphGridView grid}) reply;
    try {
      reply = await handle.graphLayout(
        revset: request.revset,
        anchors: request.anchors,
        utcOffsetMin: request.utcOffsetMin,
        prioritize: request.prioritize,
        shortPrefixes: request.shortPrefixes,
        mode: switch (request.mode) {
          GraphMode.free => LayoutMode.free,
          GraphMode.compact => LayoutMode.compact,
        },
        stacks: request.stacks,
        expandedKeys: request.expandedKeys.toList(),
        collapsedKeys: request.collapsedKeys.toList(),
        keepOpenKeys: request.keepOpenKeys.toList(),
      );
    } on LayoutContractException catch (error) {
      // The caption shows only the code: the rule and its message go to the log.
      _log.severe('the layout engine refused the topology: $error');
      throw layoutContractFailure(error);
    }
    final GraphTopologyView topology = reply.topology;
    final layout = BackendGraphLayout(topology, reply.grid, utcOffsetMinutes: request.utcOffsetMin);
    _extraOperationIds.putIfAbsent(topology.operationId, () => <String>{}).addAll(topology.extraOperationIds);
    return GraphLoad(layout, warnings: topology.warnings, precondition: handle.lastPrecondition);
  }

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) async {
    if (operationId == null || commitIds.isEmpty) {
      return const <String, GraphCommitContent>{};
    }
    final WarnedList<CommitContent> page = await _repo.handle.commitContents(
      operationId: operationId,
      commitIds: commitIds,
      extraOperationIds: _extraOperationIds[operationId]?.toList() ?? const <String>[],
    );
    return <String, GraphCommitContent>{for (final CommitContent c in page) c.commitId: graphCommitContentOf(c)};
  }

  @override
  Future<LogDefaults> logDefaults() => _repo.handle.logDefaults();

  @override
  Future<StaleRecovery> updateStale() => _repo.handle.workspaceUpdateStale();

  @override
  Future<ShowEntry> show(String commitId) async => (await _repo.handle.show(revset: commitId)).single;

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  }) => _repo.handle.findChanges(operationId, expression, limit: limit, shortPrefixes: shortPrefixes, since: since);
}

/// A broken layout-input contract as the model's error caption shows it (`ffi.unknown`, Story 10.12): the engine
/// refused the topology, which only a backend bug produces, so Retry is all the user can do.
ZanshinFfiException layoutContractFailure(LayoutContractException error) =>
    ZanshinFfiException('ffi.unknown', '${error.rule}: ${error.message}');

/// A card's content from the worker's [content]: the subject is the description's first line (jj's
/// `description.first_line()`), an undecidable `empty` (a merge read outside its index) reads as not empty.
GraphCommitContent graphCommitContentOf(CommitContent content) {
  final String description = content.description;
  final int newline = description.indexOf('\n');
  // change-id-ignore: a description's first line
  final String line = newline < 0 ? description : description.substring(0, newline);
  return GraphCommitContent(
    // Rust's `lines()` drops a CRLF's `\r` too.
    subject: line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
    description: description,
    authorName: content.authorName,
    authorEmail: content.authorEmail,
    empty: content.empty ?? false,
    conflict: content.conflict,
    timestampMs: content.committerTimestampMillis,
  );
}

/// What the graph search reads (Story 10.21). Only counts, finds and content are pinned to the shown layout's
/// operation; `bookmarks()`, `tags()`, `files()` and `userEmail()` read the live repository. A failed call throws
/// [ZanshinFfiException].
abstract interface class GraphSearchSource {
  /// How many commits each of [expressions] denotes at [operationId], at most [cap] each (9.25).
  Future<RevsetCounts> revsetCounts(String operationId, List<String> expressions, {required int cap});

  /// At most [limit] commits [expression] denotes at [operationId] (9.25).
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
  });

  /// `jj bookmark list --all-remotes`: every row, untracked remote ones included (Story 10.47: they offer Track).
  Future<List<Bookmark>> bookmarks();

  /// `jj tag list --all-remotes` without the remote `git` (Story 10.47).
  Future<List<Tag>> tags();

  /// The paths of @'s tree (`jj file list`), as the CLI's `jj log` path completion reads them.
  Future<List<String>> files();

  /// `user.email`, or null when it is unset.
  Future<String?> userEmail();

  /// The content of [commitIds] at [operationId], keyed by commit id (as [GraphSource.content]).
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds);
}

/// [GraphSearchSource] over an open [ProjectRepo]'s handle; `user.email` and the content are the passed functions
/// (`configGet` runs on the worker only; the project window passes its [RepoGraphSource.content]).
class RepoGraphSearchSource implements GraphSearchSource {
  /// The search reads of [_repo].
  RepoGraphSearchSource(this._repo, {required this._userEmail, required this._content});

  final ProjectRepo _repo;
  final AsyncValueGetter<String?> _userEmail;
  final GraphContentFetch _content;

  @override
  Future<RevsetCounts> revsetCounts(String operationId, List<String> expressions, {required int cap}) =>
      _repo.handle.revsetCounts(operationId, expressions, cap: cap);

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
  }) => _repo.handle.findChanges(operationId, expression, limit: limit, shortPrefixes: shortPrefixes);

  @override
  Future<List<Bookmark>> bookmarks() => _repo.handle.bookmarks(allRemotes: true);

  @override
  Future<List<Tag>> tags() => _repo.handle.tags();

  @override
  Future<List<String>> files() async => <String>[
    // No revision: the CLI's `-r` default @ (the handle takes a change id there, never the revset `@`).
    for (final FileEntry entry in await _repo.handle.fileList()) entry.path,
  ];

  @override
  Future<String?> userEmail() => _userEmail();

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) =>
      _content(operationId, commitIds);
}
