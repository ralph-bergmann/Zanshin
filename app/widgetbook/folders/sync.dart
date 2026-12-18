// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/home/open_report_toast.dart';
import 'package:zanshin/src/features/projects/project_session.dart' show ProjectOpenReport;
import 'package:zanshin/src/features/projects/projects_work.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_island.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show LeaveKind, pushWindowSpec;
import 'package:zanshin/src/features/window/leave_operation.dart';
import 'package:zanshin/src/jj_error_text.dart' show jjGitFailedLine;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../catalogue_view_model.dart';
import '../graph/fake_graph_source.dart';

/// The "Sync" folder: the top bar's sync island in its states, the warning of a Reload that one remote refused and of a
/// push that skipped 42 bookmarks, the failure of a fetch and of a push, and the Push sheet (DS
/// components/push/PushDialog) over demo dry-run plans — the preselection with a deleted bookmark, a bookmark whose
/// commit jj refuses and a tag, the window before its dry runs answer and once the first one did, two remotes with the
/// small checkbox that creates a bookmark on the second one, off and on, the change row with its inline Allow, a push
/// that failed in part, two pushes of which the second failed, a plan refused with jj's hints or with a diagram of jj's,
/// a push that runs (Stop), and one the user stopped with its note; and the leave sheet asking about a push, about a push
/// and a fetch, waiting, and after a failed push, and closing Projects or quitting during a clone or a creation, with a
/// push too, waiting for them and after they failed.
final syncFolder = WidgetbookFolder(
  name: 'Sync',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Sync island',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'States',
          builder: (context) => _IslandStates(viewModelFactory: catalogueViewModelFactory(_IslandStatesModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Reload warning',
          builder: (context) => _ReloadWarning(viewModelFactory: catalogueViewModelFactory(_IslandStatesModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Push warning',
          builder: (context) => _PushWarning(viewModelFactory: catalogueViewModelFactory(_IslandStatesModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Failed fetch and push',
          builder: (context) =>
              _FailedFetchAndPush(viewModelFactory: catalogueViewModelFactory(_IslandStatesModel.new)),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Opened toast',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'After a conversion', builder: (context) => const _OpenedToasts()),
      ],
    ),
    WidgetbookComponent(
      name: 'Push sheet',
      useCases: <WidgetbookUseCase>[
        for (final _Sheet sheet in _Sheet.values)
          WidgetbookUseCase(
            name: sheet.label,
            builder: (context) => _SheetHost(
              key: ValueKey<_Sheet>(sheet),
              viewModelFactory: catalogueViewModelFactory(() => _SheetModel(sheet)),
            ),
          ),
      ],
    ),
    WidgetbookComponent(
      name: 'Leave sheet',
      useCases: <WidgetbookUseCase>[
        for (final _Leave leave in _Leave.values)
          WidgetbookUseCase(
            name: leave.label,
            builder: (context) => _LeaveDemo(leave: leave),
          ),
      ],
    ),
  ],
);

/// The leave sheet's demo states.
enum _Leave {
  push('Asking about a push'),
  both('A push and a fetch'),
  waiting('Waiting', phase: LeavePhase.waiting),
  failed('Failed', phase: LeavePhase.failed),
  clone('Closing Projects during a clone'),
  creation('Closing Projects during a creation'),
  cloneWaiting('Waiting for a clone', phase: LeavePhase.waiting),
  creationWaiting('Waiting for a creation', phase: LeavePhase.waiting),
  cloneFailed('A failed clone', phase: LeavePhase.failed),
  creationFailed('A failed creation', phase: LeavePhase.failed),
  quitClone('Quitting during a clone', kind: LeaveKind.quit),
  quitBoth('Quitting during a clone and a push', kind: LeaveKind.quit),
  openClone('Opening during a clone', kind: LeaveKind.open),
  openBoth('Opening during a clone and a push', kind: LeaveKind.open);

  const _Leave(this.label, {this.kind = LeaveKind.close, this.phase = LeavePhase.asking});

  final String label;

  /// The leave the sheet asks about.
  final LeaveKind kind;

  /// What the sheet shows.
  final LeavePhase phase;
}

/// The leave sheet before [leave]'s close, open or quit in its state, over hand-made operations; its buttons do nothing.
class _LeaveDemo extends StatelessWidget {
  const _LeaveDemo({required this.leave});

  /// The hand-made operations of [leave]'s demo.
  static List<LeaveOperation> _operations(_Leave leave) {
    final push = SyncOperation(kind: SyncOperationKind.push, remotes: const <String>['origin'], progress: 0.4);
    final clone = ProjectsOperation(
      kind: ProjectsOperationKind.clone,
      folder: '~/code/jj',
      url: 'https://github.com/jj-vcs/jj.git',
      stop: () {},
      progress: 0.3,
    );
    final creation = ProjectsOperation(kind: ProjectsOperationKind.creation, folder: '~/code/legacy-git');
    return switch (leave) {
      _Leave.push || _Leave.waiting => <LeaveOperation>[push],
      _Leave.both => <LeaveOperation>[
        push,
        SyncOperation(kind: SyncOperationKind.fetch, remotes: const <String>['origin', 'upstream']),
      ],
      _Leave.clone || _Leave.cloneWaiting || _Leave.quitClone || _Leave.openClone => <LeaveOperation>[clone],
      _Leave.creation || _Leave.creationWaiting => <LeaveOperation>[creation],
      _Leave.quitBoth || _Leave.openBoth => <LeaveOperation>[push, clone],
      _Leave.cloneFailed => <LeaveOperation>[
        ProjectsOperation(
          kind: ProjectsOperationKind.clone,
          folder: '~/code/jj',
          url: 'https://github.com/jj-vcs/jj.git',
          // l10n-ignore: jj's text, as it reports the failure
          failure: (reason: 'could not resolve host: github.com', recorded: false),
        ),
      ],
      _Leave.creationFailed => <LeaveOperation>[
        ProjectsOperation(
          kind: ProjectsOperationKind.creation,
          folder: '~/code/legacy-git',
          // l10n-ignore: jj's text, as it reports the failure
          failure: (reason: 'Permission denied (os error 13)', recorded: false),
        ),
      ],
      _Leave.failed => <LeaveOperation>[
        SyncOperation(
          kind: SyncOperationKind.push,
          remotes: const <String>['origin'],
          failure: (
            // l10n-ignore: git's text, as jj passes it on
            reason: "Failed to push some refs to 'origin'\nHint: Fetch first, then push again.",
            recorded: false,
          ),
        ),
      ],
    };
  }

  final _Leave leave;

  @override
  Widget build(BuildContext context) => LeaveSheet(
    kind: leave.kind,
    phase: leave.phase,
    operations: _operations(leave),
    onCancel: () {},
    onStop: () {},
    onWait: () {},
    onRetry: () {},
    onLeaveAnyway: () {},
  );
}

enum _Sheet {
  preselection('Preselection'),
  early('Before the dry runs answer'),
  ticks('The first dry run answered'),
  remotes('Two remotes'),
  created('Two remotes, created on the second'),
  change('Change allowed'),
  done('Done in part'),
  doneSecond('Two pushes, the second failed'),
  gitSwitcher('Git switcher'),
  refused('Refused with hints'),
  diagram('Refused with a diagram'),
  signSkips('Sign-on-push skips immutable'),
  untracked('Untracked on the remote'),
  pushing('Pushing'),
  stopped('Stopped');

  const _Sheet(this.label);

  final String label;
}

/// The Push sheet's demo remotes and plans, for the catalogue's Push window (windows.dart).
RemoteSync demoPushSync() => _DemoSync();

/// A Git switcher's first push: `main` one commit ahead of an untracked `main@origin`, a new local
/// bookmark `fresh`, and an undescribed @; Track turns `main` into a forward move. The bare, tracked, all and deleted
/// plans are what the real worker plans (`test/conformance/remote_sync_conformance_test.dart`).
GitPushResult gitSwitcherPlan(PushRequest request, {required bool tracked}) {
  const untracked = PushRefusal(
    kind: PushRefusalKind.remoteUntracked,
    message: 'Non-tracking remote bookmark main@origin exists', // l10n-ignore: jj's text
    hint: 'Run `jj bookmark track main@origin` to import the remote bookmark.', // l10n-ignore: jj's text
  );
  if (request.changes.isNotEmpty || request.named.isNotEmpty) {
    return _result(
      <String, List<PushRef>>{
        'origin': <PushRef>[
          _ref(
            'push-ovknlmrozxyw',
            actionKind: PushActionKind.add,
            after: _currentCommit,
            path: request.allowEmptyDescription ? PushPath.push : PushPath.abort,
            rejection: _noDescription(_currentCommit.commit, workingCopy: true),
          ),
        ],
      },
      created: const <PushCreatedBookmark>[PushCreatedBookmark(name: 'push-ovknlmrozxyw', changeId: 'ovknlmro')],
    );
  }
  final PushRef main = tracked
      ? _main()
      : _main(path: PushPath.skip, refusal: untracked, untracked: PushUntracked.localAhead);
  return _result(<String, List<PushRef>>{
    'origin': switch (request.mode) {
      PushMode.bare || PushMode.all => <PushRef>[_fresh(skipped: request.mode == PushMode.bare), main],
      PushMode.tracked => <PushRef>[if (tracked) main],
      PushMode.deleted => const <PushRef>[],
      PushMode.custom => <PushRef>[
        _fresh(skipped: false),
        main,
      ].where((ref) => request.bookmarks.contains(ref.name)).toList(),
    },
  });
}

/// The demo commits: where `main` and `wip` are on the remotes and `feature/ZAN-412` is on origin, the one they move to,
/// `wip`'s without a description, and the working copy's, which has none either.
const _Commit _oldCommit = (
  change: 'qpvuntsmwlqtpsluzzsnyyzlmlwvmlnu',
  commit: '4c1d0e2a9b770000000000000000000000000000',
);
const _Commit _asideCommit = (
  change: 'mtwzsoklrrvnzzzzzzzzzzzzzzzzzzzz',
  commit: '1a2b3c4d5e6f0000000000000000000000000000',
);
const _Commit _newCommit = (
  change: 'ksxypqwmzzzzzzzzzzzzzzzzzzzzzzzz',
  commit: '9e8f7a6b5c4d0000000000000000000000000000',
);
const _Commit _undescribedCommit = (
  change: 'rlvkpnrzqnoozzzzzzzzzzzzzzzzzzzz',
  commit: '3f2e1d0c9b8a7f6e5d4c3b2a1f0e9d8c7b6a5f4e',
);
const _Commit _currentCommit = (
  change: 'ovknlmrozxywzzzzzzzzzzzzzzzzzzzz',
  commit: '7d6c5b4a3f2e1d0c9b8a7f6e5d4c3b2a1f0e9d8c',
);

typedef _Commit = ({String change, String commit});

/// The bookmark [name] on the commit [at], null for one that is deleted: the local one, or the tracked one on [remote],
/// which has [ahead] commits that the local one lacks and lacks one of its own.
Bookmark _bookmark(String name, _Commit? at, {String? remote, int ahead = 0}) => Bookmark(
  name: name,
  target: at?.change,
  targetCommitId: at?.commit,
  targetPrefixLen: at == null ? 0 : 2,
  kind: remote == null
      ? const LocalBookmark()
      : RemoteBookmark(
          remote,
          tracked: true,
          ahead: RefDistance(lower: ahead, upper: ahead),
          behind: const RefDistance(lower: 1, upper: 1),
        ),
  conflicted: false,
  synced: false,
);

/// The tag [name] on the commit [at]: the local one, or the tracked one on [remote].
Tag _tag(String name, _Commit at, {String? remote}) => Tag(
  name: name,
  target: at.change,
  targetCommitId: at.commit,
  targetPrefixLen: 2,
  kind: remote == null ? const LocalTag() : RemoteTag(remote, tracked: true),
  conflicted: false,
  synced: false,
);

/// A row as the bridge answers it: [actionKind] decides which of [before] and [after] it names, and jj's words.
PushRef _ref(
  String name, {
  PushRefKind kind = PushRefKind.bookmark,
  PushPath path = PushPath.push,
  PushActionKind? actionKind = PushActionKind.forward,
  PushRefusal? refusal,
  PushRefusal? explicitRefusal,
  PushCommitRejection? rejection,
  PushUntracked? untracked,
  PushRefStatus status = PushRefStatus.notReached,
  String? statusReason,
  _Commit before = _oldCommit,
  _Commit after = _newCommit,
}) {
  final _Commit? from = actionKind == null || actionKind == PushActionKind.add ? null : before;
  final _Commit? to = actionKind == null || actionKind == PushActionKind.delete ? null : after;
  String short(_Commit at) => at.commit.substring(0, 12);
  return PushRef(
    untracked: untracked,
    kind: kind,
    name: name,
    path: path,
    action: switch (actionKind) {
      null => null,
      PushActionKind.add => 'add to ${short(after)}', // l10n-ignore: jj's text
      PushActionKind.delete => 'delete from ${short(before)}', // l10n-ignore: jj's text
      PushActionKind.forward || PushActionKind.backward || PushActionKind.sideways =>
        'move ${actionKind.name} from ${short(before)} to ${short(after)}', // l10n-ignore: jj's text
    },
    actionKind: actionKind,
    before: from?.commit,
    after: to?.commit,
    beforeChangeId: from?.change,
    beforeChangePrefixLen: from == null ? 0 : 2,
    afterChangeId: to?.change,
    afterChangePrefixLen: to == null ? 0 : 2,
    refusal: refusal,
    explicitRefusal: explicitRefusal,
    rejection: rejection,
    status: status,
    statusReason: statusReason,
  );
}

/// `main` moved forward; a refused one keeps the move tracking leads to.
PushRef _main({
  PushRefStatus status = PushRefStatus.notReached,
  PushPath path = PushPath.push,
  PushRefusal? refusal,
  PushUntracked? untracked,
}) => _ref(
  'main',
  status: status,
  path: path,
  refusal: refusal,
  explicitRefusal: refusal,
  untracked: untracked,
);

/// jj's rejection of [commit]: of the bookmark [skipped] that a push leaves out, else of the whole push.
PushCommitRejection _noDescription(String commit, {bool workingCopy = false, String? skipped}) => PushCommitRejection(
  commitId: commit,
  reasons: const <String>['has no description'], // l10n-ignore: jj's text
  reasonKinds: const <PushRejectReason>[PushRejectReason.noDescription],
  workingCopy: workingCopy,
  message: skipped == null
      ? "Won't push commit ${commit.substring(0, 12)} since it has no description" // l10n-ignore: jj's text
      : "Won't push bookmark $skipped: commit ${commit.substring(0, 12)} has no description", // l10n-ignore: jj's text
);

/// `fresh`'s commit.
const _Commit _freshCommit = (
  change: 'ovvzwvxvqnqnzzzzzzzzzzzzzzzzzzzz',
  commit: '2d0dbb65bad80000000000000000000000000000',
);

/// `fresh`, new on origin: the bare push skips it ([skipped]), `--all` and `--bookmark` push it.
PushRef _fresh({required bool skipped}) => _ref(
  'fresh',
  actionKind: PushActionKind.add,
  after: _freshCommit,
  path: skipped ? PushPath.skip : PushPath.push,
  refusal: skipped
      ? const PushRefusal(
          kind: PushRefusalKind.newRemote,
          message: 'Refusing to create new remote bookmark fresh@origin', // l10n-ignore: jj's text
          hint: 'Run `jj bookmark track fresh@origin` and try again.', // l10n-ignore: jj's text
        )
      : null,
);

/// `docs/setup`, deleted here: the bare push does not name it, `--tracked` and `--all` skip it, `--deleted` and
/// `--bookmark` delete it.
PushRef? _deleted(PushRequest request) => switch (request.mode) {
  PushMode.bare => null,
  PushMode.custom when !request.bookmarks.contains('docs/setup') => null,
  PushMode.deleted || PushMode.custom => _ref('docs/setup', actionKind: PushActionKind.delete),
  PushMode.tracked || PushMode.all => _ref(
    'docs/setup',
    actionKind: PushActionKind.delete,
    path: PushPath.skip,
    refusal: const PushRefusal(
      kind: PushRefusalKind.deleted,
      message: 'Refusing to push deleted bookmark docs/setup', // l10n-ignore: jj's text
      hint:
          'Push deleted bookmarks with --deleted or forget the bookmark to suppress this '
          'warning.', // l10n-ignore: jj's text
    ),
  ),
};

GitPushResult _result(
  Map<String, List<PushRef>> remotes, {
  List<PushCreatedBookmark> created = const [],
  PushSignPlan? signPlan,
}) => GitPushResult(
  signPlan: signPlan,
  remotes: <PushRemote>[
    for (final MapEntry<String, List<PushRef>> remote in remotes.entries)
      PushRemote(name: remote.key, refs: remote.value, alreadyMatches: const <PushRefName>[], finished: false),
  ],
  createdBookmarks: created,
  hints: const <String>[],
  nothingChanged: false,
  dryRun: true,
  recorded: false,
  newOpId: 'op',
);

/// The remote has refs of the rows' names that the user does not track: `side` equal to the local one (it ticks and
/// is tracked first), `docs` behind origin's, `fix` diverged; `fresh` is new and pushes with `--bookmark`.
GitPushResult _untrackedPlan(PushRequest request) {
  PushRef untracked(String name, PushUntracked kind) => _ref(
    name,
    actionKind: null,
    path: PushPath.skip,
    untracked: kind,
    refusal: PushRefusal(
      kind: PushRefusalKind.remoteUntracked,
      message: 'Non-tracking remote bookmark $name@origin exists', // l10n-ignore: jj's text
      hint: 'Run `jj bookmark track $name@origin` to import the remote bookmark.', // l10n-ignore: jj's text
    ),
  );
  final PushRef fresh = _fresh(skipped: request.mode == PushMode.bare);
  return _result(<String, List<PushRef>>{
    'origin': switch (request.mode) {
      PushMode.tracked || PushMode.deleted => <PushRef>[_main()],
      PushMode.custom => <PushRef>[_main(), fresh].where((ref) => request.bookmarks.contains(ref.name)).toList(),
      PushMode.bare || PushMode.all => <PushRef>[
        _main(),
        fresh,
        untracked('side', PushUntracked.equal),
        untracked('docs', PushUntracked.remoteAhead),
        untracked('fix', PushUntracked.diverged),
      ],
    },
  });
}

/// A push that ran: `main` pushed, 30 bookmarks that are new on origin and 12 on a commit without a description
/// skipped, each with its warning.
GitPushResult _pushedSkipping() {
  final skipped = <PushRef>[
    for (var i = 1; i <= 30; i++)
      _ref(
        'topic-$i',
        actionKind: PushActionKind.add,
        after: _freshCommit,
        path: PushPath.skip,
        refusal: PushRefusal(
          kind: PushRefusalKind.newRemote,
          message: 'Refusing to create new remote bookmark topic-$i@origin', // l10n-ignore: jj's text
        ),
      ),
    for (var i = 1; i <= 12; i++)
      _ref(
        'wip-$i',
        path: PushPath.skip,
        after: _undescribedCommit,
        rejection: _noDescription(_undescribedCommit.commit, skipped: 'wip-$i'),
      ),
  ];
  return GitPushResult(
    remotes: <PushRemote>[
      PushRemote(
        name: 'origin',
        refs: <PushRef>[
          _main(status: PushRefStatus.pushed),
          ...skipped,
        ],
        alreadyMatches: const <PushRefName>[],
        finished: true,
      ),
    ],
    createdBookmarks: const <PushCreatedBookmark>[],
    hints: const <String>[],
    nothingChanged: false,
    dryRun: false,
    recorded: true,
    newOpId: 'op', // l10n-ignore: demo data
    description: 'push bookmark main to git remote origin', // l10n-ignore: jj's text
    warnings: <ZanshinWarning>[
      for (final PushRef ref in skipped)
        if (ref.refusal case PushRefusal(:final String message))
          ZanshinWarning(code: ZanshinWarningCode.pushRefSkipped, message: message)
        else
          ZanshinWarning(code: ZanshinWarningCode.pushCommitSkipped, message: ref.rejection!.message),
    ],
  );
}

/// Demo plans: `docs/setup` deleted, `main` forward, `wip` skipped for its empty description, `feature/ZAN-412` sideways
/// and the tag `nightly` forward, both new on upstream, and the tag `v1.5.0` new.
class _DemoSync implements RemoteSync {
  _DemoSync({
    this.names = const <String>['origin'],
    this.unreadable = false,
    this.waits = false,
    this.done = false,
    this.failsSecond = false,
    this.gitSwitcher = false,
    this.refusal,
    this.signSkips = false,
    this.untracked = false,
    this.stops = false,
    this.skips = false,
    this.fails = false,
    this.holdsDryRuns = false,
    this.answersBare = false,
  });

  final List<String> names;

  /// git reaches no remote for a fetch or a real push.
  final bool fails;

  /// A push skips 42 bookmarks for two reasons ([_pushedSkipping]).
  final bool skips;

  /// No dry run answers, as on a slow machine.
  final bool holdsDryRuns;

  /// The bare dry run answers also while [holdsDryRuns].
  final bool answersBare;

  /// A real push runs until it is stopped.
  final bool stops;

  /// Completes once a real push that [stops] started.
  final pushStarted = Completer<void>();

  /// No remote answers, as behind a login dialog, until the check is stopped.
  final bool waits;

  /// jj refuses to read the remotes.
  final bool unreadable;
  final bool done;

  /// A real push without `main` fails at its first remote.
  final bool failsSecond;
  final bool gitSwitcher;

  /// The remote has untracked refs of the rows' names ([_untrackedPlan]).
  final bool untracked;

  /// `git.sign-on-push` is on and the dry run plans to skip tagged commits (Story 11.30).
  final bool signSkips;

  /// What every push refuses with.
  final ZanshinFfiException? refusal;
  var _tracked = false;

  @override
  Future<void> track(List<String> symbols) async => _tracked = true;

  @override
  Future<void> trackTags(List<String> symbols) async {}

  @override
  Future<void> rename(String oldName, String newName) async {}

  @override
  Future<List<String>> fetchRemotes() async => names.contains('upstream') ? _read(names) : _defaults();

  @override
  Future<List<String>> pushRemotes() async => _defaults();

  @override
  Future<List<String>> remoteNames() async => _read(names);

  @override
  Future<List<Operation>> operations({required int limit}) async => const <Operation>[];

  /// The bookmarks [_plan] pushes or skips, in the order jj lists them.
  @override
  Future<List<Bookmark>> bookmarks() async => <Bookmark>[
    _bookmark('docs/setup', null),
    for (final String remote in names) _bookmark('docs/setup', _oldCommit, remote: remote),
    _bookmark('feature/ZAN-412', _newCommit),
    _bookmark('feature/ZAN-412', _asideCommit, remote: 'origin', ahead: 1),
    _bookmark('main', _newCommit),
    for (final String remote in names) _bookmark('main', _oldCommit, remote: remote),
    _bookmark('wip', _undescribedCommit),
    for (final String remote in names) _bookmark('wip', _oldCommit, remote: remote),
  ];

  /// The tags [_plan] pushes; no list tells in which direction `nightly` moves.
  @override
  Future<List<Tag>> tags() async => <Tag>[
    _tag('nightly', _newCommit),
    _tag('nightly', _oldCommit, remote: 'origin'),
    _tag('v1.5.0', _newCommit),
  ];

  @override
  Future<PushConfig> pushConfig() async => PushConfig(
    gitPushRevset: 'remote_bookmarks(remote=origin)..@',
    signOnPushRevset: signSkips ? '~signed() & mine()' : null,
  );

  @override
  NetworkOperation<GitFetchResult> fetch({List<String>? remotes}) =>
      fails ? _refused(const ZanshinFfiException('jj.network_error', _unreachable)) : _untilStopped();

  /// `upstream` refuses the login.
  @override
  NetworkOperation<WarnedList<RemoteRefChange>> remoteChanges(String remote) {
    if (waits) {
      return _untilStopped();
    }
    if (remote == 'upstream') {
      return _refused(
        const ZanshinFfiException(
          'jj.network_error',
          'External git program failed:\n'
              'git@example.com: Permission denied (publickey).\n'
              'fatal: Could not read from remote repository.\n\n'
              'Please make sure you have the correct access rights\n'
              'and the repository exists.\n', // l10n-ignore: git's text
        ),
      );
    }
    return _now(
      WarnedList<RemoteRefChange>(const <RemoteRefChange>[
        RemoteRefChange(
          kind: RemoteRefKind.bookmark,
          name: 'main',
          change: RemoteRefChangeKind.moved,
          oldCommitIds: <String>['a'],
          newCommitId: 'b',
        ),
        RemoteRefChange(
          kind: RemoteRefKind.bookmark,
          name: 'feature-x',
          change: RemoteRefChangeKind.created,
          oldCommitIds: <String>[],
          newCommitId: 'c',
        ),
      ], const <ZanshinWarning>[]),
    );
  }

  @override
  NetworkOperation<GitPushResult> push(PushRequest request) {
    final List<String> remotes = request.remotes ?? const <String>['origin'];
    if (holdsDryRuns && request.dryRun && !(answersBare && request.mode == PushMode.bare)) {
      return _untilStopped();
    }
    if (refusal case final ZanshinFfiException error) {
      return _refused(error);
    }
    if (gitSwitcher) {
      return _now(gitSwitcherPlan(request, tracked: _tracked));
    }
    if (untracked) {
      return _now(_untrackedPlan(request));
    }
    if (skips) {
      return _now(_pushedSkipping());
    }
    if (!request.dryRun) {
      return _run(request, remotes);
    }
    return _now(
      request.changes.isNotEmpty || request.named.isNotEmpty ? _namedPlan(request, remotes) : _plan(request, remotes),
    );
  }

  /// The push of [request] to [remotes] after its dry runs.
  NetworkOperation<GitPushResult> _run(PushRequest request, List<String> remotes) {
    if (done) {
      return _now(_pushedWithRejection());
    }
    final GitPushResult plan = _plan(request, remotes);
    if (stops) {
      return _untilStoppedPush(plan);
    }
    final bool unreached = fails || (failsSecond && !request.bookmarks.contains('main'));
    return _now(_ran(plan, error: unreached ? _unreachable : null));
  }

  /// As jj without `git.fetch` / `git.push`: the only remote, else `origin`.
  List<String> _defaults() => _read(names.length == 1 ? names : names.where((name) => name == 'origin').toList());

  List<String> _read(List<String> remotes) => unreadable
      ? throw const ZanshinFfiException('jj.config_error', 'Failed to parse template') // l10n-ignore: demo data
      : remotes;

  /// The plan of a push of a change or named bookmarks to [remotes]: a bookmark created for the working copy, aborted
  /// for its empty description unless [request] allows it, and the bookmarks [request] names.
  GitPushResult _namedPlan(PushRequest request, List<String> remotes) => _result(
    <String, List<PushRef>>{
      for (final String remote in remotes)
        remote: <PushRef>[
          _ref(
            'push-ovknlmrozxyw',
            actionKind: PushActionKind.add,
            after: _currentCommit,
            path: request.allowEmptyDescription ? PushPath.push : PushPath.abort,
            rejection: _noDescription(_currentCommit.commit, workingCopy: true),
          ),
          for (final String name in request.bookmarks) _ref(name),
        ],
    },
    created: const <PushCreatedBookmark>[PushCreatedBookmark(name: 'push-ovknlmrozxyw', changeId: 'ovknlmro')],
  );

  NetworkOperation<T> _now<T>(T value) => NetworkOperation<T>(
    result: Future<T>.value(value),
    progress: const Stream<ProgressEvent>.empty(),
    cancel: () async {},
  );

  NetworkOperation<T> _refused<T>(ZanshinFfiException error) => NetworkOperation<T>(
    result: Future<T>.error(error),
    progress: const Stream<ProgressEvent>.empty(),
    cancel: () async {},
  );

  /// A call that runs until it is cancelled.
  NetworkOperation<T> _untilStopped<T>() {
    final call = Completer<T>();
    return NetworkOperation<T>(
      result: call.future,
      progress: const Stream<ProgressEvent>.empty(),
      cancel: () async {
        if (!call.isCompleted) {
          call.completeError(const ZanshinFfiException('jj.cancelled', 'Cancelled')); // l10n-ignore: jj's text
        }
      },
    );
  }

  /// A push that runs until it is cancelled, then answers [plan] as the bridge does: the first remote finished, git
  /// killed for the second, nothing recorded.
  NetworkOperation<GitPushResult> _untilStoppedPush(GitPushResult plan) {
    final call = Completer<GitPushResult>();
    if (!pushStarted.isCompleted) {
      pushStarted.complete();
    }
    return NetworkOperation<GitPushResult>(
      result: call.future,
      progress: const Stream<ProgressEvent>.empty(),
      cancel: () async {
        if (call.isCompleted) {
          return;
        }
        call.complete(
          GitPushResult(
            remotes: <PushRemote>[
              for (final (int i, PushRemote remote) in plan.remotes.indexed)
                PushRemote(
                  name: remote.name,
                  refs: remote.refs,
                  alreadyMatches: remote.alreadyMatches,
                  finished: i == 0,
                  error: i == 1 ? 'External git program failed' : null, // l10n-ignore: jj's text
                ),
            ],
            createdBookmarks: const <PushCreatedBookmark>[],
            hints: const <String>[],
            nothingChanged: false,
            dryRun: false,
            recorded: false,
            newOpId: 'op2',
            failure: const PushFailure(kind: PushFailureKind.cancelled, message: 'Cancelled'), // l10n-ignore: jj's text
          ),
        );
      },
    );
  }

  /// The demo plan of [request]'s mode for each of [remotes], with the sign plan when sign-on-push skips commits.
  GitPushResult _plan(PushRequest request, List<String> remotes) => _result(<String, List<PushRef>>{
    for (final String remote in remotes)
      remote: switch (request.mode) {
        PushMode.deleted => <PushRef>[?_deleted(request)],
        PushMode.tracked => <PushRef>[
          ?_deleted(request),
          _main(),
          if (remote == 'origin') ..._onOrigin(request, remote),
        ],
        PushMode.bare || PushMode.all => _refs(request, remote),
        PushMode.custom => _refs(request, remote).where((ref) {
          final List<String> named = ref.kind == PushRefKind.tag ? request.tags : request.bookmarks;
          return named.contains(ref.name);
        }).toList(),
      },
  }, signPlan: signSkips ? _signPlan : null);

  /// Every ref that differs from [remote].
  List<PushRef> _refs(PushRequest request, String remote) => <PushRef>[
    ?_deleted(request),
    _main(),
    _ref(
      'wip',
      path: PushPath.skip,
      after: _undescribedCommit,
      rejection: _noDescription(_undescribedCommit.commit),
    ),
    ..._onOrigin(request, remote),
    _ref('v1.5.0', kind: PushRefKind.tag, actionKind: PushActionKind.add),
  ];

  /// The refs that track origin and are new on upstream, as [request] pushes them to [remote]: jj creates them on
  /// upstream only with `--all`, or once they track it too.
  List<PushRef> _onOrigin(PushRequest request, String remote) => <PushRef>[
    if (remote == 'origin') ...<PushRef>[
      _ref('feature/ZAN-412', actionKind: PushActionKind.sideways, before: _asideCommit),
      _ref('nightly', kind: PushRefKind.tag),
    ] else
      for (final (PushRefKind kind, String name) in const <(PushRefKind, String)>[
        (PushRefKind.bookmark, 'feature/ZAN-412'),
        (PushRefKind.tag, 'nightly'),
      ])
        _newOn(
          remote,
          name,
          kind: kind,
          creates: request.mode == PushMode.all,
          tracked: <String>[...request.trackBookmarks, ...request.trackTags].contains('$name@$remote'),
        ),
  ];

  /// [name], new on [remote]: the push creates it there if it [creates] it without a name, or if it is [tracked].
  PushRef _newOn(
    String remote,
    String name, {
    required PushRefKind kind,
    required bool creates,
    required bool tracked,
  }) {
    final refusal = PushRefusal(
      kind: PushRefusalKind.newRemote,
      message: 'Refusing to create new remote ${kind.name} $name@$remote', // l10n-ignore: jj's text
    );
    return _ref(
      name,
      kind: kind,
      actionKind: PushActionKind.add,
      path: creates || tracked ? PushPath.push : PushPath.skip,
      refusal: creates || tracked ? null : refusal,
      explicitRefusal: tracked ? null : refusal,
    );
  }

  /// [plan] after it ran: every ref pushed, or none, as git failed at the first remote with [error].
  GitPushResult _ran(GitPushResult plan, {String? error}) => GitPushResult(
    remotes: <PushRemote>[
      for (final (int i, PushRemote remote) in plan.remotes.indexed)
        PushRemote(
          name: remote.name,
          refs: <PushRef>[
            for (final PushRef ref in remote.refs)
              _ref(
                ref.name,
                kind: ref.kind,
                actionKind: ref.actionKind,
                status: error == null ? PushRefStatus.pushed : PushRefStatus.notReached,
              ),
          ],
          alreadyMatches: const <PushRefName>[],
          finished: error == null,
          error: i == 0 ? error : null,
        ),
    ],
    createdBookmarks: const <PushCreatedBookmark>[],
    hints: const <String>[],
    nothingChanged: false,
    dryRun: false,
    recorded: error == null,
    newOpId: 'op', // l10n-ignore: demo data
    failure: error == null ? null : PushFailure(kind: PushFailureKind.pushError, message: error),
  );

  /// A push that ran: `main` pushed, `feature/ZAN-412` rejected by its lease.
  GitPushResult _pushedWithRejection() => GitPushResult(
    remotes: <PushRemote>[
      PushRemote(
        name: 'origin',
        refs: <PushRef>[
          _ref('main', status: PushRefStatus.pushed),
          _ref(
            'feature/ZAN-412',
            status: PushRefStatus.leaseRejected,
            actionKind: PushActionKind.sideways,
            before: _asideCommit,
          ),
        ],
        alreadyMatches: const <PushRefName>[],
        finished: true,
      ),
    ],
    createdBookmarks: const <PushCreatedBookmark>[],
    hints: const <String>[],
    nothingChanged: false,
    dryRun: false,
    recorded: true,
    newOpId: 'op2',
    description: 'push bookmark main to git remote origin', // l10n-ignore: jj's text
    failure: const PushFailure(
      kind: PushFailureKind.someRefsFailed,
      message: 'Failed to push some bookmarks', // l10n-ignore: jj's text
      hint:
          'Try fetching from the remote, then make the bookmark point to where you want it to be, and push '
          'again.', // l10n-ignore: jj's text
    ),
  );
}

/// jj's text of a fetch or push to a remote that git cannot reach.
const _unreachable =
    '$jjGitFailedLine\n'
    "fatal: unable to access 'https://example.com/a/b.git/': Could not resolve host: example.com\n"; // l10n-ignore: git's text

/// A refusal with a context and two hints.
const _hintsRefusal = ZanshinFfiException.withReport(
  'jj.invalid_input',
  "Failed to parse revset: Function `descripton` doesn't exist", // l10n-ignore: demo data
  precondition: null,
  warnings: <ZanshinWarning>[],
  hints: <String>[
    'Did you mean `description`?', // l10n-ignore: demo data
    'Check the config file: /Users/me/.config/jj/config.toml', // l10n-ignore: demo data
  ],
);

/// The refusal of a `git.private-commits` that does not parse, its diagram wider than the note.
const _diagramRefusal = ZanshinFfiException.withReport(
  'jj.revset_parse_error',
  ' --> 1:95\n  |\n'
      '1 | description(glob:"wip:*") | description(glob:"private:*") | author("lena@example.com") | gone(& x\n'
      '  |                                                                                               ^---\n'
      '  |\n  = expected <argument>', // l10n-ignore: jj's text
  precondition: null,
  warnings: <ZanshinWarning>[],
  hints: <String>[
    'See https://docs.jj-vcs.dev/latest/revsets/ or use `jj help -k revsets` for revsets syntax.', // l10n-ignore: demo
  ],
);

/// Story 11.30: what sign-on-push would do after `v1.5.0` was set on `main` — one commit signed, twelve tagged ones
/// skipped (the sheet lists ten, then "and 2 more").
final _signPlan = PushSignPlan(
  toSign: const <UnsignedCommit>[
    UnsignedCommit(
      commitId: '7d6c5b4a3f2e1d0c9b8a7f6e5d4c3b2a1f0e9d8c', // l10n-ignore: demo data
      changeId: 'ovknlmrozxywzzzzzzzzzzzzzzzzzzzz', // l10n-ignore: demo data
      changePrefixLen: 2,
    ),
  ],
  skipped: <UnsignedCommit>[
    for (var i = 0; i < 12; i++)
      UnsignedCommit(
        commitId: '${'9e8f7a6b5c4d'.substring(i % 6)}${'0123456789ab' * 4}'.substring(0, 40),
        changeId: '${'kpqxywzsvrtm'[i]}${'tnvoyqrwpmlk' * 3}'.substring(0, 32), // l10n-ignore: demo data
        changePrefixLen: i.isEven ? 3 : 4,
        // The first is one of two visible commits of its change.
        changeOffset: i == 0 ? 1 : null,
      ),
  ],
);

/// The project window's "Opened" toast after a conversion (Story 11.22): nothing left untracked, one remote bookmark
/// (Track), several with a warning (Track all) — the app's own [openReportToast].
class _OpenedToasts extends StatelessWidget {
  const _OpenedToasts();

  static const _reports = <ProjectOpenReport>[
    ProjectOpenReport(name: 'myapp', warnings: <ZanshinWarning>[]),
    ProjectOpenReport(name: 'myapp', warnings: <ZanshinWarning>[], trackableRemoteBookmarks: <String>['main@origin']),
    ProjectOpenReport(
      name: 'myapp',
      warnings: <ZanshinWarning>[
        ZanshinWarning(
          code: ZanshinWarningCode.colocatedInGitWorktree,
          message: 'Workspace is a linked Git worktree; colocation may not work as expected.', // l10n-ignore: demo data
        ),
      ],
      trackableRemoteBookmarks: <String>['main@origin', 'stage@origin', 'feature/ZAN-412@origin'],
    ),
  ];

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: <Widget>[
        for (final ProjectOpenReport report in _reports)
          openReportToast(context, report, onTrack: () {}, onDismiss: () {}),
      ],
    ),
  );
}

/// The island in its states: idle, with the poll's badge, a Reload that waits for the remotes (a click stops it),
/// fetching (a click stops it), pushing without the Push window (a click stops it), without a remote, without a default
/// remote, with remotes jj refuses to read, stale.
class _IslandStates extends StatelessWidget {
  const _IslandStates({required this.viewModelFactory});

  final ViewModelFactory<_IslandStatesModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: <Widget>[
          for (final SyncModel sync in <SyncModel>[
            model.idle,
            model.badge,
            model.waiting,
            model.fetching,
            model.pushing,
            model.none,
            model.noDefault,
            model.unreadable,
            model.stale,
          ])
            SyncIsland(onReload: () => unawaited(sync.reload()), sync: sync),
          const SyncIsland(onReload: null),
        ],
      ),
    ),
  );
}

/// The toast of a Reload: what changed on one remote, and git's lines for the one that refused the login.
class _ReloadWarning extends StatelessWidget {
  const _ReloadWarning({required this.viewModelFactory});

  final ViewModelFactory<_IslandStatesModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    // After the remotes are read, so that they do not count as changed.
    init: (model) => unawaited(model.refused.reloadRemotes().then((_) => model.refused.reload())),
    builder: (context, model, _) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: <Widget>[
          SyncIsland(onReload: () => unawaited(model.refused.reload()), sync: model.refused),
          Expanded(child: ShellToastView(toasts: model.toasts)),
        ],
      ),
    ),
  );
}

/// The toast of a push of `main` that skipped 42 bookmarks for two reasons.
class _PushWarning extends StatelessWidget {
  const _PushWarning({required this.viewModelFactory});

  final ViewModelFactory<_IslandStatesModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => unawaited(
      model.skipping.reloadRemotes().then((_) => model.skipping.pushNow(const PushRequest())),
    ),
    builder: (context, model, _) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: ShellToastView(toasts: model.toasts),
    ),
  );
}

/// The toasts of a fetch and of a push, as after a delete, that git failed.
class _FailedFetchAndPush extends StatelessWidget {
  const _FailedFetchAndPush({required this.viewModelFactory});

  final ViewModelFactory<_IslandStatesModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => unawaited(model.fail()),
    builder: (context, model, _) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: ShellToastView(toasts: model.toasts),
    ),
  );
}

/// The island demo's sync models, each over its own graph, sharing their toasts.
class _IslandStatesModel extends ChangeNotifier {
  final toasts = ShellToasts();
  final _graphs = <GraphViewModel>[];
  final _models = <SyncModel>[];

  late final SyncModel idle = _model();
  late final SyncModel badge = _model(poll: RemotePollSetting.fiveMinutes);
  late final SyncModel waiting = _model(waits: true);
  late final SyncModel refused = _model(names: const <String>['origin', 'upstream']);
  late final SyncModel fetching = _model();
  late final SyncModel pushing = _model(stops: true);
  late final SyncModel skipping = _model(skips: true);
  late final SyncModel failing = _model(fails: true);
  late final SyncModel none = _model(names: const <String>[]);
  late final SyncModel noDefault = _model(names: const <String>['fork', 'mirror']);
  late final SyncModel unreadable = _model(unreadable: true);
  late final SyncModel stale = _model(stale: true);

  void start() {
    // After the remotes are read.
    unawaited(fetching.reloadRemotes().then((_) => fetching.fetch()));
    unawaited(waiting.reload());
    // The delete sheet's "now": a bookmark deleted on the remote.
    unawaited(
      pushing.reloadRemotes().then(
        (_) => pushing.pushNow(
          const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['old']),
        ),
      ),
    );
  }

  /// A fetch, then a push without the window, which both fail.
  Future<void> fail() async {
    await failing.reloadRemotes();
    await failing.fetch();
    await failing.pushNow(const PushRequest());
  }

  @override
  void dispose() {
    for (final SyncModel model in _models) {
      model.dispose();
    }
    for (final GraphViewModel graph in _graphs) {
      graph.dispose();
    }
    toasts.dispose();
    super.dispose();
  }

  /// A model whose [poll] is Off unless given: a check at the opening would put the badge on it.
  SyncModel _model({
    bool stale = false,
    bool unreadable = false,
    bool waits = false,
    bool stops = false,
    bool skips = false,
    bool fails = false,
    List<String> names = const <String>['origin'],
    RemotePollSetting poll = RemotePollSetting.off,
  }) {
    final graph = GraphViewModel()..init(FakeGraphSource((_) => _emptyLayout(), staleCause: stale ? 'stale' : null));
    _graphs.add(graph);
    final model = SyncModel(
      sync: _DemoSync(names: names, unreadable: unreadable, waits: waits, stops: stops, skips: skips, fails: fails),
      graph: graph,
      toasts: toasts,
      pollSetting: () => poll,
    );
    _models.add(model);
    return model;
  }
}

GraphLayout _emptyLayout() => RecordedGraphLayout(
  mode: GraphMode.compact,
  unit: 1,
  rows: 0,
  colCount: 0,
  keys: const <String>[],
  cols: Int32List(0),
  nodeRows: Int32List(0),
  parentCounts: Int32List(0),
  elided: Uint8List(0),
  edgeChildren: Int32List(0),
  edgeParents: Int32List(0),
  edgeKinds: const <GraphEdgeKind>[],
  edgeShapes: const <GraphEdgeShape>[],
  operationId: 'op',
  commitIds: const <String>[],
  changeIdPrefixLengths: Int32List(0),
);

/// One Push state over [_DemoSync]: the Push window's content at the size the window first opens with.
class _SheetHost extends StatelessWidget {
  const _SheetHost({required this.viewModelFactory, super.key});

  final ViewModelFactory<_SheetModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) => Center(
      child: SizedBox.fromSize(
        size: pushWindowSpec.size,
        child: PushSheet(model: model.pushSheet),
      ),
    ),
  );
}

/// The sheet's model for one [_Sheet] state, played to that state once it loaded.
class _SheetModel extends ChangeNotifier {
  _SheetModel(_Sheet sheet)
    : this._(
        sheet,
        _DemoSync(
          names: switch (sheet) {
            _Sheet.ticks ||
            _Sheet.remotes ||
            _Sheet.created ||
            _Sheet.doneSecond ||
            _Sheet.pushing ||
            _Sheet.stopped => const <String>['origin', 'upstream'],
            _ => const <String>['origin'],
          },
          stops: sheet == _Sheet.pushing || sheet == _Sheet.stopped,
          done: sheet == _Sheet.done,
          failsSecond: sheet == _Sheet.doneSecond,
          gitSwitcher: sheet == _Sheet.gitSwitcher,
          refusal: switch (sheet) {
            _Sheet.refused => _hintsRefusal,
            _Sheet.diagram => _diagramRefusal,
            _ => null,
          },
          signSkips: sheet == _Sheet.signSkips,
          untracked: sheet == _Sheet.untracked,
          holdsDryRuns: sheet == _Sheet.early || sheet == _Sheet.ticks,
          answersBare: sheet == _Sheet.ticks,
        ),
      );

  _SheetModel._(this.sheet, this._sync)
    : pushSheet = PushSheetModel(
        sync: _sync,
        change: (shown: const ZsChangeId('@'), rev: '@'),
        onPushed: (_) {},
        fetch: ({remotes}) async {},
      );

  static const PushRowKey _feature = (kind: PushRefKind.bookmark, name: 'feature/ZAN-412');

  final _Sheet sheet;
  final _DemoSync _sync;
  final PushSheetModel pushSheet;

  void start() => unawaited(_play());

  @override
  void dispose() {
    pushSheet.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    await pushSheet.load();
    switch (sheet) {
      case _Sheet.preselection ||
          _Sheet.early ||
          _Sheet.ticks ||
          _Sheet.gitSwitcher ||
          _Sheet.refused ||
          _Sheet.diagram ||
          _Sheet.signSkips:
        break;
      case _Sheet.untracked:
        // `side` ticked: the footer shows its track line above the push.
        pushSheet.toggle((kind: PushRefKind.bookmark, name: 'side'));
      case _Sheet.remotes:
        pushSheet.toggleRemote('upstream');
      case _Sheet.created:
        pushSheet.toggleRemote('upstream');
        await _checked();
        pushSheet.toggleCreate(_feature, 'upstream');
      case _Sheet.doneSecond:
        pushSheet.toggleRemote('upstream');
        await _checked();
        // One choice by hand: `main` goes to both remotes, what is new on upstream only to origin.
        pushSheet.toggle((kind: PushRefKind.tag, name: 'v1.5.0'));
        await _checked();
        await pushSheet.push();
      case _Sheet.change:
        pushSheet
          ..setAllow(PushAllow.emptyDescription, true)
          ..setChange(true);
      case _Sheet.done:
        await _checked();
        await pushSheet.push();
      case _Sheet.pushing || _Sheet.stopped:
        pushSheet.toggleRemote('upstream');
        await _checked();
        final Future<void> push = pushSheet.push();
        if (sheet == _Sheet.stopped) {
          // Once git runs: the note then names both remotes.
          await _sync.pushStarted.future;
          pushSheet.cancel();
        }
        await push;
    }
  }

  /// Completes once the command's dry run passed.
  Future<void> _checked() async {
    final ready = Completer<void>();
    void check() {
      if (!pushSheet.checking && !ready.isCompleted) {
        ready.complete();
      }
    }

    pushSheet.addListener(check);
    check();
    await ready.future;
    pushSheet.removeListener(check);
  }
}
