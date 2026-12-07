// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin_core/zanshin_core.dart';

import 'fake_content.dart';

/// The nodes of the commits `jj show` of [node] names as its parents, in [layout]: a folded stack stands for its run,
/// whose newest commit is the parent.
List<int> fakeShowParents(GraphLayout layout, int node) {
  final (:int start, :int end) = layout.parentEdges(node);
  return <int>[
    for (var e = start; e < end; e++)
      if (layout.isStackNode(layout.parentOf(e)))
        layout.runMembersOf(layout.runOf(layout.parentOf(e))!).last
      else
        layout.parentOf(e),
  ];
}

/// The catalogue's [GraphSource] (Story 10.5): [layoutOf] answers each request (the recordings), jj's builtin `jj log`
/// defaults, no events; while [staleCause] is set every layout refuses `jj.stale_working_copy` with it, and
/// [updateStale] clears it after a short wait. Content pages (Story 10.11) answer [fakeContent] by commit id after
/// [contentLatency].
class FakeGraphSource implements GraphSource {
  /// A source answering with [layoutOf].
  FakeGraphSource(this.layoutOf, {this.staleCause, this.contentLatency = const Duration(milliseconds: 400)});

  /// jj's builtin defaults (v0.46.0 `revsets.toml`).
  static const defaults = LogDefaults(
    log: 'builtin_log()',
    logGraphPrioritize: 'present(@)',
    shortPrefixes: 'builtin_log()',
    syntheticElided: false,
  );

  /// `jj.stale_working_copy` for [cause] as Rust sends it (docs/rust-error-codes.md): the op ids, jj's message as the
  /// context's fourth line, jj's hint.
  static ZanshinFfiException staleError(String cause) {
    const wc = '3f9a2c71d0e4';
    const repo = 'b81e6d09c5a7';
    const see = 'See https://docs.jj-vcs.dev/latest/working-copy/#stale-working-copy for more information.';
    final (String message, String hint) = switch (cause) {
      'sibling_operation' => (
        "The repo was loaded at operation $repo, which seems to be a sibling of the working copy's operation $wc",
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
      '$cause\n${wc * 2}\n${repo * 2}\n$message',
      precondition: null,
      warnings: const <ZanshinWarning>[],
      hints: <String>[hint],
    );
  }

  /// The layout of a request.
  final GraphLayoutReply layoutOf;

  /// How long a content page takes.
  final Duration contentLatency;

  /// `stale`, `sibling_operation` or `operation_not_found`; null answers.
  String? staleCause;

  /// The layout `show` reads a commit's real parents from (a revset holding them all, e.g. `all()`'s recording); a
  /// commit it lacks, or no [parentsLayout], refuses `jj.not_found`.
  ValueGetter<GraphLayout>? parentsLayout;

  @override
  Stream<RepoEvent> get events => const Stream<RepoEvent>.empty();

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) async {
    await Future<void>.delayed(contentLatency);
    // The recordings' commit id is the key; its hash picks a deterministic sample.
    return <String, GraphCommitContent>{for (final String id in commitIds) id: fakeContent(id.hashCode, id)};
  }

  @override
  Future<GraphLoad> layout(GraphRequest request) async {
    final String? cause = staleCause;
    if (cause != null) {
      throw staleError(cause);
    }
    return GraphLoad(layoutOf(request));
  }

  @override
  Future<LogDefaults> logDefaults() async => defaults;

  @override
  Future<StaleRecovery> updateStale() async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    staleCause = null;
    return const StaleRecovery(
      outcome: StaleRecoveryOutcome.updated,
      commitId: null,
      checkout: null,
      gitHeadResetOpId: null,
      snapshotStats: SnapshotStats(untracked: <UntrackedPath>[], invalidUtf8Paths: <String>[]),
      opId: '',
    );
  }

  @override
  Future<ShowEntry> show(String commitId) async {
    final GraphLayout? layout = parentsLayout?.call();
    final int? node = layout?.indexOfKey(commitId);
    if (node == null) {
      throw const ZanshinFfiException('jj.not_found');
    }
    final List<int> parents = fakeShowParents(layout!, node);
    const nobody = Signature(name: '', email: '', timestampMillis: 0, tzOffsetMinutes: 0);
    return ShowEntry(
      change: Change(
        id: layout.changeIdOf(node),
        commitId: commitId,
        changePrefixLen: layout.changeIdPrefixLengthOf(node),
        changeOffset: layout.changeOffsetOf(node),
        parents: parents.map(layout.changeIdOf).toList(),
        parentCommitIds: parents.map(layout.commitIdOf).toList(),
        parentPrefixLens: parents.map(layout.changeIdPrefixLengthOf).toList(),
        parentOffsets: parents.map(layout.changeOffsetOf).toList(),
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

  /// The catalogue's verbs rewrite nothing: a toast names what the layout knows.
  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  }) async => const FoundChanges(entries: <FoundChange>[], truncated: false, warnings: <ZanshinWarning>[]);
}
