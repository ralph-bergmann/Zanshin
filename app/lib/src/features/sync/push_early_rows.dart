// SPDX-License-Identifier: MIT

import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import 'push_sheet_model.dart' show PushRowKey;

/// The commit a ref names on one side: its change id as jj shows it, and its commit id.
typedef PushLineTarget = ({ZsChangeId change, String commit});

/// A ref's move on one remote: what the push does there, what the remote has and what it would get. A side that does
/// not exist is null, and so is a conflicted one, which names no single commit. A null `kind` is not known: nothing
/// tells it, or the push does nothing there.
typedef PushLine = ({PushActionKind? kind, PushLineTarget? from, PushLineTarget? to});

/// A ref that differs from a chosen remote, with its line per remote it differs on.
typedef PushEarlyRow = ({PushRowKey key, Map<String, PushLine> lines});

/// One row of the bookmark or the tag list; a null `remote` is the local ref. jj counts `ahead` (the commits only the
/// remote has) and `behind` (those only the local ref has) for a tracked bookmark with both sides alone.
typedef _Ref = ({
  PushRowKey key,
  String? remote,
  bool tracked,
  RefDistance? ahead,
  RefDistance? behind,
  bool synced,
  bool present,
  PushLineTarget? target,
});

/// The rows the Push window lists before its dry runs answer: the refs of [bookmarks] and [tags] that differ from one
/// of [remotes], bookmarks first, in the order of the lists.
///
/// They are a preview; the dry runs' rows count and replace them. They name the same refs, because `jj git push --all`
/// names every ref whose local target is not the target it tracks on the remote, and the other modes name fewer.
List<PushEarlyRow> pushEarlyRows({
  required List<Bookmark> bookmarks,
  required List<Tag> tags,
  required List<String> remotes,
}) {
  final List<_Ref> refs = _refs(bookmarks, tags).toList();
  final onRemote = <(PushRowKey, String), _Ref>{
    for (final _Ref ref in refs)
      if (ref.remote case final String remote) (ref.key, remote): ref,
  };
  final rows = <PushEarlyRow>[];
  for (final _Ref local in refs.where((ref) => ref.remote == null)) {
    final lines = <String, PushLine>{
      for (final String remote in remotes)
        if (_differs(local, onRemote[(local.key, remote)]))
          remote: (
            kind: _kind(local, onRemote[(local.key, remote)]),
            from: onRemote[(local.key, remote)]?.target,
            to: local.target,
          ),
    };
    if (lines.isNotEmpty) {
      rows.add((key: local.key, lines: lines));
    }
  }
  return rows;
}

/// The local refs of [bookmarks] and [tags] in the order the Push window lists its rows.
List<PushRowKey> pushRowOrder({required List<Bookmark> bookmarks, required List<Tag> tags}) => <PushRowKey>[
  for (final _Ref ref in _refs(bookmarks, tags))
    if (ref.remote == null) ref.key,
];

/// The line of a dry run's or a push's row [ref].
PushLine pushLineOf(PushRef ref) => (
  kind: ref.actionKind,
  from: _target(ref.beforeChangeId, ref.before, ref.beforeChangePrefixLen, ref.beforeChangeOffset),
  to: _target(ref.afterChangeId, ref.after, ref.afterChangePrefixLen, ref.afterChangeOffset),
);

/// Whether a push names [local] for the remote whose ref of the same name is [remote] (null: the remote has none). An
/// equal ref the local one does not track counts: the push would track it.
bool _differs(_Ref local, _Ref? remote) =>
    remote == null ? local.present : !remote.synced && (local.present || remote.tracked);

/// What a push does with [local] on the remote whose ref of the same name is [remote], as far as the lists tell it. A
/// push sends no conflicted ref, so a conflicted side has none. A lower bound of 0 is no commit: jj's index counts
/// exactly.
PushActionKind? _kind(_Ref local, _Ref? remote) {
  if (_conflicted(local) || (remote != null && _conflicted(remote))) {
    return null;
  }
  if (remote == null || !remote.present) {
    return PushActionKind.add;
  }
  if (!local.present) {
    return PushActionKind.delete;
  }
  return switch ((remote.ahead, remote.behind)) {
    (null, _) || (_, null) => null,
    (RefDistance(lower: 0), _) => PushActionKind.forward,
    (_, RefDistance(lower: 0)) => PushActionKind.backward,
    _ => PushActionKind.sideways,
  };
}

/// A conflicted ref is there, but names no single commit.
bool _conflicted(_Ref ref) => ref.present && ref.target == null;

Iterable<_Ref> _refs(List<Bookmark> bookmarks, List<Tag> tags) sync* {
  for (final Bookmark(:name, :kind, :synced, :target, :targetCommitId, :conflicted, :targetPrefixLen, :targetOffset)
      in bookmarks) {
    final RemoteBookmark? remote = switch (kind) {
      RemoteBookmark() => kind,
      LocalBookmark() => null,
    };
    yield (
      key: (kind: PushRefKind.bookmark, name: name),
      remote: remote?.remoteName,
      tracked: remote?.tracked ?? false,
      ahead: remote?.ahead,
      behind: remote?.behind,
      synced: synced,
      present: target != null,
      target: conflicted ? null : _target(target, targetCommitId, targetPrefixLen, targetOffset),
    );
  }
  for (final Tag(:name, :kind, :synced, :target, :targetCommitId, :conflicted, :targetPrefixLen, :targetOffset)
      in tags) {
    final RemoteTag? remote = switch (kind) {
      RemoteTag() => kind,
      LocalTag() => null,
    };
    yield (
      key: (kind: PushRefKind.tag, name: name),
      remote: remote?.remoteName,
      tracked: remote?.tracked ?? false,
      ahead: null,
      behind: null,
      synced: synced,
      present: target != null,
      target: conflicted ? null : _target(target, targetCommitId, targetPrefixLen, targetOffset),
    );
  }
}

PushLineTarget? _target(String? change, String? commit, int prefix, int? offset) => change == null || commit == null
    ? null
    : (change: ZsChangeId(change, prefix: prefix, offset: offset), commit: commit);
