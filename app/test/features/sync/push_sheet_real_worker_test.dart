// SPDX-License-Identifier: MIT

// The Push sheet over the REAL worker isolate and cdylib: a colocated repository with a bare `file://` remote. Dry runs
// plan without the network, so a git child runs only where a test pushes.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncValueSetter;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show pushWindowSpec;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';

void main() {
  setUpIconRegistry();

  testWidgets("a git.private-commits that does not parse: the plan note keeps jj's marker under the part it marks, and "
      'its live region says the reason and the hints in words', (tester) async {
    final rig = _Rig(tester);
    await rig.open(<String, String>{'git.private-commits': 'gone(& x'});
    final Finder note = find.bySemanticsIdentifier('push-plan-error');

    expect(rig.model.planError?.code, 'jj.revset_parse_error');
    expectMarkerUnder(tester, box: note, marker: '^---', faulty: '& x');
    expect(
      tester.getSemantics(note),
      isSemantics(
        identifier: 'push-plan-error',
        isLiveRegion: true,
        label:
            'Expected <argument>. See https://docs.jj-vcs.dev/latest/revsets/ or use `jj help -k revsets` for revsets '
            'syntax and how to quote symbols.',
      ),
    );
    await rig.close();
  });

  testWidgets("a templates.git_push_bookmark that does not parse: the change row shows jj's diagram, and its checkbox "
      'says why in words', (tester) async {
    final rig = _Rig(tester);
    await rig.open(<String, String>{'templates.git_push_bookmark': 'nope(change_id)'});
    final Finder row = find.bySemanticsIdentifier('push-change');

    expect(rig.model.changeError?.code, 'jj.config_error');
    expectMarkerUnder(tester, box: row, marker: '^--^', faulty: 'nope');
    final ZsCheckbox checkbox = tester.widget(find.descendant(of: row, matching: find.byType(ZsCheckbox)));
    expect(checkbox.disabledReason, "Failed to parse template: Function `nope` doesn't exist.");
    await rig.close();
  });

  testWidgets("Push before the check answers, to a bookmark name that exists: jj's refusal stands over the dry run's "
      'rows, and another name makes the window usable again', (tester) async {
    final rig = _Rig(tester);
    await rig.open(const <String, String>{});
    final PushSheetModel model = rig.model;
    Finder id(String identifier) => find.bySemanticsIdentifier(identifier);
    Future<void> answered() => rig.until(() => !model.checking && model.phase == PushSheetPhase.ready);

    await tester.tap(id('push-change-check'));
    await answered();
    final Finder name = find.descendant(of: id('push-change-name'), matching: find.byType(EditableText));
    await tester.enterText(name, 'main');
    await tester.pump();
    expect((model.command, model.checking), ('jj git push --named main=@-', true));
    await tester.tap(id('push-submit'));
    await answered();

    expect(model.pushError?.code, 'jj.bookmark_exists');
    expect(
      find.descendant(
        of: id('push-error'),
        matching: find.textContaining("'jj git push -b main' to push it", findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      tester.getRect(id('push-error')).bottom,
      lessThan(tester.getRect(id('push-row-bookmark-main')).top),
    );
    expect(model.canPush, isFalse, reason: 'the check reported the refusal too');

    await tester.enterText(name, 'mine');
    await answered();
    expect((model.command, model.canPush), ('jj git push --named mine=@-', true));
    expect(id('push-error'), findsNothing);
    await rig.close();
  });

  testWidgets('Push before the first dry runs answer runs the bare command the footer shows: origin has main', (
    tester,
  ) async {
    final rig = _Rig(tester);
    await rig.open(const <String, String>{}, waitsForPlans: false);
    final PushSheetModel model = rig.model;
    expect((model.command, model.checking), ('jj git push', true));
    expect(model.rows, isEmpty, reason: 'no dry run answered');
    await tester.tap(find.bySemanticsIdentifier('push-submit'));
    expect(model.phase, PushSheetPhase.pushing);
    await rig.until(() => model.phase != PushSheetPhase.pushing || model.closing);

    expect((model.pushError, model.closing), (null, true));
    expect((rig.pushed.single.recorded, rig.pushed.single.failure), (true, null));
    final List<String> heads = (await tester.runAsync(rig.mains))!;
    expect(heads.first, heads.last);
    await rig.close();
  });

  testWidgets('All chosen before the first dry runs answer: Push sends it at once, and the ticks that came meanwhile '
      'named exactly what origin has then', (tester) async {
    final rig = _Rig(tester);
    // The bare push leaves `fresh` out, as origin is new to it; All leaves `wip` out, as its commit has no description.
    await rig.open(
      const <String, String>{},
      waitsForPlans: false,
      prepare: (repo) async {
        final String? described = (await repo.bookmarks()).first.target;
        await repo.bookmarkCreate(<String>['fresh'], revision: described);
        await repo.bookmarkCreate(<String>['wip']);
      },
    );
    final PushSheetModel model = rig.model;
    final listed = <String>{};
    final ticked = <String>{};
    model.addListener(() {
      for (final PushRowKey key in model.earlyRows.map((row) => row.key)) {
        listed.add(key.name);
        if (model.tickOf(key) ?? false) {
          ticked.add(key.name);
        }
      }
    });
    await tester.tap(find.bySemanticsIdentifier('push-mode-all'));
    await tester.pump();
    expect((model.command, model.checking, ticked.length), ('jj git push --all', true, 0));
    await tester.tap(find.bySemanticsIdentifier('push-submit'));
    expect(model.phase, PushSheetPhase.pushing);
    await rig.until(() => model.phase != PushSheetPhase.pushing || model.closing);

    expect((model.pushError, model.closing), (null, true));
    expect(listed, <String>{'fresh', 'main', 'wip'});
    expect(ticked, <String>{'fresh', 'main'});
    expect(await tester.runAsync(rig.originBranches), <String>['fresh', 'main']);
    await rig.close();
  });

  testWidgets('a bookmark and a tag deleted here: in every mode, also where jj skips them with a warning, their rows '
      'have the name and what the push does; ticked by hand, they are deleted', (tester) async {
    final rig = _Rig(tester);
    // `topic` is not jj's default, the bookmark the bare push would send.
    await rig.open(
      const <String, String>{},
      waitsForPlans: false,
      prepare: (repo) async {
        final String? target = (await repo.bookmarks()).first.target;
        await repo.bookmarkCreate(<String>['topic'], revision: target);
        await repo.tagSet(<String>['v0'], revision: target);
        await RepoRemoteSync(() => repo, config: (_) async => null).push(const PushRequest(mode: PushMode.all)).result;
        await repo.bookmarkDelete(<String>['topic']);
        await repo.tagDelete(<String>['v0']);
      },
    );
    final PushSheetModel model = rig.model;
    await rig.until(() => model.ready);

    /// What jj plans for [request], ref by ref.
    Future<Map<String, String>> planOf(PushRequest request) async => <String, String>{
      for (final PushRef ref in (await tester.runAsync(() => rig.push(request)))!.remotes.single.refs)
        ref.name: '${ref.path.name} ${ref.actionKind?.name} ${ref.refusal?.kind.name}',
    };
    final jj = <PushMode, Map<String, String>>{};
    for (final mode in <PushMode>[PushMode.bare, PushMode.tracked, PushMode.all, PushMode.deleted]) {
      await tester.tap(find.bySemanticsIdentifier('push-mode-${mode.name}'));
      await rig.until(() => !model.checking);
      await tester.pump();
      jj[mode] = await planOf(PushRequest(mode: mode, dryRun: true));
      final Matcher line = matches(RegExp(r'^delete on origin, was at [k-z]{8}\s[0-9a-f]{12}$'));
      for (final (String id, List<Matcher> texts) in <(String, List<Matcher>)>[
        ('bookmark-topic', <Matcher>[equals('topic'), line]),
        ('tag-v0', <Matcher>[equals('v0'), equals('TAG'), line]),
      ]) {
        expect(
          tester
              .widgetList<RichText>(
                find.descendant(of: find.bySemanticsIdentifier('push-row-$id'), matching: find.byType(RichText)),
              )
              .map((text) => text.text.toPlainText()),
          texts,
          reason: '${mode.name}: $id',
        );
      }
    }
    const skipped = <String, String>{'topic': 'skip delete deleted', 'v0': 'skip delete deleted'};
    const deleted = <String, String>{'topic': 'push delete null', 'v0': 'push delete null'};
    expect(jj, <PushMode, Map<String, String>>{
      PushMode.bare: const <String, String>{},
      PushMode.tracked: skipped,
      PushMode.all: skipped,
      PushMode.deleted: deleted,
    }, reason: 'the stand-in of push_sheet_test.dart follows these plans');

    await tester.tap(find.bySemanticsIdentifier('push-mode-bare'));
    await tester.pump();
    for (final id in <String>['bookmark-topic', 'tag-v0']) {
      await tester.tap(find.bySemanticsIdentifier('push-row-$id-check'));
      await tester.pump();
    }
    await rig.until(() => !model.checking);
    expect(model.request.command, 'jj git push --bookmark topic --tag v0');
    expect(
      await planOf(
        const PushRequest(
          mode: PushMode.custom,
          bookmarks: <String>['topic'],
          tags: <String>['v0'],
          dryRun: true,
        ),
      ),
      deleted,
    );
    await rig.close();
  });
}

/// The sheet of a new repository with one described commit on `main` and the remote `origin`.
class _Rig {
  _Rig(this.tester);

  final WidgetTester tester;

  /// What the sheet reported.
  final pushed = <GitPushResult>[];
  late final PushSheetModel model;
  late final ZanshinWorker _worker;
  late final Directory _dir;
  late final RepoHandle _repo;

  /// Opens the sheet once the repository's own config sets [config]. Without [waitsForPlans] jj tracks `main` on
  /// origin, where it is new, [prepare] changes the repository, and the sheet has just sent its first dry runs: none of
  /// them can have answered.
  Future<void> open(
    Map<String, String> config, {
    bool waitsForPlans = true,
    AsyncValueSetter<RepoHandle>? prepare,
  }) async {
    useShellWindow(tester);
    // In the test font every glyph is as wide as in mono.
    await loadAppFonts(tester);
    await tester.runAsync(() => _create(config));
    model = PushSheetModel(
      sync: RepoRemoteSync(() => _repo, config: (_) async => null),
      change: const (shown: ZsChangeId('@-'), rev: '@-'),
      onPushed: pushed.add,
      fetch: ({remotes}) async {},
    );
    await tester.pumpWidget(
      shellHost(
        Center(
          child: SizedBox(
            width: pushWindowSpec.size!.width,
            height: 700,
            child: PushSheet(model: model),
          ),
        ),
      ),
    );
    if (waitsForPlans) {
      await tester.runAsync(model.load);
      await tester.pump();
      return;
    }
    await tester.runAsync(() async {
      await _repo.bookmarkTrack(<String>['main@origin']);
      await prepare?.call(_repo);
    });
    unawaited(model.load());
    await until(() => model.canPush);
    await tester.pump();
  }

  /// Waits for [done]. The worker answers in the real event loop; the sheet takes the answer in the test's own zone, at
  /// a pump.
  Future<void> until(ValueGetter<bool> done) async {
    for (var i = 0; i < 1000 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  /// What jj answers to [request], past the sheet.
  Future<GitPushResult> push(PushRequest request) =>
      RepoRemoteSync(() => _repo, config: (_) async => null).push(request).result;

  /// The commit of `main` here and on origin.
  Future<List<String>> mains() async => <String>[
    for (final repository in <String>['repo', 'origin.git'])
      (await _git('${_dir.path}/$repository', <String>['rev-parse', '--verify', 'refs/heads/main'])).trim(),
  ];

  /// The names of origin's branches, sorted.
  Future<List<String>> originBranches() async => (await _git('${_dir.path}/origin.git', <String>[
    'for-each-ref',
    '--format=%(refname:short)',
    'refs/heads',
  ])).trim().split('\n');

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
    await tester.runAsync(() async {
      await _repo.close();
      await _worker.close();
      _dir.deleteSync(recursive: true);
    });
  }

  Future<void> _create(Map<String, String> config) async {
    _worker = await startTestWorker();
    _dir = Directory.systemTemp.createTempSync('zanshin_push_sheet_');
    final String root = _dir.resolveSymbolicLinksSync();
    final path = '$root/repo';
    Directory(path).createSync();
    await _git(root, <String>['init', '--bare', '-b', 'main', 'origin.git']);
    await _git(path, <String>['init', '-b', 'main']);
    await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
    await _git(path, <String>['config', 'user.name', 'Test']);
    await _git(path, <String>['commit', '--allow-empty', '-m', 'init', '--no-gpg-sign']);
    await _git(path, <String>['remote', 'add', 'origin', 'file://$root/origin.git']);
    _repo = await _worker.convert(path);
    for (final MapEntry<String, String>(:key, :value) in config.entries) {
      await _worker.configSet(const ConfigScopeTarget(ConfigScope.repo), key, value, workspaceRoot: path);
    }
  }
}

Future<String> _git(String path, List<String> args) async {
  final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
  expect(result.exitCode, 0, reason: 'git ${args.join(' ')}: ${result.stderr}');
  return result.stdout as String;
}
