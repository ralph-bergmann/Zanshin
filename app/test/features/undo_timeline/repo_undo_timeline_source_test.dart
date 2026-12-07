// SPDX-License-Identifier: MIT

// The Undo Timeline's read of one operation by id, against the REAL worker isolate and cdylib on the real-shapes
// fixture.

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../../helpers/fixture_repos.dart';
import '../../helpers/test_worker.dart';

void main() {
  late ZanshinWorker worker;

  setUpAll(() async {
    worker = await startTestWorker();
  });

  tearDownAll(() => worker.close());

  test('an operation is read by its id at any depth, the root included; an unknown id is refused', () async {
    final (:String path, handle: _) = await openFixtureRepo(worker, 'real-shapes');
    final ProjectRepo repo = await WorkerProjectRepos(worker).open(path);
    addTearDown(repo.close);
    final source = RepoUndoTimelineSource(repo);
    final List<Operation> log = await source.opLog(limit: 1000);
    expect(log.length, greaterThan(3), reason: 'an operation below the head to read');
    // Not the head (`@`, jj's default): the oldest operation before the root.
    final Operation deep = log[log.length - 2];
    final Operation read = await source.operation(deep.id);
    expect((read.id, read.description, read.rootOp), (deep.id, deep.description, false));
    expect(read.parentIds, deep.parentIds);
    final Operation root = await source.operation(log.last.id);
    expect((root.id, root.rootOp), (log.last.id, true));
    await expectLater(source.operation('f' * 128), throwsA(isA<ZanshinFfiException>()));
  });
}
