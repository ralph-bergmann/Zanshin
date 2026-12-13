// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';

import 'graph_inspector.dart' show InspectorDraftCommit, InspectorLostDraft, InspectorViewModel;
import 'graph_layout.dart' show GraphLayout;
import 'graph_source.dart';
import 'graph_view_model.dart';
import 'inspector_viewed_store.dart';

final _log = Logger('zanshin.graph');

/// `RepoHandle.findChanges`: at most `limit` commits `expression` denotes at `operationId`; with `since` the ones it
/// denotes at that earlier operation, each as `operationId` has it.
typedef ViewStateFind = Future<FoundChanges> Function(
  String operationId,
  String expression, {
  required int limit,
  required String shortPrefixes,
  String? since,
});

// jj's change ids are reverse hex, its commit ids hex: disjoint alphabets.
final _changeId = RegExp(r'^[k-z]+$');
final _commitId = RegExp(r'^[0-9a-f]+$');

// Far above the visible commits a divergent change has: a truncated answer changes nothing, every time it is asked.
const _commitsPerId = 100;

/// Drops what was kept for changes that are gone, and finds the commits of the drafts the graph lost. Both passes ask
/// [find] for `(change_id(a) | commit_id(b) | …) & ::visible_heads()` at the layout's operation and drop the queried ids
/// it does not find. They go by existence in the repository, never by what the graph shows. An id that is neither a
/// change nor a commit id stays, and a truncated result or a failed query changes nothing.
///
/// - **View state**, once, when [graph]'s first layout lands: the ids of [viewed]'s keys and [stacks]' toggles.
/// - **Drafts**, whenever a layout lands: the change ids of [inspector]'s drafts that the graph does not show, and of the
///   changes of its squash form likewise, which count as drafts here; a draft known only by a commit id stays. For the
///   changes that are left it also asks which of their commits are mutable and, where a draft's commit is gone and
///   several are left, which one followed it; the inspector then places the drafts ([InspectorViewModel.placeDrafts]).
///   An answer counts only while the graph still shows the layout it was asked for; the next one is checked again.
class ViewStateCleanup {
  /// The cleanup of [stacks], [viewed] and [inspector]'s drafts against [graph]'s repository.
  ViewStateCleanup({
    required this.graph,
    required this.stacks,
    required this.viewed,
    required this.inspector,
    required this.find,
  }) {
    graph.addListener(_graphChanged);
    _graphChanged();
  }

  static String _idOf(String viewedKey) {
    final int colon = viewedKey.indexOf(':');
    // change-id-ignore: a stored key's whole id, never shown
    return colon < 0 ? viewedKey : viewedKey.substring(0, colon);
  }

  /// The revset term that finds [id]: a change id's or a commit id's, or null for neither.
  static String? _termOf(String id) =>
      _changeId.hasMatch(id) ? 'change_id($id)' : (_commitId.hasMatch(id) ? 'commit_id($id)' : null);

  /// The graph whose layouts start the passes.
  final GraphViewModel graph;

  /// The stack toggles.
  final GraphStackStore stacks;

  /// The Viewed marks.
  final InspectorViewedStore viewed;

  /// The inspector, which keeps the drafts and the squash form.
  final InspectorViewModel inspector;

  /// The queries.
  final ViewStateFind find;

  // The last layout that started a pass.
  GraphLayout? _checked;
  var _disposed = false;

  /// Stops the passes: a reply after this writes nothing.
  void dispose() {
    _disposed = true;
    graph.removeListener(_graphChanged);
  }

  void _graphChanged() {
    final GraphLayout? layout = graph.layout;
    final String? operationId = layout?.operationId;
    if (operationId == null || identical(layout, _checked)) {
      return;
    }
    if (_checked == null) {
      unawaited(_cleanViewState(operationId));
    }
    _checked = layout;
    unawaited(_cleanDrafts(layout!, operationId));
  }

  Future<void> _cleanViewState(String operationId) async {
    final GraphStackToggles toggles = stacks.load();
    final Set<String> gone = await _goneOf(operationId, <String>{
      for (final String key in viewed.load()) _idOf(key),
      ...toggles.expanded,
      ...toggles.collapsed,
    });
    if (gone.isNotEmpty) {
      _drop(gone);
    }
  }

  Future<void> _cleanDrafts(GraphLayout layout, String operationId) async {
    // A draft whose change id was never known is under its commit's id: that commit may be gone while its change is not.
    final Set<InspectorLostDraft> lost = inspector.draftsOutOfView
        .where((draft) => _changeId.hasMatch(draft.changeId))
        .toSet();
    final Set<String> changes = lost.map((draft) => draft.changeId).toSet();
    final List<FoundChange>? visible = await _visible('gone changes', operationId, changes);
    if (visible == null || !identical(graph.layout, layout)) {
      return;
    }
    final left = <String, List<String>>{};
    for (final FoundChange change in visible) {
      (left[change.changeId] ??= <String>[]).add(change.commitId);
    }
    final Set<String> gone = changes.difference(left.keys.toSet());
    if (gone.isNotEmpty) {
      inspector.dropDrafts(gone);
    }
    // A draft without a known commit belongs to none of those left.
    await _placeDrafts(
      layout,
      operationId,
      lost.where((draft) => draft.at != null && left.containsKey(draft.changeId)).toSet(),
      left,
    );
  }

  /// Asks jj about the drafts [lost], whose changes have the commits [left], and has the inspector place them.
  Future<void> _placeDrafts(
    GraphLayout layout,
    String operationId,
    Set<InspectorLostDraft> lost,
    Map<String, List<String>> left,
  ) async {
    final List<FoundChange>? mutable = await _visible(
      'mutable changes',
      operationId,
      lost.map((draft) => draft.changeId).toSet(),
      // `immutable()` is a user-overridable alias too; its builtin definition reads the user's `immutable_heads()`.
      but: '::(immutable_heads() | root())',
    );
    if (mutable == null) {
      return;
    }
    final successors = <String, String?>{};
    for (final (:String changeId, :InspectorDraftCommit? at) in lost) {
      final List<String> commits = left[changeId]!;
      // The operation that showed the commit: the rewrites since then are the ones the draft may have missed.
      if (at case (:final String commitId, operationId: final String since)
          when commits.length > 1 && !commits.contains(commitId)) {
        final List<FoundChange>? found = await _ask(
          'rewritten commits',
          operationId,
          'commit_id($commitId)',
          limit: 1,
          since: since,
        );
        if (found != null) {
          successors[commitId] = found.map((change) => change.commitId).where(commits.contains).firstOrNull;
        }
      }
    }
    if (!_disposed && identical(graph.layout, layout)) {
      inspector.placeDrafts((
        left: left,
        mutable: mutable.map((change) => change.commitId).toSet(),
        successors: successors,
      ));
    }
  }

  /// Those of [ids] that name no visible commit at [operationId]; none when the query gives no usable answer or the
  /// project closed.
  Future<Set<String>> _goneOf(String operationId, Set<String> ids) async {
    final Set<String> queried = ids.where((id) => _termOf(id) != null).toSet();
    final List<FoundChange>? found = await _visible('gone changes', operationId, queried);
    return found == null
        ? const <String>{}
        : queried.difference(<String>{
            for (final change in found) ...<String>[change.changeId, change.commitId],
          });
  }

  /// The visible commits [ids] name at [operationId], without those of the revset [but]; null as in [_ask], and for no
  /// [ids].
  Future<List<FoundChange>?> _visible(String what, String operationId, Set<String> ids, {String? but}) async {
    if (ids.isEmpty) {
      return null;
    }
    // `visible()` is a user-overridable alias; its builtin definition is not.
    final expression = '(${ids.map(_termOf).join(' | ')}) & ::visible_heads()';
    return _ask(what, operationId, but == null ? expression : '$expression ~ $but', limit: _commitsPerId * ids.length);
  }

  /// The commits [expression] denotes ([find]), [what] in the log; null when the query failed or was truncated, or the
  /// project closed.
  Future<List<FoundChange>?> _ask(
    String what,
    String operationId,
    String expression, {
    required int limit,
    String? since,
  }) async {
    final FoundChanges found;
    try {
      found = await find(operationId, expression, limit: limit, shortPrefixes: '', since: since);
    } on ZanshinFfiException catch (error) {
      _log.warning('the query for $what failed: ${error.code}');
      return null;
    } on Object catch (error, stack) {
      // A closed handle (the project closed mid-query) throws a StateError: nothing changes either way.
      _log.warning('the query for $what failed: ${error.runtimeType}', error, stack);
      return null;
    }
    if (_disposed) {
      return null;
    }
    if (found.truncated) {
      _log.warning('the query for $what was truncated');
      return null;
    }
    return found.entries;
  }

  /// Drops [gone]'s ids from the Viewed marks and the stack toggles, each read again: a toggle or a mark may have
  /// landed while the query ran.
  void _drop(Set<String> gone) {
    final Set<String> keys = viewed.load();
    final Set<String> keptKeys = keys.where((key) => !gone.contains(_idOf(key))).toSet();
    if (keptKeys.length != keys.length) {
      viewed.save(keptKeys);
    }
    final GraphStackToggles current = stacks.load();
    final kept = GraphStackToggles(
      expanded: current.expanded.where((key) => !gone.contains(key)).toSet(),
      collapsed: current.collapsed.where((key) => !gone.contains(key)).toSet(),
    );
    if (kept != current) {
      stacks.save(kept);
    }
  }
}
