// SPDX-License-Identifier: MIT

import 'package:zanshin/src/features/sync/push_sheet_model.dart' show PushAllow;
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';

import 'fake_bookmark_list.dart' show localRow, remoteRow;
import 'fake_graph_search_source.dart' show localTag, remoteTag;
import 'fake_remote_sync.dart';

/// What a real push of `request` answers in place of `result`, its full success.
typedef PushReply = GitPushResult Function(PushRequest request, GitPushResult result);

/// Where a remote has a bookmark or tag of [PushRepo], seen from the local one. A remote that never had it has none.
enum OnRemote {
  /// Tracked, on the same commit.
  synced(tracked: true),

  /// Tracked, on an older commit.
  older(tracked: true, action: PushActionKind.forward),

  /// Tracked before it exists there (`jj bookmark track` of a new one).
  pending(tracked: true, action: PushActionKind.add),

  /// Tracked, and its target there is a conflict.
  conflicted(tracked: true),

  /// Not tracked, on the same commit.
  untrackedEqual(tracked: false, untracked: PushUntracked.equal),

  /// Not tracked, on an older commit.
  untrackedOlder(tracked: false, action: PushActionKind.forward, untracked: PushUntracked.localAhead),

  /// Not tracked, on a newer commit.
  untrackedNewer(tracked: false, untracked: PushUntracked.remoteAhead),

  /// Not tracked, and neither commit descends from the other.
  untrackedDiverged(tracked: false, untracked: PushUntracked.diverged),

  /// Not tracked, and its target there is a conflict: the bridge compares no conflict.
  untrackedConflicted(tracked: false);

  const OnRemote({required this.tracked, this.action, this.untracked});

  /// Whether the local ref tracks it.
  final bool tracked;

  /// The move the bridge names; null for none.
  final PushActionKind? action;

  /// How the bridge compares it with the local ref.
  final PushUntracked? untracked;

  /// Whether its target is a conflict.
  bool get isConflict => this == conflicted || this == untrackedConflicted;
}

/// A local bookmark or tag of [PushRepo].
class RepoRef {
  /// [name] as it is [on] the remotes; its commit is refused for [rejection], with [rejectedOn] by those remotes alone.
  /// The bare push does not reach it on the remotes in [outside], as `revsets.git-push` is another set for each remote.
  RepoRef(
    this.name, {
    this.kind = PushRefKind.bookmark,
    Map<String, OnRemote> on = const <String, OnRemote>{},
    this.outside = const <String>{},
    this.rejection,
    this.rejectedOn,
  }) : on = <String, OnRemote>{...on};

  /// Its name.
  final String name;

  /// Bookmark or tag.
  final PushRefKind kind;

  /// Where each remote has it; a track and a push change it.
  final Map<String, OnRemote> on;

  /// The remotes whose bare push leaves it out.
  final Set<String> outside;

  /// Why jj refuses its commit.
  final PushCommitRejection? rejection;

  /// The remotes that do not have the refused commit: jj checks only what a push adds to a remote. Null for every one.
  final Set<String>? rejectedOn;

  /// Whether it tracks any remote.
  bool get tracks => on.values.any((state) => state.tracked);

  /// Another one like it, for a dry run to track.
  RepoRef copy() => RepoRef(name, kind: kind, on: on, outside: outside, rejection: rejection, rejectedOn: rejectedOn);
}

/// A repository with [refs] and several remotes, whose plans, tracks and pushes follow jj's rules (`plan_push` in
/// crates/zanshin-jj/src/push.rs; `test/conformance/remote_sync_conformance_test.dart` compares the plans). The rule this
/// is for: a named ref is created on a remote only while it tracks none at all.
class PushRepo extends FakeRemoteSync {
  /// The repository with [refs] in jj's order; every one of [remotes] is a default push remote.
  PushRepo(this.refs, {List<String> remotes = const <String>['origin', 'upstream']}) {
    names = remotes;
    pushRemoteNames = remotes;
    pushAnswer = _answer;
  }

  /// The bookmarks and tags.
  final List<RepoRef> refs;

  /// What a real push answers; it may throw jj's refusal.
  PushReply answerPush = (_, result) => result;

  var _pushed = 0;

  @override
  List<Bookmark> get bookmarkRows => <Bookmark>[
    for (final RepoRef ref in refs)
      if (ref.kind == PushRefKind.bookmark) ..._bookmarksOf(ref),
  ];

  @override
  List<Tag> get tagRows => <Tag>[
    for (final RepoRef ref in refs)
      if (ref.kind == PushRefKind.tag) ..._tagsOf(ref),
  ];

  /// What every remote has now: `<remote> <name>`, as far as it has the local commit.
  Set<String> get onRemotes => <String>{
    for (final RepoRef ref in refs)
      for (final MapEntry<String, OnRemote>(key: remote, value: state) in ref.on.entries)
        if (state == OnRemote.synced) '$remote ${ref.name}',
  };

  @override
  NetworkOperation<GitPushResult> push(PushRequest request) {
    final NetworkOperation<GitPushResult> operation = super.push(request);
    return request.dryRun
        ? operation
        : NetworkOperation<GitPushResult>(
            result: operation.result.then((result) => _record(request, result)),
            progress: operation.progress,
            cancel: operation.cancel,
          );
  }

  @override
  Future<void> track(List<String> symbols) async {
    await super.track(symbols);
    _track(refs, PushRefKind.bookmark, symbols);
  }

  @override
  Future<void> trackTags(List<String> symbols) async {
    await super.trackTags(symbols);
    _track(refs, PushRefKind.tag, symbols);
  }

  GitPushResult _answer(PushRequest request) {
    if (_namesOf(request).where(_has).firstOrNull case final String name) {
      throw ZanshinFfiException.withReport(
        'jj.bookmark_exists',
        name,
        precondition: null,
        warnings: const <ZanshinWarning>[],
        hints: <String>["Use 'jj bookmark move' to move it, and 'jj git push -b $name' to push it"],
      );
    }
    final planned = <RepoRef>[
      for (final String name in _bookmarksFor(request))
        if (!_has(name)) RepoRef(name),
      for (final ref in refs) ref.copy(),
    ];
    _track(planned, PushRefKind.bookmark, request.trackBookmarks);
    _track(planned, PushRefKind.tag, request.trackTags);
    final rows = <String, List<PushRef>>{
      for (final String remote in request.remotes ?? pushRemoteNames)
        remote: <PushRef>[for (final ref in planned) ?_row(ref, remote, request)],
    };
    final PushRef? refused = rows.values.expand((refs) => refs).where((ref) => ref.path == PushPath.abort).firstOrNull;
    return request.dryRun ? _plan(request, rows, refused) : answerPush(request, _run(rows, refused));
  }

  /// The dry run's answer: [rows], failed if jj would not push for [refused].
  GitPushResult _plan(PushRequest request, Map<String, List<PushRef>> rows, PushRef? refused) => pushResult(
    rows,
    created: <PushCreatedBookmark>[
      if (request.changes.isNotEmpty && !_has(_generated))
        const PushCreatedBookmark(name: _generated, changeId: 'ovknlmro'),
    ],
    failure: refused == null
        ? null
        : PushFailure(
            kind: refused.refusal == null ? PushFailureKind.commitRejected : PushFailureKind.refRefused,
            message: refused.refusal?.message ?? refused.rejection!.message,
            hint: refused.refusal?.hint,
          ),
  );

  /// A push of [rows] that every remote takes; jj refuses it before the network for [refused].
  GitPushResult _run(Map<String, List<PushRef>> rows, PushRef? refused) {
    if (refused != null) {
      throw refused.refusal == null
          ? ZanshinFfiException('jj.push_commit_rejected', refused.rejection!.message)
          : ZanshinFfiException('jj.push_ref_refused', refused.refusal!.message);
    }
    final finished = <String>{
      for (final MapEntry<String, List<PushRef>>(key: remote, value: refs) in rows.entries)
        if (refs.any((ref) => ref.path == PushPath.push)) remote,
    };
    return pushResult(
      <String, List<PushRef>>{
        for (final MapEntry<String, List<PushRef>>(key: remote, value: refs) in rows.entries)
          remote: <PushRef>[
            for (final ref in refs)
              if (ref.path == PushPath.push) withStatus(ref, PushRefStatus.pushed) else ref,
          ],
      },
      finished: finished,
      nothingChanged: finished.isEmpty,
      recorded: finished.isNotEmpty,
      opId: finished.isEmpty ? 'head' : 'push${++_pushed}',
    );
  }

  /// The remotes have what [result] pushed, the bookmarks that [request] creates are here, and the op log has the push,
  /// once jj recorded it.
  GitPushResult _record(PushRequest request, GitPushResult result) {
    if (!result.recorded) {
      return result;
    }
    operationRows.insert(0, pushOperation(result.newOpId));
    for (final String name in _bookmarksFor(request).where((name) => !_has(name)).toList()) {
      final int after = refs.indexWhere((ref) => ref.kind == PushRefKind.tag || ref.name.compareTo(name) > 0);
      refs.insert(after < 0 ? refs.length : after, RepoRef(name));
    }
    for (final PushRemote remote in result.remotes) {
      for (final PushRef row in remote.refs.where((ref) => ref.status == PushRefStatus.pushed)) {
        for (final RepoRef ref in refs.where((ref) => ref.kind == row.kind && ref.name == row.name)) {
          ref.on[remote.name] = OnRemote.synced;
        }
      }
    }
    return result;
  }

  bool _has(String bookmark) => refs.any((ref) => ref.kind == PushRefKind.bookmark && ref.name == bookmark);
}

/// The bookmark name jj generates for the change.
const _generated = 'push-ovknlmro';

/// The operation [id] of an op log; jj writes [description] for a push, and before one that signs
/// `sign commits before push`.
Operation pushOperation(String id, {String description = 'push bookmark main to git remote origin'}) => Operation(
  id: id,
  parentIds: const <String>[],
  timestampMillis: 0,
  tzOffsetMinutes: 0,
  user: 'test',
  host: 'test',
  description: description,
  rootOp: false,
  isSnapshot: false,
  workspaceName: 'default',
);

/// The names that [request] gives to new bookmarks: jj refuses one that exists.
Iterable<String> _namesOf(PushRequest request) => request.named.map((named) => named.split('=').first);

/// The bookmarks of the changes that [request] pushes, which it creates unless they exist.
List<String> _bookmarksFor(PushRequest request) => <String>[
  if (request.changes.isNotEmpty) _generated,
  ..._namesOf(request),
];

typedef _Target = ({String? change, String? commit});

final _Target _new = (change: 'l' * 32, commit: 'b' * 40);
final _Target _old = (change: 'k' * 32, commit: 'a' * 40);

/// What the remote names in [state]: the local commit, else another one, else nothing.
_Target _targetOf(OnRemote state) => switch (state) {
  OnRemote.synced || OnRemote.untrackedEqual => _new,
  OnRemote.pending => (change: null, commit: null),
  _ => _old,
};

/// The local bookmark [ref] and its remote ones, as `jj bookmark list --all-remotes` has them.
List<Bookmark> _bookmarksOf(RepoRef ref) => <Bookmark>[
  localRow(
    ref.name,
    _new.change,
    commit: _new.commit,
    synced: ref.on.values.every((state) => state == OnRemote.synced || !state.tracked),
  ),
  for (final MapEntry<String, OnRemote>(key: remote, value: state) in ref.on.entries)
    remoteRow(
      ref.name,
      remote,
      _targetOf(state).change,
      commit: _targetOf(state).commit,
      tracked: state.tracked,
      synced: state == OnRemote.synced,
      conflicted: state.isConflict,
      ahead: state == OnRemote.older ? const RefDistance(lower: 0, upper: 0) : null,
      behind: state == OnRemote.older ? const RefDistance(lower: 1, upper: 1) : null,
    ),
];

/// The local tag [ref] and its remote ones; jj does not list one that only tracks a remote.
List<Tag> _tagsOf(RepoRef ref) => <Tag>[
  localTag(ref.name, _new.change, commit: _new.commit),
  for (final MapEntry<String, OnRemote>(key: remote, value: state) in ref.on.entries)
    if (state != OnRemote.pending)
      remoteTag(
        ref.name,
        remote,
        _targetOf(state).change!,
        commit: _targetOf(state).commit,
        tracked: state.tracked,
        synced: state == OnRemote.synced,
        conflicted: state.isConflict,
      ),
];

/// The row of [ref] in the plan of [request] for [remote]; null when that names it not, or it has nothing to say.
PushRef? _row(RepoRef ref, String remote, PushRequest request) {
  final OnRemote? state = ref.on[remote];
  if (state == OnRemote.synced || !_asks(request, ref, remote)) {
    return null;
  }
  final PushRefusal? byName = _refusalByName(ref, remote);
  final PushRefusal? refusal = switch (request.mode) {
    // Only a bulk flag creates a ref that jj refuses by name.
    _ when state != null => byName,
    PushMode.bare => _newRemote(ref, remote),
    PushMode.custom => byName,
    PushMode.tracked || PushMode.all || PushMode.deleted => null,
  };
  final bool checked = refusal == null && (ref.rejectedOn?.contains(remote) ?? true);
  final PushCommitRejection? rejection = checked && !_allowed(ref.rejection, request) ? ref.rejection : null;
  return pushRef(
    ref.name,
    kind: ref.kind,
    actionKind: state == null ? PushActionKind.add : state.action,
    path: refusal == null && rejection == null
        ? PushPath.push
        : request.mode == PushMode.custom
        ? PushPath.abort
        : PushPath.skip,
    refusal: refusal,
    explicitRefusal: byName,
    rejection: rejection,
    untracked: state?.untracked,
    // As the lists have it, so a preview and its dry run show the same ids.
    changePrefixLen: 2,
  );
}

/// Whether [request] asks for [ref] on [remote].
bool _asks(PushRequest request, RepoRef ref, String remote) => switch (request.mode) {
  PushMode.custom =>
    (ref.kind == PushRefKind.bookmark ? <String>[..._bookmarksFor(request), ...request.bookmarks] : request.tags)
        .contains(ref.name),
  PushMode.bare => !ref.outside.contains(remote),
  PushMode.tracked => ref.on[remote]?.tracked ?? false,
  PushMode.all => true,
  PushMode.deleted => false,
};

/// Why jj refuses to push [ref] to [remote] by name; null when it does not.
PushRefusal? _refusalByName(RepoRef ref, String remote) {
  final String kind = ref.kind.name;
  final symbol = '${ref.name}@$remote';
  final OnRemote? state = ref.on[remote];
  if (state == null) {
    return ref.tracks ? _newRemote(ref, remote) : null;
  }
  if (!state.tracked) {
    return PushRefusal(
      kind: PushRefusalKind.remoteUntracked,
      message: 'Non-tracking remote $kind $symbol exists',
      hint: ref.kind == PushRefKind.tag ? null : 'Run `jj bookmark track $symbol` to import the remote bookmark.',
    );
  }
  return state != OnRemote.conflicted
      ? null
      : PushRefusal(
          kind: PushRefusalKind.remoteConflicted,
          message: '${ref.kind == PushRefKind.tag ? 'Tag' : 'Bookmark'} $symbol is conflicted',
          hint: 'Run `jj git fetch` to update the conflicted remote $kind.',
        );
}

PushRefusal _newRemote(RepoRef ref, String remote) => PushRefusal(
  kind: PushRefusalKind.newRemote,
  message: 'Refusing to create new remote ${ref.kind.name} ${ref.name}@$remote',
  hint: 'Run `jj ${ref.kind.name} track ${ref.name}@$remote` and try again.',
);

bool _allowed(PushCommitRejection? rejection, PushRequest request) =>
    rejection == null ||
    rejection.reasonKinds.every(
      (reason) => switch (PushAllow.of(reason)) {
        PushAllow.emptyDescription => request.allowEmptyDescription,
        PushAllow.private => request.allowPrivate,
        PushAllow.conflicts => request.allowConflicts,
        null => false,
      },
    );

/// `jj bookmark track` / `jj tag track` of [symbols] in [refs]: an older or equal one is merged into the local ref, which
/// stays; one the remote does not have yet is tracked too.
void _track(List<RepoRef> refs, PushRefKind kind, List<String> symbols) {
  for (final symbol in symbols) {
    final int at = symbol.lastIndexOf('@');
    final String remote = symbol.substring(at + 1);
    for (final RepoRef ref in refs.where((ref) => ref.kind == kind && ref.name == symbol.substring(0, at))) {
      ref.on[remote] = switch (ref.on[remote]) {
        null => OnRemote.pending,
        OnRemote.untrackedEqual => OnRemote.synced,
        OnRemote.untrackedOlder => OnRemote.older,
        final OnRemote state => state,
      };
    }
  }
}
