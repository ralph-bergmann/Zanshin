// SPDX-License-Identifier: MIT

// The push stand-ins against the REAL worker isolate and cdylib. FakeRemoteSync plans nothing itself, so its case is
// the push answers the tests feed it (`ralph()`) and the widgetbook's `gitSwitcherPlan`, compared with what the real
// RepoRemoteSync plans for a repository built to match them: a colocated repository and a local bare `origin`, `fresh`
// new and `main` ahead of an untracked `main@origin`, then tracked. The cancel rule and the order of calls run
// against both: a real push or fetch is held by a slow `git.executable-path` wrapper, which writes repo-scope config and
// so needs the pinned jj config.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart' show effectiveConfigEntry;
import 'package:zanshin/src/features/sync/push_sheet_model.dart' show reachedRemotes;
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/jj_error_text.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../../widgetbook/folders/sync.dart' show gitSwitcherPlan;
import '../helpers/fake_remote_sync.dart';
import '../helpers/push_answers.dart';
import '../helpers/push_repo.dart';
import '../helpers/test_worker.dart';

const _modes = <PushMode>[PushMode.bare, PushMode.tracked, PushMode.all, PushMode.deleted];

final _hex = RegExp(r'\b[0-9a-f]{12,40}\b');

/// One side of the call cases: its `sync`, how it holds a git run (a check's alone with `checksOnly`) and how a test
/// sees one running, how `origin` stops answering, how long a call that must not answer gets to do so, and how it holds
/// a dry run or a track until its `release`.
typedef _CallSubject = ({
  RemoteSync sync,
  Future<void> Function({bool checksOnly}) holdGit,
  Future<void> Function() gitRuns,
  void Function() breakOrigin,
  Future<void> Function() wait,
  void Function() holdHandle,
  void Function() release,
});

void main() {
  group('push answers against the real plans', () {
    late ZanshinWorker worker;
    late Directory temp;
    final real = <String, List<String>>{};

    setUpAll(() async {
      worker = await startTestWorker();
      temp = Directory.systemTemp.createTempSync('zanshin_push_conformance_');
      final (path: _, :RepoHandle handle, :RemoteSync sync) = await _ralphsRepo(worker, temp);
      final List<Bookmark> rows = await handle.bookmarks(allRemotes: true);
      expect(
        <bool>[
          for (final Bookmark b in rows)
            if (b.kind case RemoteBookmark(remoteName: 'origin', :final tracked) when b.name == 'main') tracked,
        ],
        <bool>[false],
        reason: 'the conversion leaves main@origin untracked',
      );
      for (final tracked in <bool>[false, true]) {
        if (tracked) {
          await sync.track(<String>['main@origin']);
        }
        for (final PushMode mode in _modes) {
          real['$tracked ${mode.name}'] = _rows(await sync.push(PushRequest(mode: mode, dryRun: true)).result);
        }
      }
    });

    tearDownAll(() async {
      await worker.close();
      temp.deleteSync(recursive: true);
    });

    for (final tracked in <bool>[false, true]) {
      final state = tracked ? 'tracked' : 'untracked';
      for (final PushMode mode in _modes) {
        final request = PushRequest(mode: mode, dryRun: true);
        test('ralph(), main@origin $state, ${mode.name}', () async {
          final fake = FakeRemoteSync();
          fake.pushAnswer = ralph(fake);
          if (tracked) {
            await fake.track(<String>['main@origin']);
          }
          expect(_rows(fake.pushAnswer(request)), real['$tracked ${mode.name}']);
        });
        test('gitSwitcherPlan, main@origin $state, ${mode.name}', () {
          expect(_rows(gitSwitcherPlan(request, tracked: tracked)), real['$tracked ${mode.name}']);
        });
      }
    }
  });

  group('PushRepo against the real plans, with a second remote', () {
    // One repository in both worlds, in jj's order.
    const onOrigin = <String, OnRemote>{'origin': OnRemote.older};
    final refs = <RepoRef>[
      RepoRef('beta', on: onOrigin),
      // `revsets.git-push` leaves out what origin has already.
      RepoRef(
        'even',
        on: const <String, OnRemote>{'origin': OnRemote.untrackedEqual},
        outside: const <String>{'origin'},
      ),
      RepoRef('fresh'),
      RepoRef('gamma', on: const <String, OnRemote>{'origin': OnRemote.synced}),
      RepoRef('loose', on: const <String, OnRemote>{'origin': OnRemote.untrackedOlder}),
      RepoRef('main', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
      RepoRef(
        'wip',
        on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older},
        outside: const <String>{'origin', 'upstream'},
        rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription]),
        rejectedOn: const <String>{'upstream'},
      ),
      RepoRef('v1', kind: PushRefKind.tag),
      RepoRef('v2', kind: PushRefKind.tag, on: onOrigin),
    ];
    late ZanshinWorker worker;
    late Directory temp;
    late RemoteSync sync;

    setUpAll(() async {
      worker = await startTestWorker();
      temp = Directory.systemTemp.createTempSync('zanshin_push_repo_conformance_');
      sync = await _twoRemotes(worker, temp, refs);
    });

    tearDownAll(() async {
      await worker.close();
      temp.deleteSync(recursive: true);
    });

    for (final remotes in <List<String>?>[
      null,
      <String>['upstream'],
    ]) {
      for (final (String name, PushRequest request) in <(String, PushRequest)>[
        for (final PushMode mode in _modes) (mode.name, PushRequest(remotes: remotes, mode: mode, dryRun: true)),
        for (final ref in refs) ...<(String, PushRequest)>[
          ('${ref.name} by name', _byName(ref, remotes: remotes, dryRun: true)),
          (
            '${ref.name} by name after its tracks',
            _byName(ref, remotes: remotes).dryRunTracking(
              bookmarks: <String>[
                if (ref.kind == PushRefKind.bookmark) ...<String>[
                  if (ref.on['origin'] case final OnRemote state when !state.tracked) '${ref.name}@origin',
                  if (ref.on['upstream'] == null) '${ref.name}@upstream',
                ],
              ],
              tags: <String>[
                if (ref.kind == PushRefKind.tag && ref.on['upstream'] == null) '${ref.name}@upstream',
              ],
            ),
          ),
        ],
      ]) {
        test('$name to ${remotes?.join(', ') ?? 'the default remotes'}', () async {
          final (:PushFailure? failure, :List<String> rows) = await _planOf(sync, request);
          final fake = PushRepo(refs);
          final (failure: PushFailure? fakeFailure, rows: List<String> fakeRows) = await _planOf(fake, request);
          expect(fakeRows, rows);
          expect((fakeFailure?.kind, _noIds(fakeFailure?.message)), (failure?.kind, _noIds(failure?.message)));
        });
      }
    }

    test('a recorded push of --named creates the bookmark: jj refuses that name next, and pushes it by name', () async {
      final Directory other = Directory.systemTemp.createTempSync('zanshin_push_named_conformance_');
      addTearDown(() => other.deleteSync(recursive: true));
      const first = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, named: <String>['mine=@-']);
      Future<List<Object?>> facts(RemoteSync sync) async {
        final bool recorded = (await sync.push(first).result).recorded;
        Object? refusal;
        try {
          await sync.push(first.asDryRun).result;
        } on ZanshinFfiException catch (error) {
          refusal = (error.code, error.context, error.hints.join('\n'));
        }
        final (:PushFailure? failure, :List<String> rows) = await _planOf(
          sync,
          const PushRequest(mode: PushMode.custom, bookmarks: <String>['mine'], dryRun: true),
        );
        return <Object?>[recorded, refusal, rows.join('\n'), failure?.message];
      }

      final List<Object?> real = await facts(await _twoRemotes(worker, other, const <RepoRef>[]));
      expect(real[1], isNotNull);
      expect(await facts(PushRepo(<RepoRef>[])), real);
    });
  });

  final callCases = <String, AsyncValueSetter<_CallSubject>>{
    // Nothing holds a real dry run; `a_dry_run_cancelled_before_it_starts_answers_its_plan` in
    // crates/zanshin-jj/tests/it/network_cancel.rs pins the bridge's rule that a dry run has no cancel checkpoint.
    'a dry run cancelled while it runs answers its plan': (s) async {
      const request = PushRequest(dryRun: true);
      s.holdHandle();
      final NetworkOperation<GitPushResult> dryRun = s.sync.push(request);
      await dryRun.cancel();
      s.release();
      final GitPushResult plan = await dryRun.result;
      expect(plan.failure, isNull);
      expect(_rows(plan), _rows(await s.sync.push(request).result));
    },
    'a push cancelled while git runs fails as cancelled': (s) async {
      await s.holdGit();
      final NetworkOperation<GitPushResult> push = s.sync.push(const PushRequest(mode: PushMode.tracked));
      await s.gitRuns();
      await push.cancel();
      final GitPushResult result = await push.result;
      expect((result.failure?.kind, result.failure?.message), (PushFailureKind.cancelled, 'Cancelled'));
    },
    'a push cancelled while git runs reaches the remote git ran for': (s) async {
      await s.holdGit();
      final NetworkOperation<GitPushResult> push = s.sync.push(const PushRequest(mode: PushMode.all));
      await s.gitRuns();
      await push.cancel();
      final GitPushResult result = await push.result;
      expect((result.failure?.kind, result.recorded), (PushFailureKind.cancelled, false));
      expect(reachedRemotes(result), <String>['origin']);
    },
    "git fails at a remote: that remote's error is the push's failure, jj's line, then git's own lines": (s) async {
      s.breakOrigin();
      final GitPushResult result = await s.sync.push(const PushRequest(mode: PushMode.all)).result;
      expect((result.failure?.kind, result.recorded), (PushFailureKind.pushError, false));
      final PushRemote origin = result.remotes.single;
      expect((origin.finished, origin.error), (false, result.failure?.message));
      expect(result.failure?.message, startsWith('$jjGitFailedLine\nfatal: '));
    },
    'a dry run and a push answer beside a running check': (s) async {
      await s.holdGit(checksOnly: true);
      final NetworkOperation<Object?> check = s.sync.remoteChanges('origin');
      await s.gitRuns();
      var checked = false;
      final Future<void> refused = expectLater(
        check.result.whenComplete(() => checked = true),
        _refuses('jj.cancelled'),
      );
      const request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['fresh']);
      for (final sent in <PushRequest>[request.asDryRun, request]) {
        final GitPushResult answer = await s.sync.push(sent).result.timeout(const Duration(seconds: 10));
        expect(answer.remotes.single.refs.map((ref) => ref.name), <String>['fresh'], reason: '$sent');
        expect(checked, isFalse, reason: 'the check still runs');
      }
      await check.cancel();
      await refused;
    },
    'a push cancelled while it waits behind a fetch reaches no remote': (s) async {
      await s.holdGit();
      final NetworkOperation<GitFetchResult> fetch = s.sync.fetch();
      await s.gitRuns();
      final NetworkOperation<GitPushResult> push = s.sync.push(const PushRequest(mode: PushMode.all));
      await push.cancel();
      final Future<void> fetched = expectLater(fetch.result, _refuses('jj.cancelled'));
      await fetch.cancel();
      await fetched;
      final GitPushResult result = await push.result;
      expect((result.failure?.kind, result.recorded), (PushFailureKind.cancelled, false));
      expect(reachedRemotes(result), isEmpty);
      expect(result.remotes.map((remote) => remote.name), <String>['origin'], reason: 'the plan comes back');
    },
    'a fetch cancelled while git runs refuses with jj.cancelled': (s) async {
      await s.holdGit();
      final NetworkOperation<GitFetchResult> fetch = s.sync.fetch();
      await s.gitRuns();
      final Future<void> refused = expectLater(
        fetch.result,
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.cancelled')),
      );
      await fetch.cancel();
      await refused;
    },
    'a fetch from a named remote fetches only that remote': (s) async {
      final GitFetchResult fetched = await s.sync.fetch(remotes: <String>['upstream']).result;
      expect(fetched.remotes, <String>['upstream']);
    },
    'a check cancelled while git runs refuses with jj.cancelled': (s) async {
      await s.holdGit();
      final NetworkOperation<Object?> check = s.sync.remoteChanges('origin');
      await s.gitRuns();
      final Future<void> refused = expectLater(check.result, _refuses('jj.cancelled'));
      await check.cancel();
      await refused;
    },
    for (final (String what, String wrapper, AsyncValueSetter<RemoteSync> call)
        in <(String, String, AsyncValueSetter<RemoteSync>)>[
          ('a check', jjGitCheckFailedLine, (sync) => sync.remoteChanges('origin').result),
          ('a fetch', jjGitFailedLine, (sync) => sync.fetch(remotes: <String>['origin']).result),
        ])
      "$what that fails refuses with jj.network_error: a wrapper line, then git's own lines": (s) async {
        s.breakOrigin();
        Object? refusal;
        try {
          await call(s.sync);
        } on ZanshinFfiException catch (error) {
          refusal = error;
        }
        expect(refusal, isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.network_error'));
        final List<String> lines = (refusal! as ZanshinFfiException).context!.split('\n');
        expect(lines.first, wrapper);
        expect(lines.skip(1).first, startsWith('fatal: '));
        expect(lines.last, isEmpty, reason: "git's last line break stays");
      },
    'a fetch sent while a check runs waits for it, also once it is cancelled': (s) async {
      await s.holdGit();
      final NetworkOperation<Object?> check = s.sync.remoteChanges('origin');
      await s.gitRuns();
      final answered = <String>[];
      final NetworkOperation<GitFetchResult> fetch = s.sync.fetch();
      final Future<void> fetched = expectLater(
        fetch.result.whenComplete(() => answered.add('fetch')),
        _refuses('jj.cancelled'),
      );
      await fetch.cancel();
      await s.wait();
      expect(answered, isEmpty, reason: 'the check still runs');

      final Future<void> checked = expectLater(
        check.result.whenComplete(() => answered.add('check')),
        _refuses('jj.cancelled'),
      );
      await check.cancel();
      await Future.wait(<Future<void>>[fetched, checked]);
      expect(answered, <String>['check', 'fetch']);
    },
    'a read runs beside a check, but a read and a dry run wait once a fetch waits behind that check, also once the '
        'fetch is cancelled': (s) async {
      await s.holdGit();
      final NetworkOperation<Object?> check = s.sync.remoteChanges('origin');
      await s.gitRuns();
      expect(await s.sync.fetchRemotes(), <String>['origin']);

      final answered = <String>[];
      final NetworkOperation<GitFetchResult> fetch = s.sync.fetch();
      final calls = <Future<void>>[
        expectLater(fetch.result.whenComplete(() => answered.add('fetch')), _refuses('jj.cancelled')),
        s.sync.push(const PushRequest(dryRun: true)).result.then((_) => answered.add('dry run')),
        s.sync.fetchRemotes().then((_) => answered.add('read')),
      ];
      await fetch.cancel();
      await s.wait();
      expect(answered, isEmpty, reason: 'the check still runs');
      final Future<void> checked = expectLater(check.result, _refuses('jj.cancelled'));
      await check.cancel();
      await Future.wait(<Future<void>>[checked, ...calls]);
      expect(answered, <String>['fetch', 'dry run', 'read']);
    },
    'a check sent while a push runs waits for it': (s) async {
      await s.holdGit();
      final answered = <String>[];
      final NetworkOperation<GitPushResult> push = s.sync.push(const PushRequest(mode: PushMode.all));
      await s.gitRuns();
      final NetworkOperation<Object?> check = s.sync.remoteChanges('origin');
      final calls = <Future<void>>[
        push.result.then((_) => answered.add('push')),
        expectLater(check.result.whenComplete(() => answered.add('check')), _refuses('jj.cancelled')),
      ];
      await check.cancel();
      await s.wait();
      expect(answered, isEmpty, reason: 'the push still runs');
      await push.cancel();
      await Future.wait(calls);
      expect(answered, <String>['push', 'check']);
    },
    'a check sent while a check runs waits for it': (s) async {
      await s.holdGit();
      final NetworkOperation<Object?> first = s.sync.remoteChanges('origin');
      await s.gitRuns();
      final answered = <String>[];
      final NetworkOperation<Object?> second = s.sync.remoteChanges('upstream');
      final calls = <Future<void>>[
        expectLater(first.result.whenComplete(() => answered.add('first')), _refuses('jj.cancelled')),
        expectLater(second.result.whenComplete(() => answered.add('second')), _refuses('jj.cancelled')),
      ];
      await second.cancel();
      await s.wait();
      expect(answered, isEmpty, reason: 'the first check still runs');
      await first.cancel();
      await Future.wait(calls);
      expect(answered, <String>['first', 'second']);
    },
    for (final (String what, AsyncValueSetter<RemoteSync> call) in <(String, AsyncValueSetter<RemoteSync>)>[
      ('a track', (sync) => sync.track(<String>['main@origin'])),
      ('a rename', (sync) => sync.rename('fresh', 'renamed')),
    ])
      '$what sent while a dry run is out answers after it': (s) async {
        s.holdHandle();
        final answered = <String>[];
        final calls = <Future<void>>[
          s.sync.push(const PushRequest(dryRun: true)).result.then((_) => answered.add('dry run')),
          call(s.sync).then((_) => answered.add('call')),
        ];
        await pumpEventQueue();
        s.release();
        await Future.wait(calls);
        expect(answered, <String>['dry run', 'call']);
      },
    'the config is read while a push runs; the bookmarks and the tags wait for it': (s) async {
      await s.holdGit();
      final answered = <String>[];
      final NetworkOperation<GitPushResult> push = s.sync.push(const PushRequest(mode: PushMode.all));
      final calls = <Future<void>>[
        push.result.then((_) => answered.add('push')),
        s.sync.bookmarks().then((_) => answered.add('bookmarks')),
        s.sync.tags().then((_) => answered.add('tags')),
      ];
      await s.gitRuns();
      await s.sync.pushConfig().timeout(const Duration(seconds: 10));
      expect(answered, isEmpty, reason: 'the push still runs');
      await push.cancel();
      await Future.wait(calls);
      expect(answered, <String>['push', 'bookmarks', 'tags']);
    },
    for (final (String what, AsyncValueSetter<RemoteSync> call) in <(String, AsyncValueSetter<RemoteSync>)>[
      ('a dry run', (sync) => sync.push(const PushRequest(dryRun: true)).result),
      ('a track', (sync) => sync.track(<String>['main@origin'])),
    ])
      'the reads sent after $what answer after it': (s) async {
        s.holdHandle();
        final answered = <String>[];
        final calls = <Future<void>>[
          call(s.sync).then((_) => answered.add('call')),
          s.sync.fetchRemotes().then((_) => answered.add('fetch')),
          s.sync.pushRemotes().then((_) => answered.add('push')),
          s.sync.remoteNames().then((_) => answered.add('names')),
          s.sync.bookmarks().then((_) => answered.add('bookmarks')),
          s.sync.tags().then((_) => answered.add('tags')),
        ];
        await pumpEventQueue();
        s.release();
        await Future.wait(calls);
        expect(answered, <String>['call', 'fetch', 'push', 'names', 'bookmarks', 'tags']);
      },
  };

  group('FakeRemoteSync: cancels and the order of calls', () {
    late _CallSubject subject;

    setUp(() {
      final fake = FakeRemoteSync();
      fake.pushAnswer = ralph(fake);
      subject = (
        sync: fake,
        holdGit: ({checksOnly = false}) async => fake
          ..pushGate = checksOnly ? null : Completer<void>()
          ..fetchGate = checksOnly ? null : Completer<void>()
          ..changesGate = Completer<void>(),
        gitRuns: pumpEventQueue,
        breakOrigin: () {
          const said = 'fatal: Could not read from remote repository.\n';
          final ZanshinFfiException refusal = gitFetchRefusal(said);
          fake
            ..changesErrors['origin'] = gitRefusal(said)
            ..fetchAnswer = (() => throw refusal)
            ..pushAnswer = (_) => pushResult(
              <String, List<PushRef>>{
                'origin': <PushRef>[pushRef('main')],
              },
              failure: PushFailure(kind: PushFailureKind.pushError, message: refusal.context!),
              stoppedAt: 'origin',
            );
        },
        wait: pumpEventQueue,
        holdHandle: () => fake.trackGate = fake.dryRunGate = Completer<void>(),
        release: () {
          fake.dryRunGate?.complete();
          fake.trackGate = fake.dryRunGate = null;
        },
      );
    });

    callCases.forEach((name, run) => test(name, () => run(subject)));
  });

  group('RepoRemoteSync (real worker): cancels and the order of calls', () {
    late ZanshinWorker worker;
    late _CallSubject subject;

    setUpAll(() async {
      worker = await startTestWorker();
    });

    tearDownAll(() => worker.close());

    setUp(() async {
      final Directory temp = Directory.systemTemp.createTempSync('zanshin_push_cancel_');
      addTearDown(() => temp.delete(recursive: true));
      final (:String path, handle: _, :RemoteSync sync) = await _ralphsRepo(
        worker,
        temp,
        moreRemotes: <String>['upstream'],
      );
      await sync.track(<String>['main@origin']);
      final marker = File('${temp.path}/git-started');
      subject = (
        sync: sync,
        holdGit: ({checksOnly = false}) async {
          final String realGit = (Process.runSync('/bin/sh', <String>['-c', 'command -v git']).stdout as String).trim();
          final wrapper = File('${temp.path}/slow-git')
            ..writeAsStringSync(
              '#!/bin/sh\n'
              "${checksOnly ? "case \"\$*\" in *ls-remote*) ;; *) exec '$realGit' \"\$@\" ;; esac\n" : ''}"
              "touch '${marker.path}'\n'$realGit' \"\$@\"; s=\$?; sleep 30; exit \$s\n",
            );
          Process.runSync('chmod', <String>['755', wrapper.path]);
          await worker.configSet(
            const ConfigScopeTarget(ConfigScope.repo),
            'git.executable-path',
            wrapper.path,
            workspaceRoot: path,
          );
        },
        gitRuns: () async {
          final DateTime deadline = DateTime.now().add(const Duration(seconds: 20));
          while (!marker.existsSync()) {
            if (DateTime.now().isAfter(deadline)) {
              fail('git never started');
            }
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        },
        // git itself must refuse: for a remote whose folder is gone a fetch and a push answer with jj's own text.
        breakOrigin: () =>
            File('${temp.path}/origin.git/config').writeAsStringSync('[core]\n\trepositoryformatversion = 99\n'),
        wait: () => Future<void>.delayed(const Duration(milliseconds: 300)),
        holdHandle: () {},
        release: () {},
      );
    });

    callCases.forEach((name, run) => test(name, () => run(subject)));
  });
}

Matcher _refuses(String code) => throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', code));

String? _refusal(PushRefusal? r) => r == null ? null : '${r.kind.name}: ${r.message} / ${r.hint}';

String? _noIds(String? text) => text?.replaceAll(_hex, '<id>');

/// [plan] as the facts the Push sheet reads, one line per row: of the two sides only which ids there are, as the ids
/// themselves differ from repository to repository.
List<String> _rows(GitPushResult plan) => <String>[
  for (final PushRemote remote in plan.remotes)
    for (final PushRef r in remote.refs)
      <Object?>[
        remote.name,
        r.kind.name,
        r.name,
        r.actionKind?.name,
        _noIds(r.action),
        <String>[
          if (r.before != null) 'before',
          if (r.beforeChangeId != null) 'before change',
          if (r.after != null) 'after',
          if (r.afterChangeId != null) 'after change',
        ],
        r.path.name,
        _refusal(r.refusal),
        _refusal(r.explicitRefusal),
        r.rejection?.reasonKinds.map((reason) => reason.name).join(', '),
        r.untracked?.name,
      ].join(' | '),
];

Future<void> _git(String path, List<String> args) async {
  final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
  if (result.exitCode != 0) {
    fail('git ${args.join(' ')} failed: ${result.stderr}');
  }
}

/// What [sync] plans for [request]: its rows, and how jj refuses it.
Future<({List<String> rows, PushFailure? failure})> _planOf(RemoteSync sync, PushRequest request) async {
  final GitPushResult plan = await sync.push(request).result;
  return (rows: _rows(plan), failure: plan.failure);
}

/// A repository in a fresh folder below [temp] whose [refs] are where each says on the bare remotes `origin` and
/// `upstream`, both default push remotes.
Future<RemoteSync> _twoRemotes(ZanshinWorker worker, Directory temp, List<RepoRef> refs) async {
  const remotes = <String>['origin', 'upstream'];
  final String root = temp.resolveSymbolicLinksSync();
  final path = '$root/repo';
  await Directory(path).create();
  await _git(path, <String>['init', '-b', 'start']);
  await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
  await _git(path, <String>['config', 'user.name', 'Test']);
  for (final remote in remotes) {
    await _git(root, <String>['init', '--bare', '-b', 'main', '$remote.git']);
    await _git(path, <String>['remote', 'add', remote, 'file://$root/$remote.git']);
  }
  Future<String> commit(String message) async {
    await _git(path, <String>['commit', '--allow-empty', '--allow-empty-message', '-m', message, '--no-gpg-sign']);
    final ProcessResult head = await Process.run('git', <String>['-C', path, 'rev-parse', 'HEAD']);
    return (head.stdout as String).trim();
  }

  final commits = <String>[
    for (final message in <String>['old', 'pushed', 'new']) await commit(message),
  ];
  // On a branch of its own: below a tag the undescribed commit would be immutable, and jj checks no such commit.
  await _git(path, <String>['checkout', '-b', 'own', commits.first]);
  final own = <String>[await commit(''), await commit('described')];
  await _git(path, <String>['checkout', 'start']);
  final RepoHandle handle = await worker.convert(path);
  addTearDown(handle.close);
  await worker.configSet(
    const ConfigScopeTarget(ConfigScope.repo),
    'git.push',
    '["origin", "upstream"]',
    workspaceRoot: path,
  );
  final sync = RepoRemoteSync(() => handle, config: (_) async => null);
  for (final ref in refs) {
    await _place(handle, sync, ref, commits, own: own);
  }
  await handle.bookmarkForget(<String>['start', 'own']);
  return sync;
}

/// Creates [ref] and pushes it, so that each remote has it as it says, with [commits] of the older refs, of those that
/// do not move after their push, and of the newest. One that some remotes reject is on [own], an undescribed commit,
/// which the other remotes have, and its child.
Future<void> _place(
  RepoHandle handle,
  RemoteSync sync,
  RepoRef ref,
  List<String> commits, {
  required List<String> own,
}) async {
  Future<void> put(String revision) async => ref.kind == PushRefKind.bookmark
      ? await handle.bookmarkSet(<String>[ref.name], revision: revision)
      : await handle.tagSet(<String>[ref.name], revision: revision, allowMove: true);

  if (ref.on.isEmpty) {
    await put(commits.last);
    return;
  }
  final bool moves = ref.on.values.any((state) => state.action == PushActionKind.forward);
  await put(moves ? commits.first : commits[1]);
  await sync.push(_byName(ref, remotes: ref.on.keys.toList())).result;
  for (final MapEntry<String, OnRemote>(key: remote, value: state) in ref.on.entries) {
    if (!state.tracked) {
      await handle.bookmarkUntrack(<String>['${ref.name}@$remote']);
    }
  }
  if (ref.rejectedOn case final Set<String> rejectedOn) {
    await put(own.first);
    await sync
        .push(
          PushRequest(
            remotes: ref.on.keys.where((remote) => !rejectedOn.contains(remote)).toList(),
            mode: PushMode.custom,
            bookmarks: <String>[ref.name],
            allowEmptyDescription: true,
          ),
        )
        .result;
    await put(own.last);
  } else if (moves) {
    await put(commits.last);
  }
}

/// The push of [ref] by its name.
PushRequest _byName(RepoRef ref, {List<String>? remotes, bool dryRun = false}) => PushRequest(
  remotes: remotes,
  mode: PushMode.custom,
  bookmarks: <String>[if (ref.kind == PushRefKind.bookmark) ref.name],
  tags: <String>[if (ref.kind == PushRefKind.tag) ref.name],
  dryRun: dryRun,
);

/// Ralph's repository in a fresh folder below [temp]: `main` one commit ahead of `origin`'s, `fresh` beside it and on
/// no remote, converted to a colocated jj repository whose `main@origin` is not tracked.
Future<({String path, RepoHandle handle, RemoteSync sync})> _ralphsRepo(
  ZanshinWorker worker,
  Directory temp, {
  List<String> moreRemotes = const <String>[],
}) async {
  final String root = temp.resolveSymbolicLinksSync();
  final path = '$root/repo';
  await Directory(path).create();
  await _git(root, <String>['init', '--bare', '-b', 'main', 'origin.git']);
  await _git(path, <String>['init', '-b', 'main']);
  await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
  await _git(path, <String>['config', 'user.name', 'Test']);
  await _git(path, <String>['remote', 'add', 'origin', 'file://$root/origin.git']);
  File('$path/README.md').writeAsStringSync('hello\n');
  await _git(path, <String>['add', '.']);
  await _git(path, <String>['commit', '-m', 'init', '--no-gpg-sign']);
  await _git(path, <String>['push', 'origin', 'main']);
  File('$path/NOTES.md').writeAsStringSync('notes\n');
  await _git(path, <String>['add', '.']);
  await _git(path, <String>['commit', '-m', 'notes', '--no-gpg-sign']);
  await _git(path, <String>['branch', 'fresh']);
  for (final remote in moreRemotes) {
    await _git(path, <String>['remote', 'add', remote, 'file://$root/origin.git']);
  }
  final RepoHandle handle = await worker.convert(path);
  addTearDown(handle.close);
  final sync = RepoRemoteSync(
    () => handle,
    config: (name) async => effectiveConfigEntry(
      await worker.configList(name: name, workspaceRoot: path, includeOverridden: true),
    )?.value,
  );
  return (path: path, handle: handle, sync: sync);
}
