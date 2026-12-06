// SPDX-License-Identifier: MIT

// The stand-in for jj's refusal of an immutable commit (helpers/immutable_refusal.dart) against the refusal the REAL
// worker isolate and cdylib answer, for a verb's own call and for its preview.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../helpers/immutable_refusal.dart';
import '../helpers/pinned_jj_config.dart';

void main() {
  late ZanshinWorker worker;
  late RepoHandle handle;

  setUpAll(() async => worker = await ZanshinWorker.start());

  tearDownAll(() => worker.close());

  setUp(() async {
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_immutable_conformance_');
    addTearDown(() => dir.delete(recursive: true));
    handle = await worker.initRepo(dir.resolveSymbolicLinksSync(), backend: 0);
    addTearDown(handle.close);
  });

  /// [run] is refused and so is the abandon preview of [changeId]: both with [expected]'s code, context and hints.
  Future<void> expectRefused(String changeId, AsyncCallback run, ActionRefusal expected) async {
    final ZanshinFfiException error = immutableError(refusal: expected);
    await expectLater(
      run,
      throwsA(
        isA<ZanshinFfiException>()
            .having((e) => e.code, 'code', error.code)
            .having((e) => e.context, 'context', error.context)
            .having((e) => e.hints, 'hints', error.hints),
      ),
    );
    final ActionRefusal preview = (await handle.changeActions(changeId)).abandon.refusal!;
    expect((preview.code, preview.context), (expected.code, expected.context));
    expect(preview.hints, expected.hints);
  }

  test('an immutable commit', () async {
    final String first = (await handle.status()).workingCopyChangeId!;
    await handle.describe(changeId: first, description: 'first');
    final String second = (await handle.newChange(<String>[first])).newChangeIds.single;
    await handle.describe(changeId: second, description: 'second');
    await handle.newChange(<String>[second]);
    await handle.tagSet(<String>['v1'], revision: second);
    final String commit = (await handle.show(revset: first)).single.change.commitId;

    await expectRefused(
      first,
      () => handle.abandon(<String>[first]),
      immutableRefusal(
        commitId: commit,
        summary: '${first.substring(0, 8)} ${commit.substring(0, 8)} (empty) first',
        rewrites: 2,
      ),
    );
  }, skip: unpinnedJjConfigSkip);

  test('the root commit', () async {
    final Change root = (await handle.show(revset: 'root()')).single.change;

    await expectRefused(
      root.id,
      () => handle.describe(changeId: root.id, description: 'x'),
      immutableRefusal(commitId: root.commitId),
    );
  });
}
