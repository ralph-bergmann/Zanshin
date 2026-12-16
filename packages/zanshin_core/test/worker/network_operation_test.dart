// SPDX-License-Identifier: MIT

// Story 9.52 witnesses: the network verbs run on a helper isolate and return a
// `NetworkOperation` — live progress, per-handle serialization, Cancel — driven
// through the REAL Isolate.spawn flow against the REAL compiled cdylib.
//
// A slow `git` is a wrapper script set as the repo's `git.executable-path` through
// the REPO-scope config verb (never the shared user config: the XDG dir is one per
// suite). It runs the real `git` from PATH, then holds its pipes open, so the verb
// is still running when the test acts.
//
// The Dart VM reaps its child processes, so jj-lib's `Child::wait()` on a git that
// exited on its own fails inside `dart test` ("Failed to wait for the git
// process", deferred-work.md). The witnesses below do not depend on that wait:
// a cancelled call maps any git failure to the cancel, and the clone accepts the
// reaping outcome.
//
// JJ_CONFIG="" and XDG_CONFIG_HOME (a throwaway dir under target/) are pinned
// externally by Makefile.toml.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/config.dart';
import 'package:zanshin_core/src/ffi/diagnostics.dart';
import 'package:zanshin_core/src/ffi/git_fetch_result.dart'
    show
        DefaultFetchRefs,
        DefaultFetchRemotes,
        NamedFetchRemotes,
        PatternFetchRefs,
        decodeGitFetchResultEnvelopeInternal;
import 'package:zanshin_core/src/ffi/git_push_result.dart';
import 'package:zanshin_core/src/ffi/remote.dart' show decodeRemoteChangesEnvelopeInternal;
import 'package:zanshin_core/src/ffi/repo.dart' show zanshinNetworkRelease, zanshinNetworkToken;
import 'package:zanshin_core/src/worker/network_operation.dart';
import 'package:zanshin_core/src/worker/repo_event.dart';
import 'package:zanshin_core/src/worker/repo_handle.dart';
import 'package:zanshin_core/src/worker/worker_command.dart';
import 'package:zanshin_core/src/worker/worker_response.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

import '../support/test_worker.dart';

Matcher ffiError(String code) => throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', code));

const ConfigTarget repoScope = ConfigScopeTarget(ConfigScope.repo);

/// Fetches go to the real git, then the wrapper holds git's pipes for 30 s.
const slowAfterGit = r'"$GIT" "$@"; s=$?; sleep 30; exit $s';

Future<void> git(List<String> args, String dir) async {
  final ProcessResult result = await Process.run('git', ['-C', dir, ...args]);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  }
}

void main() {
  group('Story 9.52 network operations (real cdylib)', () {
    late ZanshinWorker worker;
    late Directory tempDir;
    late String bare;
    late String source;

    setUp(() async {
      worker = await startTestWorker();
      tempDir = Directory.systemTemp.createTempSync('zanshin_network_test_');
      source = '${tempDir.resolveSymbolicLinksSync()}/src';
      Directory(source).createSync();
      await git(['init', '-b', 'main'], source);
      await git(['config', 'user.email', 'test@test.invalid'], source);
      await git(['config', 'user.name', 'Test'], source);
      for (var i = 0; i < 3; i++) {
        File('$source/file$i.txt').writeAsStringSync('content $i\n' * 200);
        await git(['add', '.'], source);
        await git(['commit', '-m', 'commit $i', '--no-gpg-sign'], source);
      }
      bare = '${tempDir.resolveSymbolicLinksSync()}/remote.git';
      await git(['clone', '--bare', source, bare], tempDir.path);
    });

    tearDown(() async {
      await worker.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    /// A git-backed jj workspace at `<temp>/<name>` with `origin` = the bare remote.
    Future<RepoHandle> repoWithOrigin(String name) async {
      final root = '${tempDir.resolveSymbolicLinksSync()}/$name';
      final RepoHandle repo = await worker.initRepo(root, backend: 1, noColocate: true);
      await repo.gitRemoteAdd(name: 'origin', url: bare);
      return repo;
    }

    /// Sets the repo's `git.executable-path` to a wrapper running [body]; `$GIT` is
    /// the real git.
    Future<void> slowGit(String name, String body) async {
      final root = '${tempDir.resolveSymbolicLinksSync()}/$name';
      final String realGit = (Process.runSync('/bin/sh', ['-c', 'command -v git']).stdout as String).trim();
      final wrapper = File('${tempDir.path}/slow-git-$name')..writeAsStringSync("#!/bin/sh\nGIT='$realGit'\n$body\n");
      Process.runSync('chmod', ['755', wrapper.path]);
      await worker.configSet(repoScope, 'git.executable-path', wrapper.path, workspaceRoot: root);
    }

    Future<String> headOp(RepoHandle repo) async => (await repo.opLog(limit: 1)).single.id;

    test('a fetch reports progress while it runs, and its cancel refuses with nothing imported', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      await slowGit('a', slowAfterGit);
      final String before = await headOp(repo);

      final NetworkOperation<Object?> fetch = repo.gitFetch();
      var resultDone = false;
      unawaited(fetch.result.then((_) => resultDone = true, onError: (Object _) => resultDone = true));
      final ProgressEvent first = await fetch.progress.first.timeout(const Duration(seconds: 20));

      expect(resultDone, isFalse, reason: 'progress arrives while the fetch still runs');
      expect(first.handleId, repo.handleId);
      expect(first.operation, 'fetch');
      final stopwatch = Stopwatch()..start();
      await fetch.cancel();
      await expectLater(fetch.result, ffiError('jj.cancelled'));
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 10)), reason: 'the cancel killed the slow git');
      expect(await headOp(repo), before, reason: 'a cancelled fetch imports nothing');
      await fetch.cancel();
    });

    test('a fetch that fails before it reaches Rust leaves no cancel token registered', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      // Session ids and tokens share one counter; this suite runs alone in the
      // process (dart_test.yaml), so the fetch's token is the next id.
      final String logDir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
      final Map<String, int> logged = _logSizes(logDir);
      final marker = 'refused-remote-${DateTime.now().microsecondsSinceEpoch}';
      final int before = zanshinNetworkToken();
      late final int commandId;
      // Past the calling side's guard: the helper's adapter refuses the remote.
      final WorkerResponse response = await worker.sendRaw((id) {
        commandId = id;
        return GitFetchCommand(
          commandId: id,
          handleId: repo.handleId,
          remotes: NamedFetchRemotes(['$marker\u0000']),
          refs: const DefaultFetchRefs(),
        );
      });
      expect(
        () => decodeGitFetchResultEnvelopeInternal((response as BufferResult).bytes),
        ffiError('internal.dispatch_error'),
      );
      final int after = zanshinNetworkToken();
      expect(after, before + 2, reason: 'the fetch took exactly one id, so its token was ${before + 1}');
      expect(zanshinNetworkRelease(before + 1), isFalse, reason: 'the worker released the fetch token');
      expect(zanshinNetworkRelease(before), isTrue, reason: 'the test releases its own token');
      expect(zanshinNetworkRelease(after), isTrue);

      final List<String> lines = _logTail(logDir, logged).split('\n');
      expect(
        lines.where((line) => line.contains('helper failed for command $commandId: ArgumentError')),
        isNotEmpty,
        reason: 'the helper failure names the command and the error type',
      );
      expect(lines.where((line) => line.contains(marker)), isEmpty, reason: 'the refused remote stays out of the log');
    });

    test('a clone that fails before it reaches Rust logs only the error type and frees its token', () async {
      final String logDir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
      final Map<String, int> logged = _logSizes(logDir);
      final marker = 'refused-source-${DateTime.now().microsecondsSinceEpoch}';
      final int before = zanshinNetworkToken();
      late final int commandId;
      // Past the calling side's guard: the helper's adapter refuses the source.
      final WorkerResponse response = await worker.sendRaw((id) {
        commandId = id;
        return CloneRepoCommand(
          commandId: id,
          source: 'https://user:$marker@example.invalid/\u0000',
          destination: '${tempDir.path}/clone',
        );
      });
      expect(response, isA<BufferResult>(), reason: 'the refusal answers with an error envelope');
      final int after = zanshinNetworkToken();
      expect(after, before + 2, reason: 'the clone took exactly one id, so its token was ${before + 1}');
      expect(zanshinNetworkRelease(before + 1), isFalse, reason: 'the worker released the clone token');
      expect(zanshinNetworkRelease(before), isTrue);
      expect(zanshinNetworkRelease(after), isTrue);

      final List<String> lines = _logTail(logDir, logged).split('\n');
      expect(
        lines.where((line) => line.contains('clone helper failed for command $commandId: ArgumentError')),
        isNotEmpty,
        reason: 'the helper failure names the command and the error type',
      );
      expect(lines.where((line) => line.contains(marker)), isEmpty, reason: 'the refused source stays out of the log');
    });

    test('a call on another repo does not wait for a fetch; one on the same repo does', () async {
      final RepoHandle a = await repoWithOrigin('a');
      final RepoHandle b = await worker.initRepo('${tempDir.resolveSymbolicLinksSync()}/b', backend: 1);
      await slowGit('a', slowAfterGit);

      final order = <String>[];
      final NetworkOperation<Object?> fetch = a.gitFetch();
      final Future<void> fetched = fetch.result.then(
        (_) => order.add('fetch'),
        onError: (Object _) => order.add('fetch'),
      );
      await fetch.progress.first.timeout(const Duration(seconds: 20));
      final Future<void> sameRepo = a.status().then((_) => order.add('status a'));
      await b.status().then((_) => order.add('status b'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(order, ['status b'], reason: 'the other repo answered; the same repo waits for the fetch');

      await fetch.cancel();
      await Future.wait([fetched, sameRepo]);
      expect(order, ['status b', 'fetch', 'status a']);
    });

    test('closing the worker during a fetch cancels it and a queued one, and acks within its window', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      await slowGit('a', slowAfterGit);
      final NetworkOperation<Object?> fetch = repo.gitFetch();
      final Future<Object?> outcome = fetch.result.then<Object?>((value) => value, onError: (Object e) => e);
      await fetch.progress.first.timeout(const Duration(seconds: 20));
      final NetworkOperation<Object?> queued = repo.gitFetch();
      final Future<Object?> queuedOutcome = queued.result.then<Object?>((value) => value, onError: (Object e) => e);
      final Future<void> closed = repo.close();

      final stopwatch = Stopwatch()..start();
      await worker.close();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)), reason: 'acked, not killed by the backstop');
      final TypeMatcher<ZanshinFfiException> cancelled = isA<ZanshinFfiException>().having(
        (e) => e.code,
        'code',
        'jj.cancelled',
      );
      expect(await outcome, cancelled, reason: 'the shutdown cancelled the fetch before it closed the session');
      expect(await queuedOutcome, cancelled, reason: 'the queued fetch started cancelled');
      await closed.catchError((Object _) {});
      await fetch.cancel();
    });

    test('a fetch queued behind another on the same handle takes none of its events', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      await slowGit('a', slowAfterGit);
      final NetworkOperation<Object?> first = repo.gitFetch();
      final NetworkOperation<Object?> second = repo.gitFetch();
      var firstDone = false;
      final Future<void> firstSettled = first.result.then(
        (_) => firstDone = true,
        onError: (Object _) => firstDone = true,
      );
      final secondEvents = <bool>[];
      second.progress.listen((_) => secondEvents.add(firstDone));

      await first.progress.first.timeout(const Duration(seconds: 20));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(secondEvents, isEmpty, reason: 'the queued fetch has not started');
      await first.cancel();
      await firstSettled;
      // The second fetch runs now (its git finds nothing new, so it may report nothing).
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(secondEvents, everyElement(isTrue), reason: 'none of the first fetch\'s events are its own');
      await second.cancel();
      await expectLater(second.result, ffiError('jj.cancelled'));
    });

    test('a fetch queued behind another and cancelled starts cancelled', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      await slowGit('a', slowAfterGit);
      final NetworkOperation<Object?> first = repo.gitFetch();
      await first.progress.first.timeout(const Duration(seconds: 20));
      final NetworkOperation<Object?> queued = repo.gitFetch();
      await queued.cancel();
      await first.cancel();
      await expectLater(first.result, ffiError('jj.cancelled'));
      await expectLater(queued.result, ffiError('jj.cancelled'));
    });

    test('a remote-change poll queued behind a fetch and cancelled starts cancelled (Story 9.24)', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      await slowGit('a', slowAfterGit);
      final NetworkOperation<Object?> fetch = repo.gitFetch();
      await fetch.progress.first.timeout(const Duration(seconds: 20));
      final NetworkOperation<Object?> queued = repo.remoteChanges('origin');
      await queued.cancel();
      await fetch.cancel();
      await expectLater(fetch.result, ffiError('jj.cancelled'));
      await expectLater(queued.result, ffiError('jj.cancelled'));
    });

    test('a queued fetch cancelled and then refused leaves no cancel behind for its command id', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      final RepoHandle other = await repoWithOrigin('b');
      await slowGit('a', slowAfterGit);
      final NetworkOperation<Object?> first = repo.gitFetch();
      await first.progress.first.timeout(const Duration(seconds: 20));
      // The close and then the fetch queue behind the running fetch: when the fetch's
      // turn comes its handle is gone, so it answers without ever starting.
      final Future<void> closed = repo.close();
      late final int queuedId;
      final Future<WorkerResponse> queued = worker.sendRaw((id) {
        queuedId = id;
        return GitFetchCommand(
          commandId: id,
          handleId: repo.handleId,
          remotes: const DefaultFetchRemotes(),
          refs: const DefaultFetchRefs(),
        );
      });
      await worker.sendRaw((id) => NetworkCancelCommand(commandId: id, targetCommandId: queuedId));
      await first.cancel();
      await expectLater(first.result, ffiError('jj.cancelled'));
      await closed;
      final Uint8List refused = ((await queued) as BufferResult).bytes;
      expect(() => decodeGitFetchResultEnvelopeInternal(refused), ffiError('ffi.invalid_handle'));

      // Ids are never reused by the worker's callers; a reused one is the only way to
      // see whether the refused call's cancel stayed behind. A stale cancel makes this
      // poll start cancelled; it must instead reach git.
      try {
        decodeRemoteChangesEnvelopeInternal(
          await worker.send(
            GitRemoteChangesCommand(commandId: queuedId, handleId: other.handleId, remoteName: 'origin'),
          ),
        );
      } on ZanshinFfiException catch (e) {
        // The only failure a poll that ran git may have here: the Dart VM reaped git first.
        expect((e.code, e.context), ('jj.network_error', 'Failed to wait for the git process'));
      }
    });

    test('a remote-change poll cancelled while its git runs is killed and refuses (Story 9.24)', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      final marker = File('${tempDir.path}/listed');
      // ls-remote sends no progress: the wrapper's marker says git is running.
      await slowGit('a', '"\$GIT" "\$@"; s=\$?; touch \'${marker.path}\'; sleep 30; exit \$s');
      final NetworkOperation<Object?> poll = repo.remoteChanges('origin');
      final DateTime deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!marker.existsSync() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(marker.existsSync(), isTrue, reason: 'the poll reached git');
      final stopwatch = Stopwatch()..start();
      await poll.cancel();
      await expectLater(poll.result, ffiError('jj.cancelled'));
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 10)), reason: 'the cancel killed the slow git');
    });

    // Not `origin`: a poll that fell back to a default remote would refuse at once.
    NetworkOperation<Object?> pollUpstream(RepoHandle repo) => repo.remoteChanges('upstream');
    for (final (String what, NetworkOperation<Object?> Function(RepoHandle) send) in [
      ('a fetch', (repo) => repo.gitFetch()),
      ('fix', (repo) => repo.fix()),
      ('the next poll', pollUpstream),
    ]) {
      test('a running poll lets reads through and holds $what and the close', () async {
        final root = '${tempDir.resolveSymbolicLinksSync()}/a';
        final RepoHandle repo = await worker.initRepo(root, backend: 1, noColocate: true);
        await repo.gitRemoteAdd(name: 'upstream', url: bare);
        final marker = File('${tempDir.path}/listed');
        await slowGit('a', '"\$GIT" "\$@"; s=\$?; touch \'${marker.path}\'; sleep 30; exit \$s');
        final NetworkOperation<Object?> poll = pollUpstream(repo);
        await _appears(marker);

        const answers = Duration(seconds: 5);
        await repo.status().timeout(answers);
        await repo.opLog(limit: 1).timeout(answers);
        final NetworkOperation<Object?> call = send(repo);
        final done = <String>[];
        final Future<Object?> ended = call.result
            .then<Object?>((value) => value, onError: (Object e) => e)
            .whenComplete(() => done.add(what));
        final Future<void> closed = repo.close().whenComplete(() => done.add('close'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(done, isEmpty, reason: '$what and the close wait for the poll');

        await call.cancel();
        await poll.cancel();
        await expectLater(poll.result, ffiError('jj.cancelled'));
        expect(await ended, isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.cancelled'));
        await closed.timeout(answers);
        expect(done, <String>[what, 'close'], reason: 'the handle closed once the calls before it ended');
      });
    }

    test('a call a poll holds back for 500 ms or longer leaves one record: its kind and the time, no name', () async {
      final String logDir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
      final marker = 'upstream-${DateTime.now().microsecondsSinceEpoch}';
      final RepoHandle repo = await worker.initRepo(
        '${tempDir.resolveSymbolicLinksSync()}/a',
        backend: 1,
        noColocate: true,
      );
      await repo.gitRemoteAdd(name: marker, url: 'https://example.invalid/$marker.git');
      await slowGit('a', 'sleep 30');

      Future<List<String>> recordsAfter(Duration wait) async {
        final Map<String, int> logged = _logSizes(logDir);
        final NetworkOperation<Object?> poll = repo.remoteChanges(marker);
        // Not the poll's remote: this one is missing, so the fetch ends without git once it starts.
        final NetworkOperation<Object?> fetch = repo.gitFetch(remotes: NamedFetchRemotes(['$marker-missing']));
        final Future<Object?> fetched = fetch.result.then<Object?>((value) => value, onError: (Object e) => e);
        await Future<void>.delayed(wait);
        await poll.cancel();
        await expectLater(poll.result, ffiError('jj.cancelled'));
        await fetched;
        return _logTail(logDir, logged).split('\n').where((line) => line.contains('behind a remote check')).toList();
      }

      expect(await recordsAfter(Duration.zero), isEmpty, reason: 'a short wait');
      final String record = (await recordsAfter(const Duration(milliseconds: 700))).single;
      expect(record, matches(r'INFO.*GitFetchCommand waited \d{3,} ms behind a remote check'));
      expect(record, isNot(contains(marker)), reason: 'no remote or URL');
    });

    test('a dry run and a push run beside a poll; a read behind the push waits for the push alone', () async {
      final String logDir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
      final RepoHandle repo = await repoWithOrigin('a');
      // Not jj's defaults: two remotes, the second one chosen, and a bookmark that is not the only one.
      final upstream = '${tempDir.resolveSymbolicLinksSync()}/upstream.git';
      await git(['init', '--bare', upstream], tempDir.path);
      await repo.gitRemoteAdd(name: 'upstream', url: upstream);
      await repo.describe(changeId: (await repo.status()).workingCopyChangeId!, description: 'A\n');
      await repo.bookmarkCreate(const ['main', 'side']);
      final listed = File('${tempDir.path}/listed');
      final pushing = File('${tempDir.path}/pushing');
      // Both git calls are held: the poll's until it is cancelled, the push's long enough for a record.
      await slowGit(
        'a',
        'case "\$*" in\n'
            "*ls-remote*) touch '${listed.path}'; sleep 30 ;;\n"
            "*push*) touch '${pushing.path}'; sleep 1; exec \"\$GIT\" \"\$@\" ;;\n"
            '*) exec "\$GIT" "\$@" ;;\n'
            'esac',
      );
      final Map<String, int> logged = _logSizes(logDir);
      final NetworkOperation<Object?> poll = repo.remoteChanges('origin');
      var polled = false;
      final Future<Object?> pollEnded = poll.result
          .then<Object?>((value) => value, onError: (Object e) => e)
          .whenComplete(() => polled = true);
      await _appears(listed);

      const answers = Duration(seconds: 10);
      final GitPushResult plan = await repo
          .gitPush(remotes: const ['upstream'], bookmarks: const ['side'], dryRun: true)
          .result
          .timeout(answers);
      expect((plan.remotes.single.name, plan.remotes.single.refs.single.name), ('upstream', 'side'));
      expect(polled, isFalse, reason: 'the dry run answered while the poll ran');

      final NetworkOperation<GitPushResult> push = repo.gitPush(
        remotes: const ['upstream'],
        bookmarks: const ['side'],
      );
      final done = <String>[];
      final Future<Object?> pushed = push.result
          .then<Object?>((value) => value, onError: (Object e) => e)
          .whenComplete(() => done.add('push'));
      final Future<void> read = repo.status().whenComplete(() => done.add('status'));
      final NetworkOperation<Object?> fetch = repo.gitFetch(remotes: const NamedFetchRemotes(['missing']));
      final Future<Object?> fetched = fetch.result
          .then<Object?>((value) => value, onError: (Object e) => e)
          .whenComplete(() => done.add('fetch'));
      await _appears(pushing);
      final result = (await pushed.timeout(answers))! as GitPushResult;
      await read.timeout(answers);
      expect(result.remotes.single.name, 'upstream');
      expect(polled, isFalse, reason: 'the push and the read behind it answered while the poll ran');
      expect(done, <String>[
        'push',
        'status',
      ], reason: 'the read waited for the push, and the fetch waits for the poll');
      expect(
        _logTail(logDir, logged).split('\n').where((line) => line.contains('behind a remote check')),
        isEmpty,
        reason: 'the read waited for the push, not for the check',
      );

      await poll.cancel();
      expect(await pollEnded, isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.cancelled'));
      await fetched.timeout(answers);
      final String record = _logTail(
        logDir,
        logged,
      ).split('\n').singleWhere((l) => l.contains('behind a remote check'));
      expect(record, contains('GitFetchCommand'));
    });

    test('a fetch that waits for a poll and then for a push counts only the poll', () async {
      final String logDir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
      final RepoHandle repo = await repoWithOrigin('a');
      await repo.describe(changeId: (await repo.status()).workingCopyChangeId!, description: 'A\n');
      await repo.bookmarkCreate(const ['side']);
      final listed = File('${tempDir.path}/listed');
      final pushing = File('${tempDir.path}/pushing');
      // The poll's git ends by itself once `go` exists: a shell outlives the cancel's SIGTERM for 2 s.
      final go = File('${tempDir.path}/go');
      await slowGit(
        'a',
        'case "\$*" in\n'
            "*ls-remote*) touch '${listed.path}'; until [ -f '${go.path}' ]; do sleep 0.05; done; exit 1 ;;\n"
            "*push*) touch '${pushing.path}'; sleep 2; exec \"\$GIT\" \"\$@\" ;;\n"
            '*) exec "\$GIT" "\$@" ;;\n'
            'esac',
      );
      final Map<String, int> logged = _logSizes(logDir);
      final NetworkOperation<Object?> poll = repo.remoteChanges('origin');
      final Future<Object?> pollEnded = poll.result.then<Object?>((value) => value, onError: (Object e) => e);
      await _appears(listed);
      final Future<Object?> pushed = repo
          .gitPush(bookmarks: const ['side'])
          .result
          .then<Object?>((value) => value, onError: (Object e) => e);
      await _appears(pushing);
      final Future<Object?> fetched = repo
          .gitFetch(remotes: const NamedFetchRemotes(['missing']))
          .result
          .then<Object?>((value) => value, onError: (Object e) => e);
      final waited = Stopwatch()..start();
      go.createSync();
      await pollEnded;
      expect(waited.elapsedMilliseconds, lessThan(500), reason: 'the poll ended long before the push');

      await Future.wait([pushed, fetched]).timeout(const Duration(seconds: 10));
      expect(waited.elapsedMilliseconds, greaterThan(1000), reason: 'the push held the fetch for long');
      expect(
        _logTail(logDir, logged).split('\n').where((line) => line.contains('behind a remote check')),
        isEmpty,
        reason: 'the check ended at once; the fetch then waited for the push',
      );
    });

    test('a close during a poll waits for it: the handle closes once the poll ended', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      final marker = File('${tempDir.path}/listed');
      await slowGit('a', '"\$GIT" "\$@"; s=\$?; touch \'${marker.path}\'; sleep 30; exit \$s');
      final NetworkOperation<Object?> poll = repo.remoteChanges('origin');
      final DateTime deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!marker.existsSync() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(marker.existsSync(), isTrue, reason: 'the poll reached git');
      final done = <String>[];
      final Future<void> polled = poll.result.then<void>(
        (_) => done.add('poll'),
        onError: (Object _) => done.add('poll'),
      );
      final Future<void> closed = repo.close().whenComplete(() => done.add('close'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(done, isEmpty, reason: 'the close waits for the poll');

      await poll.cancel();
      await Future.wait(<Future<void>>[polled, closed]).timeout(const Duration(seconds: 5));
      expect(done, <String>['poll', 'close']);
    });

    test('a read that arrives after a fetch waiting for a poll runs after that fetch', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      final marker = File('${tempDir.path}/listed');
      await slowGit('a', '"\$GIT" "\$@"; s=\$?; touch \'${marker.path}\'; sleep 30; exit \$s');
      final NetworkOperation<Object?> poll = repo.remoteChanges('origin');
      final DateTime deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!marker.existsSync() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(marker.existsSync(), isTrue, reason: 'the poll reached git');
      final NetworkOperation<Object?> fetch = repo.gitFetch();
      final order = <String>[];
      final Future<void> fetched = fetch.result.then<void>(
        (_) => order.add('fetch'),
        onError: (Object _) => order.add('fetch'),
      );
      final Future<void> status = repo.status().then<void>((_) => order.add('status'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(order, isEmpty, reason: 'the read waits behind the fetch, in arrival order');

      await fetch.cancel();
      await poll.cancel();
      await expectLater(poll.result, ffiError('jj.cancelled'));
      await Future.wait(<Future<void>>[fetched, status]).timeout(const Duration(seconds: 5));
      expect(order, <String>['fetch', 'status']);
    });

    test('a network call whose helper throws answers internal.dispatch_error and frees its handle', () async {
      final RepoHandle repo = await worker.initRepo('${tempDir.path}/plain', backend: 1, noColocate: true);
      // The interior NUL is refused inside the helper isolate (the FFI adapter's guard).
      await expectLater(
        repo.gitFetch(remotes: const NamedFetchRemotes(['a\u0000b'])).result,
        ffiError('internal.dispatch_error'),
      );
      await repo.status();
    });

    test('a fetch carries its refs through the worker to the helper', () async {
      final RepoHandle repo = await worker.initRepo('${tempDir.path}/plain', backend: 1, noColocate: true);
      // Only the branch pattern holds the NUL: a dropped `refs` would reach Rust and refuse
      // `jj.invalid_input` (the repo has no remote) instead of the helper's guard.
      await expectLater(
        repo.gitFetch(refs: const PatternFetchRefs(branches: ['a\u0000b'])).result,
        ffiError('internal.dispatch_error'),
      );
      await repo.status();
    });

    test('a push queued behind a fetch and cancelled starts cancelled and reports it as data', () async {
      final RepoHandle repo = await repoWithOrigin('a');
      final String at = (await repo.status()).workingCopyChangeId!;
      await repo.describe(changeId: at, description: 'A\n');
      await repo.bookmarkCreate(const ['main']);
      await slowGit('a', slowAfterGit);

      final NetworkOperation<Object?> fetch = repo.gitFetch();
      await fetch.progress.first.timeout(const Duration(seconds: 20));
      final NetworkOperation<GitPushResult> push = repo.gitPush(bookmarks: const ['main']);
      await push.cancel();
      await fetch.cancel();
      await expectLater(fetch.result, ffiError('jj.cancelled'));

      final GitPushResult result = await push.result;
      expect(result.failure?.kind, PushFailureKind.cancelled);
      expect(result.failure?.message, 'Cancelled');
      expect(result.recorded, isFalse);
      expect(result.remotes.single.finished, isFalse, reason: 'no git push ran');
    });

    test('a clone reports progress under the handle it gets before its result', () async {
      final events = <ProgressEvent>[];
      var resultDone = false;
      final NetworkOperation<CreatedRepoHandle> clone = worker.cloneRepo(
        source: 'file://$source',
        destination: '${tempDir.path}/cloned',
        noColocate: true,
      );
      final StreamSubscription<ProgressEvent> listening = clone.progress.listen((event) {
        expect(resultDone, isFalse, reason: 'progress arrives before the result');
        events.add(event);
      });
      Object? outcome;
      try {
        outcome = await clone.result;
      } on ZanshinFfiException catch (e) {
        // The VM's child reaping can fail jj-lib's wait on a git that exited
        // on its own (see the file comment).
        outcome = e;
      }
      resultDone = true;
      await listening.cancel();

      expect(events, isNotEmpty, reason: 'a local clone reports progress while it runs');
      expect(events.map((e) => e.operation), everyElement('clone'));
      expect(events.map((e) => e.handleId).toSet(), hasLength(1));
      switch (outcome) {
        case final CreatedRepoHandle handle:
          expect(events.first.handleId, handle.handleId, reason: 'the reserved handle id is the clone handle');
          await handle.close();
        case ZanshinFfiException(:final String code):
          expect(code, 'jj.network_error');
        default:
          fail('unexpected clone outcome $outcome');
      }
    });

    test('a clone cancelled right after it starts refuses and leaves no folder', () async {
      final destination = '${tempDir.path}/cancelled';
      final NetworkOperation<CreatedRepoHandle> clone = worker.cloneRepo(
        source: 'file://$source',
        destination: destination,
        noColocate: true,
      );
      await clone.cancel();
      await expectLater(clone.result, ffiError('jj.cancelled'));
      expect(Directory(destination).existsSync(), isFalse, reason: 'the folder the clone created is gone');
    });

    test('a cancel after the call completed, or after the worker closed, is a no-op', () async {
      final RepoHandle repo = await worker.initRepo('${tempDir.path}/plain', backend: 1, noColocate: true);
      final NetworkOperation<Object?> fetch = repo.gitFetch(remotes: const NamedFetchRemotes(['nonexistent']));
      await expectLater(fetch.result, ffiError('jj.invalid_input'));
      await fetch.cancel();
      await expectLater(fetch.progress.toList(), completion(isEmpty), reason: 'progress closed with the result');

      final NetworkOperation<GitPushResult> push = repo.gitPush(remotes: const []);
      await expectLater(push.result, ffiError('jj.invalid_input'));
      final RepoHandle other = await worker.initRepo('${tempDir.path}/other', backend: 1, noColocate: true);
      await other.close();
      expect(other.gitFetch, throwsStateError, reason: 'the closed-handle guard stays synchronous');
      await worker.close();
      await push.cancel();
      await expectLater(repo.gitFetch().result, throwsStateError, reason: 'a closed worker fails the result');
    });
  });
}

/// Waits until [marker] exists: the held git that writes it runs then.
Future<void> _appears(File marker) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!marker.existsSync() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(marker.existsSync(), isTrue, reason: 'git runs');
}

/// The size of every `zanshin.log*` file of the tracing sink's directory, by path.
Map<String, int> _logSizes(String dir) => {
  for (final FileSystemEntity entity in Directory(dir).listSync())
    if (entity is File && entity.uri.pathSegments.last.startsWith('zanshin.log')) entity.path: entity.lengthSync(),
};

/// What the `zanshin.log*` files gained since [sizes] was taken.
String _logTail(String dir, Map<String, int> sizes) => [
  for (final String path in _logSizes(dir).keys)
    String.fromCharCodes(File(path).readAsBytesSync().skip(sizes[path] ?? 0)),
].join();
