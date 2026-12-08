// SPDX-License-Identifier: MIT

// Every reply that carries a change id the app shows also carries what `jj log`
// prints it with: the unique prefix length, and the offset (`/n`) of a divergent
// or hidden commit. The REAL worker answers on the `real-shapes` fixture, which
// has a divergent change and a hidden commit. The expected values come from the
// topology, whose rows the parity oracle compares with the CLI's.

import 'dart:io';

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/bookmark.dart';
import 'package:zanshin_core/src/ffi/change.dart';
import 'package:zanshin_core/src/ffi/commit_views.dart';
import 'package:zanshin_core/src/ffi/git_push_result.dart';
import 'package:zanshin_core/src/ffi/graph_topology_view.dart';
import 'package:zanshin_core/src/ffi/revset_search.dart';
import 'package:zanshin_core/src/ffi/tag.dart';
import 'package:zanshin_core/src/worker/repo_handle.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

import '../support/test_worker.dart';

/// Prefix length and shown offset.
typedef _Look = (int, int?);

void main() {
  group('the look of a change id (real cdylib)', () {
    late ZanshinWorker worker;
    late Directory tempDir;
    late RepoHandle handle;
    late String operationId;
    late String hidden;
    late Map<String, _Look> looks;

    /// The commit ids of the divergent change, `/0` first.
    late List<String> divergent;

    Future<void> readLooks() async {
      final List<EvologEntry> evolution = await handle.evolog(revset: 'description(exact:"Write notes")');
      hidden = evolution[1].change.commitId;
      final GraphTopologyView view = await handle.graphTopology(
        revset: 'all() | $hidden',
        anchors: const [],
        withTimestamps: false,
      );
      operationId = view.operationId;
      looks = {
        for (var i = 0; i < view.nodeCount; i++)
          view.commitId(i): (
            view.changeIdPrefixLength(i),
            view.isHidden(i) || view.isDivergent(i) ? view.changeOffset(i) : null,
          ),
      };
      divergent = [
        for (var i = 0; i < view.nodeCount; i++)
          if (view.isDivergent(i)) view.commitId(i),
      ]..sort((a, b) => looks[a]!.$2!.compareTo(looks[b]!.$2!));
    }

    setUp(() async {
      worker = await startTestWorker();
      tempDir = Directory.systemTemp.createTempSync('zanshin_change_id_look_test_');
      final ProcessResult tar = await Process.run('tar', [
        '-xf',
        '../../test-fixtures/repos/real-shapes.tar',
        '-C',
        tempDir.path,
      ]);
      expect(tar.exitCode, 0, reason: '${tar.stderr}');
      handle = await worker.openRepo(tempDir.path);
      await readLooks();
    });

    tearDown(() async {
      await handle.close();
      await worker.close();
      tempDir.deleteSync(recursive: true);
    });

    test('the fixture has a divergent change and a hidden commit', () {
      expect([for (final String id in divergent) looks[id]], [(2, 0), (2, 1)]);
      expect(looks[hidden], (1, 1));
    });

    test('a change and its parents', () async {
      final List<Change> shown = [
        for (final ShowEntry entry in await handle.show(revset: 'all() | $hidden')) entry.change,
        for (final EvologEntry entry in await handle.evolog(revset: 'all()')) entry.change,
        await handle.getChange('xs'),
      ];
      for (final change in shown) {
        // An evolution reaches commits outside the topology's rows.
        if (looks[change.commitId] case final _Look look) {
          expect((change.changePrefixLen, change.changeOffset), look, reason: change.commitId);
          expect(
            [
              for (var i = 0; i < change.parents.length; i++) (change.parentPrefixLens[i], change.parentOffsets[i]),
            ],
            [for (final String parent in change.parentCommitIds) looks[parent]],
            reason: 'the parents of ${change.commitId}',
          );
        }
      }
      expect(shown.map((change) => change.commitId), containsAll([hidden, ...divergent]));
    });

    test('bookmark and tag rows', () async {
      await handle.tagSet(const ['divergent-tag'], revision: divergent.first);
      await readLooks();

      final List<Bookmark> bookmarks = await handle.bookmarks(allRemotes: true);
      for (final row in bookmarks) {
        expect((row.targetPrefixLen, row.targetOffset), looks[row.targetCommitId] ?? (0, null), reason: row.name);
      }
      expect(bookmarks.firstWhere((row) => row.name == 'refactor').targetOffset, isNotNull);
      final List<Tag> tags = await handle.tags();
      for (final row in tags) {
        expect((row.targetPrefixLen, row.targetOffset), looks[row.targetCommitId] ?? (0, null), reason: row.name);
      }
      expect(tags.firstWhere((row) => row.name == 'divergent-tag').targetOffset, 0);
      expect(tags.firstWhere((row) => row.name == 'v1').targetOffset, isNull);
    });

    test('a divergent parent', () async {
      await handle.newChange([divergent.last]);
      // The new change's random id can make the parent's unique prefix longer.
      await readLooks();
      final Change child = (await handle.show(revset: '@')).single.change;
      expect(child.parentCommitIds, [divergent.last]);
      expect(
        (child.parentPrefixLens.single, child.parentOffsets.single),
        (looks[divergent.last]!.$1, 1),
        reason: 'beside the new change ${child.id}',
      );
    });

    test('a remote bookmark whose commit was rewritten since, and the push that moves it', () async {
      // `main@origin` is trunk, which the default keeps immutable.
      File('${tempDir.path}/.jj/repo/config.toml').writeAsStringSync(
        '[revset-aliases]\n"immutable_heads()" = "none()"\n',
      );
      Future<Bookmark> remote() async => (await handle.bookmarks(allRemotes: true)).firstWhere(
        (row) => row.name == 'main' && row.kind is RemoteBookmark,
      );
      final String pushed = (await remote()).targetCommitId!;
      await handle.describe(changeId: pushed, description: 'reworded');

      final Bookmark row = await remote();
      expect((row.targetCommitId, row.targetOffset), (pushed, 1));
      final GitPushResult plan = await handle.gitPush(bookmarks: const ['main'], dryRun: true).result;
      final PushRef move = plan.remotes.single.refs.single;
      expect((move.before, move.beforeChangePrefixLen, move.beforeChangeOffset), (pushed, row.targetPrefixLen, 1));
      expect(move.afterChangeOffset, isNull);
    });

    test('search hits, and since follows a rewritten commit', () async {
      final FoundChanges found = await handle.findChanges(
        operationId,
        'all() | $hidden',
        limit: 100,
        shortPrefixes: defaultShortPrefixes,
      );
      expect({
        for (final FoundChange hit in found.entries) hit.commitId: (hit.changePrefixLen, hit.changeOffset),
      }, looks);
      expect(found.entries.map((hit) => hit.sinceCommitId), found.entries.map((hit) => hit.commitId));

      final since = operationId;
      final String older = divergent.last;
      await handle.describe(changeId: older, description: 'again');
      await readLooks();
      final FoundChange rewritten = (await handle.findChanges(
        operationId,
        older,
        limit: 1,
        shortPrefixes: defaultShortPrefixes,
        since: since,
      )).entries.single;
      expect(rewritten.sinceCommitId, older);
      expect(rewritten.commitId, divergent.first, reason: 'the rewritten commit is the newest of its change');
      expect((rewritten.changePrefixLen, rewritten.changeOffset), (2, 0));
      await expectLater(
        handle.findChanges(operationId, older, limit: 1, shortPrefixes: '', since: 'a\u0000'),
        throwsArgumentError,
      );
    });

    test('push rows and the commits a push would sign', () async {
      File('${tempDir.path}/.jj/repo/config.toml').writeAsStringSync('[revsets]\ngit-sign-on-push = "all()"\n');

      final GitPushResult plan = await handle.gitPush(bookmarks: const ['refactor'], dryRun: true).result;
      final PushRef row = plan.remotes.single.refs.single;
      expect(divergent, contains(row.after));
      expect((row.afterChangePrefixLen, row.afterChangeOffset), looks[row.after]);
      expect((row.beforeChangePrefixLen, row.beforeChangeOffset), (0, null));
      final commits = <UnsignedCommit>[...plan.signPlan!.toSign, ...plan.signPlan!.skipped];
      expect(commits.map((commit) => commit.commitId), contains(row.after));
      for (final commit in commits) {
        expect((commit.changePrefixLen, commit.changeOffset), looks[commit.commitId], reason: commit.commitId);
      }
      final List<UnsignedCommit> unsigned = await handle.tagUnsigned('v9', revision: row.after);
      expect(unsigned.map((commit) => commit.commitId), contains(row.after));
      for (final commit in unsigned) {
        expect((commit.changePrefixLen, commit.changeOffset), looks[commit.commitId], reason: commit.commitId);
      }
    });
  });
}
