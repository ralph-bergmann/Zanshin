// SPDX-License-Identifier: MIT

// One set of expectations for a project repository's calls after its close, and for the order a detect and an init
// answer in, run against FakeProjectRepos and against WorkerProjectRepos on the REAL worker isolate and cdylib. The
// fake-only tests check the fake's own bookkeeping against RepoHandle's rule: it refuses before it sends anything.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../helpers/fake_projects.dart';
import '../helpers/test_worker.dart';

/// What a [RepoHandle] call after its close throws.
final Matcher _closed = throwsA(
  isA<RepoHandleClosedError>().having((e) => e.message, 'message', 'RepoHandle is already closed'),
);

const _detectCase = 'a detect of another folder asked while an init runs answers after it';

const _untrackedCase = 'a tracked bookmark of a conversion is no longer untracked';

const _detectDuringCloneCase = 'a detect asked while a clone runs answers before it';

void main() {
  final cases = <String, AsyncValueSetter<ProjectRepo>>{
    'read after close is refused': (repo) async {
      await repo.close();
      await expectLater(repo.read, _closed);
    },
    'trackBookmarks after close is refused': (repo) async {
      await repo.close();
      await expectLater(() => repo.trackBookmarks(<String>['main@origin']), _closed);
    },
    'stillUntracked after close is refused': (repo) async {
      await repo.close();
      await expectLater(() => repo.stillUntracked(<String>['main@origin']), _closed);
    },
    'a verb through the handle after close is refused': (repo) async {
      await repo.close();
      await expectLater(() => repo.handle.status(), _closed);
    },
  };

  group('FakeProjectRepo', () {
    late ProjectRepo repo;

    setUp(() async {
      repo = await FakeProjectRepos().open('/repo');
    });

    cases.forEach((name, run) => test(name, () => run(repo)));
    test(_detectCase, () {
      // A real init takes time: the fake's ends only after everything that answers at once has answered.
      final gate = Completer<void>();
      Timer.run(gate.complete);
      return _detectDuringInit(FakeProjectRepos()..creationGate = gate);
    });
    test(_detectDuringCloneCase, () {
      final repos = FakeProjectRepos()..cloneGate = Completer<void>();
      return _detectDuringClone(repos, url: 'git://127.0.0.1/repo.git', running: Future<void>.value());
    });

    test(_untrackedCase, () async {
      final repos = FakeProjectRepos()..creationTrackable['/repo'] = const <String>['main@origin', 'side@origin'];
      await _untrackedAfterTrack(await repos.convert('/repo'));
    });

    // Nothing queues behind the handle's running call.
    test('a read after close is refused before it waits, counts or logs', () async {
      final repos = FakeProjectRepos();
      final repo = await repos.open('/repo') as FakeProjectRepo;
      final behind = <String>[];
      repos.readBehind = (path) async => behind.add(path);
      await repo.close();

      await expectLater(repo.read, _closed);
      expect(behind, isEmpty);
      expect(repo.reads, 0);
      expect(repos.log, <String>['open /repo', 'close /repo']);
    });

    // The real read is several handle calls: one after the close was asked for is refused.
    test('a read whose close is asked while it waits is refused', () async {
      final repos = FakeProjectRepos();
      final repo = await repos.open('/repo') as FakeProjectRepo;
      final behind = Completer<void>();
      repos.readBehind = (_) => behind.future;
      final Future<ProjectReading> read = repo.read();
      unawaited(repo.close());
      behind.complete();

      await expectLater(read, _closed);
    });

    test('trackBookmarks after close is refused before it logs', () async {
      final repos = FakeProjectRepos();
      final ProjectRepo repo = await repos.open('/repo');
      await repo.close();

      await expectLater(() => repo.trackBookmarks(<String>['main@origin']), _closed);
      expect(repos.log, <String>['open /repo', 'close /repo']);
    });
  });

  group('WorkerProjectRepos (real worker)', () {
    late ZanshinWorker worker;
    late ProjectRepo repo;

    setUpAll(() async {
      worker = await startTestWorker();
    });

    tearDownAll(() => worker.close());

    setUp(() async {
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_repo_conformance_');
      addTearDown(() => dir.delete(recursive: true));
      final String path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      repo = await WorkerProjectRepos(worker).open(path);
    });

    cases.forEach((name, run) => test(name, () => run(repo)));
    test(_detectCase, () => _detectDuringInit(WorkerProjectRepos(worker)));
    test(_untrackedCase, () async {
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_repo_conformance_');
      addTearDown(() => dir.delete(recursive: true));
      final String path = dir.resolveSymbolicLinksSync();
      for (final args in const <List<String>>[
        <String>['init', '-b', 'main'],
        <String>[
          '-c',
          'user.name=T',
          '-c',
          'user.email=t@t.invalid',
          'commit',
          '--allow-empty',
          '-m',
          'x',
          '--no-gpg-sign',
        ],
        <String>['branch', 'side'],
        <String>['update-ref', 'refs/remotes/origin/main', 'HEAD'],
        <String>['update-ref', 'refs/remotes/origin/side', 'HEAD'],
      ]) {
        final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }
      await _untrackedAfterTrack(await WorkerProjectRepos(worker).convert(path));
    });
    test(_detectDuringCloneCase, () async {
      // It accepts git's connection and never replies, so the clone cannot end by itself.
      final ServerSocket server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final connected = Completer<void>();
      server.listen((socket) {
        addTearDown(socket.destroy);
        connected.complete();
      });
      await _detectDuringClone(
        WorkerProjectRepos(worker),
        url: 'git://127.0.0.1:${server.port}/repo.git',
        running: connected.future,
      );
    });
  });
}

/// Tracks one of the two bookmarks [creation] left untracked; the other is all that stays untracked.
Future<void> _untrackedAfterTrack(ProjectCreation creation) async {
  final ProjectRepo repo = creation.repo;
  addTearDown(repo.close);
  final List<String> symbols = creation.trackableRemoteBookmarks;
  expect(symbols, <String>['main@origin', 'side@origin']);
  expect(await repo.stillUntracked(symbols), symbols);
  await repo.trackBookmarks(<String>['side@origin']);
  expect(await repo.stillUntracked(symbols), <String>['main@origin']);
}

/// Starts a clone of [url] that cannot end by itself, asks for a detect once it is [running], checks that the detect
/// answers while the clone still runs, and cancels the clone.
Future<void> _detectDuringClone(ProjectRepos repos, {required String url, required Future<void> running}) async {
  final Directory dir = Directory.systemTemp.createTempSync('zanshin_repos_conformance_');
  addTearDown(() => dir.delete(recursive: true));
  final String root = dir.resolveSymbolicLinksSync();
  Directory('$root/other').createSync();

  final ticket = CloneTicket();
  var ended = false;
  final Future<ProjectCreation> clone = repos.clone(url: url, destination: '$root/cloned', ticket: ticket);
  final Future<void> cancelled = expectLater(
    clone.whenComplete(() => ended = true),
    throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.cancelled')),
  );
  await running.timeout(const Duration(seconds: 20));
  await repos.detect('$root/other').timeout(const Duration(seconds: 20));
  expect(ended, isFalse);
  await ticket.cancel();
  await cancelled;
}

/// Inits one folder, asks for a detect of another meanwhile and checks which of the two answers first.
Future<void> _detectDuringInit(ProjectRepos repos) async {
  final Directory dir = Directory.systemTemp.createTempSync('zanshin_repos_conformance_');
  addTearDown(() => dir.delete(recursive: true));
  final String root = dir.resolveSymbolicLinksSync();
  for (final name in <String>['created', 'other']) {
    Directory('$root/$name').createSync();
  }

  final order = <String>[];
  final Future<ProjectCreation> init = repos.init('$root/created').whenComplete(() => order.add('init'));
  await repos.detect('$root/other').whenComplete(() => order.add('detect'));
  await (await init).repo.close();
  expect(order, <String>['init', 'detect']);
}
