// SPDX-License-Identifier: MIT

// Worker round-trip tests for the tree arm of `restore` (`jj restore -i`) on
// [RepoHandle]: `restore(tree:, right:)` and `SelectTreeVerb.restore`.
//
// These tests boot the REAL Isolate.spawn flow against the REAL compiled cdylib
// via @ffi.Native native assets. No mocked isolates, no mocked FFI
// (project-context: "Worker / isolate testing").
//
// What these tests own is the DART half of the chain; the semantics are
// witnessed by the Rust suites (crates/zanshin-jj/tests/it/restore_tree.rs) and
// against the stock CLI by the parity oracle (crates/zanshin-parity).
//
// JJ_CONFIG / GIT_CONFIG_GLOBAL are pinned externally by [tasks.test-core]
// in Makefile.toml (project-context "Property of every test suite").

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/commit_views.dart' show ShowEntry;
import 'package:zanshin_core/src/ffi/file.dart' show FileContents;
import 'package:zanshin_core/src/ffi/mutation_result.dart' show MutationResult;
import 'package:zanshin_core/src/ffi/selected_tree.dart';
import 'package:zanshin_core/src/worker/repo_handle.dart';
import 'package:zanshin_core/src/worker/worker_response.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

import '../support/test_worker.dart';

const fLeft = 'a\nb\nc\nd\ne\n';
const fRight = 'A\nb\nC\nd\nE\n';
const fOneAndThree = 'A\nb\nc\nd\nE\n';
const section1 = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
const section3 = HunkKey(oldStart: 4, oldCount: 1, newStart: 4, newCount: 1);

void main() {
  group('RepoHandle restore tree arm round-trips (real cdylib)', () {
    late ZanshinWorker worker;
    late Directory tempDir;
    late RepoHandle repo;

    /// Change id of `@` on the commit holding f.txt's left side; `@` changes
    /// f.txt in three sections.
    late String at;

    setUp(() async {
      worker = await startTestWorker();
      tempDir = Directory.systemTemp.createTempSync('zanshin_restore_tree_test_');
      repo = await worker.initRepo(tempDir.path, backend: 0);
      File('${tempDir.path}/f.txt').writeAsStringSync(fLeft);
      final String a = (await repo.status()).workingCopyChangeId!;
      await repo.newChange([a]);
      File('${tempDir.path}/f.txt').writeAsStringSync(fRight);
      at = (await repo.status()).workingCopyChangeId!;
    });

    tearDown(() async {
      await repo.close();
      await worker.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<String> fileAt(String revision) async {
      final FileContents shown = await repo.fileShow(revision: revision, paths: const ['f.txt']);
      return utf8.decode(shown.files.single.content);
    }

    /// Restoring section 2 of `@`: its complement (sections 1 and 3) selected
    /// for `restore` against `@`'s parent tree.
    Future<(TreeSelection, List<String>)> selectSection2() async {
      final ShowEntry shown = (await repo.show(revset: at)).single;
      final List<String> left = shown.parentTreeIds;
      final SelectedTree tree = await repo.selectTree(
        left: left,
        files: const [
          FileSelection.hunks('f.txt', [section1, section3]),
        ],
        verb: SelectTreeVerb.restore,
      );
      return (TreeSelection.of(tree, left: left), shown.treeIds);
    }

    test('a_partial_restore_writes_the_selected_tree_as_restore_into_commit', () async {
      final (TreeSelection tree, List<String> right) = await selectSection2();
      final MutationResult result = await repo.restore(tree: tree, right: right);
      expect(result.workingCopyChangeId, at);
      expect(await fileAt(at), fOneAndThree);
      expect((await repo.opLog(limit: 1)).single.description, startsWith('restore into commit '));
    });

    test('a_destination_edited_on_disk_after_the_selection_is_stale', () async {
      final (TreeSelection tree, List<String> right) = await selectSection2();
      File('${tempDir.path}/f.txt').writeAsStringSync('edited\n');
      await expectLater(
        repo.restore(tree: tree, right: right),
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.stale_selection')),
      );
      expect(await fileAt(at), 'edited\n', reason: 'the disk edit is kept');
    });

    test('a_tree_with_paths_or_without_right_is_refused', () async {
      final (TreeSelection tree, List<String> right) = await selectSection2();
      await expectLater(
        repo.restore(tree: tree, right: right, paths: const ['f.txt']),
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.invalid_input')),
      );
      await expectLater(
        repo.restore(tree: tree),
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.invalid_input')),
      );
      expect(await fileAt(at), fRight);
    });
  });
}
