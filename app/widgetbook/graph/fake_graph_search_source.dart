// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart' show BookmarkListSource;
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin_core/zanshin_core.dart';

import 'fake_content.dart';

/// The catalogue's [GraphSearchSource] (Story 10.21) over the `all()` recording [all]: counts are a deterministic
/// sample of each expression (every fifth one zero, a `files()` count capped), the lookups resolve a change-id prefix
/// against [all] (two hits are jj's ambiguity refusal), bookmarks and tags are [all]'s refs (a remote one untracked
/// unless synced, so `b:` and `t:` show Track), and a local bookmark out of sync also gets a tracked `origin` row; @'s
/// paths are a fixed tree, and `user.email` is the design's first author. Each answer takes [latency]. The bookmark list
/// of the same demo reads it too.
class FakeGraphSearchSource implements GraphSearchSource, BookmarkListSource {
  /// The search reads over [all].
  FakeGraphSearchSource(this.all, {this.latency = const Duration(milliseconds: 250)});

  /// The `all()` layout the lookups search.
  final ValueGetter<GraphLayout> all;

  /// How long an answer takes.
  final Duration latency;

  @override
  Future<RevsetCounts> revsetCounts(String operationId, List<String> expressions, {required int cap}) async {
    await Future<void>.delayed(latency);
    return WarnedList<RevsetCount>(<RevsetCount>[
      for (final String e in expressions)
        // A `:::` is jj's syntax error at its third colon (Story 10.30), as the backend reports it.
        if (e.indexOf(':::') case final int at when at >= 0)
          RevsetCount(
            n: 0,
            capped: false,
            error: ZanshinFfiException.withReport(
              'jj.revset_parse_error',
              'Syntax error', // l10n-ignore: jj's message
              precondition: null,
              warnings: const <ZanshinWarning>[],
              revsetError: RevsetErrorDetail(
                kind: RevsetErrorKind.syntaxError,
                span: RevsetSpan(offset: at + 2, length: 0),
                symbol: null,
                candidates: const <String>[],
                message: 'Syntax error at ${at + 3}: expected <EOI>, `|`, `&`, or `~`', // l10n-ignore: jj's message
              ),
            ),
          )
        else if (e.startsWith('files(') && e.contains('cwd:'))
          RevsetCount(n: cap, capped: true, error: null)
        else
          RevsetCount(n: e.hashCode % 5 == 0 ? 0 : e.hashCode % 240 + 1, capped: false, error: null),
    ], const <ZanshinWarning>[]);
  }

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
  }) async {
    await Future<void>.delayed(latency);
    final GraphLayout layout = all();
    final hits = <FoundChange>[
      if (RegExp(r'^[a-z0-9]+$').hasMatch(expression))
        for (var node = 0; node < layout.nodeCount; node++)
          if (!layout.isStackNode(node) && layout.keyOf(node).startsWith(expression))
            FoundChange(
              commitId: layout.commitIdOf(node),
              changeId: layout.keyOf(node),
              commitPrefixLen: 7,
              changePrefixLen: layout.changeIdPrefixLengthOf(node),
            ),
    ];
    if (hits.length > 1) {
      throw ZanshinFfiException.withReport(
        'jj.revset_resolution_error',
        'Change ID prefix `$expression` is ambiguous', // l10n-ignore: jj's message
        precondition: null,
        warnings: const <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: RevsetErrorKind.ambiguousChangeIdPrefix,
          span: null,
          symbol: expression,
          candidates: const <String>[],
          message: 'Change ID prefix `$expression` is ambiguous', // l10n-ignore: jj's message
        ),
      );
    }
    return FoundChanges(entries: hits.take(limit).toList(), truncated: false, warnings: const <ZanshinWarning>[]);
  }

  @override
  Future<List<Bookmark>> bookmarks() async {
    final GraphLayout layout = all();
    return <Bookmark>[
      for (var node = 0; node < layout.nodeCount; node++)
        for (final GraphRef ref in layout.refsOf(node)) ...<Bookmark>[
          Bookmark(
            name: ref.name,
            target: layout.keyOf(node),
            kind: switch (ref.remote) {
              final String remote => RemoteBookmark(remote, tracked: ref.synced),
              null => const LocalBookmark(),
            },
            conflicted: ref.conflicted,
            synced: ref.synced,
          ),
          // A local bookmark is out of sync only with a tracked remote.
          if (ref.remote == null && !ref.synced)
            Bookmark(
              name: ref.name,
              target: layout.keyOf(layout.nodeCount - 1),
              kind: const RemoteBookmark(
                'origin',
                tracked: true,
                ahead: RefDistance(lower: 0, upper: 0),
                behind: RefDistance(lower: 2, upper: 2),
              ),
              conflicted: false,
              synced: false,
            ),
        ],
    ];
  }

  @override
  Future<List<Tag>> tags() async {
    final GraphLayout layout = all();
    return <Tag>[
      for (var node = 0; node < layout.nodeCount; node++)
        for (final GraphRef ref in layout.tagsOf(node))
          Tag(
            name: ref.name,
            target: layout.keyOf(node),
            kind: switch (ref.remote) {
              final String remote => RemoteTag(remote, tracked: ref.synced),
              null => const LocalTag(),
            },
            conflicted: ref.conflicted,
            synced: ref.synced,
          ),
    ];
  }

  @override
  Future<List<String>> files() async => const <String>[
    'lib/features/settings/settings_page.dart',
    'lib/features/settings/cache_store.dart',
    'lib/features/graph/graph_view.dart',
    'lib/main.dart',
    'docs/api-reference.md',
    'README.md',
    'pubspec.yaml',
  ];

  @override
  Future<String?> userEmail() async => fakeContent(0, '').authorEmail;

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) async =>
      <String, GraphCommitContent>{for (final String id in commitIds) id: fakeContent(id.hashCode, id)};
}
