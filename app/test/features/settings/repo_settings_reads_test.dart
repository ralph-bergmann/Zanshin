// SPDX-License-Identifier: MIT

// RepoSettingsReads.revsetMembers on the REAL worker isolate and cdylib, over an in-test native-backend repository.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart' show exactNamePattern;
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/undo_timeline/operation_changes_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../../helpers/fake_projects_environment.dart';
import '../../helpers/test_worker.dart';

void main() {
  test("revsetMembers maps each commit's refs, change id with prefix and /n, and root flag", () async {
    final ZanshinWorker worker = await startTestWorker();
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_settings_reads_');
    final String path = dir.resolveSymbolicLinksSync();
    await (await worker.initRepo(path, backend: 0)).close();
    final ProjectRepo repo = await WorkerProjectRepos(worker).open(path);
    try {
      final String at = (await repo.handle.status()).workingCopyChangeId!;
      final int prefix = prefixBesideRoot(at);
      await repo.handle.bookmarkCreate(<String>['feature'], revision: at);
      final reads = RepoSettingsReads(repo);

      final RevsetMember member = (await reads.revsetMembers('@')).single;
      expect(member.refs.map((ref) => (ref.name, ref.kind, ref.remote)), <(String, TopologyRefKind, String?)>[
        ('feature', TopologyRefKind.bookmark, null),
      ]);
      expect(member.changeId, ZsChangeId(at, prefix: prefix));
      expect(member.isRoot, isFalse);

      final String hidden = (await repo.handle.show(revset: '@')).single.change.commitId;
      await repo.handle.describe(changeId: at, description: 'now');
      expect((await reads.revsetMembers(hidden)).single.changeId, ZsChangeId(at, prefix: prefix, offset: 1));

      final String described = (await repo.handle.show(revset: '@')).single.change.commitId;
      // Editing the hidden commit makes it visible beside the described one: the change is divergent.
      await repo.handle.edit(hidden);
      expect(
        <ZsChangeId>{
          for (final commit in <String>[described, hidden]) (await reads.revsetMembers(commit)).single.changeId,
        },
        <ZsChangeId>{ZsChangeId(at, prefix: prefix, offset: 0), ZsChangeId(at, prefix: prefix, offset: 1)},
      );

      final RevsetMember root = (await reads.revsetMembers('root()')).single;
      expect(root.isRoot, isTrue);
      expect(headLabels(<RevsetMember>[root]), <HeadLabel>[(name: 'root()', changeId: null)]);
    } finally {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    }
  });

  test('the prefix follows the effective revsets.short-prefixes, here and in the operation view', () async {
    final ZanshinWorker worker = await startTestWorker();
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_settings_prefixes_');
    final String path = dir.resolveSymbolicLinksSync();
    await (await worker.initRepo(path, backend: 0)).close();
    await worker.configSet(
      const ConfigScopeTarget(ConfigScope.repo),
      'revsets.short-prefixes',
      '@',
      workspaceRoot: path,
    );
    final ProjectRepo repo = await WorkerProjectRepos(worker).open(path);
    try {
      // New changes until @ shares its first letter with an older one: one letter is then unique only within `@`.
      String at = (await repo.handle.status()).workingCopyChangeId!;
      late String operation;
      final firstLetters = <String>{};
      while (firstLetters.add(at[0])) {
        final MutationResult made = await repo.handle.newChange(<String>[at]);
        at = made.newChangeIds.single;
        operation = made.newOpId;
      }

      final RevsetMember member = (await RepoSettingsReads(repo).revsetMembers('@')).single;
      expect(member.changeId, ZsChangeId(at, prefix: 1));

      final String commit = (await repo.handle.show(revset: '@')).single.change.commitId;
      final changes = RepoOperationChangesSource(repo, environment: FakeProjectsEnvironment(), root: path);
      expect((await changes.names(operation, <String>{commit})).single.changePrefixLen, 1);
    } finally {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    }
  });

  test('the remote verbs add, rename, set the URL of and remove a remote; remotes() reflects each', () async {
    final ZanshinWorker worker = await startTestWorker();
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_settings_remotes_');
    final String path = dir.resolveSymbolicLinksSync();
    await (await worker.initRepo(path, backend: 1, noColocate: true)).close();
    final ProjectRepo repo = await WorkerProjectRepos(worker).open(path);
    try {
      final reads = RepoSettingsReads(repo);
      List<(String, String?, String?)> rows(List<Remote> remotes) => <(String, String?, String?)>[
        for (final Remote remote in remotes) (remote.name, remote.url, remote.pushUrl),
      ];

      expect(await reads.remoteAdd(name: 'upstream', url: 'https://example.com/a.git'), isEmpty);
      final List<Remote> afterAdd = await reads.remotes();
      expect(rows(afterAdd), <(String, String?, String?)>[
        ('upstream', 'https://example.com/a.git', null),
      ]);

      final List<ZanshinWarning> duplicate = await reads.remoteAdd(name: 'twin', url: 'https://example.com/a.git');
      expect(duplicate.single.code, ZanshinWarningCode.remoteUrlDuplicate);
      await reads.remoteRemove('twin');

      await reads.remoteRename('upstream', 'fork');
      final List<Remote> afterRename = await reads.remotes();
      expect(rows(afterRename), <(String, String?, String?)>[('fork', 'https://example.com/a.git', null)]);

      await reads.remoteSetUrl(name: 'fork', url: 'https://example.com/b.git');
      final List<Remote> afterSetUrl = await reads.remotes();
      expect(rows(afterSetUrl), <(String, String?, String?)>[('fork', 'https://example.com/b.git', null)]);

      await expectLater(
        reads.remoteRename('fork', 'git'),
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.invalid_input')),
      );

      await reads.remoteRemove('fork');
      final List<Remote> afterRemove = await reads.remotes();
      expect(afterRemove, isEmpty);
    } finally {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    }
  });

  test(
    'a remote whose name is no plain pattern: its bookmarks are read, and as a default it is that remote alone',
    () async {
      final ZanshinWorker worker = await startTestWorker();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_settings_patterns_');
      final String path = dir.resolveSymbolicLinksSync();
      Future<void> git(List<String> args) async {
        final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
        expect(result.exitCode, 0, reason: 'git ${args.join(' ')}: ${result.stderr}');
      }

      const names = <String>['c++', 'fork|origin', '{fork}'];
      const author = <String>['-c', 'user.name=Test', '-c', 'user.email=test@test.invalid'];
      await git(<String>['init', '-b', 'main']);
      await git(<String>[...author, 'commit', '--allow-empty', '--no-gpg-sign', '-m', 'init']);
      for (final remote in <String>['fork', 'origin', ...names]) {
        await git(<String>['remote', 'add', remote, 'https://example.com/a.git']);
        await git(<String>['update-ref', 'refs/remotes/$remote/on-$remote', 'HEAD']);
      }
      await (await worker.convert(path)).close();
      try {
        for (final name in names) {
          for (final key in <String>[SettingsKeys.gitFetch, SettingsKeys.gitPush]) {
            await worker.configSet(
              const ConfigScopeTarget(ConfigScope.repo),
              key,
              tomlString(exactNamePattern(name)),
              workspaceRoot: path,
            );
          }
          final ProjectRepo repo = await WorkerProjectRepos(worker).open(path);
          final reads = RepoSettingsReads(repo);
          expect(await reads.defaultFetchRemotes(), <String>[name]);
          expect(await reads.defaultPushRemotes(), <String>[name]);
          expect(await reads.remoteBookmarks(name), <String>['on-$name']);
          await repo.close();
        }
      } finally {
        await worker.close();
        dir.deleteSync(recursive: true);
      }
    },
  );
}
