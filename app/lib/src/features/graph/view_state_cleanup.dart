// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';

import 'graph_inspector.dart' show InspectorViewModel;
import 'graph_source.dart';
import 'graph_view_model.dart';
import 'inspector_viewed_store.dart';

final _log = Logger('zanshin.graph');

/// `RepoHandle.findChanges`: at most `limit` commits `expression` denotes at `operationId`.
typedef ViewStateFind = Future<FoundChanges> Function(
  String operationId,
  String expression, {
  required int limit,
  required String shortPrefixes,
});

// jj's change ids are reverse hex, its commit ids hex: disjoint alphabets.
final _changeId = RegExp(r'^[k-z]+$');
final _commitId = RegExp(r'^[0-9a-f]+$');

/// Drops what was kept for changes that are gone. Both passes ask [find] for `(change_id(a) | commit_id(b) | …) &
/// ::visible_heads()` at the layout's operation and drop the queried ids it does not find. They go by existence in the
/// repository, never by what the graph shows. An id that is neither a change nor a commit id stays, and a truncated
/// result or a failed query drops nothing.
///
/// - **View state**, once, when [graph]'s first layout lands: the ids of [viewed]'s keys and [stacks]' toggles.
/// - **Drafts**, whenever a layout of another operation lands: the change ids of [inspector]'s drafts that the graph does
///   not show; a draft known only by a commit id stays. An answer counts only while the graph still shows the operation
///   it was asked at; the next one is checked again.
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

  /// The inspector, which keeps the drafts.
  final InspectorViewModel inspector;

  /// The existence query.
  final ViewStateFind find;

  // The operation of the last layout that started a pass.
  String? _checked;
  var _disposed = false;

  /// Stops the passes: a reply after this writes nothing.
  void dispose() {
    _disposed = true;
    graph.removeListener(_graphChanged);
  }

  void _graphChanged() {
    final String? operationId = graph.layout?.operationId;
    if (operationId == null || operationId == _checked) {
      return;
    }
    if (_checked == null) {
      unawaited(_cleanViewState(operationId));
    }
    _checked = operationId;
    unawaited(_cleanDrafts(operationId));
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

  Future<void> _cleanDrafts(String operationId) async {
    // A draft whose change id was never known is under its commit's id: that commit may be gone while its change is not.
    final Set<String> changes = inspector.draftsOutOfView.where(_changeId.hasMatch).toSet();
    final Set<String> gone = await _goneOf(operationId, changes);
    if (gone.isNotEmpty && graph.layout?.operationId == operationId) {
      inspector.dropDrafts(gone);
    }
  }

  /// Those of [ids] that name no visible commit at [operationId]; none when the query gives no usable answer or the
  /// project closed.
  Future<Set<String>> _goneOf(String operationId, Set<String> ids) async {
    final queried = <String>{};
    final terms = <String>[];
    for (final id in ids) {
      final String? term = _termOf(id);
      if (term != null) {
        queried.add(id);
        terms.add(term);
      }
    }
    if (terms.isEmpty) {
      return const <String>{};
    }
    final FoundChanges found;
    try {
      found = await find(
        operationId,
        // `visible()` is a user-overridable alias; its builtin definition is not.
        '(${terms.join(' | ')}) & ::visible_heads()',
        limit: 4 * terms.length,
        shortPrefixes: '',
      );
    } on ZanshinFfiException catch (error) {
      _log.warning('the query for gone changes failed: ${error.code}');
      return const <String>{};
    } on Object catch (error, stack) {
      // A closed handle (the project closed mid-query) throws a StateError: nothing is dropped either way.
      _log.warning('the query for gone changes failed: ${error.runtimeType}', error, stack);
      return const <String>{};
    }
    if (_disposed) {
      return const <String>{};
    }
    if (found.truncated) {
      _log.warning('the query for gone changes was truncated');
      return const <String>{};
    }
    return queried.difference(<String>{
      for (final FoundChange change in found.entries) ...<String>[change.changeId, change.commitId],
    });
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
