// SPDX-License-Identifier: MIT

import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';

import 'fake_remote_sync.dart';

const _untracked = PushRefusal(
  kind: PushRefusalKind.remoteUntracked,
  message: 'Non-tracking remote bookmark main@origin exists',
  hint: 'Run `jj bookmark track main@origin` to import the remote bookmark.',
);

const _conflicted = PushRefusal(
  kind: PushRefusalKind.localConflicted,
  message: 'Bookmark main is conflicted',
  hint: 'Run `jj bookmark list` to inspect, and use `jj bookmark set` to fix it up.',
);

const _fresh = PushRefusal(
  kind: PushRefusalKind.newRemote,
  message: 'Refusing to create new remote bookmark fresh@origin',
  hint: 'Run `jj bookmark track fresh@origin` and try again.',
);

/// Ralph's repository, as the real worker plans it (`test/conformance/remote_sync_conformance_test.dart` checks the
/// bare, tracked, all and deleted modes): `fresh` new, which the bare push skips and `--all` or naming it pushes, and
/// `main` one commit ahead of an untracked `main@origin` — refused with the ancestry class `localAhead` and the forward
/// move tracking leads to — until the fake saw the Track; tracked, `main` moves forward.
PushAnswer ralph(FakeRemoteSync sync) =>
    (request) => _ralphsPlan(
      request,
      tracked: sync.log.contains('track main@origin'),
      untrackedMain: pushRef(
        'main',
        path: PushPath.skip,
        refusal: _untracked,
        explicitRefusal: _untracked,
        untracked: PushUntracked.localAhead,
      ),
      trackedMain: pushRef('main'),
    );

/// Ralph's repository with an untracked `main@origin` whose target is a conflict, not a single commit: the bridge
/// sends no ancestry class and no move for it (`refused_update` in crates/zanshin-jj/src/push.rs), so the sheet shows
/// jj's refusal and the Track fix-it. Tracking merges the conflicted target into the local `main`, so the push then
/// refuses the local bookmark as conflicted (`a_conflicted_untracked_remote_ref_has_no_class` in
/// crates/zanshin-jj/tests/it/push.rs checks both plans against the bridge).
PushAnswer ralphUnclassified(FakeRemoteSync sync) =>
    (request) => _ralphsPlan(
      request,
      tracked: sync.log.contains('track main@origin'),
      untrackedMain: pushRef(
        'main',
        action: null,
        actionKind: null,
        path: PushPath.skip,
        refusal: _untracked,
        explicitRefusal: _untracked,
      ),
      trackedMain: pushRef(
        'main',
        action: null,
        actionKind: null,
        path: PushPath.skip,
        refusal: _conflicted,
        explicitRefusal: _conflicted,
      ),
    );

/// The plan of [request]: `fresh`, then `main` as [untrackedMain] or, when [tracked], [trackedMain].
GitPushResult _ralphsPlan(
  PushRequest request, {
  required bool tracked,
  required PushRef untrackedMain,
  required PushRef trackedMain,
}) {
  final main = tracked ? trackedMain : untrackedMain;
  final PushRef fresh = pushRef(
    'fresh',
    action: 'add to 2d0dbb65bad8',
    actionKind: PushActionKind.add,
    path: request.mode == PushMode.bare ? PushPath.skip : PushPath.push,
    refusal: request.mode == PushMode.bare ? _fresh : null,
  );
  return pushResult(<String, List<PushRef>>{
    'origin': switch (request.mode) {
      PushMode.bare || PushMode.all => <PushRef>[fresh, main],
      PushMode.tracked => <PushRef>[if (tracked) main],
      PushMode.deleted => const <PushRef>[],
      PushMode.custom => <PushRef>[fresh, main].where((ref) => request.bookmarks.contains(ref.name)).toList(),
    },
  });
}
