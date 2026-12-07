// SPDX-License-Identifier: MIT

import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import 'graph_actions.dart';
import 'graph_change_id.dart';
import 'graph_layout.dart';
import 'graph_source.dart';

final _log = Logger('zanshin.graph');

/// A full change id in a command: jj's 32 letters k–z.
final graphFullChangeId = RegExp(r'\b[k-z]{32}\b');

/// A full commit id in a command: 40 hex digits, the key of a hidden or divergent card.
final graphFullCommitId = RegExp(r'\b[0-9a-f]{40}\b');

/// The `findChanges` read of the commits [keys] (full change ids and commit ids) name. A change id may be divergent
/// since, so the limit leaves room for more than one commit each.
({String expression, int limit}) graphKeysLookup(Set<String> keys) => (
  // jj's change ids are reverse hex, its commit ids hex: disjoint alphabets.
  expression: keys.map((key) => key.startsWith(RegExp('[k-z]')) ? 'change_id($key)' : 'commit_id($key)').join(' | '),
  limit: 4 * keys.length,
);

/// The names the toast of [action] needs, by the key the action holds: each commit as jj shows it once the verb wrote
/// [result], because a verb moves `/n`. A commit the verb abandoned keeps the name it had in [before], the layout the
/// verb ran on, as `jj abandon` lists it; so does every commit when [source] cannot answer. [destination] is the card a
/// squash went into.
Future<Map<String, ZsChangeId>> graphOutcomeNames(
  GraphSource source,
  GraphAction action,
  MutationResult result, {
  required GraphLayout? before,
  required String? destination,
  required String shortPrefixes,
}) async {
  final Set<String> keys = _keysOf(action, before, destination);
  final Map<String, ZsChangeId> names = _namesIn(before, keys);
  if (!result.committed || _keepsNames(action, names)) {
    return names;
  }
  Future<Map<String, FoundChange>> read(Set<String> keys, {String? since}) =>
      _read(source, result.newOpId, keys, shortPrefixes: shortPrefixes, since: since);
  final String? since = before?.operationId;
  final bool command = action is GraphUndo || action is GraphRedo;
  final born = <String>{if (action is GraphRevert || action is GraphSplit) ?result.newChangeIds.firstOrNull};
  try {
    // Together: a layout of the new operation must not land between the two.
    final List<Map<String, FoundChange>> found = await Future.wait(<Future<Map<String, FoundChange>>>[
      // An undone command names commits of the operation that is the head again, not of the one before the undo.
      if (command) read(keys) else if (since != null) read(keys, since: since),
      read(born),
    ]);
    for (final MapEntry<String, FoundChange>(:String key, value: FoundChange now) in found.expand(
      (each) => each.entries,
    )) {
      // An absorb lists no abandoned change: it rewrote its source, or the source was left empty and jj abandoned it.
      final bool abandoned =
          now.commitId == now.sinceCommitId &&
          (action is GraphAbsorb || result.abandonedChangeIds.contains(now.changeId));
      if (!abandoned || !names.containsKey(key)) {
        names[key] = now.shownId;
      }
    }
  } on ZanshinFfiException catch (error) {
    _log.warning('reading the names of a toast failed: ${error.code}');
    // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
  } on RepoHandleClosedError {
    _log.info('the project closed before the names of a toast were read');
  }
  return names;
}

/// The names of those [keys] that [layout] has.
Map<String, ZsChangeId> _namesIn(GraphLayout? layout, Set<String> keys) => <String, ZsChangeId>{
  for (final String key in keys)
    if (layout?.indexOfKey(key) case final int node) key: graphChangeId(layout!, node),
};

/// Whether the [names] from before [action] are the ones to show: an abandon names what it took away. The others have no
/// toast that names a change, only the menu's Undo does, so without a `/n` that may move they need no read.
bool _keepsNames(GraphAction action, Map<String, ZsChangeId> names) => switch (action) {
  GraphAbandon() => true,
  GraphNew(:final List<String> parents) when parents.length > 1 => false,
  GraphEdit() || GraphDescribe() || GraphNew() => names.values.every((name) => name.offset == null),
  _ => false,
};

/// The keys of the commits [action] names.
Set<String> _keysOf(GraphAction action, GraphLayout? before, String? destination) {
  final String? at = switch (before?.workingCopyIndex) {
    final int node => before!.keyOf(node),
    null => null,
  };
  final Set<String?> named = switch (action) {
    GraphUndo(:final GraphAction of) || GraphRedo(:final GraphAction of) => _idsIn(of.command),
    GraphSquash(revision: null, from: []) => <String?>{at, ...action.pendingKeys, destination},
    GraphSquash() => <String?>{...action.pendingKeys, destination},
    // Without a revision jj takes @.
    GraphBookmarkCreate(revision: null) || GraphBookmarkMove(to: null) || GraphTagSet(revision: null) => <String?>{at},
    _ => action.pendingKeys,
  };
  return <String>{
    for (final String? key in named)
      if (key == graphWorkingCopySymbol ? at : key case final String key
          // Move to… sends typed revset text.
          when before?.indexOfKey(key) != null || _idsIn(key).contains(key))
        key,
  };
}

Set<String> _idsIn(String text) => <String>{
  for (final RegExp id in <RegExp>[graphFullChangeId, graphFullCommitId])
    for (final RegExpMatch match in id.allMatches(text)) match[0]!,
};

/// The commits [keys] name at [since], by key, as they are at [operationId].
Future<Map<String, FoundChange>> _read(
  GraphSource source,
  String operationId,
  Set<String> keys, {
  required String shortPrefixes,
  String? since,
}) async {
  if (keys.isEmpty) {
    return const <String, FoundChange>{};
  }
  final (:String expression, :int limit) = graphKeysLookup(keys);
  final FoundChanges found = await source.findChanges(
    operationId,
    expression,
    limit: limit,
    shortPrefixes: shortPrefixes,
    since: since,
  );
  return <String, FoundChange>{
    for (final FoundChange each in found.entries)
      // The commit id first: a hidden commit's card can stand beside the card of its change.
      if (keys.contains(each.sinceCommitId))
        each.sinceCommitId: each
      else if (keys.contains(each.changeId))
        each.changeId: each,
  };
}
