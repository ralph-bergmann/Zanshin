// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// What a push of [request] answers.
typedef PushAnswer = GitPushResult Function(PushRequest request);

/// What a cancelled call answers; `ran` says whether it ran or still waited for its turn.
typedef _CancelAnswer<T> = T Function({required bool ran});

/// [RemoteSync] for the sync tests (Story 11.8): scripted remotes, a log of every call (`fetch` and the remotes it
/// names, `changes <remote>`,
/// and each push's command, a dry run with ` --dry-run`; a cancel as `cancel <entry>`), gates that hold a fetch, a poll,
/// a real push or a read of the remotes, and controllable progress. A cancel ends a held call as the worker does;
/// [handleFree] says when the worker would run a read of the handle, and the reads of the remotes wait for it. Never a
/// real jj call.
class FakeRemoteSync implements RemoteSync {
  /// A cancelled fetch or poll refuses, as the worker's does, whether it ran or waited for its turn.
  static Never _cancelled({required bool ran}) => throw const ZanshinFfiException('jj.cancelled', 'Cancelled');

  /// Every call in order.
  final log = <String>[];

  /// What a remote-change poll answers per remote; a remote not listed has none.
  final changes = <String, List<RemoteRefChange>>{};

  /// What a poll of a remote listed here fails with.
  final changesErrors = <String, Object>{};

  /// What a poll of a remote listed here waits for, in place of [changesGate].
  final changesGates = <String, Completer<void>>{};

  /// The default fetch remotes.
  var fetchRemoteNames = <String>['origin'];

  /// The default push remotes.
  var pushRemoteNames = <String>['origin'];

  /// Every remote.
  var names = <String>['origin'];

  /// The config the sheet names.
  var config = const PushConfig();

  /// While set, only reading [config] is refused with it.
  ZanshinFfiException? configError;

  /// What a fetch answers.
  ValueGetter<GitFetchResult> fetchAnswer = fetchResult;

  /// While set, a fetch waits for it.
  Completer<void>? fetchGate;

  /// While set, reading the default fetch remotes waits for it.
  Completer<void>? fetchRemotesGate;

  /// While set, reading every remote waits for it.
  Completer<void>? namesGate;

  /// While set, every read of the remotes is refused with it, as jj does for a broken template.
  ZanshinFfiException? remotesError;

  /// While set, only reading the default fetch remotes is refused with it, as jj does for a `git.fetch` of a wrong type.
  ZanshinFfiException? fetchRemotesError;

  /// While set, only reading the default push remotes is refused with it, as jj does for a `git.push` of a wrong type.
  ZanshinFfiException? pushRemotesError;

  /// Whether a cancel comes after the worker's last checkpoint, so the call runs on to its answer.
  var cancelTooLate = false;

  /// How often the remotes were read.
  var remoteReads = 0;

  /// While set, a poll waits for it.
  Completer<void>? changesGate;

  /// What a push answers (a dry run too).
  PushAnswer pushAnswer = (_) => pushResult(const <String, List<PushRef>>{});

  /// While set, a real push waits for it.
  Completer<void>? pushGate;

  /// How many of the remotes a held push sends something to git finished before a cancel: git runs for the next one,
  /// which the cancel kills.
  var pushRemotesDone = 0;

  /// While set, a dry run waits for it.
  Completer<void>? dryRunGate;

  late ValueChanged<ProgressEvent> _emit;

  /// The fetches, pushes, dry runs and tracks running; a poll is none of them.
  var _holding = 0;

  /// Completes when [_holding] drops to zero.
  Completer<void>? _freed;

  /// The end of the fetch, poll, push or dry run sent last, null once it ended: the worker runs them one at a time.
  Future<void>? _lastCall;

  /// While set, a track fails with it.
  Object? trackError;

  /// While set, a track waits for it and holds the handle ([handleFree]); tag tracks and renames answer at once.
  Completer<void>? trackGate;

  /// While set, reading every remote fails with it.
  Object? namesError;

  /// While set, a rename fails with it.
  ZanshinFfiException? renameError;

  /// The real pushes, in order.
  List<String> get pushes => <String>[
    for (final String entry in log)
      if (entry.startsWith('jj git push') && !entry.endsWith('--dry-run')) entry,
  ];

  /// Completes once no fetch, push, dry run or track runs: the worker runs a read on the handle only then. A running
  /// poll holds no read.
  Future<void> get handleFree => _holding == 0 ? Future<void>.value() : (_freed ??= Completer<void>()).future;

  /// Reports [event] as the latest call's progress.
  void emitProgress(ProgressEvent event) => _emit(event);

  @override
  Future<List<String>> fetchRemotes() async {
    remoteReads++;
    await handleFree;
    if (fetchRemotesGate case final Completer<void> gate) {
      await gate.future;
    }
    if (fetchRemotesError case final error?) {
      throw error;
    }
    return _refusable(fetchRemoteNames);
  }

  @override
  Future<List<String>> pushRemotes() async {
    await handleFree;
    if (pushRemotesError case final error?) {
      throw error;
    }
    return _refusable(pushRemoteNames);
  }

  @override
  Future<List<String>> remoteNames() async {
    await handleFree;
    if (namesGate case final Completer<void> gate) {
      await gate.future;
    }
    final Object? error = namesError ?? remotesError;
    if (error != null) {
      throw error;
    }
    return names;
  }

  @override
  Future<PushConfig> pushConfig() async {
    if (configError case final error?) {
      throw error;
    }
    return config;
  }

  @override
  NetworkOperation<GitFetchResult> fetch({List<String>? remotes}) {
    final String entry = <String>['fetch', ...?remotes].join(' ');
    log.add(entry);
    return _operation(entry, () async {
      await fetchGate?.future;
      final GitFetchResult answer = fetchAnswer();
      // As jj: a fetch from named remotes fetches only those.
      return remotes == null
          ? answer
          : GitFetchResult(
              mutation: answer.mutation,
              remotes: remotes,
              hints: answer.hints,
              failedRefNames: answer.failedRefNames,
              changedBookmarks: answer.changedBookmarks,
              changedTags: answer.changedTags,
              numRewritten: answer.numRewritten,
              warnings: answer.warnings,
            );
    }, _cancelled);
  }

  @override
  NetworkOperation<WarnedList<RemoteRefChange>> remoteChanges(String remote) {
    log.add('changes $remote');
    return _operation(
      'changes $remote',
      () async {
        await (changesGates[remote] ?? changesGate)?.future;
        if (changesErrors[remote] case final Object error) {
          throw error;
        }
        return WarnedList<RemoteRefChange>(changes[remote] ?? const <RemoteRefChange>[], const <ZanshinWarning>[]);
      },
      _cancelled,
      holdsHandle: false,
    );
  }

  @override
  Future<void> track(List<String> symbols) async {
    log.add('track ${symbols.join(' ')}');
    if (trackGate case final Completer<void> gate) {
      await _holdHandle(gate.future);
    }
    final Object? error = trackError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> trackTags(List<String> symbols) async {
    log.add('track tags ${symbols.join(' ')}');
    final Object? error = trackError;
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
    final entry = request.toString();
    log.add(entry);
    return _operation(
      entry,
      () async {
        if (!request.dryRun) {
          await pushGate?.future;
        } else if (dryRunGate case final Completer<void> gate) {
          await gate.future;
        }
        return pushAnswer(request);
      },
      // As the bridge: a dry run has no cancel checkpoint and answers its plan.
      request.dryRun ? null : ({required ran}) => _cancelledPush(request, ran: ran),
    );
  }

  /// What a cancelled push of [request] answers, as the bridge does: its plan, nothing recorded. One that [ran] got
  /// through [pushRemotesDone] of the remotes it sends something to, and the next one's git was killed; one cancelled
  /// while it waited for its turn starts with the cancel and stops before its first remote.
  GitPushResult _cancelledPush(PushRequest request, {required bool ran}) {
    final GitPushResult plan = pushAnswer(request);
    // As the bridge: a remote with nothing to push is not contacted.
    final sent = <String>[
      for (final PushRemote remote in plan.remotes)
        if (remote.refs.any((ref) => ref.path == PushPath.push)) remote.name,
    ];
    final List<String> done = ran ? sent.take(pushRemotesDone).toList() : const <String>[];
    final String? killed = ran && sent.length > pushRemotesDone ? sent[pushRemotesDone] : null;
    return GitPushResult(
      signPlan: plan.signPlan,
      remotes: <PushRemote>[
        for (final PushRemote remote in plan.remotes)
          PushRemote(
            name: remote.name,
            refs: remote.refs,
            alreadyMatches: remote.alreadyMatches,
            finished: done.contains(remote.name),
            error: remote.name == killed ? 'External git program failed' : null, // l10n-ignore: jj's text
          ),
      ],
      createdBookmarks: plan.createdBookmarks,
      hints: const <String>[],
      nothingChanged: false,
      dryRun: false,
      recorded: false,
      newOpId: plan.newOpId,
      description: plan.description,
      failure: const PushFailure(kind: PushFailureKind.cancelled, message: 'Cancelled'),
    );
  }

  /// [names], unless [remotesError] refuses the read.
  List<String> _refusable(List<String> names) {
    if (remotesError case final error?) {
      throw error;
    }
    return names;
  }

  /// [call], which keeps [handleFree] pending until it ends.
  Future<T> _holdHandle<T>(Future<T> call) {
    _holding++;
    return call.whenComplete(() {
      if (--_holding == 0) {
        _freed?.complete();
        _freed = null;
      }
    });
  }

  /// Puts [call] behind the one sent last and gives that one's end, null when [call] runs at once.
  Future<void>? _queue(Future<Object?> call) {
    final Future<void>? turn = _lastCall;
    late final Future<void> ended;
    ended = _lastCall = call.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_lastCall, ended)) {
        _lastCall = null;
      }
    });
    return turn;
  }

  /// Ends [call] with [answer], unless a cancel ended it before.
  Future<void> _answer<T>(Completer<T> call, Future<T> answer) => answer.then(
    (value) {
      if (!call.isCompleted) {
        call.complete(value);
      }
    },
    onError: (Object error, StackTrace stack) {
      if (!call.isCompleted) {
        call.completeError(error, stack);
      }
    },
  );

  /// A call logged as [entry] that [run] answers once the calls sent before it have ended. Its cancel logs
  /// `cancel <entry>` and, while the call still runs, ends it as the worker does with [cancelled]'s answer (a throw for
  /// a fetch or a poll), told that it `ran`; a call still waiting for its turn answers that at its turn, told that it did
  /// not. Without [cancelled] the call runs on to its answer. After the call ended the cancel changes nothing else. A
  /// call that [holdsHandle] keeps [handleFree] pending until it ends.
  NetworkOperation<T> _operation<T>(
    String entry,
    AsyncValueGetter<T> run,
    _CancelAnswer<T>? cancelled, {
    bool holdsHandle = true,
  }) {
    final controller = StreamController<ProgressEvent>();
    _emit = controller.add;
    final done = Completer<T>();
    if (holdsHandle) {
      _holdHandle(done.future).ignore();
    }
    final Future<void>? turn = _queue(done.future);
    var waiting = turn != null;
    var cancelledWaiting = false;
    Future<T> inTurn() async {
      await turn;
      waiting = false;
      return cancelledWaiting ? cancelled!(ran: false) : await run();
    }

    unawaited(_answer(done, waiting ? inTurn() : run()));
    // Not awaited: a progress stream nobody listens to never finishes closing.
    final Future<T> result = done.future.whenComplete(() => unawaited(controller.close()));
    return NetworkOperation<T>(
      result: result,
      progress: controller.stream,
      cancel: () async {
        log.add('cancel $entry');
        if (cancelled != null && waiting) {
          cancelledWaiting = true;
        } else if (cancelled != null && !cancelTooLate && !done.isCompleted) {
          try {
            done.complete(cancelled(ran: true));
          } on Object catch (error, stack) {
            done.completeError(error, stack);
          }
        }
      },
    );
  }
}

/// The refusal of a poll whose git failed with [stderr], as the bridge words it.
ZanshinFfiException gitRefusal(String stderr) =>
    ZanshinFfiException('jj.network_error', 'External git program failed:\n$stderr');

/// A fetch result changing [bookmarks] on [remotes] (updated and tracked), then the bookmark [updates], and the [tags].
GitFetchResult fetchResult({
  List<String> bookmarks = const <String>[],
  List<GitRefUpdate> updates = const <GitRefUpdate>[],
  List<GitRefUpdate> tags = const <GitRefUpdate>[],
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
    ...updates,
  ],
  changedTags: tags,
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

/// One push row: [name] moved by [action], on [path]. The bridge sends [actionKind] with every action, so a row with
/// another action names its kind too (`add to` → add, `delete from` → delete, no action → null).
PushRef pushRef(
  String name, {
  PushRefKind kind = PushRefKind.bookmark,
  PushPath path = PushPath.push,
  String? action = 'move forward from aaaaaaaaaaaa to bbbbbbbbbbbb',
  PushActionKind? actionKind = PushActionKind.forward,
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
  int? beforeChangeOffset,
  int? afterChangeOffset,
}) => PushRef(
  untracked: untracked,
  kind: kind,
  name: name,
  path: path,
  status: status,
  action: action,
  actionKind: action == null ? null : actionKind,
  before: before,
  after: after,
  beforeChangeId: beforeChangeId,
  beforeChangePrefixLen: beforeChangeId == null ? 0 : changePrefixLen,
  afterChangeId: afterChangeId,
  beforeChangeOffset: beforeChangeOffset,
  afterChangePrefixLen: afterChangeId == null ? 0 : changePrefixLen,
  afterChangeOffset: afterChangeOffset,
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
