// SPDX-License-Identifier: MIT

// One set of expectations for a project repository's calls after its close, run against FakeProjectRepo and against a
// repository WorkerProjectRepos opens on the REAL worker isolate and cdylib: both must refuse them the same way. The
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
  });
}
