// SPDX-License-Identifier: MIT

// The Push sheet over the REAL worker isolate and cdylib: a colocated repository with a bare `file://` remote. Dry runs
// plan without the network, so a git child runs only where a test pushes.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncValueSetter;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show pushWindowSpec;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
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
    expect(model.command, 'jj git push --bookmark topic --tag v0');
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

  group('two remotes, beta and the tag v2 on origin alone, fresh on none; all others have moved', () {
    for (final (String small, List<String> commands, Set<String> created) in <(String, List<String>, Set<String>)>[
      (
        'bookmark-beta',
        <String>[
          'jj bookmark track beta@upstream',
          'jj git push --bookmark beta --bookmark main',
          'jj git push --remote origin --tag v2',
        ],
        <String>{'heads/beta'},
      ),
      (
        'tag-v2',
        <String>[
          'jj tag track v2@upstream',
          'jj git push --bookmark fresh --bookmark main --tag v2',
          'jj git push --remote origin --bookmark beta',
        ],
        <String>{'heads/fresh', 'tags/v2'},
      ),
    ]) {
      final bool fresh = created.contains('heads/fresh');
      testWidgets(
        'jj refuses the plain push of $small by name; with its small checkbox the window tracks it first, and '
        'the remotes get exactly what is ticked${fresh ? ', fresh without a track' : ''}',
        (tester) async {
          final rig = _Rig(tester);
          await rig.openTwoRemotes();
          final PushSheetModel model = rig.model;
          await tester.tap(find.bySemanticsIdentifier('push-row-bookmark-docs-check'));
          await rig.until(() => !model.checking);
          expect(model.command, 'jj git push --bookmark main\njj git push --remote origin --bookmark beta --tag v2');
          if (fresh) {
            await tester.tap(find.bySemanticsIdentifier('push-row-bookmark-fresh-check'));
            await rig.until(() => !model.checking);
          }

          final (PushRefKind kind, String name) = small == 'tag-v2'
              ? (PushRefKind.tag, 'v2')
              : (PushRefKind.bookmark, 'beta');
          final GitPushResult plain = (await tester.runAsync(
            () => rig.push(
              PushRequest(
                mode: PushMode.custom,
                bookmarks: <String>[if (kind == PushRefKind.bookmark) name],
                tags: <String>[if (kind == PushRefKind.tag) name],
                dryRun: true,
              ),
            ),
          ))!;
          expect(plain.failure?.message, 'Refusing to create new remote ${kind.name} $name@upstream');

          await tester.tap(find.bySemanticsIdentifier('push-row-$small-upstream-check'));
          await rig.until(() => !model.checking);
          expect(
            <String>[...model.tracks.map((track) => track.command), ...model.command.split('\n')],
            commands,
          );
          expect((model.checkError, model.canPush), (null, true));

          expect(await tester.runAsync(() => rig.refs('upstream')), <String>{'heads/docs', 'heads/main'});
          await tester.tap(find.bySemanticsIdentifier('push-submit'));
          await rig.until(() => model.phase != PushSheetPhase.pushing || model.closing);
          expect((model.pushError, model.closing), (null, true));
          expect(rig.pushed, hasLength(2));
          await tester.runAsync(() async {
            final String pushed = rig.commits.last;
            final onOrigin = <String>{'heads/beta', 'heads/main', 'tags/v2', ...created};
            final onUpstream = <String>{'heads/main', ...created};
            expect(await rig.refs('origin', commit: pushed), onOrigin);
            expect(await rig.refs('upstream', commit: pushed), onUpstream);
            expect(await rig.refs('origin'), <String>{...onOrigin, 'heads/docs'});
            expect(await rig.refs('upstream'), <String>{...onUpstream, 'heads/docs'});
          });
          await rig.close();
        },
      );
    }

    testWidgets("upstream refuses the change's new bookmark in the first of two pushes: Push again sends the bookmark "
        'that exists here now, then the second push', (tester) async {
      final rig = _Rig(tester);
      await rig.openTwoRemotes();
      final PushSheetModel model = rig.model;
      Finder id(String identifier) => find.bySemanticsIdentifier(identifier);
      await tester.tap(id('push-row-bookmark-docs-check'));
      await tester.tap(id('push-change-check'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: id('push-change-name'), matching: find.byType(EditableText)),
        'mine',
      );
      await rig.until(() => !model.checking);
      const second = 'jj git push --remote origin --bookmark beta --tag v2';
      expect(model.command, 'jj git push --bookmark main --named mine=@-\n$second');
      final File hook = (await tester.runAsync(() => rig.refuse('upstream', 'mine')))!;
      await tester.tap(id('push-submit'));
      await rig.until(() => model.phase == PushSheetPhase.done);
      expect(rig.pushed, isEmpty);
      final GitPushResult first = model.outcome!.ran.single;
      expect((first.recorded, first.failure?.kind), (true, PushFailureKind.someRefsFailed));
      expect(await tester.runAsync(() => rig.refs('upstream', commit: rig.commits.last)), <String>{'heads/main'});

      hook.deleteSync();
      final commands = <String>{};
      model.addListener(() {
        if (model.phase == PushSheetPhase.pushing) {
          commands.add(<String>[...model.tracks.map((track) => track.command), model.command].join('\n'));
        }
      });
      await tester.tap(id('push-again'));
      await rig.until(() => model.closing || model.pushError != null);
      expect(model.pushError, isNull);
      expect(commands.first, 'jj bookmark track mine@upstream\njj git push --bookmark mine\n$second');
      expect(rig.pushed.map((result) => result.failure?.kind), <PushFailureKind?>[
        PushFailureKind.someRefsFailed,
        null,
        null,
      ]);
      await tester.runAsync(() async {
        final String pushed = rig.commits.last;
        expect(await rig.refs('origin', commit: pushed), <String>{'heads/beta', 'heads/main', 'heads/mine', 'tags/v2'});
        expect(await rig.refs('upstream', commit: pushed), <String>{'heads/main', 'heads/mine'});
      });
      await rig.close();
    });

    testWidgets(
      'origin refuses beta, which upstream does not have yet: upstream still gets it, and the result says what '
      'each remote did',
      (tester) async {
        final rig = _Rig(tester);
        await rig.openTwoRemotes();
        final PushSheetModel model = rig.model;
        await tester.tap(find.bySemanticsIdentifier('push-row-bookmark-docs-check'));
        await tester.tap(find.bySemanticsIdentifier('push-row-bookmark-beta-upstream-check'));
        await rig.until(() => !model.checking);
        await tester.runAsync(() => rig.refuse('origin', 'beta'));
        await tester.tap(find.bySemanticsIdentifier('push-submit'));
        await rig.until(() => model.phase == PushSheetPhase.done);

        final results = <String>[
          for (final RichText text in tester.widgetList<RichText>(
            find.descendant(
              of: find.bySemanticsIdentifier('push-result-bookmark-beta'),
              matching: find.byType(RichText),
            ),
          ))
            if (text.text.toPlainText() case final String shown
                when const <String>{'origin', 'upstream', 'rejected', 'pushed', 'not pushed'}.contains(shown))
              shown,
        ];
        expect(results, <String>['origin', 'rejected', 'upstream', 'pushed']);
        await tester.runAsync(() async {
          expect(await rig.refs('origin', commit: rig.commits.last), <String>{'heads/main'});
          expect(await rig.refs('upstream', commit: rig.commits.last), <String>{'heads/beta', 'heads/main'});
        });
        await rig.close();
      },
    );

    for (final (String gone, String others) in <(String, String)>[
      ('origin', 'Nothing was pushed.'),
      ('upstream', 'The push to origin is done.'),
    ]) {
      testWidgets('git fails at $gone: the note has the error text once, then where the push stopped', (tester) async {
        final rig = _Rig(tester);
        await rig.openTwoRemotes();
        final PushSheetModel model = rig.model;
        Directory('${rig._dir.path}/$gone.git').deleteSync(recursive: true);
        await tester.tap(find.bySemanticsIdentifier('push-submit'));
        await rig.until(() => model.phase == PushSheetPhase.done);
        final String failure = model.outcome!.failure!.message;
        expect(failure, contains('$gone.git'), reason: 'the push failed because the remote is gone');
        expect(
          tester
              .widget<Text>(
                find.descendant(of: find.bySemanticsIdentifier('push-done-note'), matching: find.byType(Text)),
              )
              .data,
          '$failure\nThe push stopped at $gone. $others\nNothing was recorded.',
        );
        await rig.close();
      });
    }

    testWidgets("jj hands on git's own text with its last line break: no empty line follows it in the note", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.openTwoRemotes();
      final PushSheetModel model = rig.model;
      // git itself must refuse: for a remote whose folder is gone jj's text has no line break at its end.
      File('${rig._dir.path}/origin.git/config').writeAsStringSync('[core]\n\trepositoryformatversion = 99\n');
      await tester.tap(find.bySemanticsIdentifier('push-submit'));
      await rig.until(() => model.phase == PushSheetPhase.done);
      final String failure = model.outcome!.failure!.message;
      expect(failure, allOf(contains('External git program failed:\n'), endsWith('the repository exists.\n')));
      expect(
        tester
            .widget<Text>(
              find.descendant(of: find.bySemanticsIdentifier('push-done-note'), matching: find.byType(Text)),
            )
            .data,
        '${failure.trimRight()}\nThe push stopped at origin. Nothing was pushed.\nNothing was recorded.',
      );
      await rig.close();
    });

    testWidgets('Undo in the toast takes back both pushes, Redo brings both back', (tester) async {
      final rig = _Rig(tester);
      await rig.openTwoRemotes();
      final ProjectRepo project = (await tester.runAsync(rig.openProject))!;
      final graph = GraphViewModel()..init(RepoGraphSource(project), actions: RepoGraphActions(project));
      final toasts = ShellToasts();
      final sync = SyncModel(
        sync: RepoRemoteSync(() => project.handle, config: (_) async => null),
        graph: graph,
        toasts: toasts,
        pollSetting: () => RemotePollSetting.off,
      );
      await rig.until(() => graph.layout != null && sync.canPush);
      sync.openPush();
      final PushSheetModel sheet = sync.pushSheet!;
      await rig.until(() => sheet.ready && !sheet.checking);
      sheet.toggle((kind: PushRefKind.bookmark, name: 'docs'));
      await rig.until(() => !sheet.checking);
      expect(sheet.requests, hasLength(2));

      /// Where the two pushes moved something: what jj knows of the remotes.
      Future<Map<String, bool>> moved() async => (await tester.runAsync(
        () async => <String, bool>{
          for (final Bookmark bookmark in await project.handle.bookmarks(allRemotes: true))
            if (bookmark.kind
                case RemoteBookmark(
                  :final String remoteName,
                )
                when remoteName != 'git' && bookmark.name != 'docs')
              '${bookmark.name}@$remoteName': bookmark.targetCommitId == rig.commits.last,
        },
      ))!;
      const before = <String, bool>{'beta@origin': false, 'main@origin': false, 'main@upstream': false};
      const after = <String, bool>{'beta@origin': true, 'main@origin': true, 'main@upstream': true};
      expect(await moved(), before);
      unawaited(sheet.push());
      await rig.until(() => sheet.closing);
      expect(await moved(), after);

      await tester.pumpWidget(shellHost(Builder(builder: (context) => toasts.current!.build(context, () {}))));
      await tester.tap(find.bySemanticsIdentifier('sync-toast-undo'));
      await rig.until(() => graph.redoable != null);
      expect(await moved(), before);

      final Future<GraphActionResult> redone = graph.redoLast();
      await rig.until(() => graph.redoable == null);
      expect(await redone, isA<GraphActionDone>());
      expect(await moved(), after);

      sync.dispose();
      graph.dispose();
      toasts.dispose();
      await tester.runAsync(project.close);
      await rig.close();
    });
  });
}

/// The sheet of a new repository with one described commit on `main` and the remote `origin`.
class _Rig {
  _Rig(this.tester);

  final WidgetTester tester;

  /// The repository's described commits, the oldest first.
  final commits = <String>[];

  /// What the sheet reported.
  final pushed = <GitPushResult>[];
  late final PushSheetModel model;
  late final ZanshinWorker _worker;
  late final Directory _dir;
  late final RepoHandle _repo;

  /// Opens the sheet once the repository's own config sets [config]. Without [waitsForPlans] jj tracks `main` on
  /// origin, where it is new, [prepare] changes the repository, and the sheet has just sent its first dry runs: none of
  /// them can have answered. With [second] the repository is the one of [openTwoRemotes], before its preparation.
  Future<void> open(
    Map<String, String> config, {
    bool waitsForPlans = true,
    bool second = false,
    AsyncValueSetter<RepoHandle>? prepare,
  }) async {
    useShellWindow(tester);
    // In the test font every glyph is as wide as in mono.
    await loadAppFonts(tester);
    await tester.runAsync(() => _create(config, second: second));
    model = PushSheetModel(
      sync: RepoRemoteSync(() => _repo, config: (_) async => null),
      change: const (shown: ZsChangeId('@-'), rev: '@-'),
      onPushed: pushed.addAll,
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

  /// Opens the sheet with its plans read, over the remotes `origin` and `upstream`, both jj's default: on both are the
  /// bookmarks `docs` and `main`, on origin alone `beta` and the tag `v2`, each on the first of two [commits] there and
  /// on the second here; on none is the bookmark `fresh`, on the second commit.
  Future<void> openTwoRemotes() async {
    await open(
      const <String, String>{'git.push': '["origin", "upstream"]'},
      waitsForPlans: false,
      second: true,
      prepare: (repo) async {
        await repo.bookmarkTrack(<String>['beta@origin', 'docs@origin', 'docs@upstream', 'main@upstream']);
        await repo.tagSet(<String>['v2'], revision: commits.first);
        await push(const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, tags: <String>['v2']));
        await repo.tagSet(<String>['v2'], revision: commits.last, allowMove: true);
        await repo.bookmarkCreate(<String>['fresh'], revision: commits.last);
      },
    );
    await until(() => model.ready && !model.checking);
  }

  /// The repository once more, as the project window has it.
  Future<ProjectRepo> openProject() => WorkerProjectRepos(_worker).open('${_dir.resolveSymbolicLinksSync()}/repo');

  /// The branches and tags [remote] has, as `heads/<name>` and `tags/<name>`; with [commit] those on it alone.
  Future<Set<String>> refs(String remote, {String? commit}) async => (await _git('${_dir.path}/$remote.git', <String>[
    'for-each-ref',
    '--format=%(refname:lstrip=1)',
    if (commit != null) '--points-at=$commit',
  ])).trim().split('\n').toSet();

  /// Makes [remote] refuse [bookmark] and take every other, until the returned hook is deleted.
  Future<File> refuse(String remote, String bookmark) async {
    final hook = File('${_dir.path}/$remote.git/hooks/update')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\n[ "\$1" != refs/heads/$bookmark ]\n');
    expect((await Process.run('chmod', <String>['+x', hook.path])).exitCode, 0);
    return hook;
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

  Future<void> _create(Map<String, String> config, {required bool second}) async {
    _worker = await startTestWorker();
    _dir = Directory.systemTemp.createTempSync('zanshin_push_sheet_');
    final String root = _dir.resolveSymbolicLinksSync();
    final path = '$root/repo';
    Directory(path).createSync();
    await _git(root, <String>['init', '--bare', '-b', 'main', 'origin.git']);
    await _git(path, <String>['init', '-b', 'main']);
    await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
    await _git(path, <String>['config', 'user.name', 'Test']);
    Future<void> commit(String message) async {
      await _git(path, <String>['commit', '--allow-empty', '-m', message, '--no-gpg-sign']);
      commits.add((await _git(path, <String>['rev-parse', 'HEAD'])).trim());
    }

    await commit('init');
    await _git(path, <String>['remote', 'add', 'origin', 'file://$root/origin.git']);
    if (second) {
      await _git(root, <String>['init', '--bare', '-b', 'main', 'upstream.git']);
      await _git(path, <String>['remote', 'add', 'upstream', 'file://$root/upstream.git']);
      await _git(path, <String>['push', 'origin', 'main', 'main:beta', 'main:docs']);
      await _git(path, <String>['push', 'upstream', 'main', 'main:docs']);
      await commit('more');
      await _git(path, <String>['branch', 'beta']);
      await _git(path, <String>['branch', 'docs']);
    }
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
