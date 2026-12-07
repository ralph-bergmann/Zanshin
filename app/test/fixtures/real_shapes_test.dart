// SPDX-License-Identifier: MIT

// The real-shapes fixture opened with the REAL worker isolate and cdylib, through `openFixtureRepo`.

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../helpers/fixture_repos.dart';
import '../helpers/test_worker.dart';

void main() {
  late ZanshinWorker worker;

  setUpAll(() async {
    worker = await startTestWorker();
  });

  tearDownAll(() => worker.close());

  test('the divergent change reads as two commits with one change id', () async {
    final (path: _, :RepoHandle handle) = await openFixtureRepo(worker, 'real-shapes');

    final WarnedList<ShowEntry> divergent = await handle.show(revset: 'divergent()');

    expect(divergent, hasLength(2));
    expect(divergent[0].change.id, divergent[1].change.id);
    expect(divergent[0].change.commitId, isNot(divergent[1].change.commitId));
    expect(divergent.every((e) => e.change.divergent), isTrue);
  });
}
