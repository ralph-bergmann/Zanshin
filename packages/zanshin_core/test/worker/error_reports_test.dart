// SPDX-License-Identifier: MIT

// Worker round-trip witnesses for Story 9.35: a failed command's error envelope
// keeps its report on the Dart side — the thrown [ZanshinFfiException] carries
// the envelope's `precondition` and `warnings`. Each test drives the REAL
// Isolate.spawn flow against the REAL compiled cdylib, one per command family
// (handle-scoped, handle-less config, creation) plus an error Rust stamps no
// report on. The recipes mirror the Rust witnesses in crates/zanshin-ffi/tests/
// (snapshot_ffi.rs, config_ffi.rs, repo_ffi.rs).
//
// JJ_CONFIG="" and XDG_CONFIG_HOME (a throwaway dir under target/) are pinned
// externally by Makefile.toml, so the repo-scope config files these tests write
// land there — never in the developer's real ~/.config/jj.

import 'dart:io';

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/config.dart';
import 'package:zanshin_core/src/ffi/config_fault.dart';
import 'package:zanshin_core/src/ffi/graph_topology_view.dart';
import 'package:zanshin_core/src/ffi/revset_search.dart';
import 'package:zanshin_core/src/ffi/zanshin_warning.dart';
import 'package:zanshin_core/src/worker/repo_handle.dart';
import 'package:zanshin_core/src/worker/worker_response.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

import '../support/test_worker.dart';

void main() {
  group('Story 9.35 error reports (real cdylib)', () {
    late ZanshinWorker worker;
    late Directory tempDir;
    late String root;

    setUp(() async {
      worker = await startTestWorker();
      tempDir = Directory.systemTemp.createTempSync('zanshin_error_reports_test_');
      root = tempDir.resolveSymbolicLinksSync();
    });

    tearDown(() async {
      await worker.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    /// A fresh Git-backend workspace at [root], closed again.
    Future<void> initGit() async => (await worker.initRepo(root, backend: 1, noColocate: true)).close();

    /// Replace the repo-scope config file of the workspace at [root] with [toml].
    Future<void> writeRepoConfig(String toml) async {
      final ConfigFileText file = await worker.configFileRead(
        const ConfigScopeTarget(ConfigScope.repo),
        workspaceRoot: root,
      );
      await worker.configFileWrite(file.path, toml, workspaceRoot: root);
    }

    test('a_handle_scoped_refusal_keeps_the_precondition_and_its_warnings', () async {
      await initGit();
      await writeRepoConfig("[revset-aliases]\n'bad(' = 'x'\n");
      final RepoHandle handle = await worker.openRepo(root);
      // A new file, so the pre-verb snapshot takes one — a report that differs from a stale one.
      File('$root/new.txt').writeAsStringSync('new');

      // The root change: the pre-verb snapshot runs (and records the alias warning), then
      // `describe` refuses to rewrite the root commit.
      final ZanshinFfiException e = await _thrown(handle.describe(changeId: 'z' * 32, description: 'x'));

      expect((e.code, e.context), ('jj.immutable', 'The root commit 000000000000 is immutable'));
      expect(_codes(e.warnings), [ZanshinWarningCode.configAliasInvalid]);
      expect(e.warnings.single.message, startsWith('Failed to load `revset-aliases.bad(`: '));
      expect(e.precondition, isNotNull, reason: 'the report rides the error arm');
      expect(e.precondition!.wasSnapshotTaken, isTrue, reason: 'the snapshot recorded new.txt before the refusal');
      expect(e.precondition!.warnings, isEmpty, reason: "the call's warnings live on the exception");
      expect(handle.lastPrecondition, isNotNull, reason: 'the choke point still records it');
      expect(handle.lastPrecondition!.wasSnapshotTaken, isTrue, reason: 'the same report as the exception');
      await handle.close();
    });

    test('a_failed_identity_set_keeps_its_check_report', () async {
      await initGit();
      // `user.name` is a TABLE in the repo file (the pinned `JJ_USER` keeps the start-up stack
      // valid), so the write fails AFTER the identity check snapshotted and warned.
      await writeRepoConfig('[user.name]\nx = 1\n');

      final ZanshinFfiException e = await _thrown(
        worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'user.name', 'x', workspaceRoot: root),
      );

      expect(e.code, 'jj.config_would_overwrite');
      expect(e.precondition, isNotNull, reason: 'the identity check ran before the write failed');
      expect(_codes(e.warnings), [ZanshinWarningCode.configWorkingCopyAuthor]);
      expect(e.warnings.single.message, startsWith('This setting will only impact future commits.'));
    });

    test('a_failed_conversion_keeps_its_warnings_and_partial_snapshot_report', () async {
      await _gitWithCommit(tempDir);
      // A ref in the reserved `refs/remotes/git/` namespace — the refs import refuses it.
      await _git(tempDir, ['update-ref', 'refs/remotes/git/stolen', 'HEAD']);
      // A new file the conversion's snapshot cannot open.
      final String locked = (File('$root/locked.txt')..writeAsStringSync('unreadable')).path;
      await _chmod('000', locked);

      final ZanshinFfiException e;
      try {
        e = await _thrown(worker.convert(root));
      } finally {
        await _chmod('644', locked);
      }

      expect(e.code, 'jj.convert_failed');
      expect(e.warnings, const [
        ZanshinWarning(
          code: ZanshinWarningCode.gitImportFailed,
          message: 'Failed to import some Git refs:\n  refs/remotes/git/stolen',
        ),
      ]);
      expect(e.precondition, isNotNull, reason: 'the partial snapshot report rides the error envelope');
      expect(e.precondition!.gitHeadImported, isTrue, reason: 'the head import ran before the snapshot failed');
      // Story 9.57: nothing is rolled back — the disk is as `jj git init` leaves it — and the
      // exception names the `.jj/` the failure left, at the canonical root.
      expect(Directory('$root/.jj').existsSync(), isTrue, reason: 'the failed conversion leaves its .jj/');
      expect(e.leftBehind, ['$root/.jj']);
      expect(() => e.leftBehind.add('x'), throwsUnsupportedError, reason: 'decoded lists are unmodifiable');
    });

    // Story 9.58: a failed init over `.git/` (the External flow) is not rolled back either, and
    // the exception names the `.jj/` the init created; the destination existed, so it is not listed.
    test('a_failed_init_over_git_names_the_jj_it_left', () async {
      await _gitWithCommit(tempDir);
      final String locked = (File('$root/locked.txt')..writeAsStringSync('unreadable')).path;
      await _chmod('000', locked);

      final ZanshinFfiException e;
      try {
        e = await _thrown(worker.initRepo(root, backend: 1, colocate: true));
      } finally {
        await _chmod('644', locked);
      }

      expect(e.code, 'jj.convert_failed');
      expect(Directory('$root/.jj').existsSync(), isTrue, reason: 'the failed init leaves its .jj/');
      expect(e.leftBehind, ['$root/.jj']);
    });

    // Story 9.58: an init under a missing parent refuses having written nothing — the CLI's
    // "Failed to create workspace" — and leaves nothing behind.
    test('an_init_refusal_that_wrote_nothing_leaves_nothing_behind', () async {
      final ZanshinFfiException e = await _thrown(worker.initRepo('$root/missing/dest', backend: 1));

      expect(e.code, 'jj.jj_lib_error');
      expect(e.context, startsWith('Failed to create workspace: '));
      expect(e.leftBehind, isEmpty);
      expect(Directory('$root/missing').existsSync(), isFalse, reason: 'no parent is created');
    });

    test('an_error_without_a_report_carries_none', () async {
      // An existing directory that is not a jj repo: Rust stamps no report on open.
      final ZanshinFfiException e = await _thrown(worker.openRepo(root));

      expect(e.code, 'jj.repo_not_found');
      expect(e.precondition, isNull);
      expect(e.warnings, isEmpty);
      expect(e.hints, isEmpty, reason: 'a hint-less error carries no hints (Story 9.56)');
      expect(
        e.leftBehind,
        isEmpty,
        reason: 'only a failed init or conversion leaves something behind (Stories 9.57/9.58)',
      );
    });

    // Story 9.56: the CLI's hint lines ride the error envelope's `FfiError.hints` through the
    // worker onto the thrown exception — never inside its context.
    test('a_refusal_carries_the_clis_hints', () async {
      await initGit();
      final RepoHandle handle = await worker.openRepo(root);
      await handle.bookmarkCreate(['taken']);

      final ZanshinFfiException e = await _thrown(handle.bookmarkCreate(['taken']));

      expect(e.code, 'jj.bookmark_exists');
      expect(e.context, 'taken');
      expect(e.hints, ['Use `jj bookmark set` to update it.']);
      expect(e.configFault, isNull, reason: 'no config error');
      await handle.close();
    });

    test('a_broken_template_names_its_setting_file_and_faulty_part', () async {
      await initGit();
      final RepoHandle handle = await worker.openRepo(root);
      await writeRepoConfig("templates.commit_summary = '\"ü\" ++ description.frst_line()'\n");
      final String path = (await worker.configPath(ConfigScope.repo, workspaceRoot: root)).single;

      final ZanshinFfiException e = await _thrown(handle.status());

      expect(e.code, 'jj.config_error');
      expect(e.hints, ['Did you mean `first_line`?']);
      final ConfigFault fault = e.configFault!;
      expect((fault.setting, fault.path, fault.scope), ('templates.commit_summary', path, ConfigScope.repo));
      final TemplateFault template = fault.template!;
      expect((template.before, template.faulty, template.after), ('"ü" ++ description.', 'frst_line', '()'));
      expect(template.reason, "Method `frst_line` doesn't exist for type `String`");

      // A value that is no string has no template text; the same file repairs it.
      await writeRepoConfig('templates.op_summary = 1\n');
      final ConfigFault typed = (await _thrown(handle.status())).configFault!;
      expect((typed.setting, typed.path, typed.template), ('templates.op_summary', path, null));

      // The graph reads its defaults first, without the start every workspace call shares.
      await writeRepoConfig('revsets.log = 3\n');
      final ConfigFault log = (await _thrown(handle.logDefaults())).configFault!;
      expect((log.setting, log.path, log.scope), ('revsets.log', path, ConfigScope.repo));

      // The lists read a setting of their own after that start.
      await writeRepoConfig('ui.bookmark-list-sort-keys = 1\nui.tag-list-sort-keys = 1\n');
      final ConfigFault bookmarks = (await _thrown(handle.bookmarks())).configFault!;
      expect((bookmarks.setting, bookmarks.path), ('ui.bookmark-list-sort-keys', path));
      final ConfigFault tags = (await _thrown(handle.tags())).configFault!;
      expect((tags.setting, tags.path), ('ui.tag-list-sort-keys', path));
      await writeRepoConfig('');
      await handle.status();
      await handle.close();
    });

    test('a_file_that_is_no_toml_is_named_without_a_setting', () async {
      await initGit();
      final RepoHandle handle = await worker.openRepo(root);
      await writeRepoConfig('');
      final String path = (await worker.configPath(ConfigScope.repo, workspaceRoot: root)).single;
      // Behind the worker's back, which writes no broken file.
      File(path).writeAsStringSync('[user\n');

      for (final e in <ZanshinFfiException>[
        await _thrown(handle.logDefaults()),
        await _thrown(handle.status()),
        await _thrown(_topology(handle, 'all()')),
      ]) {
        expect(e.code, 'jj.config_error');
        expect(
          e.context,
          'Configuration cannot be parsed as TOML document\n'
          'Caused by: TOML parse error at line 1, column 6\n'
          '  |\n1 | [user\n  |      ^\nunclosed table, expected `]`\n',
        );
        expect(e.hints, ['Check the config file: $path']);
        final ConfigFault fault = e.configFault!;
        expect((fault.setting, fault.path, fault.scope, fault.template), (null, path, ConfigScope.repo, null));
      }
      await writeRepoConfig('');
      await _topology(handle, 'all()');
      await handle.close();
    });

    test('a_project_that_does_not_open_names_its_broken_config_file', () async {
      await initGit();
      await writeRepoConfig('');
      final String path = (await worker.configPath(ConfigScope.repo, workspaceRoot: root)).single;
      // Behind the worker's back, which writes no broken file.
      File(path).writeAsStringSync('[user\n');

      final ZanshinFfiException e = await _thrown(worker.openRepo(root));

      expect(e.code, 'jj.config_error');
      expect(e.context, startsWith('Configuration cannot be parsed as TOML document\nCaused by: TOML parse error'));
      expect(e.hints, ['Check the config file: $path']);
      final ConfigFault? fault = e.configFault;
      expect((fault?.setting, fault?.path, fault?.scope), (null, path, ConfigScope.repo));

      // The editor's calls need no open project, so the file can be repaired from here.
      expect(
        (await worker.configFileRead(const ConfigScopeTarget(ConfigScope.repo), workspaceRoot: root)).text,
        '[user\n',
      );
      await writeRepoConfig('');
      await (await worker.openRepo(root)).close();
    });

    test('a_broken_immutable_heads_names_the_alias_to_repair', () async {
      await initGit();
      final RepoHandle handle = await worker.openRepo(root);
      final String path = (await worker.configPath(ConfigScope.repo, workspaceRoot: root)).single;
      const missing =
          "Invalid `revset-aliases.immutable_heads()`: cannot resolve revset: Revision `gone` doesn't exist";
      const failing = 'The revset has fewer than the expected 1 revisions (got 0)';

      for (final (String release, String message, String setting) in const <(String, String, String)>[
        // A missing name is repaired in the text that holds it, a failing revset where it is used.
        ('gone', missing, 'revset-aliases.release()'),
        ('exactly(none(), 1)', failing, 'revset-aliases.immutable_heads()'),
      ]) {
        await writeRepoConfig("[revset-aliases]\n'immutable_heads()' = 'release()'\n'release()' = '$release'\n");
        // First with nothing to record, then the snapshot meets the alias before the graph does.
        for (final dirty in <bool>[false, true]) {
          if (dirty) {
            File('$root/new.txt').writeAsStringSync(release);
          }
          final ZanshinFfiException e = await _thrown(_topology(handle, 'all()'));
          expect((e.code, e.context), ('jj.config_error', message), reason: '$release, dirty: $dirty');
          final ConfigFault fault = e.configFault!;
          expect((fault.setting, fault.path, fault.scope), (setting, path, ConfigScope.repo));
        }
        File('$root/new.txt').deleteSync();
      }
      await handle.close();
    });

    for (final (String name, String log, String code, String message) in const <(String, String, String, String)>[
      ('does_not_parse', 'nope(', 'jj.revset_parse_error', 'Syntax error at 6: expected <argument>'),
      ('names_a_missing_revision', 'gone', 'jj.revset_resolution_error', "Revision `gone` doesn't exist"),
      (
        'fails_on_evaluation',
        'exactly(none(), 1)',
        'jj.revset_resolution_error',
        'The revset has fewer than the expected 1 revisions (got 0)',
      ),
    ]) {
      test('a_log_revset_that_${name}_names_its_setting_and_file', () async {
        await initGit();
        final RepoHandle handle = await worker.openRepo(root);
        await writeRepoConfig("revsets.log = '$log'\nrevsets.short-prefixes = 'all()'\n");
        final String path = (await worker.configPath(ConfigScope.repo, workspaceRoot: root)).single;

        final ZanshinFfiException e = await _thrown(_topology(handle, (await handle.logDefaults()).log));

        expect((e.code, e.revsetError?.message), (code, message), reason: "jj's error stays");
        final ConfigFault? fault = e.configFault;
        expect((fault?.setting, fault?.path, fault?.scope), ('revsets.log', path, ConfigScope.repo));

        // A search with a text of its own is not the setting's.
        expect((await _thrown(_topology(handle, 'missing'))).configFault, isNull);
        await handle.close();
      });
    }

    test('a_search_that_cannot_be_evaluated_is_a_revset_error', () async {
      await initGit();
      final RepoHandle handle = await worker.openRepo(root);
      for (final config in <String>['', "revset-aliases.'immutable_heads()' = 'gone'\n"]) {
        await writeRepoConfig(config);

        final ZanshinFfiException e = await _thrown(_topology(handle, 'exactly(none(), 1)'));

        const message = 'The revset has fewer than the expected 1 revisions (got 0)';
        expect((e.code, e.context, e.configFault), ('jj.revset_resolution_error', message, null), reason: config);
        expect((e.revsetError!.kind, e.revsetError!.message), (RevsetErrorKind.other, message));
      }
      await handle.close();
    });
  });
}

Future<GraphTopologyView> _topology(RepoHandle handle, String revset) =>
    handle.graphTopology(revset: revset, anchors: const <String>[], withTimestamps: false);

/// Makes [dir] a Git repository with one commit on `main` — the input `convert`
/// turns into a colocated workspace.
Future<void> _gitWithCommit(Directory dir) async {
  await _git(dir, ['init', '-b', 'main']);
  await _git(dir, ['config', 'user.email', 'test@test.invalid']);
  await _git(dir, ['config', 'user.name', 'Test']);
  File('${dir.path}/README').writeAsStringSync('init');
  await _git(dir, ['add', '.']);
  await _git(dir, ['commit', '-m', 'init', '--no-gpg-sign']);
}

Future<void> _git(Directory dir, List<String> args) async {
  final ProcessResult result = await Process.run('git', ['-C', dir.path, ...args]);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  }
}

Future<void> _chmod(String mode, String path) async {
  final ProcessResult result = await Process.run('chmod', [mode, path]);
  if (result.exitCode != 0) {
    throw StateError('chmod $mode failed: ${result.stderr}');
  }
}

/// The [ZanshinFfiException] [call] fails with.
Future<ZanshinFfiException> _thrown(Future<Object?> call) async {
  try {
    await call;
  } on ZanshinFfiException catch (e) {
    return e;
  }
  fail('the call must fail with a ZanshinFfiException');
}

List<String> _codes(List<ZanshinWarning> warnings) => [for (final ZanshinWarning w in warnings) w.code];
