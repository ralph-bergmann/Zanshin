// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// What a [FakeGraphDrops] is asked.
enum DropsQuestion {
  /// `commitOf`, about a typed text.
  commit,

  /// `dropActions`, about a bookmark.
  direction,

  /// `pushLeavesBehind`, about a bookmark.
  push,
}

/// The bookmark moves in a repository with a small history. It computes its answers as jj does
/// (`plan_bookmark_move` in crates/zanshin-jj/src/bookmark_ops.rs, `RepoGraphDrops` for the rest);
/// `test/conformance/graph_drops_conformance_test.dart` holds it against the real worker.
class FakeGraphDrops implements GraphDrops {
  /// The repository of the commits in [parents], with [bookmarks] on them.
  FakeGraphDrops({
    required this.parents,
    required this.bookmarks,
    this.tracked = const <String, String>{},
    this.revisions = const <String, List<String>>{},
  });

  /// Each commit's parents. A change has one commit here, and one ID stands for both.
  final Map<String, List<String>> parents;

  /// The commit of each local bookmark.
  final Map<String, String> bookmarks;

  /// The commit of the remote bookmark that a local one tracks, by the local one's name.
  final Map<String, String> tracked;

  /// The commits a typed text names, for the texts that are no ID and no bookmark's name. jj cannot read any other.
  final Map<String, List<String>> revisions;

  /// Every question, with the text or the bookmark it is about.
  final asked = <(DropsQuestion, String)>[];

  /// The questions that wait, each until its completer completes.
  final gates = <DropsQuestion, Completer<void>>{};

  /// The questions that fail as a repository that cannot be read does.
  final failing = <DropsQuestion>{};

  @override
  Future<String?> commitOf(String revision) async {
    await _ask(DropsQuestion.commit, revision);
    if (parents.containsKey(revision)) {
      return revision;
    }
    final List<String> named = revisions[revision] ?? <String>[?bookmarks[revision]];
    return named.length == 1 ? named.single : null;
  }

  @override
  Future<DropActions> dropActions(DropSource source, List<DropLocation> locations) async {
    final String name = (source as BookmarkDropSource).name;
    await _ask(DropsQuestion.direction, name);
    return DropActions(
      actions: <DropAction>[
        for (final (int i, DropLocation location) in locations.indexed)
          DropAction(
            verb: DropVerb.bookmarkMove,
            location: i,
            outcome: _move(from: bookmarks[name]!, to: location.onto.single),
          ),
      ],
    );
  }

  @override
  Future<bool> pushLeavesBehind(String bookmark, {required String to}) async {
    await _ask(DropsQuestion.push, bookmark);
    final String? remote = tracked[bookmark];
    if (remote == null) {
      return false;
    }
    final Set<String> kept = _history(to);
    return _history(bookmarks[bookmark]!).difference(kept).intersection(_history(remote)).isNotEmpty;
  }

  /// A move is no fast-forward when [to] does not descend from [from].
  ActionOutcome _move({required String from, required String to}) => ActionOutcome(
    status: from == to ? ActionStatus.noOp : ActionStatus.available,
    refusal: null,
    combinedDescriptionNeeded: false,
    movesBackwards: !_history(to).contains(from),
  );

  /// [commit] and its ancestors.
  Set<String> _history(String commit) => <String>{
    commit,
    for (final String parent in parents[commit]!) ..._history(parent),
  };

  Future<void> _ask(DropsQuestion question, String about) async {
    asked.add((question, about));
    await gates[question]?.future;
    if (failing.contains(question)) {
      throw const ZanshinFfiException('jj.jj_lib_error', 'disk');
    }
  }
}
