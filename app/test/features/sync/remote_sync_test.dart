// SPDX-License-Identifier: MIT

// RepoRemoteSync against the REAL worker isolate and cdylib (project-context "Worker / isolate testing"): a colocated
// repository with a bare `file://` remote. Dry runs plan without the network, so only the tests that push or ask a
// remote run a git child. JJ_CONFIG, GIT_CONFIG_GLOBAL and XDG_CONFIG_HOME are pinned by Makefile.toml's test-flutter.

import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncValueGetter;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart' show effectiveConfigEntry;
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsToast;

import '../../helpers/fake_bookmark_list.dart' show bookmarkLayout;
import '../../helpers/icon_registry.dart';
import '../../helpers/notification_rows.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';

/// Brings a repository to the state a test pushes from.
typedef _PrepareRepo = Future<void> Function(RepoHandle handle, RemoteSync sync);

void main() {
  setUpIconRegistry();

  late ZanshinWorker worker;
  late Directory temp;

  setUpAll(() async => worker = await startTestWorker());
  tearDownAll(() => worker.close());
  setUp(() async => temp = await Directory.systemTemp.createTemp('remote_sync_test'));
  tearDown(() => temp.delete(recursive: true));

  Future<void> git(String path, List<String> args) async {
    final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
    if (result.exitCode != 0) {
      fail('git ${args.join(' ')} failed: ${result.stderr}');
    }
  }

  /// A colocated repository with one described commit on `main` and the [remotes], all at one bare repository, and its
  /// sync.
  Future<(String, RepoHandle, RemoteSync)> repo({List<String> remotes = const <String>['origin']}) async {
    final String root = temp.resolveSymbolicLinksSync();
    final path = '$root/repo';
    await Directory(path).create();
    await git(root, <String>['init', '--bare', '-b', 'main', 'origin.git']);
    await git(path, <String>['init', '-b', 'main']);
    await git(path, <String>['config', 'user.email', 'test@test.invalid']);
    await git(path, <String>['config', 'user.name', 'Test']);
    File('$path/README.md').writeAsStringSync('hello');
    await git(path, <String>['add', '.']);
    await git(path, <String>['commit', '-m', 'init', '--no-gpg-sign']);
    for (final remote in remotes) {
      await git(path, <String>['remote', 'add', remote, 'file://$root/origin.git']);
    }
    final RepoHandle handle = await worker.convert(path);
    addTearDown(handle.close);
    final sync = RepoRemoteSync(
      () => handle,
      config: (name) async => effectiveConfigEntry(
        await worker.configList(name: name, workspaceRoot: path, includeOverridden: true),
      )?.value,
    );
    return (path, handle, sync);
  }

  List<String> pushed(GitPushResult plan) => <String>[
    for (final PushRemote remote in plan.remotes)
      for (final PushRef ref in remote.refs)
        if (ref.path == PushPath.push) '${ref.kind.name} ${ref.name}',
  ];

  test('each mode reaches gitPush: the bare push sends no untracked bookmark, --all sends them', () async {
    final (_, RepoHandle handle, RemoteSync sync) = await repo();
    final WorkingCopyStatus status = await handle.status();
    await handle.bookmarkCreate(<String>['feature'], revision: status.parentChangeId);

    expect(await sync.remoteNames(), <String>['origin']);
    expect(await sync.pushRemotes(), <String>['origin']);
    expect(await sync.fetchRemotes(), <String>['origin']);

    final GitPushResult bare = await sync.push(const PushRequest(dryRun: true)).result;
    expect(pushed(bare), isEmpty);
    // jj 0.48 reports a dry run as a dry run even with nothing to push.
    expect((bare.dryRun, bare.nothingChanged), (true, false));
    final GitPushResult all = await sync.push(const PushRequest(mode: PushMode.all, dryRun: true)).result;
    expect(pushed(all), containsAll(<String>['bookmark feature', 'bookmark main']));
    final GitPushResult tracked = await sync.push(const PushRequest(mode: PushMode.tracked, dryRun: true)).result;
    expect(pushed(tracked), isEmpty);
    final GitPushResult deleted = await sync.push(const PushRequest(mode: PushMode.deleted, dryRun: true)).result;
    expect(pushed(deleted), isEmpty);
  });

  /// The default fetch remotes, the default push remotes and every remote, as [sync] reads them.
  Future<List<List<String>>> reads(RemoteSync sync) async => <List<String>>[
    await sync.fetchRemotes(),
    await sync.pushRemotes(),
    await sync.remoteNames(),
  ];

  test('a broken repo config refuses every read of the remotes; they answer again once it is repaired', () async {
    final (String path, _, RemoteSync sync) = await repo(remotes: <String>['fork', 'origin']);
    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.fetch', 'fork', workspaceRoot: path);
    const answers = <List<String>>[
      <String>['fork'],
      <String>['origin'],
      <String>['fork', 'origin'],
    ];
    expect(await reads(sync), answers);

    final file = File((await worker.configPath(ConfigScope.repo, workspaceRoot: path)).single);
    final String sound = file.readAsStringSync();
    file.writeAsStringSync('$sound\n[templates]\nop_summary = "description.frst_line()"\n');
    for (final read in <AsyncValueGetter<List<String>>>[
      sync.fetchRemotes,
      sync.pushRemotes,
      sync.remoteNames,
    ]) {
      await expectLater(read(), throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.config_error')));
    }
    expect(
      effectiveConfigEntry(await worker.configList(name: 'git.fetch', workspaceRoot: path))?.value,
      '"fork"',
      reason: 'Settings still shows the configured remote',
    );

    file.writeAsStringSync(sound);
    expect(await reads(sync), answers);
  });

  for (final key in <String>['git.fetch', 'git.push']) {
    test('a $key of a wrong type refuses only its default remotes; as a TOML string it names the remote', () async {
      final (String path, _, RemoteSync sync) = await repo(remotes: <String>['1', 'origin']);
      final (AsyncValueGetter<List<String>> own, AsyncValueGetter<List<String>> other) = key == 'git.fetch'
          ? (sync.fetchRemotes, sync.pushRemotes)
          : (sync.pushRemotes, sync.fetchRemotes);
      await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), key, '1', workspaceRoot: path);
      await expectLater(own(), throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.config_error')));
      expect(await other(), <String>['origin']);
      expect(await sync.remoteNames(), <String>['1', 'origin']);

      await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), key, '"1"', workspaceRoot: path);
      expect(await own(), <String>['1']);
    });
  }

  test('two remotes without an origin have names and no default; a written git.fetch is the default at once', () async {
    final (String path, _, RemoteSync sync) = await repo(remotes: <String>['fork', 'mirror']);
    expect(await reads(sync), <List<String>>[
      <String>[],
      <String>[],
      <String>['fork', 'mirror'],
    ]);

    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.fetch', 'mirror', workspaceRoot: path);
    expect(await sync.fetchRemotes(), <String>['mirror']);

    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.fetch', 'gone', workspaceRoot: path);
    expect(await sync.fetchRemotes(), isEmpty, reason: 'jj keeps only remotes that exist');
  });

  test('a git.push written while the Push window is open: Push goes only to the remote the window shows', () async {
    final (String path, RepoHandle handle, RemoteSync sync) = await repo(remotes: <String>['mirror', 'origin']);
    final results = <GitPushResult>[];
    final model = PushSheetModel(sync: sync, onPushed: results.addAll, fetch: ({remotes}) async {});
    addTearDown(model.dispose);
    Future<void> checked() async {
      while (model.checking) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    Future<List<String>> pushedTo() async => <String>[
      for (final Bookmark bookmark in await handle.bookmarks(allRemotes: true))
        if (bookmark.kind case RemoteBookmark(:final remoteName) when remoteName != 'git') remoteName,
    ];

    await model.load();
    model.setMode(PushMode.all);
    await checked();
    expect(<String>[...model.chosen, model.command], <String>['origin', 'jj git push --all']);

    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.push', 'mirror', workspaceRoot: path);
    await model.push();
    expect(await pushedTo(), isEmpty);
    expect(model.wentElsewhere, isTrue);
    expect(<String>[...model.chosen, model.command], <String>['mirror', 'jj git push --all']);

    await checked();
    await model.push();
    expect(model.wentElsewhere, isFalse);
    expect(results.single.failure, isNull);
    expect(await pushedTo(), <String>['mirror']);
  });

  test('Stop while git runs for the second remote: the sheet is ready and names both; jj recorded nothing', () async {
    final (String path, _, RemoteSync sync) = await repo(remotes: <String>['r1', 'r2']);
    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.push', '["r1", "r2"]', workspaceRoot: path);
    final model = PushSheetModel(
      sync: sync,
      onPushed: (_) => fail('a stopped push reports nothing'),
      fetch: ({
        remotes,
      }) async {},
    );
    addTearDown(model.dispose);
    await model.load();
    model.setMode(PushMode.all);
    while (model.checking) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(<String>[...model.chosen, model.command], <String>['r1', 'r2', 'jj git push --all']);

    // git for r2 waits, so r1 is done and r2 has nothing when Stop comes.
    final marker = File('${temp.path}/git-r2');
    final String realGit = (Process.runSync('/bin/sh', <String>['-c', 'command -v git']).stdout as String).trim();
    final wrapper = File('${temp.path}/slow-git')
      ..writeAsStringSync(
        "#!/bin/sh\nfor a in \"\$@\"; do [ \"\$a\" = r2 ] && { touch '${marker.path}'; sleep 30; }; done\n"
        "exec '$realGit' \"\$@\"\n",
      );
    Process.runSync('chmod', <String>['755', wrapper.path]);
    await worker.configSet(
      const ConfigScopeTarget(ConfigScope.repo),
      'git.executable-path',
      wrapper.path,
      workspaceRoot: path,
    );
    List<String> opHeads() => <String>[
      for (final FileSystemEntity head in Directory('$path/.jj/repo/op_heads/heads').listSync()) head.path,
    ];
    final List<String> before = opHeads();

    final Future<void> push = model.push();
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!marker.existsSync()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('git never ran for r2');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    model.cancel();
    await push;
    expect(model.phase, PushSheetPhase.ready);
    expect(model.stopped, <String>['r1', 'r2']);
    expect(opHeads(), before, reason: 'jj recorded none of it');
    // r1's bare repository (every remote's here) took main.
    await git('${File(path).parent.path}/origin.git', <String>['rev-parse', '--verify', 'refs/heads/main']);
  });

  test('a reload that a git.push of a wrong type refuses still plans for the remote just chosen', () async {
    final (String path, _, RemoteSync sync) = await repo(remotes: <String>['mirror', 'origin']);
    final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
    addTearDown(model.dispose);
    await model.load();
    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.push', '1', workspaceRoot: path);
    model.toggleRemote('mirror');
    await model.reloadRemotes();
    expect((model.planError?.code, model.command), ('jj.config_error', 'jj git push --remote mirror --remote origin'));
    expect(model.refOn((kind: PushRefKind.bookmark, name: 'main'), 'mirror'), isNotNull);
  });

  testWidgets('Reload names what changed on the remote that git.fetch names; it downloads and writes nothing', (
    tester,
  ) async {
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    await tester.runAsync(() async {
      final (String path, RepoHandle handle, RemoteSync sync) = await repo(remotes: <String>['fork', 'origin']);
      await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.fetch', 'fork', workspaceRoot: path);
      // By its path, so that the repository does not learn of them.
      await git(path, <String>[
        'push',
        '${File(path).parent.path}/origin.git',
        'main:refs/heads/main',
        'main:refs/heads/dev',
        'main:refs/tags/v1',
      ]);
      List<String> opHeads() => <String>[
        for (final FileSystemEntity head in Directory('$path/.jj/repo/op_heads/heads').listSync()) head.path,
      ];
      final List<String> before = opHeads();

      final graph = GraphViewModel()..init(ScriptedGraphSource(respond: bookmarkLayout));
      final model = SyncModel(sync: sync, graph: graph, toasts: toasts, pollSetting: () => RemotePollSetting.off);
      await model.reloadRemotes();
      await model.reload();
      expect(model.badge, 2);
      expect(opHeads(), before);
      expect(<String>[
        for (final Bookmark bookmark in await handle.bookmarks(allRemotes: true))
          if (bookmark.kind case RemoteBookmark(:final remoteName) when remoteName != 'git') remoteName,
      ], isEmpty);
      model.dispose();
      graph.dispose();
    });
    await tester.pumpWidget(shellHost(ShellToastView(toasts: toasts)));
    await tester.pump();
    expect(
      tester.widget<ZsToast>(find.byType(ZsToast)).message.toPlainText(),
      '2 bookmarks and 1 tag changed on fork',
    );
  });

  const toFork = <String>['fork'];

  /// Pushes in [mode] to `fork`, which is not jj's default, after [prepare]: what the toast and the list's row say.
  Future<(String toast, String row)> pushedToFork(
    WidgetTester tester,
    PushMode mode,
    _PrepareRepo prepare,
  ) async {
    final toasts = ShellToasts();
    final now = ValueNotifier<int>(0);
    addTearDown(toasts.dispose);
    addTearDown(now.dispose);
    await tester.runAsync(() async {
      final (_, RepoHandle handle, RemoteSync sync) = await repo(remotes: <String>['fork', 'origin']);
      expect(await sync.pushRemotes(), <String>['origin']);
      await prepare(handle, sync);

      final graph = GraphViewModel()..init(ScriptedGraphSource(respond: bookmarkLayout));
      addTearDown(graph.dispose);
      final model = SyncModel(sync: sync, graph: graph, toasts: toasts, pollSetting: () => RemotePollSetting.off);
      addTearDown(model.dispose);
      await model.reloadRemotes();
      expect(await model.pushNow(PushRequest(remotes: toFork, mode: mode)), isTrue);
    });
    await tester.pumpWidget(
      shellHost(
        Row(
          children: <Widget>[
            Expanded(child: ShellToastView(toasts: toasts)),
            SizedBox(width: 320, child: NotificationsRailItem(AppLocalizationsEn(), toasts, now: now).panel),
          ],
        ),
      ),
    );
    await tester.pump();
    return (
      tester.widget<ZsToast>(find.byType(ZsToast)).message.toPlainText(),
      drawnText(notificationTexts(tester).single),
    );
  }

  testWidgets("a push to the remote that is not jj's default sums up three new bookmarks; the list names each", (
    tester,
  ) async {
    final (String toast, String row) = await pushedToFork(tester, PushMode.bare, (handle, sync) async {
      // main is tracked on fork and then one commit ahead of it; the others point there too and are new to fork.
      const first = PushRequest(remotes: toFork, mode: PushMode.custom, bookmarks: <String>['main']);
      expect((await sync.push(first).result).failure, isNull);
      final String change = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: change, description: 'work');
      await handle.bookmarkSet(<String>['main'], revision: change);
      await handle.bookmarkCreate(<String>['a', 'b', 'c'], revision: change);
    });
    expect(toast, 'Pushed main to fork · Refusing to create 3 new remote bookmarks on fork');
    expect(
      row,
      'Pushed main to fork · Refusing to create new remote bookmark a@fork · '
      'Refusing to create new remote bookmark b@fork · Refusing to create new remote bookmark c@fork',
    );
  });

  testWidgets('a push of all to fork sums up three bookmarks on an undescribed commit; the list names each', (
    tester,
  ) async {
    final (String toast, String row) = await pushedToFork(tester, PushMode.all, (handle, _) async {
      // main points to the described commit below @; the others point to @, which has no description.
      final String change = (await handle.status()).workingCopyChangeId!;
      await handle.bookmarkCreate(<String>['a', 'b', 'c'], revision: change);
    });
    expect(toast, "Pushed main to fork · Won't push 3 bookmarks with a commit that has no description");
    expect(
      row,
      matches(
        "^Pushed main to fork · Won't push bookmark a: commit ([0-9a-f]{12}) has no description · "
        r"Won't push bookmark b: commit \1 has no description · Won't push bookmark c: commit \1 has no description$",
      ),
    );
  });

  test('a repository without a remote reads empty lists', () async {
    final (_, _, RemoteSync sync) = await repo(remotes: const <String>[]);
    expect(await reads(sync), <List<String>>[<String>[], <String>[], <String>[]]);
  });

  test('a named bookmark goes as an exact pattern: a glob-like name matches only itself', () async {
    final (_, RepoHandle handle, RemoteSync sync) = await repo();
    final WorkingCopyStatus status = await handle.status();
    await handle.bookmarkCreate(<String>['f*'], revision: status.parentChangeId);
    await handle.bookmarkCreate(<String>['fun'], revision: status.parentChangeId);

    const request = PushRequest(mode: PushMode.custom, bookmarks: <String>['f*'], dryRun: true);
    expect(request.command, '''jj git push --bookmark 'exact:"f*"\'''');
    expect(request.bookmarkPatterns, <String>['exact:"f*"']);
    final GitPushResult plan = await sync.push(request).result;
    expect(pushed(plan), <String>['bookmark f*']);
  });

  for (final (String remote, String flag) in <(String, String)>[
    ('c++', ''''"c++"\''''),
    // As a pattern it matches the two others.
    ('fork|origin', ''''"fork|origin"\''''),
    ('{fork}', ''''exact:"{fork}"\''''),
  ]) {
    test('a push to the remote $remote goes there and to no other remote', () async {
      final (_, RepoHandle handle, RemoteSync sync) = await repo(remotes: <String>['fork', 'origin', remote]);
      final request = PushRequest(remotes: <String>[remote], mode: PushMode.custom, bookmarks: const <String>['main']);
      final GitPushResult result = await sync.push(request).result;
      expect(result.failure, isNull);
      expect(
        <String>[
          for (final Bookmark bookmark in await handle.bookmarks(allRemotes: true))
            if (bookmark.kind case RemoteBookmark(:final remoteName) when remoteName != 'git') remoteName,
        ],
        <String>[remote],
      );
      expect(request.command, 'jj git push --remote $flag --bookmark main');
    });
  }

  test('the track lists reach gitPush: outside a dry run the bridge refuses them', () async {
    final (_, _, RemoteSync sync) = await repo();
    Matcher refused(String field) => throwsA(
      isA<ZanshinFfiException>()
          .having((e) => e.code, 'code', 'jj.invalid_input')
          .having((e) => e.context, 'context', "the argument '$field' requires '--dry-run'"),
    );
    await expectLater(
      sync
          .push(
            const PushRequest(
              mode: PushMode.custom,
              bookmarks: <String>['x'],
              trackBookmarks: <String>['x@origin'],
            ),
          )
          .result,
      refused('track_bookmarks'),
    );
    await expectLater(
      sync.push(const PushRequest(mode: PushMode.custom, tags: <String>['v'], trackTags: <String>['v@origin'])).result,
      refused('track_tags'),
    );
  });

  test('pushConfig reads revsets.git-sign-on-push, a deprecated git.sign-on-push migrated', () async {
    final (String path, _, RemoteSync sync) = await repo();
    final PushConfig configBefore = await sync.pushConfig();
    expect(configBefore.signOnPushRevset, isNull, reason: "unset: jj's default none()");
    expect(configBefore.signOnPush, isFalse);
    await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.sign-on-push', 'true', workspaceRoot: path);
    final PushConfig configAfter = await sync.pushConfig();
    expect(configAfter.signOnPushRevset, '~signed() & mine()');
    expect(configAfter.signOnPush, isTrue);
  });

  test('pushConfig reads git.push as it is written, so that any change of it shows', () async {
    final (String path, _, RemoteSync sync) = await repo(remotes: <String>['mirror', 'origin']);
    Future<String?> written(String value) async {
      await worker.configSet(const ConfigScopeTarget(ConfigScope.repo), 'git.push', value, workspaceRoot: path);
      return (await sync.pushConfig()).gitPush;
    }

    expect((await sync.pushConfig()).gitPush, isNull);
    expect(await written('mirror'), '"mirror"');
    expect(await written('["mirror", "origin"]'), '["mirror", "origin"]');
  });
}
