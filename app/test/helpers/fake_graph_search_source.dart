// SPDX-License-Identifier: MIT

import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// The count of the revset [expression].
typedef RevsetCountReply = RevsetCount Function(String expression);

/// The answer to a find of [expression] with at most [limit] changes.
typedef FoundChangesReply = FoundChanges Function(String expression, int limit);

/// A [GraphSearchSource] a test scripts: counts from [count], finds from [find] (either may throw), and records every
/// call.
class FakeGraphSearchSource implements GraphSearchSource {
  /// Every count call: its operation and expressions.
  final countCalls = <({String operationId, List<String> expressions})>[];

  /// Every find call: its operation and expression.
  final findCalls = <({String operationId, String expression})>[];

  /// Every content call's commit ids.
  final contentCalls = <List<String>>[];

  /// The count of an expression; 0 by default.
  RevsetCountReply count = (_) => const RevsetCount(n: 0, capped: false, error: null);

  /// The answer to a find; nothing by default.
  FoundChangesReply find = (_, _) =>
      const FoundChanges(entries: <FoundChange>[], truncated: false, warnings: <ZanshinWarning>[]);

  /// The bookmarks.
  var bookmarkList = <Bookmark>[];

  /// @'s paths.
  var paths = <String>[];

  /// `user.email`.
  String? email;

  /// The content of a found change.
  var foundContent = <String, GraphCommitContent>{};

  /// How many times `bookmarks()` was read.
  var bookmarkReads = 0;

  /// The tags.
  var tagList = <Tag>[];

  /// How many times `tags()` was read.
  var tagReads = 0;

  /// While set, `bookmarks()` throws it.
  Object? bookmarkFailure;

  /// While set, `content` throws it.
  Object? contentFailure;

  @override
  Future<RevsetCounts> revsetCounts(String operationId, List<String> expressions, {required int cap}) async {
    countCalls.add((operationId: operationId, expressions: expressions));
    return WarnedList<RevsetCount>(<RevsetCount>[
      for (final String e in expressions) count(e),
    ], const <ZanshinWarning>[]);
  }

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
  }) async {
    findCalls.add((operationId: operationId, expression: expression));
    return find(expression, limit);
  }

  @override
  Future<List<Bookmark>> bookmarks() async {
    bookmarkReads++;
    if (bookmarkFailure case final error?) {
      throw error;
    }
    return bookmarkList;
  }

  @override
  Future<List<Tag>> tags() async {
    tagReads++;
    return tagList;
  }

  @override
  Future<List<String>> files() async => paths;

  @override
  Future<String?> userEmail() async => email;

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) async {
    contentCalls.add(commitIds);
    if (contentFailure case final error?) {
      throw error;
    }
    return <String, GraphCommitContent>{
      for (final String id in commitIds)
        if (foundContent[id] case final GraphCommitContent c) id: c,
    };
  }
}

/// A local bookmark [name] on [target].
Bookmark localBookmark(String name, String? target) =>
    Bookmark(name: name, target: target, kind: const LocalBookmark(), conflicted: false, synced: true);

/// A remote bookmark [name]@[remote] on [target], tracked unless [tracked] is false; [synced]: tracked and where the
/// local one is.
Bookmark remoteBookmark(String name, String remote, String target, {bool tracked = true, bool synced = false}) =>
    Bookmark(
      name: name,
      target: target,
      kind: RemoteBookmark(remote, tracked: tracked),
      conflicted: false,
      synced: synced,
    );

/// A local tag [name] on [target], the change of [commit].
Tag localTag(String name, String? target, {String? commit}) => Tag(
  name: name,
  target: target,
  targetCommitId: commit,
  kind: const LocalTag(),
  conflicted: false,
  synced: true,
);

/// A remote tag [name]@[remote] on [target], tracked unless [tracked] is false; [synced]: tracked and where the local
/// one is.
Tag remoteTag(
  String name,
  String remote,
  String target, {
  bool tracked = true,
  bool synced = false,
  bool conflicted = false,
  String? commit,
}) => Tag(
  name: name,
  target: target,
  targetCommitId: commit,
  kind: RemoteTag(remote, tracked: tracked),
  conflicted: conflicted,
  synced: synced,
);
