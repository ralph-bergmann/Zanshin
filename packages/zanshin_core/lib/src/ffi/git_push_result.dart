// SPDX-License-Identifier: MIT

import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../worker/worker_response.dart';
import 'bindings.dart';
import 'change.dart' show decodeChangeOffsetInternal;
import 'envelope_zanshin.ffi_generated.dart' as fbs;
import 'precondition.dart' show decodeEnvelopeErrorInternal;
import 'request_bytes.dart';
import 'zanshin_warning.dart';

// This file owns the Dart half of Story 9.20's push: the `zanshin_git_push`
// adapter, the `GitPushResult` model and its decoder. `dart:ffi` stays inside
// `ffi/` — only the worker isolate calls the adapter.

// ── FFI adapter ──────────────────────────────────────────────────────────────

/// Call `zanshin_git_push` with the raw `u64` handle and a `GitPushRequest`
/// request buffer, and return the FlatBuffers `Envelope` bytes (Story 9.20) —
/// the CLI's `jj git push` with every parameter passed through.
///
/// [remotes] is `--remote` (`null` = not given: `git.push`, else the only
/// remote, else `origin`); [bookmarks] / [tags] are `-b` / `-t` patterns;
/// [all] / [tracked] / [deleted] the bulk modes; [allowEmptyDescription] /
/// [allowPrivate] / [allowConflicts] the commit-check overrides; [revisions]
/// is `-r`, [changes] `-c`, [named] `--named NAME=REVISION`; [dryRun] plans
/// without pushing; [options] are `--option` push options. Progress rides the
/// event sink as `operation: "push"`. [cancelToken] (Story 9.52) is `0` (not
/// cancellable) or a token from `zanshinNetworkToken`; a cancel stops the push
/// before the next remote and is reported as data
/// ([PushFailureKind.cancelled]). [trackBookmarks] / [trackTags] are no CLI
/// flags: `NAME@REMOTE` symbols a dry run tracks before it plans, nothing
/// written; the refs named in [bookmarks] / [tags] are then planned as after
/// `jj bookmark track` / `jj tag track`. Refused (`jj.invalid_input`) without
/// [dryRun], with [all] / [tracked] / [deleted], naming a pattern or with a
/// symbol that does not parse.
Uint8List zanshinGitPush(
  int rawHandle, {
  List<String>? remotes,
  List<String> bookmarks = const [],
  List<String> tags = const [],
  bool all = false,
  bool tracked = false,
  bool deleted = false,
  bool allowEmptyDescription = false,
  bool allowPrivate = false,
  bool allowConflicts = false,
  List<String> revisions = const [],
  List<String> changes = const [],
  List<String> named = const [],
  bool dryRun = false,
  List<String> options = const [],
  int cancelToken = 0,
  List<String> trackBookmarks = const [],
  List<String> trackTags = const [],
}) {
  _rejectGitPushNuls(remotes, bookmarks, tags, revisions, changes, named, options, trackBookmarks, trackTags);
  final Uint8List request = fbs.GitPushRequestObjectBuilder(
    kind: fbs.RequestKind.GitPush,
    remotes: remotes,
    bookmarks: bookmarks,
    tags: tags,
    all: all,
    tracked: tracked,
    deleted: deleted,
    allowEmptyDescription: allowEmptyDescription,
    allowPrivate: allowPrivate,
    allowConflicts: allowConflicts,
    revisions: revisions,
    changes: changes,
    named: named,
    dryRun: dryRun,
    options: options,
    cancelToken: cancelToken,
    trackBookmarks: trackBookmarks,
    trackTags: trackTags,
  ).toBytes();
  return callWithRequest(request, (ptr, len) => zanshin_git_push(rawHandle, ptr, len));
}

// ── Dart models ──────────────────────────────────────────────────────────────

/// Outcome of `gitPush` (mirrors `zanshin_jj::GitPushOutcome`). A push that
/// fails once the network is involved is DATA here ([failure]), not an error.
final class GitPushResult {
  const GitPushResult({
    required this.remotes,
    required this.createdBookmarks,
    required this.hints,
    required this.nothingChanged,
    required this.dryRun,
    required this.recorded,
    required this.newOpId,
    this.signing,
    this.signPlan,
    this.description,
    this.failure,
    this.warnings = const [],
  });

  /// One entry per matched remote, sorted by name.
  final List<PushRemote> remotes;

  /// The bookmarks `--change` created.
  final List<PushCreatedBookmark> createdBookmarks;

  /// Hints to show verbatim.
  final List<String> hints;

  /// What signing before the push did; `null` when it signed nothing.
  final PushSigning? signing;

  /// What the real push would sign and skip; only on a dry run with an update
  /// to push, no abort and a `revsets.git-sign-on-push` that reads, parses and
  /// evaluates (empty lists for the default `none()`), else `null`.
  final PushSignPlan? signPlan;

  /// The CLI's "Nothing changed." of a real push; a dry run with nothing to push
  /// sets only [dryRun].
  final bool nothingChanged;

  /// This was a plan.
  final bool dryRun;

  /// An operation was written.
  final bool recorded;

  /// The operation's description; `null` when nothing changed.
  final String? description;

  /// The operation-log head after the call.
  final String newOpId;

  /// The failure; `null` on full success.
  final PushFailure? failure;

  /// The call's warnings; empty when there were none.
  final List<ZanshinWarning> warnings;
}

/// Which kind of ref a push row moves.
enum PushRefKind {
  /// A bookmark (`refs/heads/…` on the remote).
  bookmark,

  /// A tag (`refs/tags/…` on the remote).
  tag,
}

/// What the push does with a row.
enum PushPath {
  /// The ref is pushed (a dry run: would be).
  push,

  /// A skipping mode (bare, `-r`, `--all`, `--tracked`, `--deleted`) refused
  /// the ref and warned; the rest goes on.
  skip,

  /// An explicitly named ref was refused — a dry run's plan only (the real run
  /// answers an error envelope).
  abort,
}

/// Where a row ended after the push.
enum PushRefStatus {
  /// The push did not reach this ref (a dry run, a skipped row, or the push
  /// stopped before this remote).
  notReached,

  /// Pushed.
  pushed,

  /// The remote's ref moved since the last fetch (the lease failed).
  leaseRejected,

  /// The remote refused the update (e.g. a hook).
  remoteRejected,
}

/// How a push did not fully succeed.
enum PushFailureKind {
  /// A dry run's explicit ref refusal.
  refRefused,

  /// A dry run's explicit commit rejection.
  commitRejected,

  /// "Failed to push some bookmarks" — possibly recorded.
  someRefsFailed,

  /// The push stopped at a remote, nothing recorded; or a step after the push
  /// loop failed, and [GitPushResult.recorded] says whether the operation was
  /// written.
  pushError,

  /// The push's cancel was requested (Story 9.52): it stopped before the next
  /// remote, nothing recorded; [PushRemote.finished] says which remotes
  /// already got their refs.
  cancelled,
}

/// Which refusal a ref got (Story 11.22).
enum PushRefusalKind {
  /// The local bookmark or tag is conflicted.
  localConflicted,

  /// The remote-tracking ref is conflicted.
  remoteConflicted,

  /// An untracked remote ref of that name exists.
  remoteUntracked,

  /// The push would create a new remote ref the mode does not allow.
  newRemote,

  /// The push would delete the remote ref, which the mode does not allow.
  deleted,
}

/// One reason a commit check rejects a commit (Story 11.22).
enum PushRejectReason {
  /// "has no description".
  noDescription,

  /// "has no author and/or committer set".
  noAuthor,

  /// "has conflicts".
  conflicts,

  /// "is private".
  private,
}

/// How an untracked remote ref relates to the local ref of the same name, by
/// ancestry: the case tracking takes when it merges the two.
enum PushUntracked {
  /// Both point to the same commit.
  equal,

  /// The local ref descends from the remote one: after tracking, the push
  /// moves it forward.
  localAhead,

  /// The remote ref descends from the local one: tracking leaves nothing to
  /// push.
  remoteAhead,

  /// Neither is an ancestor of the other: tracking leaves the local ref
  /// conflicted.
  diverged,
}

/// Which move [PushRef.action] names.
enum PushActionKind {
  /// "add to …": the remote has no such ref yet.
  add,

  /// "move forward from … to …": the new commit descends from the old one.
  forward,

  /// "move backward from … to …": the old commit descends from the new one.
  backward,

  /// "move sideways from … to …": neither descends from the other.
  sideways,

  /// "delete from …".
  delete,
}

/// A refusal of a ref, verbatim from the CLI.
final class PushRefusal {
  const PushRefusal({required this.kind, required this.message, this.hint});

  /// Which refusal it is.
  final PushRefusalKind kind;

  /// The CLI's message.
  final String message;

  /// The CLI's hint, when it gives one.
  final String? hint;
}

/// A commit a ref would push that is not ready (no description, no author, a
/// conflict, private, …).
final class PushCommitRejection {
  const PushCommitRejection({
    required this.commitId,
    required this.reasons,
    required this.message,
    this.reasonKinds = const [],
    this.workingCopy = false,
    this.hints = const [],
  });

  /// The rejected commit, full hex.
  final String commitId;

  /// The reasons, the CLI's words ("has no description", …).
  final List<String> reasons;

  /// The same reasons as kinds, index for index.
  final List<PushRejectReason> reasonKinds;

  /// The rejected commit is the workspace's working-copy commit (`@`).
  final bool workingCopy;

  /// The CLI's message ("Won't push commit … since it …").
  final String message;

  /// The CLI's hints.
  final List<String> hints;
}

/// One ref a push moves on one remote.
final class PushRef {
  const PushRef({
    required this.kind,
    required this.name,
    required this.path,
    required this.status,
    this.before,
    this.after,
    this.beforeChangeId,
    this.beforeChangePrefixLen = 0,
    this.beforeChangeOffset,
    this.afterChangeId,
    this.afterChangePrefixLen = 0,
    this.afterChangeOffset,
    this.action,
    this.actionKind,
    this.refusal,
    this.explicitRefusal,
    this.rejection,
    this.untracked,
    this.statusReason,
  });

  /// Bookmark or tag.
  final PushRefKind kind;

  /// The ref's name.
  final String name;

  /// The remote's target, full hex; `null` when absent there, or for a ref
  /// refused as conflicted or untracked — except an untracked one whose local
  /// ref is ahead ([PushUntracked.localAhead]).
  final String? before;

  /// The pushed target, full hex; `null` for a deletion, or for a ref refused
  /// as conflicted or untracked — except an untracked one whose local ref is
  /// ahead.
  final String? after;

  /// The change id of [before] (reverse hex); `null` with it.
  final String? beforeChangeId;

  /// The length of [beforeChangeId]'s shortest unique prefix (0 without one).
  final int beforeChangePrefixLen;

  /// The `/n` jj prints after [beforeChangeId]: only when [before] is divergent or hidden.
  final int? beforeChangeOffset;

  /// The change id of [after] (reverse hex); `null` with it.
  final String? afterChangeId;

  /// The length of [afterChangeId]'s shortest unique prefix (0 without one).
  final int afterChangePrefixLen;

  /// The `/n` jj prints after [afterChangeId]: only when [after] is divergent or hidden.
  final int? afterChangeOffset;

  /// jj's words: "move forward from … to …", "add to …", "delete from …"; `null` for a
  /// ref refused as conflicted or untracked.
  final String? action;

  /// Which move [action] names; null exactly when [action] is null.
  final PushActionKind? actionKind;

  /// Push, skip or abort.
  final PushPath path;

  /// Why the mode refused the ref; `null` when it did not.
  final PushRefusal? refusal;

  /// What naming the ref explicitly (`-b` / `-t`) would get; `null` = the ref
  /// can be pushed explicitly.
  final PushRefusal? explicitRefusal;

  /// The commit check's rejection; `null` when the commit is ready.
  final PushCommitRejection? rejection;

  /// For a ref refused as [PushRefusalKind.remoteUntracked] whose two targets
  /// are single commits: how they relate; `null` otherwise.
  final PushUntracked? untracked;

  /// Where the row ended.
  final PushRefStatus status;

  /// The remote's reason for a rejected row.
  final String? statusReason;
}

/// A ref by kind and name.
final class PushRefName {
  const PushRefName({required this.kind, required this.name});

  /// Bookmark or tag.
  final PushRefKind kind;

  /// The ref's name.
  final String name;
}

/// The push to one remote.
final class PushRemote {
  const PushRemote({
    required this.name,
    required this.refs,
    required this.alreadyMatches,
    required this.finished,
    this.error,
  });

  /// The remote's name.
  final String name;

  /// The rows, in the CLI's order.
  final List<PushRef> refs;

  /// Explicit refs already where the push would put them ("Bookmark N@R
  /// already matches N").
  final List<PushRefName> alreadyMatches;

  /// The push to this remote ran.
  final bool finished;

  /// The error that stopped the push here; `null` when none did.
  final String? error;
}

/// A bookmark `--change` created.
final class PushCreatedBookmark {
  const PushCreatedBookmark({required this.name, required this.changeId});

  /// The bookmark's name (`push-…`).
  final String name;

  /// The change it points at.
  final String changeId;
}

/// What signing before the push did (`revsets.git-sign-on-push`).
final class PushSigning {
  const PushSigning({required this.updatedSignatures, required this.rebasedDescendants});

  /// Commits signed.
  final int updatedSignatures;

  /// Descendants rebased onto the signed commits.
  final int rebasedDescendants;
}

/// A commit `revsets.git-sign-on-push` names that is, or would stay, unsigned:
/// one of a push's signing sets, or a commit a tag would make immutable.
final class UnsignedCommit {
  const UnsignedCommit({
    required this.commitId,
    required this.changeId,
    required this.changePrefixLen,
    this.changeOffset,
  });

  /// The full commit id (hex).
  final String commitId;

  /// The change id (reverse hex).
  final String changeId;

  /// The length of the change id's shortest unique prefix.
  final int changePrefixLen;

  /// The `/n` jj prints after the change id: only for a divergent or hidden commit.
  final int? changeOffset;
}

/// What the real push would sign, from a dry run: the commits to push that
/// `revsets.git-sign-on-push` names.
final class PushSignPlan {
  const PushSignPlan({required this.toSign, required this.skipped});

  /// The mutable commits to push the revset names: the push signs them.
  final List<UnsignedCommit> toSign;

  /// The immutable commits to push the revset names: the push skips them and
  /// they go out unsigned. Complete.
  final List<UnsignedCommit> skipped;
}

/// How a push did not fully succeed.
final class PushFailure {
  const PushFailure({required this.kind, required this.message, this.hint});

  /// The failure's kind.
  final PushFailureKind kind;

  /// The CLI's message.
  final String message;

  /// The CLI's hint, when it gives one.
  final String? hint;
}

// ── Decoder ──────────────────────────────────────────────────────────────────

/// Decode a `GitPushResult` `Envelope` buffer into a [GitPushResult].
///
/// Exposed for decode-contract tests with synthetic buffers; production calls
/// go through `ZanshinWorker.gitPush`.
@visibleForTesting
GitPushResult decodeGitPushResultEnvelope(Uint8List bytes) => decodeGitPushResultEnvelopeInternal(bytes);

/// Internal decoder used by production code in `zanshin_worker.dart`.
GitPushResult decodeGitPushResultEnvelopeInternal(Uint8List bytes) {
  final env = fbs.Envelope(bytes);
  if (!env.ok) {
    throw decodeEnvelopeErrorInternal(env);
  }
  final Object? payload = env.data;
  if (payload is! fbs.GitPushResult) {
    throw ZanshinFfiException('ffi.unknown', 'expected GitPushResult payload, got ${env.dataType}');
  }
  final fbs.PushSigning? signing = payload.signing;
  final fbs.PushFailure? failure = payload.failure;
  return GitPushResult(
    remotes: [for (final remote in payload.remotes ?? const <fbs.PushRemote>[]) _remote(remote)],
    createdBookmarks: [
      for (final created in payload.createdBookmarks ?? const <fbs.PushCreatedBookmark>[])
        PushCreatedBookmark(
          name: created.name ?? _missing('created_bookmarks.name'),
          changeId: created.changeId ?? _missing('created_bookmarks.change_id'),
        ),
    ],
    hints: List.unmodifiable(payload.hints ?? const <String>[]),
    signing: signing == null
        ? null
        : PushSigning(updatedSignatures: signing.updatedSignatures, rebasedDescendants: signing.rebasedDescendants),
    signPlan: switch (payload.signPlan) {
      null => null,
      final fbs.PushSignPlan plan => PushSignPlan(
        toSign: decodeUnsignedCommitsInternal(plan.toSign),
        skipped: decodeUnsignedCommitsInternal(plan.skipped),
      ),
    },
    nothingChanged: payload.nothingChanged,
    dryRun: payload.dryRun,
    recorded: payload.recorded,
    description: payload.description,
    newOpId: payload.newOpId ?? _missing('new_op_id'),
    failure: failure == null
        ? null
        : PushFailure(
            kind: _failureKind(failure.kind),
            message: failure.message ?? _missing('failure.message'),
            hint: failure.hint,
          ),
    warnings: decodeEnvelopeWarningsInternal(env),
  );
}

/// The `[UnsignedCommit]` vector of a sign plan or a tag read (Story 11.30);
/// absent is empty.
List<UnsignedCommit> decodeUnsignedCommitsInternal(List<fbs.UnsignedCommit>? commits) => [
  for (final commit in commits ?? const <fbs.UnsignedCommit>[])
    UnsignedCommit(
      // The ids are the row's identity: an absent field is corruption.
      commitId: commit.commitId ?? (throw const ZanshinFfiException('ffi.unknown', 'UnsignedCommit missing commit_id')),
      changeId: commit.changeId ?? (throw const ZanshinFfiException('ffi.unknown', 'UnsignedCommit missing change_id')),
      changePrefixLen: commit.changePrefixLen,
      changeOffset: decodeChangeOffsetInternal(commit.changeOffset),
    ),
];

/// [zanshinGitPush]'s interior-NUL backstop, one list after the other in the parameters' order, so
/// the first offending list names the error.
void _rejectGitPushNuls(
  List<String>? remotes,
  List<String> bookmarks,
  List<String> tags,
  List<String> revisions,
  List<String> changes,
  List<String> named,
  List<String> options,
  List<String> trackBookmarks,
  List<String> trackTags,
) {
  rejectInteriorNuls(remotes ?? const [], 'remotes');
  rejectInteriorNuls(bookmarks, 'bookmarks');
  rejectInteriorNuls(tags, 'tags');
  rejectInteriorNuls(revisions, 'revisions');
  rejectInteriorNuls(changes, 'changes');
  rejectInteriorNuls(named, 'named');
  rejectInteriorNuls(options, 'options');
  rejectInteriorNuls(trackBookmarks, 'trackBookmarks');
  rejectInteriorNuls(trackTags, 'trackTags');
}

PushRemote _remote(fbs.PushRemote remote) => PushRemote(
  name: remote.name ?? _missing('remotes.name'),
  refs: [for (final row in remote.refs ?? const <fbs.PushRef>[]) _ref(row)],
  alreadyMatches: [
    for (final name in remote.alreadyMatches ?? const <fbs.PushRefName>[])
      PushRefName(kind: _kind(name.kind), name: name.name ?? _missing('already_matches.name')),
  ],
  finished: remote.finished,
  error: remote.error,
);

PushRef _ref(fbs.PushRef row) {
  final fbs.PushCommitRejection? rejection = row.rejection;
  return PushRef(
    kind: _kind(row.kind),
    name: row.name ?? _missing('refs.name'),
    before: row.before,
    after: row.after,
    beforeChangeId: row.beforeChangeId,
    beforeChangePrefixLen: row.beforeChangePrefixLen,
    beforeChangeOffset: decodeChangeOffsetInternal(row.beforeChangeOffset),
    afterChangeId: row.afterChangeId,
    afterChangePrefixLen: row.afterChangePrefixLen,
    afterChangeOffset: decodeChangeOffsetInternal(row.afterChangeOffset),
    action: row.action,
    actionKind: _actionKind(row.actionKind),
    path: _path(row.path),
    refusal: _refusal(row.refusal),
    explicitRefusal: _refusal(row.explicitRefusal),
    rejection: rejection == null
        ? null
        : PushCommitRejection(
            commitId: rejection.commitId ?? _missing('rejection.commit_id'),
            reasons: List.unmodifiable(rejection.reasons ?? const <String>[]),
            reasonKinds: [for (final kind in rejection.reasonKinds ?? const <fbs.PushRejectReason>[]) _reason(kind)],
            workingCopy: rejection.workingCopy,
            message: rejection.message ?? _missing('rejection.message'),
            hints: List.unmodifiable(rejection.hints ?? const <String>[]),
          ),
    untracked: _untracked(row.untracked),
    status: _status(row.status),
    statusReason: row.statusReason,
  );
}

PushUntracked? _untracked(fbs.PushUntracked untracked) => switch (untracked) {
  fbs.PushUntracked.None => null,
  fbs.PushUntracked.Equal => PushUntracked.equal,
  fbs.PushUntracked.LocalAhead => PushUntracked.localAhead,
  fbs.PushUntracked.RemoteAhead => PushUntracked.remoteAhead,
  fbs.PushUntracked.Diverged => PushUntracked.diverged,
};

PushActionKind? _actionKind(fbs.PushActionKind kind) => switch (kind) {
  fbs.PushActionKind.None => null,
  fbs.PushActionKind.Add => PushActionKind.add,
  fbs.PushActionKind.Forward => PushActionKind.forward,
  fbs.PushActionKind.Backward => PushActionKind.backward,
  fbs.PushActionKind.Sideways => PushActionKind.sideways,
  fbs.PushActionKind.Delete => PushActionKind.delete,
};

PushRefusal? _refusal(fbs.PushRefusal? refusal) => refusal == null
    ? null
    : PushRefusal(
        kind: _refusalKind(refusal.kind),
        message: refusal.message ?? _missing('refusal.message'),
        hint: refusal.hint,
      );

PushRefusalKind _refusalKind(fbs.PushRefusalKind kind) => switch (kind) {
  fbs.PushRefusalKind.LocalConflicted => PushRefusalKind.localConflicted,
  fbs.PushRefusalKind.RemoteConflicted => PushRefusalKind.remoteConflicted,
  fbs.PushRefusalKind.RemoteUntracked => PushRefusalKind.remoteUntracked,
  fbs.PushRefusalKind.NewRemote => PushRefusalKind.newRemote,
  fbs.PushRefusalKind.Deleted => PushRefusalKind.deleted,
};

PushRejectReason _reason(fbs.PushRejectReason reason) => switch (reason) {
  fbs.PushRejectReason.NoDescription => PushRejectReason.noDescription,
  fbs.PushRejectReason.NoAuthor => PushRejectReason.noAuthor,
  fbs.PushRejectReason.Conflicts => PushRejectReason.conflicts,
  fbs.PushRejectReason.Private => PushRejectReason.private,
};

PushRefKind _kind(fbs.PushRefKind kind) => switch (kind) {
  fbs.PushRefKind.Bookmark => PushRefKind.bookmark,
  fbs.PushRefKind.Tag => PushRefKind.tag,
};

PushPath _path(fbs.PushPath path) => switch (path) {
  fbs.PushPath.Push => PushPath.push,
  fbs.PushPath.Skip => PushPath.skip,
  fbs.PushPath.Abort => PushPath.abort,
};

PushRefStatus _status(fbs.PushRefStatus status) => switch (status) {
  fbs.PushRefStatus.NotReached => PushRefStatus.notReached,
  fbs.PushRefStatus.Pushed => PushRefStatus.pushed,
  fbs.PushRefStatus.LeaseRejected => PushRefStatus.leaseRejected,
  fbs.PushRefStatus.RemoteRejected => PushRefStatus.remoteRejected,
};

PushFailureKind _failureKind(fbs.PushFailureKind kind) => switch (kind) {
  fbs.PushFailureKind.RefRefused => PushFailureKind.refRefused,
  fbs.PushFailureKind.CommitRejected => PushFailureKind.commitRejected,
  fbs.PushFailureKind.SomeRefsFailed => PushFailureKind.someRefsFailed,
  fbs.PushFailureKind.PushError => PushFailureKind.pushError,
  fbs.PushFailureKind.Cancelled => PushFailureKind.cancelled,
};

Never _missing(String field) => throw ZanshinFfiException('ffi.unknown', 'GitPushResult payload is missing its $field');
