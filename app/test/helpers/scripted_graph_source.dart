// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../features/graph/graph_harness.dart';

/// A layout of [keys], newest first, one per row in column 0; [at] is @'s key.
RecordedGraphLayout keysLayout(List<String> keys, {String? at}) {
  final int? wc = at == null ? null : keys.indexOf(at);
  return handLayout(
    <(String, int, int)>[for (var i = 0; i < keys.length; i++) (keys[i], keys.length - 1 - i, 0)],
    edges: <(int, int)>[for (var i = 0; i + 1 < keys.length; i++) (i, i + 1)],
    workingCopy: wc,
  );
}

/// The answer to a content page of [commitIds] at [operationId], keyed by commit id; it may throw.
typedef ContentReply = Map<String, GraphCommitContent> Function(String? operationId, List<String> commitIds);

/// A [GraphSource] a test scripts: [respond] answers each layout request (it may throw), or every request waits on
/// a completer in [held] while [hold] is set; [requests] records them.
class ScriptedGraphSource implements GraphSource {
  ScriptedGraphSource({GraphLayoutReply? respond})
    : respond = respond ?? ((_) => keysLayout(<String>['a', 'b', 'c'], at: 'a'));

  /// The held requests' completers, oldest first.
  final held = <Completer<GraphLoad>>[];

  /// Every layout request, oldest first.
  final requests = <GraphRequest>[];

  /// The held content pages' completers, oldest first.
  final heldContent = <Completer<Map<String, GraphCommitContent>>>[];

  /// Every content page, oldest first.
  final contentRequests = <({String? operationId, List<String> commitIds})>[];

  final _events = StreamController<RepoEvent>.broadcast(sync: true);

  /// Every `show`, oldest first.
  final shows = <String>[];

  /// Every `findChanges`, oldest first.
  final finds = <({String operationId, String expression, String shortPrefixes, String? since})>[];

  /// The answer to a request.
  GraphLayoutReply respond;

  /// The `logDefaults()` answer.
  var defaults = const LogDefaults(
    log: 'L',
    logGraphPrioritize: 'P',
    shortPrefixes: 'S',
    syntheticElided: false,
  );

  /// While set, `logDefaults()` waits on it.
  Completer<LogDefaults>? defaultsGate;

  /// Holds every layout request on a completer in [held].
  var hold = false;

  /// How many times `logDefaults()` was read.
  var defaultsReads = 0;

  /// Called on each layout request, before it is answered.
  ValueChanged<GraphRequest>? onLayout;

  /// The `updateStale()` answer.
  AsyncValueGetter<StaleRecovery> update = () async => const StaleRecovery(
    outcome: StaleRecoveryOutcome.updated,
    commitId: null,
    checkout: null,
    gitHeadResetOpId: null,
    snapshotStats: SnapshotStats(untracked: <UntrackedPath>[], invalidUtf8Paths: <String>[]),
    opId: 'op',
  );

  var updates = 0;

  /// The answer to a content page (it may throw); the default gives each id a subject naming it, so a view's cards
  /// fill before any skeleton shows.
  ContentReply contentRespond = (_, ids) => <String, GraphCommitContent>{
    for (final String id in ids) id: GraphCommitContent(subject: 'about $id'),
  };

  /// Holds every content page on a completer in [heldContent].
  var holdContent = false;

  /// The real parents `show` answers per commit id, each as (change id, commit id); an id without an entry throws
  /// `jj.not_found`.
  var parentsOf = <String, List<(String, String)>>{};

  /// While set, every `show` throws it.
  Object? showFailure;

  /// The commits `findChanges` knows, each as the verb left it; a `commit_id()` term finds one by its `sinceCommitId`.
  var commits = const <FoundChange>[];

  /// While set, every `findChanges` throws it.
  Object? findFailure;

  /// While set, every `findChanges` waits for it.
  Completer<void>? findGate;

  @override
  Stream<RepoEvent> get events => _events.stream;

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) {
    contentRequests.add((operationId: operationId, commitIds: commitIds));
    if (holdContent) {
      final completer = Completer<Map<String, GraphCommitContent>>();
      heldContent.add(completer);
      return completer.future;
    }
    return Future<Map<String, GraphCommitContent>>.sync(() => contentRespond(operationId, commitIds));
  }

  /// Emits [event] on [events].
  void emit(RepoEvent event) => _events.add(event);

  @override
  Future<GraphLoad> layout(GraphRequest request) {
    requests.add(request);
    onLayout?.call(request);
    if (hold) {
      final completer = Completer<GraphLoad>();
      held.add(completer);
      return completer.future;
    }
    return Future<GraphLoad>.sync(() => GraphLoad(respond(request)));
  }

  @override
  Future<LogDefaults> logDefaults() async {
    defaultsReads++;
    return defaultsGate?.future ?? defaults;
  }

  @override
  Future<StaleRecovery> updateStale() {
    updates++;
    return update();
  }

  @override
  Future<ShowEntry> show(String commitId) async {
    shows.add(commitId);
    if (showFailure case final error?) {
      throw error;
    }
    final List<(String, String)>? parents = parentsOf[commitId];
    if (parents == null) {
      throw const ZanshinFfiException('jj.not_found');
    }
    return showEntryOf(commitId, parents);
  }

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  }) async {
    finds.add((operationId: operationId, expression: expression, shortPrefixes: shortPrefixes, since: since));
    await findGate?.future;
    if (findFailure case final error?) {
      throw error;
    }
    final all = <FoundChange>[
      for (final FoundChange each in commits)
        if (expression.contains('commit_id(${each.sinceCommitId})') ||
            expression.contains('change_id(${each.changeId})'))
          each,
    ];
    return FoundChanges(
      entries: all.take(limit).toList(),
      truncated: all.length > limit,
      warnings: const <ZanshinWarning>[],
    );
  }
}

/// A `show` answer for [commitId] with [parents], each as (change id, commit id), and nothing else; [looks] gives each
/// parent's unique prefix length and its offset (a divergent or hidden one's), as jj sends them.
ShowEntry showEntryOf(String commitId, List<(String, String)> parents, {List<(int, int?)>? looks}) {
  const nobody = Signature(name: '', email: '', timestampMillis: 0, tzOffsetMinutes: 0);
  return ShowEntry(
    change: Change(
      id: commitId,
      commitId: commitId,
      parents: <String>[for (final (String change, _) in parents) change],
      parentCommitIds: <String>[for (final (_, String commit) in parents) commit],
      parentPrefixLens: <int>[for (final (int prefix, _) in looks ?? const <(int, int?)>[]) prefix],
      parentOffsets: <int?>[for (final (_, int? offset) in looks ?? const <(int, int?)>[]) offset],
      description: '',
      author: nobody,
      committer: nobody,
      isSigned: false,
      conflict: ConflictState.clean,
      conflictedPaths: const <String>[],
      isAnonymous: true,
      divergent: false,
    ),
    fileChanges: const <FileChange>[],
  );
}

/// `jj.stale_working_copy` for [cause] shaped as Rust sends it (docs/rust-error-codes.md): 40-hex stand-ins `aaaa…`
/// (working copy) and `bbbb…` (repo) for the 128-hex op ids, jj's message as the context's fourth line, jj's hint.
ZanshinFfiException staleError(String cause) {
  const wc = 'aaaaaaaaaaaa';
  const see = 'See https://docs.jj-vcs.dev/latest/working-copy/#stale-working-copy for more information.';
  final (String message, String hint) = switch (cause) {
    'sibling_operation' => (
      "The repo was loaded at operation bbbbbbbbbbbb, which seems to be a sibling of the working copy's operation $wc",
      "Run `jj op integrate $wc` to add the working copy's operation to the operation log.",
    ),
    'operation_not_found' => (
      "Could not read working copy's operation.",
      'Run `jj workspace update-stale` to recover.\n$see',
    ),
    _ => (
      'The working copy is stale (not updated since operation $wc).',
      'Run `jj workspace update-stale` to update it.\n$see',
    ),
  };
  return ZanshinFfiException.withReport(
    'jj.stale_working_copy',
    '$cause\n${'a' * 40}\n${'b' * 40}\n$message',
    precondition: null,
    warnings: const <ZanshinWarning>[],
    hints: <String>[hint],
  );
}
