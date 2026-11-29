// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// What a push of [request] answers.
typedef PushAnswer = GitPushResult Function(PushRequest request);

/// [RemoteSync] for the sync tests (Story 11.8): scripted remotes, a log of every call (`fetch`, `changes <remote>`,
/// and each push's command, a dry run with ` --dry-run`), gates that hold a fetch, a poll or a real push, and
/// controllable progress. Never a real jj call.
class FakeRemoteSync implements RemoteSync {
  /// Every call in order.
  final log = <String>[];

  /// What a remote-change poll answers per remote; a remote not listed has none.
  final changes = <String, List<RemoteRefChange>>{};

  /// The default fetch remotes.
  var fetchRemoteNames = <String>['origin'];

  /// The default push remotes.
  var pushRemoteNames = <String>['origin'];

  /// Every remote.
  var names = <String>['origin'];

  /// The config the sheet names.
  var config = const PushConfig();

  /// What a fetch answers.
  ValueGetter<GitFetchResult> fetchAnswer = fetchResult;

  /// While set, a fetch waits for it.
  Completer<void>? fetchGate;

  /// While set, a poll fails with it.
  ZanshinFfiException? changesError;

  /// While set, a poll waits for it.
  Completer<void>? changesGate;

  /// What a push answers (a dry run too).
  PushAnswer pushAnswer = (_) => pushResult(const <String, List<PushRef>>{});

  /// While set, a real push waits for it.
  Completer<void>? pushGate;

  late ValueChanged<ProgressEvent> _emit;

  /// While set, a track fails with it.
  ZanshinFfiException? trackError;

  /// While set, a track waits for it.
  Completer<void>? trackGate;

  /// While set, reading every remote fails with it.
  ZanshinFfiException? namesError;

  /// While set, a rename fails with it.
  ZanshinFfiException? renameError;

  /// The real pushes, in order.
  List<String> get pushes => <String>[
    for (final String entry in log)
      if (entry.startsWith('jj git push') && !entry.endsWith('--dry-run')) entry,
  ];

  /// Reports [event] as the latest call's progress.
  void emitProgress(ProgressEvent event) => _emit(event);

  @override
  Future<List<String>> fetchRemotes() async => fetchRemoteNames;

  @override
  Future<List<String>> pushRemotes() async => pushRemoteNames;

  @override
  Future<List<String>> remoteNames() async {
    final ZanshinFfiException? error = namesError;
    if (error != null) {
      throw error;
    }
    return names;
  }

  @override
  Future<PushConfig> pushConfig() async => config;

  @override
  NetworkOperation<GitFetchResult> fetch() {
    log.add('fetch');
    return _operation(() async {
      await fetchGate?.future;
      return fetchAnswer();
    });
  }

  @override
  NetworkOperation<WarnedList<RemoteRefChange>> remoteChanges(String remote) {
    log.add('changes $remote');
    return _operation(() async {
      await changesGate?.future;
      final ZanshinFfiException? error = changesError;
      if (error != null) {
        throw error;
      }
      return WarnedList<RemoteRefChange>(changes[remote] ?? const <RemoteRefChange>[], const <ZanshinWarning>[]);
    });
  }

  @override
  Future<void> track(List<String> symbols) async {
    log.add('track ${symbols.join(' ')}');
    await trackGate?.future;
    final ZanshinFfiException? error = trackError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> trackTags(List<String> symbols) async {
    log.add('track tags ${symbols.join(' ')}');
    final ZanshinFfiException? error = trackError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> rename(String oldName, String newName) async {
    log.add('rename $oldName $newName');
    final ZanshinFfiException? error = renameError;
    if (error != null) {
      throw error;
    }
  }

  @override
  NetworkOperation<GitPushResult> push(PushRequest request) {
    log.add(request.toString());
    return _operation(() async {
      if (!request.dryRun) {
        await pushGate?.future;
      }
      return pushAnswer(request);
    });
  }

  NetworkOperation<T> _operation<T>(ValueGetter<Future<T>> run) {
    final controller = StreamController<ProgressEvent>();
    _emit = controller.add;
    // Not awaited: a progress stream nobody listens to never finishes closing.
    final Future<T> result = run().whenComplete(() => unawaited(controller.close()));
    return NetworkOperation<T>(result: result, progress: controller.stream, cancel: () async {});
  }
}

/// A fetch result changing [bookmarks] on [remotes].
GitFetchResult fetchResult({
  List<String> bookmarks = const <String>[],
  List<String> remotes = const <String>['origin'],
  List<ZanshinWarning> warnings = const <ZanshinWarning>[],
}) => GitFetchResult(
  warnings: warnings,
  mutation: const MutationResult(
    newOpId: 'op',
    committed: true,
    newChangeIds: <String>[],
    abandonedChangeIds: <String>[],
    workingCopyChangeId: null,
    finish: null,
  ),
  remotes: remotes,
  hints: const <String>[],
  failedRefNames: const <String>[],
  changedBookmarks: <GitRefUpdate>[
    for (final String name in bookmarks)
      GitRefUpdate(name: name, remote: remotes.first, kind: GitRefUpdateKind.updated, tracked: true),
  ],
  changedTags: const <GitRefUpdate>[],
  numRewritten: 0,
);

/// A push result: each remote's [remotes] rows.
GitPushResult pushResult(
  Map<String, List<PushRef>> remotes, {
  bool nothingChanged = false,
  bool recorded = false,
  PushFailure? failure,
  List<PushCreatedBookmark> created = const <PushCreatedBookmark>[],
  Map<String, String> errors = const <String, String>{},
  Set<String> finished = const <String>{},
  PushSignPlan? signPlan,
  List<ZanshinWarning> warnings = const <ZanshinWarning>[],
}) => GitPushResult(
  signPlan: signPlan,
  warnings: warnings,
  remotes: <PushRemote>[
    for (final MapEntry<String, List<PushRef>> remote in remotes.entries)
      PushRemote(
        name: remote.key,
        refs: remote.value,
        alreadyMatches: const <PushRefName>[],
        finished: finished.contains(remote.key),
        error: errors[remote.key],
      ),
  ],
  createdBookmarks: created,
  hints: const <String>[],
  nothingChanged: nothingChanged,
  dryRun: false,
  recorded: recorded,
  newOpId: 'pushop',
  description: 'push bookmark main to git remote origin',
  failure: failure,
);

/// One push row: [name] moved by [action], on [path].
PushRef pushRef(
  String name, {
  PushRefKind kind = PushRefKind.bookmark,
  PushPath path = PushPath.push,
  String? action = 'move forward from aaaaaaaaaaaa to bbbbbbbbbbbb',
  PushRefusal? refusal,
  PushRefusal? explicitRefusal,
  PushCommitRejection? rejection,
  PushUntracked? untracked,
  PushRefStatus status = PushRefStatus.notReached,
  String? statusReason,
  String? before,
  String? after,
  String? beforeChangeId,
  String? afterChangeId,
  int changePrefixLen = 0,
}) => PushRef(
  untracked: untracked,
  kind: kind,
  name: name,
  path: path,
  status: status,
  action: action,
  before: before,
  after: after,
  beforeChangeId: beforeChangeId,
  beforeChangePrefixLen: beforeChangeId == null ? 0 : changePrefixLen,
  afterChangeId: afterChangeId,
  afterChangePrefixLen: afterChangeId == null ? 0 : changePrefixLen,
  refusal: refusal,
  explicitRefusal: explicitRefusal,
  rejection: rejection,
  statusReason: statusReason,
);

/// jj's words for each [PushRejectReason].
const _reasonTexts = <PushRejectReason, String>{
  PushRejectReason.noDescription: 'has no description', // l10n-ignore: jj's text
  PushRejectReason.noAuthor: 'has no author and/or committer set', // l10n-ignore: jj's text
  PushRejectReason.conflicts: 'has conflicts', // l10n-ignore: jj's text
  PushRejectReason.private: 'is private', // l10n-ignore: jj's text
};

/// jj's rejection of a commit for [reasons]; [workingCopy] = the commit is @.
PushCommitRejection rejected(List<PushRejectReason> reasons, {bool workingCopy = false}) => PushCommitRejection(
  commitId: 'c' * 40,
  reasons: <String>[for (final PushRejectReason reason in reasons) _reasonTexts[reason]!],
  reasonKinds: reasons,
  workingCopy: workingCopy,
  message: "Won't push commit cccccccccccc since it ${reasons.map((r) => _reasonTexts[r]).join(' and ')}",
);
