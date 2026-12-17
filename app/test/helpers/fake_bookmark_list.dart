// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/bookmarks/ref_delete_flow.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../features/graph/graph_harness.dart';
import 'fake_graph_search_source.dart';
import 'scripted_graph_source.dart';

/// A [BookmarkListSource] a test scripts: [list] answers `bookmarks()` (or [error] is thrown), finds resolve
/// `change_id(x)` to x's visible commits, and every find and content call is recorded.
class FakeBookmarkListSource implements BookmarkListSource {
  FakeBookmarkListSource(this.list);

  /// Every find: its operation and expression.
  final finds = <({String operationId, String expression})>[];

  /// Every content call's operation and commit ids.
  final contents = <({String operationId, List<String> commitIds})>[];

  /// The change ids whose commits with a `/n` in [list] are hidden: one other commit is visible. A `/n` of any other
  /// change means it is divergent, with two visible commits.
  var rewritten = const <String>{};

  /// The rows `bookmarks()` answers.
  List<Bookmark> list;

  /// Thrown by the next `bookmarks()` calls while set; any object, as a failure jj did not report can be.
  Object? error;

  /// While set, `bookmarks()` waits on it.
  Completer<void>? gate;

  /// How many times `bookmarks()` was read.
  var reads = 0;

  @override
  Future<List<Bookmark>> bookmarks() async {
    reads++;
    await gate?.future;
    if (error case final Object error) {
      throw error;
    }
    return list;
  }

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
  }) async {
    finds.add((operationId: operationId, expression: expression));
    return FoundChanges(
      entries: <FoundChange>[
        for (final Match m in RegExp(r'change_id\(([^)]*)\)').allMatches(expression))
          if (rewritten.contains(m[1]))
            FoundChange(commitId: 'new-${m[1]}', changeId: m[1]!, commitPrefixLen: 4, changePrefixLen: 2)
          else
            for (final n in <int>[0, 1])
              FoundChange(
                commitId: 'c${m[1]}-$n',
                changeId: m[1]!,
                commitPrefixLen: 4,
                changePrefixLen: 2,
                changeOffset: n,
              ),
      ],
      truncated: false,
      warnings: const <ZanshinWarning>[],
    );
  }

  @override
  Future<Map<String, GraphCommitContent>> content(String operationId, List<String> commitIds) async {
    contents.add((operationId: operationId, commitIds: commitIds));
    return <String, GraphCommitContent>{
      for (final String id in commitIds) id: GraphCommitContent(subject: id == 'cempty' ? '' : 'about $id'),
    };
  }
}

/// A local row [name] on [target]; its commit is [commit], else `c<target>` (the fake's and [bookmarkLayout]'s rule),
/// as the worker fills it from the same ref target. [offset] is that commit's `/n`, for a divergent or hidden one.
Bookmark localRow(
  String name,
  String? target, {
  bool synced = true,
  bool conflicted = false,
  String? commit,
  int? offset,
}) => Bookmark(
  name: name,
  target: target,
  targetCommitId: target == null ? null : commit ?? 'c$target',
  targetPrefixLen: target == null ? 0 : 2,
  targetOffset: offset,
  kind: const LocalBookmark(),
  conflicted: conflicted,
  synced: synced,
);

/// A remote row [name]@[remote] on [target]; its commit as [localRow]'s.
Bookmark remoteRow(
  String name,
  String remote,
  String? target, {
  bool tracked = true,
  bool synced = true,
  bool conflicted = false,
  RefDistance? ahead,
  RefDistance? behind,
  String? commit,
  int? offset,
}) => Bookmark(
  name: name,
  target: target,
  targetCommitId: target == null ? null : commit ?? 'c$target',
  targetPrefixLen: target == null ? 0 : 2,
  targetOffset: offset,
  kind: RemoteBookmark(remote, tracked: tracked, ahead: ahead, behind: behind),
  conflicted: conflicted,
  synced: synced,
);

/// The default view: `k0` (@) … `k2`, newest first, at `op1`; `all()` adds `hid` (and whatever [extra] names) at
/// `op1`. Commit ids are `c<key>`, prefixes 2.
GraphLayout bookmarkLayout(GraphRequest request, {List<String> extra = const <String>[], String op = 'op1'}) {
  final keys = <String>[
    'k0',
    'k1',
    'k2',
    if (request.revset == 'all()') ...<String>['hid', ...extra],
  ];
  return handLayout(
    <(String, int, int)>[for (var i = 0; i < keys.length; i++) (keys[i], keys.length - 1 - i, 0)],
    edges: <(int, int)>[for (var i = 0; i + 1 < keys.length; i++) (i, i + 1)],
    workingCopy: 0,
    commitIds: <String>[for (final String k in keys) 'c$k'],
    prefixLengths: <int>[for (final _ in keys) 2],
    operationId: op,
    contents: <GraphCommitContent?>[for (final String k in keys) GraphCommitContent(subject: 'card $k')],
  );
}

/// The graph, its search, the delete flow and the list over [source] (a [ListModel.tag] for [RefKind.tag]), wired as
/// the project window wires them; the flow's pushes land in [pushes].
class BookmarkRig {
  BookmarkRig(this.source, {GraphLayoutReply? respond, RefKind kind = RefKind.bookmark, FakeBookmarkListSource? tags}) {
    graphSource.respond = respond ?? bookmarkLayout;
    search = GraphSearchController(model: graph, source: FakeGraphSearchSource(), store: store);
    graph.init(graphSource, actions: actions, clock: () => DateTime.utc(2026, 11), revset: search.revset);
    deletes = RefDeleteFlow(
      graph: graph,
      push: (request) async {
        pushes.add(request);
        return true;
      },
      toasts: toasts,
    );
    // The project wires the bookmark list to the tag list, whose names it checks.
    tagModel = tags == null ? null : ListModel.tag(tags, search: search, deletes: deletes);
    model = switch (kind) {
      RefKind.bookmark => ListModel.bookmark(source, search: search, deletes: deletes, tags: tagModel),
      RefKind.tag => ListModel.tag(source, search: search, deletes: deletes),
    };
  }

  final FakeBookmarkListSource source;
  final graphSource = ScriptedGraphSource();
  final graph = GraphViewModel();
  final store = MemoryGraphSearchStore();
  final actions = RecordingGraphActions();
  final pushes = <PushRequest>[];

  /// The project window's toasts, which the delete flow and the panel show in.
  final toasts = ShellToasts();
  late final GraphSearchController search;
  late final RefDeleteFlow deletes;
  late final ListModel model;

  /// The tag list a bookmark rig was given tags for.
  late final ListModel? tagModel;

  void dispose() {
    model.dispose();
    tagModel?.dispose();
    deletes.dispose();
    search.dispose();
    graph.dispose();
    toasts.dispose();
  }
}

/// [GraphActions] recording every action; each runs and writes `op2`, except those [refuse] names, which jj refuses.
/// While [gate] is set, an action (recorded first) runs until it completes, so the graph's runner stays busy.
class RecordingGraphActions implements GraphActions {
  final ran = <GraphAction>[];

  /// The commands jj refuses.
  final refuse = <String>{};

  /// While set, a run waits for it.
  Completer<void>? gate;

  @override
  Future<String> headOpId() async => 'op1';

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    await gate?.future;
    if (refuse.contains(action.command)) {
      throw ZanshinFfiException.withReport(
        'jj.invalid_input',
        'refused: ${action.command}',
        precondition: null,
        warnings: const <ZanshinWarning>[],
      );
    }
    return const MutationResult(
      newOpId: 'op2',
      committed: true,
      newChangeIds: <String>[],
      abandonedChangeIds: <String>[],
      workingCopyChangeId: null,
      finish: null,
    );
  }

  @override
  Future<AbsorbResult> absorb(String from) async => AbsorbResult(
    mutation: await run(GraphAbsorb(from)),
    rewrittenChangeIds: const <String>[],
    sourceChangeId: from,
    numRebased: 0,
    skippedPaths: const <SkippedPath>[],
  );
}
