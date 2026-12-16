// SPDX-License-Identifier: MIT

import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import 'push_sheet_model.dart' show PushRowKey;

/// The commit a ref names on one side: its change id as jj shows it, and its commit id.
typedef PushEarlyTarget = ({ZsChangeId change, String commit});

/// A ref's move on one remote: what the remote has and what it would get. A side that does not exist is null, and so is
/// a conflicted one, which names no single commit.
typedef PushEarlyLine = ({PushEarlyTarget? from, PushEarlyTarget? to});

/// A ref that differs from a chosen remote, with its line per remote it differs on.
typedef PushEarlyRow = ({PushRowKey key, Map<String, PushEarlyLine> lines});

/// One row of the bookmark or the tag list; a null `remote` is the local ref.
typedef _Ref = ({PushRowKey key, String? remote, bool tracked, bool synced, bool present, PushEarlyTarget? target});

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
    final lines = <String, PushEarlyLine>{
      for (final String remote in remotes)
        if (_differs(local, onRemote[(local.key, remote)]))
          remote: (from: onRemote[(local.key, remote)]?.target, to: local.target),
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

/// Whether a push names [local] for the remote whose ref of the same name is [remote] (null: the remote has none). An
/// equal ref the local one does not track counts: the push would track it.
bool _differs(_Ref local, _Ref? remote) =>
    remote == null ? local.present : !remote.synced && (local.present || remote.tracked);

Iterable<_Ref> _refs(List<Bookmark> bookmarks, List<Tag> tags) sync* {
  for (final Bookmark(:name, :kind, :synced, :target, :targetCommitId, :conflicted, :targetPrefixLen, :targetOffset)
      in bookmarks) {
    yield (
      key: (kind: PushRefKind.bookmark, name: name),
      remote: switch (kind) {
        RemoteBookmark(:final String remoteName) => remoteName,
        LocalBookmark() => null,
      },
      tracked: switch (kind) {
        RemoteBookmark(:final bool tracked) => tracked,
        LocalBookmark() => false,
      },
      synced: synced,
      present: target != null,
      target: conflicted ? null : _target(target, targetCommitId, targetPrefixLen, targetOffset),
    );
  }
  for (final Tag(:name, :kind, :synced, :target, :targetCommitId, :conflicted, :targetPrefixLen, :targetOffset)
      in tags) {
    yield (
      key: (kind: PushRefKind.tag, name: name),
      remote: switch (kind) {
        RemoteTag(:final String remoteName) => remoteName,
        LocalTag() => null,
      },
      tracked: switch (kind) {
        RemoteTag(:final bool tracked) => tracked,
        LocalTag() => false,
      },
      synced: synced,
      present: target != null,
      target: conflicted ? null : _target(target, targetCommitId, targetPrefixLen, targetOffset),
    );
  }
}

PushEarlyTarget? _target(String? change, String? commit, int prefix, int? offset) => change == null || commit == null
    ? null
    : (change: ZsChangeId(change, prefix: prefix, offset: offset), commit: commit);
