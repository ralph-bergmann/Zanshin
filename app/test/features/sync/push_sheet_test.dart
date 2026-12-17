// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:ui' show BoxHeightStyle, CheckedState, Tristate;

import 'package:flutter/foundation.dart' show AsyncCallback, ValueListenable;
import 'package:flutter/rendering.dart' show RenderParagraph, SemanticsData, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/features/graph/graph_name_sheet.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_host.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_island.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show pushWindowSpec;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/bold_marks.dart';
import '../../helpers/fake_bookmark_list.dart' show bookmarkLayout, localRow, remoteRow;
import '../../helpers/fake_graph_search_source.dart' show localTag, remoteTag;
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/push_answers.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

/// Story 11.8's island and sheet in a floating shell over a fake port.
class _Rig {
  _Rig({
    ValueChanged<FakeRemoteSync>? configure,
    RemotePollSetting poll = RemotePollSetting.off,
    PushChangeTarget change = const (shown: ZsChangeId('@'), rev: '@'),
    double? width,
  }) : width = width ?? pushWindowSpec.size!.width {
    configure?.call(sync);
    model = SyncModel(
      sync: sync,
      graph: graph,
      toasts: toasts,
      pollSetting: () => poll,
      changeTarget: () => change,
    );
  }

  /// The Push window's width, by default its first and smallest one.
  final double width;
  final sync = FakeRemoteSync();
  final graph = GraphViewModel();
  final toasts = ShellToasts();
  final shell = ShellController();
  final windows = FakeWindowActions();
  late final SyncModel model;

  /// The project window's shell with the opener, and the Push window's content beside it as [_PushWindowStandIn].
  Widget host() => shellHost(
    AppWindowActionsScope(
      actions: windows,
      child: Stack(
        children: <Widget>[
          FloatingShell(
            controller: shell,
            graph: PushSheetHost(sync: model, child: const SizedBox.expand()),
            syncGroup: SyncIsland(onReload: () {}, sync: model),
          ),
          Positioned(
            left: 40,
            top: 60,
            width: width,
            height: 700,
            child: _PushWindowStandIn(model),
          ),
        ],
      ),
    ),
  );

  void dispose() {
    model.dispose();
    graph.dispose();
    toasts.dispose();
    shell.dispose();
  }
}

/// What the Push window does with the sheet, for these tests: it shows [model]'s sheet, and once the sheet leaves it
/// goes and tells the sync.
class _PushWindowStandIn extends StatelessWidget {
  const _PushWindowStandIn(this.model);

  final SyncModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final PushSheetModel? sheet = model.pushSheet;
      if (sheet == null) {
        return const SizedBox.shrink();
      }
      return ListenableBuilder(
        listenable: sheet,
        builder: (context, _) {
          if (!sheet.closing) {
            return PushSheet(model: sheet);
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (identical(model.pushSheet, sheet)) {
              model.pushSheetClosed();
            }
          });
          return const SizedBox.shrink();
        },
      );
    },
  );
}

void main() {
  setUpIconRegistry();

  Future<_Rig> open(
    WidgetTester tester, {
    ValueChanged<FakeRemoteSync>? configure,
    PushChangeTarget change = const (shown: ZsChangeId('@'), rev: '@'),
  }) async {
    useShellWindow(tester);
    final rig = _Rig(
      change: change,
      configure: (sync) {
        sync.pushAnswer = _bare;
        configure?.call(sync);
      },
    );
    await tester.pumpWidget(rig.host());
    await tester.pump();
    await tester.tap(_id('sync-push'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return rig;
  }

  testWidgets('Push opens the window and shows the sheet there; again only brings the window forward, the sheet kept', (
    tester,
  ) async {
    final _Rig rig = await open(tester);
    expect(rig.windows.pushes, 1);
    final PushSheetModel? sheet = rig.model.pushSheet;
    expect(sheet, isNotNull);
    expect(find.byType(PushSheet), findsOneWidget);
    expect(rig.shell.calm.held, isFalse, reason: 'not modal: the project window stays as it is');
    expect(find.byType(ZsSheet), findsNothing);

    await tester.tap(_id('sync-push'));
    await tester.pump();
    expect(rig.windows.pushes, 2, reason: 'the second Push asks for the window again, which brings it forward');
    expect(rig.model.pushSheet, same(sheet), reason: 'the sheet is not rebuilt');
    rig.dispose();
  });

  testWidgets('a reload keeps the chosen remotes; one that is gone leaves them, also when jj refused a read between', (
    tester,
  ) async {
    final _Rig rig = await open(tester, configure: (sync) => sync.names = <String>['origin', 'upstream']);
    Future<void> reload() async {
      await rig.model.reloadRemotes();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.tap(_id('push-remote-upstream'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await reload();
    expect(_command(tester), 'jj git push --remote origin --remote upstream');

    // upstream is removed while `git.push` has a wrong type.
    rig.sync
      ..names = <String>['origin']
      ..pushRemotesError = _broken;
    await reload();
    rig.sync.pushRemotesError = null;
    await reload();
    expect(_id('push-remote-upstream'), findsNothing);
    expect(_command(tester), 'jj git push');
    rig.dispose();
  });

  group('`git.push` changes from origin to upstream while the window is open', () {
    const docsAhead = PushRefusal(
      kind: PushRefusalKind.remoteUntracked,
      message: 'Non-tracking remote bookmark docs@origin exists',
    );

    /// The window over origin, the default, and upstream. A push without `--remote` goes to the default remotes, as jj's
    /// does; `docs` is behind an untracked remote `docs`, which offers the fix-it "Bring it in".
    Future<_Rig> openTwo(WidgetTester tester) => open(
      tester,
      configure: (sync) => sync
        ..names = <String>['origin', 'upstream']
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          for (final String remote in request.remotes ?? sync.pushRemoteNames)
            remote: <PushRef>[
              pushRef('main', status: request.dryRun ? PushRefStatus.notReached : PushRefStatus.pushed),
              if (request.dryRun)
                pushRef(
                  'docs',
                  actionKind: null,
                  path: PushPath.skip,
                  untracked: PushUntracked.remoteAhead,
                  refusal: docsAhead,
                  explicitRefusal: docsAhead,
                ),
            ],
        }),
    );

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// The remotes whose chip is on, then the footer's command.
    List<String?> shown(WidgetTester tester) => <String?>[
      for (final remote in <String>['origin', 'upstream'])
        if (tester.widget<ZsChip>(find.ancestor(of: _id('push-remote-$remote'), matching: find.byType(ZsChip))).on)
          remote,
      _command(tester),
    ];

    /// Writes the new default as Settings does; the project window's last read of the remotes answers only once
    /// [busy] made the Push window busy.
    Future<void> writeWhile(WidgetTester tester, _Rig rig, AsyncCallback busy) async {
      final Completer<void> names = rig.sync.namesGate = Completer<void>();
      rig.sync.pushRemoteNames = <String>['upstream'];
      unawaited(rig.model.reloadRemotes());
      await tester.pump();
      await busy();
      await tester.pump();
      expect(rig.model.pushSheet!.ready, isFalse);
      rig.sync.namesGate = null;
      names.complete();
      await tester.pump();
    }

    testWidgets('during a re-plan: the window shows upstream, where its command pushes', (tester) async {
      final _Rig rig = await openTwo(tester);
      final Completer<void> dryRuns = rig.sync.dryRunGate = Completer<void>();
      await writeWhile(tester, rig, () async => unawaited(rig.model.pushSheet!.replan()));
      rig.sync.dryRunGate = null;
      dryRuns.complete();
      await settle(tester);
      expect(shown(tester), <String>['upstream', 'jj git push']);
      rig.dispose();
    });

    for (final fails in <bool>[false, true]) {
      testWidgets('during a fix-it that ${fails ? 'fails' : 'lands'}: the window shows upstream', (tester) async {
        final _Rig rig = await openTwo(tester);
        final Completer<void> track = rig.sync.trackGate = Completer<void>();
        rig.sync.trackError = fails ? _broken : null;
        await writeWhile(tester, rig, () => tester.tap(_id('push-bring-bookmark-docs')));
        expect(rig.sync.log.last, 'track docs@origin');
        track.complete();
        await settle(tester);
        expect(shown(tester), <String>['upstream', 'jj git push']);
        expect(find.textContaining(_broken.context!), fails ? findsOneWidget : findsNothing);
        rig.dispose();
      });
    }

    for (final replanning in <bool>[false, true]) {
      testWidgets('Push is off while ${replanning ? 'a re-planning' : 'an idle'} window reads the remotes again', (
        tester,
      ) async {
        final _Rig rig = await openTwo(tester);
        await tester.tap(_id('push-remote-upstream'));
        await settle(tester);
        final Completer<void> dryRuns = rig.sync.dryRunGate = Completer<void>();
        if (replanning) {
          unawaited(rig.model.pushSheet!.replan());
        }
        final Completer<void> names = rig.sync.namesGate = Completer<void>();
        rig.sync.pushRemoteNames = <String>['upstream'];
        unawaited(rig.model.pushSheet!.reloadRemotes());
        rig.sync.dryRunGate = null;
        dryRuns.complete();
        await settle(tester);
        await tester.tap(_id('push-submit'));
        await settle(tester);
        expect(rig.sync.pushes, isEmpty);

        rig.sync.namesGate = null;
        names.complete();
        await settle(tester);
        expect(shown(tester), <String>['upstream', 'jj git push']);
        rig.dispose();
      });
    }

    testWidgets('during a push that jj refuses: the push goes where it showed, then the window shows upstream', (
      tester,
    ) async {
      final _Rig rig = await openTwo(tester);
      await tester.tap(_id('push-remote-upstream'));
      await settle(tester);
      final PushAnswer plans = rig.sync.pushAnswer;
      final Completer<void> push = rig.sync.pushGate = Completer<void>();
      rig.sync.pushAnswer = (request) => request.dryRun ? plans(request) : throw _broken;
      await writeWhile(tester, rig, () => tester.tap(_id('push-submit')));
      push.complete();
      await settle(tester);
      expect(rig.sync.pushes, <String>['jj git push --remote origin --remote upstream']);
      expect(shown(tester), <String>['upstream', 'jj git push']);
      expect(find.textContaining(_broken.context!), findsOneWidget, reason: "jj's refusal stays");

      await tester.tap(_id('push-submit'));
      await settle(tester);
      expect(rig.sync.log.last, 'jj git push', reason: 'the reload ran once: the next refused push plans nothing');
      rig.dispose();
    });

    testWidgets('outside the app: Push pushes nothing and shows upstream; the next Push pushes there', (tester) async {
      final _Rig rig = await openTwo(tester);
      rig.sync.pushRemoteNames = <String>['upstream'];
      expect(shown(tester), <String>['origin', 'jj git push']);
      await tester.tap(_id('push-submit'));
      await settle(tester);
      expect(rig.sync.pushes, isEmpty);
      expect(shown(tester), <String>['upstream', 'jj git push']);

      await tester.tap(_id('push-submit'));
      await settle(tester);
      expect(rig.sync.pushes, <String>['jj git push']);
      expect(rig.model.pushSheet, isNull, reason: 'pushed: the window went');
      rig.dispose();
    });

    testWidgets('outside the app to a value jj refuses: Push pushes nothing and shows the refusal', (tester) async {
      final _Rig rig = await openTwo(tester);
      rig.sync.pushRemotesError = _broken;
      await tester.tap(_id('push-submit'));
      await settle(tester);
      expect(rig.sync.pushes, isEmpty);
      expect(find.textContaining(_broken.context!), findsOneWidget);
      rig.dispose();
    });

    testWidgets(
      'to a value jj refuses, while the window plans for a remote just chosen: it lists what Push sends there',
      (
        tester,
      ) async {
        final _Rig rig = await openTwo(tester);
        final PushAnswer plans = rig.sync.pushAnswer;
        // jj reads `git.push` only without `--remote`.
        rig.sync.pushAnswer = (request) => switch (request.remotes) {
          null => throw _broken,
          final List<String> remotes when remotes.contains('upstream') => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main')],
            'upstream': <PushRef>[pushRef('main'), pushRef('only-upstream')],
          }),
          _ => plans(request),
        };
        final Completer<void> dryRuns = rig.sync.dryRunGate = Completer<void>();
        await tester.tap(_id('push-remote-upstream'));
        await tester.pump();
        rig.sync.pushRemotesError = _broken;
        unawaited(rig.model.pushSheet!.reloadRemotes());
        rig.sync.dryRunGate = null;
        dryRuns.complete();
        await settle(tester);
        expect(shown(tester), <String>['origin', 'upstream', 'jj git push --remote origin --remote upstream']);
        expect(_id('push-row-bookmark-only-upstream'), findsOneWidget);
        expect(_id('push-plan-error'), findsOneWidget, reason: "jj's refusal of `git.push` stays");
        rig.dispose();
      },
    );

    testWidgets('to a value jj refuses, while a fix-it lands: the window plans again after the fix-it', (tester) async {
      final _Rig rig = await openTwo(tester);
      await tester.tap(_id('push-remote-upstream'));
      await settle(tester);
      final PushAnswer plans = rig.sync.pushAnswer;
      rig.sync.pushAnswer = (request) => rig.sync.log.contains('track docs@origin')
          ? pushResult(<String, List<PushRef>>{
              for (final String remote in request.remotes!) remote: <PushRef>[pushRef('main')],
            })
          : plans(request);
      final Completer<void> track = rig.sync.trackGate = Completer<void>();
      await tester.tap(_id('push-bring-bookmark-docs'));
      await tester.pump();
      rig.sync.pushRemotesError = _broken;
      unawaited(rig.model.pushSheet!.reloadRemotes());
      track.complete();
      await settle(tester);
      expect(_id('push-plan-error'), findsOneWidget);
      expect(_id('push-bring-bookmark-docs'), findsNothing, reason: 'docs is tracked now');
      rig.dispose();
    });

    // The worker answers the reads after the fix-it, so a reload asked for while one runs comes right after its failure.
    for (final refused in <bool>[false, true]) {
      testWidgets("a reload right after a fix-it failed keeps the fix-it's text (the reload refused: $refused)", (
        tester,
      ) async {
        final _Rig rig = await openTwo(tester);
        rig.sync.trackError = const ZanshinFfiException('jj.invalid_input', 'No such remote bookmark');
        await tester.tap(_id('push-bring-bookmark-docs'));
        await settle(tester);
        rig.sync.pushRemotesError = refused ? _broken : null;
        await rig.model.reloadRemotes();
        await settle(tester);
        expect(_id('push-row-bookmark-docs-fix-error'), findsOneWidget);
        rig.dispose();
      });
    }
  });

  testWidgets('many long remote names stay inside the header', (tester) async {
    const names = <String>[
      'origin-with-a-very-long-name',
      'upstream-mirror-in-another-region',
      'fork-of-a-colleague-far-away',
      'backup-server-in-the-basement',
    ];
    final _Rig rig = await open(tester, configure: (sync) => sync.names = names);
    expect(tester.takeException(), isNull);
    for (final remote in names) {
      expect(_id('push-remote-$remote'), findsOneWidget);
    }
    rig.dispose();
  });

  testWidgets('the opener handed another project\'s sync follows it: its first Push opens the window', (tester) async {
    final rig = _Rig(configure: (sync) => sync.pushAnswer = _bare);
    final other = SyncModel(
      sync: rig.sync,
      graph: rig.graph,
      toasts: rig.toasts,
      pollSetting: () => RemotePollSetting.off,
    );
    addTearDown(other.dispose);
    Future<void> opener(SyncModel sync) => tester.pumpWidget(
      shellHost(
        AppWindowActionsScope(
          actions: rig.windows,
          child: PushSheetHost(sync: sync, child: const SizedBox.expand()),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
    }

    await opener(rig.model);
    await settle();
    rig.model.openPush();
    await settle();
    expect((rig.model.pushRequests, rig.windows.pushes), (1, 1));

    await opener(other);
    await settle();
    expect(rig.windows.pushes, 1, reason: 'switching syncs is not a request');
    other.openPush();
    await settle();
    expect((other.pushRequests, rig.windows.pushes), (1, 2));
    rig.dispose();
  });

  group('Stop (the running push)', () {
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// The sheet pushing to origin and upstream, held while git runs for the remote after [done] finished ones.
    Future<_Rig> pushing(WidgetTester tester, {int done = 0}) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..pushRemotesDone = done,
      );
      await tester.tap(_id('push-remote-upstream'));
      await settle(tester);
      rig.sync.pushGate = Completer<void>();
      await tester.tap(_id('push-submit'));
      await tester.pump();
      expect(rig.model.pushSheet?.phase, PushSheetPhase.pushing);
      return rig;
    }

    for (final (String how, Future<void> Function(WidgetTester) press)
        in <(String, Future<void> Function(WidgetTester))>[
          ('a click on Stop', (tester) => tester.tap(_id('push-cancel'))),
          ('Esc', (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
          (
            'Space on Stop',
            (tester) async {
              tester
                  .widget<FocusableActionDetector>(
                    find.descendant(of: _id('push-cancel'), matching: find.byType(FocusableActionDetector)),
                  )
                  .focusNode!
                  .requestFocus();
              await tester.pump();
              await tester.sendKeyEvent(LogicalKeyboardKey.space);
            },
          ),
          ('VoiceOver', (tester) async => tester.semantics.tap(find.semantics.byLabel('Stop the push'))),
        ]) {
      testWidgets('$how stops the push: the sheet stays, plans again and names only the remotes it reached', (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        final _Rig rig = await pushing(tester);
        expect(find.descendant(of: _id('push-cancel'), matching: find.text('Stop')), findsOneWidget);
        expect(tester.getSemantics(_id('push-cancel')), isSemantics(label: 'Stop the push', isEnabled: true));

        final int before = rig.sync.log.length;
        await press(tester);
        await settle(tester);
        expect(rig.sync.log[before], 'cancel jj git push --remote origin --remote upstream');
        expect(rig.sync.log.skip(before + 1), contains(endsWith('--dry-run')), reason: 'the sheet plans again');
        expect((rig.model.pushSheet?.phase, rig.model.pushSheet?.closing), (PushSheetPhase.ready, false));
        expect(rig.toasts.current, isNull, reason: 'the note says it; no result toast');
        expect(
          find.descendant(
            of: _id('push-stopped-note'),
            matching: find.textContaining(
              'Push stopped. origin may already have taken some refs; jj recorded none of them. A Fetch shows what '
              'origin has.',
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
        expect(tester.getSemantics(_id('push-cancel')), isSemantics(label: 'Cancel'));

        rig.sync.pushGate = null;
        await tester.tap(_id('push-submit'));
        await settle(tester);
        expect(rig.sync.pushes, hasLength(2), reason: 'Push works again');
        rig.dispose();
        semantics.dispose();
      });
    }

    testWidgets('a push that waits behind a dry run: nothing was sent, and the note has no Fetch', (tester) async {
      final _Rig rig = await open(tester);
      final Completer<void> dryRun = rig.sync.dryRunGate = Completer<void>();
      await tester.tap(_id('push-mode-tracked'));
      await tester.pump();
      rig.sync.pushGate = Completer<void>();
      await tester.tap(_id('push-submit'));
      await tester.pump();
      await tester.tap(_id('push-cancel'));
      await tester.pump();
      rig.sync.dryRunGate = null;
      dryRun.complete();
      await settle(tester);
      expect(rig.model.pushSheet?.phase, PushSheetPhase.ready);
      expect(
        find.descendant(
          of: _id('push-stopped-note'),
          matching: find.textContaining('Push stopped. Nothing was sent.', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(_id('push-stopped-fetch'), findsNothing);
      rig.dispose();
    });

    testWidgets("the note's Fetch fetches from the remotes the push reached, then the sheet plans again", (
      tester,
    ) async {
      final _Rig rig = await pushing(tester, done: 1);
      await tester.tap(_id('push-cancel'));
      await settle(tester);
      expect(
        find.textContaining(
          'Push stopped. origin and upstream may already have taken some refs; jj recorded none of them. A Fetch shows '
          'what origin and upstream have.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      final ZsTooltip tip = tester.widget<ZsTooltip>(
        find.ancestor(of: _id('push-stopped-fetch'), matching: find.byType(ZsTooltip)).first,
      );
      expect(
        (tip.message, tip.cmd),
        (
          'Downloads new commits and bookmarks from origin and upstream; your own changes stay as they are.',
          'jj git fetch --remote origin --remote upstream',
        ),
      );

      final int before = rig.sync.log.length;
      final Completer<void> fetch = rig.sync.fetchGate = Completer<void>();
      await tester.tap(_id('push-stopped-fetch'));
      await tester.pump();
      expect(
        tester
            .widget<ZsChip>(find.ancestor(of: _id('push-stopped-fetch'), matching: find.byType(ZsChip)).first)
            .onChanged,
        isNull,
        reason: 'off while it fetches',
      );
      fetch.complete();
      await settle(tester);
      expect(rig.sync.log[before], 'fetch origin upstream');
      expect(rig.sync.log.skip(before + 1), contains(endsWith('--dry-run')), reason: 'the sheet plans again');
      rig.dispose();
    });
  });

  testWidgets('a click in the project window while pushing does nothing; the push closes the sheet', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final _Rig rig = await open(tester);
    final Finder sheet = _id('push-sheet');
    expect(sheet, findsOneWidget);
    expect(rig.sync.pushes, isEmpty, reason: 'nothing pushes before the sheet\'s Push');
    expect(find.text('jj git push'), findsOneWidget);

    rig.sync
      ..pushGate = Completer<void>()
      ..pushAnswer = (request) => request.dryRun
          ? _bare(request)
          : pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
            }, recorded: true);
    await tester.tap(_id('push-submit'));
    await tester.pump();
    await tester.tapAt(const Offset(20, 880));
    await tester.pump();
    expect(rig.model.pushSheet?.closing, isFalse);
    expect(sheet, findsOneWidget);

    rig.sync.pushGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sheet, findsNothing);
    expect(rig.model.pushSheet, isNull, reason: 'the window told the sync');
    expect(rig.toasts.current, isNotNull, reason: 'the result toast');
    rig.dispose();
    semantics.dispose();
  });

  for (final how in <String>['Cancel', 'Esc']) {
    testWidgets('$how closes it; a click in the project window before does nothing', (tester) async {
      final _Rig rig = await open(tester);
      await tester.tapAt(const Offset(20, 880));
      await tester.pump(const Duration(seconds: 1));
      final Finder sheet = find.byType(PushSheet);
      expect(sheet, findsOneWidget);
      if (how == 'Cancel') {
        await tester.tap(find.text('Cancel'));
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(sheet, findsNothing);
      expect(rig.model.pushSheet, isNull);
      rig.dispose();
    });
  }

  testWidgets('the chip of a remote named c++ shows the flag that the command holds once it is chosen', (tester) async {
    final _Rig rig = await open(tester, configure: (sync) => sync.names = <String>['c++', 'origin']);
    final ZsTooltip tip = tester.widget<ZsTooltip>(
      find.ancestor(of: _id('push-remote-c++'), matching: find.byType(ZsTooltip)).first,
    );
    expect(tip.cmd, '''--remote '"c++"\'''');
    await tester.tap(_id('push-remote-c++'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_command(tester), '''jj git push --remote '"c++"' --remote origin''');
    rig.dispose();
  });

  testWidgets('a partial push with nothing exported shows no Undo sentence and names the remote that stopped it', (
    tester,
  ) async {
    final _Rig rig = await open(tester, configure: (sync) => sync.names = <String>['origin', 'upstream']);
    (String, String?) chipTip(String remote) {
      final ZsTooltip tip = tester.widget<ZsTooltip>(
        find.ancestor(of: _id('push-remote-$remote'), matching: find.byType(ZsTooltip)).first,
      );
      return (tip.message, tip.cmd);
    }

    expect(chipTip('origin'), ('Pushes to origin, a default remote.', null));
    expect(chipTip('upstream'), ('Pushes to upstream too.', '--remote upstream'));
    await tester.tap(_id('push-remote-upstream'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    rig.sync.pushAnswer = (request) => request.dryRun
        ? _bare(request)
        : pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
              'upstream': <PushRef>[pushRef('main', actionKind: PushActionKind.add)],
            },
            failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Failed to push to upstream'),
            errors: <String, String>{'upstream': 'Could not resolve host'},
            finished: <String>{'origin'},
          );
    await tester.tap(_id('push-submit'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final String note = tester
        .widget<Text>(
          find.descendant(of: _id('push-done-note'), matching: find.byType(Text)),
        )
        .data!;
    expect(note, contains('The push stopped at upstream. origin already got their refs.'));
    expect(note, contains('Nothing was recorded.'));
    expect(note, isNot(contains('Undo')));
    expect(find.text('Done'), findsOneWidget);
    expect(
      <String>[
        for (final RichText(:InlineSpan text) in tester.widgetList<RichText>(
          find.descendant(of: _id('push-result-bookmark-main'), matching: find.byType(RichText)),
        ))
          _spaced(text.toPlainText()),
      ],
      <String>[
        'main',
        'origin',
        'move forward from kkkkkkkk aaaaaaaaaaaa to llllllll bbbbbbbbbbbb',
        'pushed',
        'upstream',
        'new, at llllllll bbbbbbbbbbbb',
        'not pushed',
      ],
      reason: 'each line starts with its remote, so it tells which one took the ref',
    );
    rig.dispose();
  });

  testWidgets('a recorded partial push says Undo works', (tester) async {
    final _Rig rig = await open(tester);
    rig.sync.pushAnswer = (request) => request.dryRun
        ? _bare(request)
        : pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[
                pushRef('main', status: PushRefStatus.leaseRejected, statusReason: 'stale info'),
              ],
            },
            recorded: true,
            failure: const PushFailure(
              kind: PushFailureKind.someRefsFailed,
              message: 'Failed to push some bookmarks',
              hint:
                  'Try fetching from the remote, then make the bookmark point to where you want it to be, and '
                  'push again.',
            ),
          );
    await tester.tap(_id('push-submit'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final String note = tester
        .widget<Text>(
          find.descendant(of: _id('push-done-note'), matching: find.byType(Text)),
        )
        .data!;
    expect(note, contains('The push is recorded, so Undo works as usual.'));
    expect(find.text('moved on origin'), findsOneWidget);
    expect(
      tester.widget<ZsCheckbox>(find.byType(ZsCheckbox).first).value,
      isTrue,
      reason: 'a sent row stays ticked in the done state (DS PushDialog.jsx:158)',
    );
    // Done is the default after the push: ↩ runs it.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(rig.model.pushSheet, isNull);
    rig.dispose();
  });

  group("jj's hints on a refusal", () {
    const hinted = ZanshinFfiException.withReport(
      'jj.invalid_input',
      'Invalid revset',
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Did you mean `main`?', 'second hint'],
    );
    String note(WidgetTester tester, String identifier) =>
        tester.widget<Text>(find.descendant(of: _id(identifier), matching: find.byType(Text))).data!;

    testWidgets('a refused plan shows the context, then each hint on its own line', (tester) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = (_) => throw hinted);
      expect(note(tester, 'push-plan-error'), 'Invalid revset\nDid you mean `main`?\nsecond hint');
      rig.dispose();
    });

    testWidgets('a refused plan without hints shows the context only', (tester) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (_) => throw const ZanshinFfiException('jj.network_error', 'x'),
      );
      expect(note(tester, 'push-plan-error'), 'x');
      rig.dispose();
    });

    testWidgets('a refused push shows the context, then each hint', (tester) async {
      final _Rig rig = await open(tester);
      rig.sync.pushAnswer = (request) => request.dryRun ? _bare(request) : throw hinted;
      await tester.tap(_id('push-submit'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(note(tester, 'push-error'), 'Invalid revset\nDid you mean `main`?\nsecond hint');
      rig.dispose();
    });

    testWidgets(
      "a refused plan with a diagram of jj's: the live region says the reason and the hints in words, and the "
      'marker stands under the part it marks',
      (tester) async {
        final _Rig rig = await open(
          tester,
          configure: (sync) => sync.pushAnswer = (_) => throw ZanshinFfiException.withReport(
            'jj.revset_parse_error',
            wideJjError,
            precondition: null,
            warnings: const <ZanshinWarning>[],
            hints: const <String>['Did you mean `none`?'],
          ),
        );
        final Finder note = _id('push-plan-error');
        expect(
          tester.getSemantics(note),
          isSemantics(isLiveRegion: true, label: '$wideJjErrorSpoken Did you mean `none`?'),
        );
        expect(spokenIn(tester, note), <String>['$wideJjErrorSpoken Did you mean `none`?', 'Diagram']);
        expectWideJjError(tester, note);
        rig.dispose();
      },
    );

    testWidgets("a refused change with a diagram of jj's: the row draws it, the checkbox says why in words", (
      tester,
    ) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) =>
            sync.pushAnswer = (request) =>
                request.changes.isEmpty ? _bare(request) : throw ZanshinFfiException('jj.config_error', wideJjError),
      );
      expect(tester.getSemantics(_id('push-change-check')), isSemantics(hint: wideJjErrorSpoken));
      expect(
        tester
            .widgetList<ZsTooltip>(find.descendant(of: _id('push-change'), matching: find.byType(ZsTooltip)))
            .map((tip) => tip.message),
        contains(wideJjErrorSpoken),
      );
      expect(spokenIn(tester, _id('push-change')), contains(contains(wideJjErrorSpoken)));
      expectWideJjError(tester, _id('push-change'));
      rig.dispose();
    });

    testWidgets("a failed check with a diagram of jj's: the footer draws it", (tester) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) {
          var plans = 0;
          // The four bulk plans and the change's pass, the check of the command does not.
          sync.pushAnswer = (request) =>
              ++plans > 5 ? throw ZanshinFfiException('jj.revset_parse_error', wideJjError) : _bare(request);
        },
      );
      expect(rig.model.pushSheet?.checkError, wideJjError);
      expectWideJjError(tester, _id('push-sheet'));
      expect(spokenIn(tester, _id('push-sheet')), contains(contains(wideJjErrorSpoken)));
      rig.dispose();
    });

    testWidgets("a typed bookmark name: the footer draws a diagram of jj's, the field shows any other error", (
      tester,
    ) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = _bare);
      await tester.tap(_id('push-change-check'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final Finder name = find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText));
      Future<String?> type(String text, String error) async {
        rig.sync.pushAnswer = (_) => throw ZanshinFfiException('jj.config_error', error);
        await tester.enterText(name, text);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(rig.model.pushSheet?.checkError, error);
        return tester.widget<ZsTextField>(find.ancestor(of: name, matching: find.byType(ZsTextField))).error;
      }

      expect(await type('mine', 'not a name'), 'not a name');
      expect(find.text('not a name'), findsOneWidget);

      expect(await type('mine2', wideJjError), isNull);
      expectWideJjError(tester, _id('push-sheet'));
      expect(spokenIn(tester, _id('push-sheet')), contains(contains(wideJjErrorSpoken)));
      rig.dispose();
    });

    testWidgets('a push that fails with an error that is not jj\'s leaves pushing and shows it', (tester) async {
      final _Rig rig = await open(tester);
      rig.sync.pushAnswer = (request) => request.dryRun ? _bare(request) : throw StateError('the worker is gone');
      final logged = <LogRecord>[];
      final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(logged.add);
      addTearDown(logs.cancel);
      await tester.tap(_id('push-submit'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(note(tester, 'push-error'), 'Bad state: the worker is gone');
      final LogRecord failed = logged.singleWhere((record) => record.message == 'the push failed: StateError');
      expect(failed.error, isNull, reason: 'the log names what failed, not its text');
      expect(failed.stackTrace, isNotNull, reason: 'a failure that is not jj\'s is a bug; its stack shows where');
      final ZsButton push = tester.widget<ZsButton>(
        find.ancestor(of: _id('push-submit'), matching: find.byType(ZsButton)).first,
      );
      expect(push.busy, isFalse, reason: 'the sheet is no longer pushing');
      final ZsButton cancel = tester.widget<ZsButton>(
        find.ancestor(of: _id('push-cancel'), matching: find.byType(ZsButton)).first,
      );
      expect(cancel.onPressed, isNotNull);
      rig.dispose();
    });
  });

  group('before the first dry runs answer', () {
    const command = 'jj git push --remote origin --remote upstream';

    /// Lets every answer that is due arrive and shows it; no time goes by.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump();
      }
    }

    Future<void> answer(WidgetTester tester, _Rig rig) async {
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await settle(tester);
    }

    /// The window in its first frames, its dry runs held out. jj lists the tag `v1` and the bookmarks `zeta` (a commit
    /// further than origin's), `docs` (new on upstream, equal on origin), `clash` (conflicted here), `gone` (deleted
    /// here) and `same` (equal); the dry runs name `main` too, and their rows come in another order.
    Future<_Rig> opening(
      WidgetTester tester, {
      List<String> remotes = const <String>['origin'],
      ValueChanged<FakeRemoteSync>? configure,
    }) async {
      useShellWindow(tester);
      final rig = _Rig(
        configure: (sync) {
          sync
            ..names = remotes
            ..pushRemoteNames = remotes
            ..dryRunGate = Completer<void>()
            ..bookmarkRows = <Bookmark>[
              localRow('zeta', 'znewznew', synced: false, commit: 'a' * 40),
              remoteRow(
                'zeta',
                'origin',
                'zoldzold',
                synced: false,
                commit: 'b' * 40,
                ahead: _none,
                behind: _one,
              ),
              remoteRow('zeta', 'upstream', 'znewznew', commit: 'a' * 40),
              localRow('docs', 'dnewdnew', synced: false, commit: 'c' * 40),
              remoteRow('docs', 'origin', 'dnewdnew', commit: 'c' * 40),
              localRow('clash', 'cnewcnew', synced: false, conflicted: true),
              remoteRow('clash', 'origin', 'coldcold', synced: false, commit: 'd' * 40),
              localRow('gone', null, synced: false),
              remoteRow('gone', 'origin', 'goldgold', synced: false, commit: 'e' * 40),
              localRow('same', 'snewsnew'),
              remoteRow('same', 'origin', 'snewsnew'),
              remoteRow('same', 'upstream', 'snewsnew'),
              localRow('main', 'mnewmnew'),
              remoteRow('main', 'origin', 'mnewmnew'),
              remoteRow('main', 'upstream', 'mnewmnew'),
            ]
            ..tagRows = <Tag>[localTag('v1', 'tnewtnew', commit: 'f' * 40)]
            ..pushAnswer = (request) => request.changes.isNotEmpty
                ? pushResult(<String, List<PushRef>>{})
                : pushResult(<String, List<PushRef>>{
                    for (final String remote in request.remotes ?? sync.pushRemoteNames)
                      remote: <PushRef>[
                        pushRef('v1', kind: PushRefKind.tag),
                        pushRef('main'),
                        // As jj: upstream has the commit already, so it is not named for it.
                        if (remote == 'origin')
                          pushRef(
                            'zeta',
                            before: 'b' * 40,
                            beforeChangeId: 'zoldzold',
                            after: 'a' * 40,
                            afterChangeId: 'znewznew',
                            changePrefixLen: 2,
                          ),
                      ],
                  });
          configure?.call(sync);
        },
      );
      await tester.pumpWidget(rig.host());
      await settle(tester);
      rig.model.openPush();
      await settle(tester);
      return rig;
    }

    /// The identifiers of the rows on screen, top to bottom.
    List<String> rows(WidgetTester tester) {
      final List<Element> found = find
          .byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                RegExp(r'^push-(early|row)-(bookmark|tag)-\w+$').hasMatch(widget.properties.identifier ?? ''),
          )
          .evaluate()
          .toList();
      double top(Element element) => (element.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
      found.sort((a, b) => top(a).compareTo(top(b)));
      return <String>[for (final Element element in found) (element.widget as Semantics).properties.identifier!];
    }

    /// Every text of the row [id], a line each.
    String textOf(WidgetTester tester, String id) => <String>[
      for (final RichText text in tester.widgetList<RichText>(
        find.descendant(of: _id(id), matching: find.byType(RichText)),
      ))
        _spaced(text.text.toPlainText()),
    ].join('\n');

    const early = <String>[
      'push-early-bookmark-zeta',
      'push-early-bookmark-docs',
      'push-early-bookmark-clash',
      'push-early-bookmark-gone',
      'push-early-tag-v1',
    ];

    List<Rect> places(WidgetTester tester) => <Rect>[for (final String id in early) tester.getRect(_id(id))];

    /// Where "from" stands in the row [id].
    double from(WidgetTester tester, String id) {
      final RenderParagraph text = tester
          .renderObjectList<RenderParagraph>(find.descendant(of: _id(id), matching: find.byType(RichText)))
          .firstWhere((paragraph) => _spaced(paragraph.text.toPlainText()).contains('from '));
      final int at = _spaced(text.text.toPlainText()).indexOf('from ');
      return text.localToGlobal(text.getOffsetForCaret(TextPosition(offset: at), Rect.zero)).dx;
    }

    /// What the checkbox of each row shows, by the row's name; null where its place is still open.
    Map<String, bool?> ticks(WidgetTester tester) => <String, bool?>{
      for (final String id in rows(tester))
        id.split('-').last: tester
            .widgetList<ZsCheckbox>(find.descendant(of: _id(id), matching: find.byType(ZsCheckbox)))
            .firstOrNull
            ?.value,
    };

    /// The remote and mode chips that take a click.
    List<String> openChips(WidgetTester tester) => <String>[
      for (final ZsChip chip in tester.widgetList<ZsChip>(find.byType(ZsChip)))
        if (chip.identifier case final String id
            when chip.onChanged != null && id.contains(RegExp('push-(remote|mode)-')))
          id,
    ];

    /// Origin has the tag `v1` on another commit, so the lists do not tell where it moves there.
    FakeRemoteSync movedTag(FakeRemoteSync sync) =>
        sync..tagRows = <Tag>[...sync.tagRows, remoteTag('v1', 'origin', 'toldtold', commit: 'd' * 40)];

    /// The modes name different refs: the bare push sends `zeta` and skips the tag for its commit check, All sends `docs`
    /// too, and the others send `zeta` at most.
    GitPushResult byMode(PushRequest request) => pushResult(<String, List<PushRef>>{
      for (final String remote in request.remotes ?? const <String>['origin', 'upstream'])
        remote: <PushRef>[
          if (request.mode != PushMode.deleted && request.changes.isEmpty) pushRef('zeta'),
          if (request.mode == PushMode.all) pushRef('docs'),
          if (request.mode == PushMode.bare)
            pushRef(
              'v1',
              kind: PushRefKind.tag,
              path: PushPath.skip,
              rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription]),
            ),
        ],
    });

    testWidgets(
      "the window lists what differs by name, with what the push does and jj's ids per remote; then exactly the "
      "dry runs' rows, in the order of jj's lists",
      (tester) async {
        final _Rig rig = await opening(tester, remotes: <String>['origin', 'upstream']);
        expect(rows(tester), early);
        expect(
          textOf(tester, early[0]),
          'zeta\norigin\nmove forward from zoldzold ${'b' * 12} to znewznew ${'a' * 12}\nupstream\n',
        );
        expect(textOf(tester, early[1]), 'docs\norigin\n\nupstream\nnew, at dnewdnew ${'c' * 12}');
        expect(
          textOf(tester, early[2]),
          'clash\norigin\nfrom coldcold ${'d' * 12}\nupstream\n',
          reason: 'conflicted here: no push sends it, so it has no kind',
        );
        expect(textOf(tester, early[3]), 'gone\norigin\ndelete, was at goldgold ${'e' * 12}\nupstream\n');
        expect(
          textOf(tester, early[4]),
          'v1\nTAG\norigin\nnew, at tnewtnew ${'f' * 12}\nupstream\nnew, at tnewtnew ${'f' * 12}',
        );
        expect(find.text('BOOKMARKS AND TAGS'), findsOneWidget);
        expect(find.text('Checking…'), findsOneWidget, reason: 'it stays in the footer');

        await answer(tester, rig);
        expect(rows(tester), <String>['push-row-bookmark-zeta', 'push-row-bookmark-main', 'push-row-tag-v1']);
        rig.dispose();
      },
    );

    testWidgets(
      'an early row claims no more than the lists tell: no checkbox, refusal or skip; VoiceOver reads its name '
      'and its lines',
      (tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        final _Rig rig = await opening(tester, remotes: <String>['origin', 'upstream']);
        await tester.pump(const Duration(seconds: 1));
        for (final id in early) {
          expect(
            find.descendant(of: _id(id), matching: find.byType(ZsCheckbox)),
            findsNothing,
            reason: id,
          );
          expect(textOf(tester, id), isNot(matches('conflict|refus|skip|sent')), reason: id);
          final SemanticsNode node = tester.getSemantics(_id(id));
          expect(node, isSemantics(hasCheckedState: false, hasEnabledState: false, hasTapAction: false), reason: id);
          expect(
            _spaced(node.label).split('\n').where((line) => line.isNotEmpty),
            textOf(tester, id).split('\n').where((line) => line.isNotEmpty),
          );
          expect(node.childrenCount, 0, reason: 'nothing else to land on');
        }
        rig.dispose();
        semantics.dispose();
      },
    );

    testWidgets("for 300 ms the checkboxes' places are empty, then they show the Skeleton; no row moves, also once the "
        'dry runs answered', (tester) async {
      await loadAppFonts(tester);
      final _Rig rig = await opening(tester, remotes: <String>['origin', 'upstream']);
      final List<Rect> before = places(tester);
      final double fromBefore = from(tester, early.first);
      final Rect name = tester.getRect(find.text('zeta'));
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.byType(ZsSkeleton), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      for (final id in early) {
        // Only the checkbox: the lists tell the kind of every line here, and a conflicted ref has none.
        final Finder skeleton = find.descendant(of: _id(id), matching: find.byType(ZsSkeleton));
        expect(tester.getSize(skeleton), const Size(15, 15), reason: id);
        expect(skeleton, paints..rrect(), reason: 'it waits no longer itself');
      }
      expect(places(tester), before);

      await answer(tester, rig);
      expect(find.byType(ZsSkeleton), findsNothing);
      expect(tester.getRect(_id('push-row-bookmark-zeta')).size, before.first.size);
      expect(tester.getRect(find.text('zeta')), name);
      expect(from(tester, 'push-row-bookmark-zeta'), moreOrLessEquals(fromBefore, epsilon: .5));
      rig.dispose();
    });

    group('every kind of move from `qpvuntsm` to `ksxypqwm`', () {
      const from = 'qpvuntsm aaaaaaaaaaaa';
      const to = 'ksxypqwm bbbbbbbbbbbb';

      /// Origin has `gone` (deleted here) and the moved `fore`, `back` and `side`; `loose`, which is untracked, and the
      /// tag `v2`, whose directions no list tells; `clash`, conflicted here, `theirs`, conflicted there, and `even`,
      /// untracked on the same commit. `fresh` and the tag `v1` are new. Upstream has nothing. The dry runs confirm all
      /// but the last three bookmarks, which jj leaves where they are.
      void everyMove(FakeRemoteSync sync) {
        final String a = 'a' * 40;
        final String b = 'b' * 40;
        PushRef answered(String remote, String name, PushRefKind kind, PushActionKind? action) {
          final PushRefusal? refusal = switch (name) {
            'clash' => const PushRefusal(
              kind: PushRefusalKind.localConflicted,
              message: 'Bookmark clash is conflicted',
            ),
            'theirs' when remote == 'origin' => const PushRefusal(
              kind: PushRefusalKind.remoteConflicted,
              message: 'Bookmark theirs@origin is conflicted',
            ),
            'even' when remote == 'origin' => const PushRefusal(
              kind: PushRefusalKind.remoteUntracked,
              message: 'Non-tracking remote bookmark even@origin exists',
            ),
            _ => null,
          };
          return pushRef(
            name,
            kind: kind,
            path: refusal == null ? PushPath.push : PushPath.skip,
            actionKind: remote == 'origin' || refusal != null ? action : PushActionKind.add,
            refusal: refusal,
            explicitRefusal: refusal,
            untracked: refusal?.kind == PushRefusalKind.remoteUntracked ? PushUntracked.equal : null,
            beforeChangeId: 'qpvuntsm',
            afterChangeId: 'ksxypqwm',
            changePrefixLen: kind == PushRefKind.tag ? 0 : 2,
          );
        }

        Bookmark local(String name, {bool conflicted = false}) =>
            localRow(name, 'ksxypqwm', synced: false, conflicted: conflicted, commit: b);
        Bookmark moved(String name, {RefDistance? ahead, RefDistance? behind}) => remoteRow(
          name,
          'origin',
          'qpvuntsm',
          tracked: ahead != null,
          synced: false,
          commit: a,
          ahead: ahead,
          behind: behind,
        );
        sync
          ..bookmarkRows = <Bookmark>[
            local('fresh'),
            localRow('gone', null, synced: false),
            remoteRow('gone', 'origin', 'qpvuntsm', synced: false, commit: a),
            local('fore'),
            moved('fore', ahead: _none, behind: _one),
            local('back'),
            moved('back', ahead: _one, behind: _none),
            local('side'),
            moved('side', ahead: _one, behind: _one),
            local('loose'),
            moved('loose'),
            local('clash', conflicted: true),
            remoteRow('clash', 'origin', 'qpvuntsm', synced: false, commit: a),
            local('theirs'),
            remoteRow('theirs', 'origin', 'qpvuntsm', synced: false, conflicted: true, commit: a),
            local('even'),
            remoteRow('even', 'origin', 'ksxypqwm', tracked: false, synced: false, commit: b),
          ]
          ..tagRows = <Tag>[
            localTag('v1', 'ksxypqwm', commit: b),
            localTag('v2', 'ksxypqwm', commit: b),
            remoteTag('v2', 'origin', 'qpvuntsm', commit: a),
          ]
          ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            for (final String remote in request.remotes ?? sync.pushRemoteNames)
              remote: <PushRef>[
                for (final (String name, PushRefKind kind, PushActionKind? action)
                    in const <(String, PushRefKind, PushActionKind?)>[
                      ('fresh', PushRefKind.bookmark, PushActionKind.add),
                      ('gone', PushRefKind.bookmark, PushActionKind.delete),
                      ('fore', PushRefKind.bookmark, PushActionKind.forward),
                      ('back', PushRefKind.bookmark, PushActionKind.backward),
                      ('side', PushRefKind.bookmark, PushActionKind.sideways),
                      ('loose', PushRefKind.bookmark, PushActionKind.forward),
                      ('clash', PushRefKind.bookmark, null),
                      ('theirs', PushRefKind.bookmark, null),
                      ('even', PushRefKind.bookmark, null),
                      ('v1', PushRefKind.tag, PushActionKind.add),
                      ('v2', PushRefKind.tag, PushActionKind.forward),
                    ])
                  if (request.changes.isEmpty && (remote == 'origin' || name != 'gone'))
                    answered(remote, name, kind, action),
              ],
          });
      }

      const confirmed = <String>[
        'bookmark-fresh',
        'bookmark-gone',
        'bookmark-fore',
        'bookmark-back',
        'bookmark-side',
        'bookmark-loose',
        'tag-v1',
        'tag-v2',
      ];

      /// The line of the row [id] on each remote that names a commit: its text, an open place as "…", its colour, and
      /// where each change id starts.
      List<({String text, Color? color, List<double> ids})> moves(
        WidgetTester tester,
        String id,
      ) => <({String text, Color? color, List<double> ids})>[
        for (final RenderParagraph line in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: _id(id), matching: find.byType(RichText)),
        ))
          if (_spaced(line.text.toPlainText()) case final String text when text.contains(RegExp('[ab]{12}')))
            (
              text: text.replaceAll(String.fromCharCode(PlaceholderSpan.placeholderCodeUnit), '…'),
              color: line.text.style?.color,
              ids: <double>[
                for (final Match id in RegExp('qpvuntsm|ksxypqwm').allMatches(text))
                  line.localToGlobal(line.getOffsetForCaret(TextPosition(offset: id.start), Rect.zero)).dx,
              ],
            ),
      ];

      for (final remotes in <List<String>>[
        <String>['origin'],
        <String>['origin', 'upstream'],
      ]) {
        testWidgets(
          "the first frame has what the lists tell, in the kind's colour; the dry runs confirm it, no id moves "
          'sideways and no confirmed row changes its height: ${remotes.join(' and ')}',
          (tester) async {
            await loadAppFonts(tester);
            final _Rig rig = await opening(tester, remotes: remotes, configure: everyMove);
            final ZsColors colors = ZsColors.of(tester.element(find.byType(PushSheet)));
            final bool several = remotes.length > 1;
            final fresh = several ? 'new, at $to' : 'new on origin, at $to';
            for (final (String id, String text, Color color) in <(String, String, Color)>[
              ('bookmark-fresh', fresh, colors.add),
              ('bookmark-gone', several ? 'delete, was at $from' : 'delete on origin, was at $from', colors.warn),
              ('bookmark-fore', 'move forward from $from to $to', colors.textMuted),
              ('bookmark-back', 'move backward from $from to $to', colors.warn),
              ('bookmark-side', 'move sideways from $from to $to', colors.warn),
              ('bookmark-loose', 'move … from $from to $to', colors.textMuted),
              ('bookmark-clash', 'from $from', colors.textMuted),
              ('bookmark-theirs', 'to $to', colors.textMuted),
              ('bookmark-even', 'from $to to $to', colors.textMuted),
              ('tag-v1', fresh, colors.add),
              ('tag-v2', 'move … from $from to $to', colors.textMuted),
            ]) {
              final List<({Color? color, List<double> ids, String text})> lines = moves(tester, 'push-early-$id');
              expect((lines.first.text, lines.first.color), (text, color), reason: id);
              if (several && id != 'bookmark-gone' && id != 'bookmark-clash') {
                expect((lines.last.text, lines.last.color), (fresh, colors.add), reason: '$id is new on upstream');
              }
            }
            expect(
              paintedMarks(tester, of: _id('push-early-bookmark-gone')),
              contains(predicate<String>((text) => _spaced(text).endsWith('was at *qp*vuntsm aaaaaaaaaaaa'))),
            );

            final before = <String, List<({Color? color, List<double> ids, String text})>>{
              for (final id in confirmed) id: moves(tester, 'push-early-$id'),
            };
            final heights = <String, double>{
              for (final id in confirmed) id: tester.getSize(_id('push-early-$id')).height,
            };
            await answer(tester, rig);
            for (final id in confirmed) {
              final List<({Color? color, List<double> ids, String text})> lines = moves(tester, 'push-row-$id');
              expect(lines, hasLength(before[id]!.length), reason: id);
              for (final (int i, ({Color? color, List<double> ids, String text}) line) in lines.indexed) {
                final ({Color? color, List<double> ids, String text}) was = before[id]![i];
                expect((line.text, line.color), (was.text.replaceAll('…', 'forward'), was.color), reason: id);
                expect(line.ids, <Matcher>[
                  for (final double left in was.ids) moreOrLessEquals(left, epsilon: .5),
                ], reason: id);
              }
              expect(tester.getSize(_id('push-row-$id')).height, heights[id], reason: id);
            }
            for (final id in <String>['bookmark-clash', 'bookmark-theirs', 'bookmark-even']) {
              expect(_id('push-row-$id'), findsOneWidget);
              expect(
                <String>[for (final line in moves(tester, 'push-row-$id')) line.text],
                <String>[if (several && id != 'bookmark-clash') fresh],
                reason: '$id: origin keeps what it has, so the early line goes',
              );
            }
            rig.dispose();
          },
        );
      }

      testWidgets('a direction that no list tells is a place as wide as "forward": empty for 300 ms, then a Skeleton; '
          'no other line has one', (tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await loadAppFonts(tester);
        final _Rig rig = await opening(tester, configure: everyMove);
        await tester.pump(const Duration(milliseconds: 299));
        expect(find.byType(ZsSkeleton), findsNothing);
        final heights = <String, double>{
          for (final id in confirmed) id: tester.getSize(_id('push-early-$id')).height,
        };
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump();

        final RenderParagraph fore = tester.renderObject<RenderParagraph>(
          find.descendant(of: _id('push-early-bookmark-fore'), matching: find.byType(RichText)).last,
        );
        final int at = fore.text.toPlainText().indexOf('forward');
        final Rect forward = fore
            .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 'forward'.length))
            .single
            .toRect()
            .shift(fore.localToGlobal(Offset.zero));
        for (final String id in rows(tester)) {
          final Finder skeletons = find.descendant(of: _id(id), matching: find.byType(ZsSkeleton));
          if (id != 'push-early-bookmark-loose' && id != 'push-early-tag-v2') {
            expect(tester.getSize(skeletons), const Size(15, 15), reason: '$id: only its checkbox');
            continue;
          }
          expect(skeletons, findsNWidgets(2), reason: '$id: its checkbox and its direction');
          final Rect place = tester.getRect(skeletons.last);
          expect(place.left, moreOrLessEquals(forward.left, epsilon: .5), reason: id);
          expect(place.right, moreOrLessEquals(forward.right, epsilon: .5), reason: id);
        }
        for (final id in confirmed) {
          expect(tester.getSize(_id('push-early-$id')).height, heights[id], reason: id);
        }
        expect(
          tester.getSemantics(_id('push-early-bookmark-loose')).label.split(RegExp(r'\s+')),
          'loose move from $from to $to'.split(' '),
        );
        rig.dispose();
        semantics.dispose();
      });

      testWidgets('a dry run that finds another move than the lists replaces the line', (tester) async {
        final _Rig rig = await opening(
          tester,
          configure: (sync) {
            everyMove(sync);
            sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[
                pushRef(
                  'fore',
                  actionKind: PushActionKind.sideways,
                  beforeChangeId: 'qpvuntsm',
                  afterChangeId: 'ksxypqwm',
                ),
              ],
            });
          },
        );
        final ZsColors colors = ZsColors.of(tester.element(find.byType(PushSheet)));
        expect(moves(tester, 'push-early-bookmark-fore').single.text, 'move forward from $from to $to');
        await answer(tester, rig);
        final ({Color? color, List<double> ids, String text}) line = moves(tester, 'push-row-bookmark-fore').single;
        expect((line.text, line.color), ('move sideways from $from to $to', colors.warn));
        rig.dispose();
      });
    });

    testWidgets('the line of a remote that has the ref already gets "not sent" with the dry runs; no row moves', (
      tester,
    ) async {
      await loadAppFonts(tester);
      final _Rig rig = await opening(
        tester,
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..bookmarkRows = <Bookmark>[
            for (final Bookmark row in sync.bookmarkRows)
              if (row.name == 'zeta' || row.name == 'docs') row,
          ]
          // As jj: a remote that has the ref already is not named for it, and one that does not have it gets a new one.
          ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[
              if (request.mode != PushMode.deleted && request.changes.isEmpty) pushRef('zeta'),
              if (request.mode == PushMode.all) pushRef('v1', kind: PushRefKind.tag, actionKind: PushActionKind.add),
            ],
            'upstream': <PushRef>[
              if (request.mode == PushMode.all) ...<PushRef>[
                pushRef('docs', actionKind: PushActionKind.add),
                pushRef('v1', kind: PushRefKind.tag, actionKind: PushActionKind.add),
              ],
            ],
          }),
      );
      await tester.tap(_id('push-remote-upstream'));
      await tester.pump();
      expect(rows(tester), <String>[early[0], early[1], early[4]]);
      List<Rect> rects() => <Rect>[for (final String id in rows(tester)) tester.getRect(_id(id))];
      final List<Rect> before = rects();

      await answer(tester, rig);
      expect(rows(tester), <String>['push-row-bookmark-zeta', 'push-row-bookmark-docs', 'push-row-tag-v1']);
      expect(textOf(tester, 'push-row-bookmark-zeta'), endsWith('upstream\n\nnot sent'));
      expect(textOf(tester, 'push-row-bookmark-docs'), startsWith('docs\norigin\n\nnot sent\nupstream\n'));
      expect(rects(), before);
      expect(tester.widget<Text>(find.text('not sent').first).style!.fontVariations, const <FontVariation>[
        FontVariation.weight(500),
      ]);
      rig.dispose();
    });

    testWidgets(
      "the mode's dry run ticks what it sends, every other row stays empty; the last one brings the rows, their "
      'refusals and the choice',
      (tester) async {
        await loadAppFonts(tester);
        final SemanticsHandle semantics = tester.ensureSemantics();
        final bare = Completer<void>();
        final change = Completer<void>();
        final _Rig rig = await opening(
          tester,
          remotes: <String>['origin', 'upstream'],
          configure: (sync) => movedTag(sync)
            ..pushAnswer = byMode
            ..dryRunGates['jj git push --dry-run'] = bare
            ..dryRunGates['jj git push --change @ --dry-run'] = change,
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(ZsSkeleton), findsNWidgets(6));

        /// Where the names and the first row's "from" start.
        List<double> texts() => <double>[
          for (final id in early) tester.getRect(find.text(id.split('-').last)).left,
          from(tester, early.first),
        ];
        final List<Rect> placesBefore = places(tester);
        final List<double> textsBefore = texts();

        Future<void> expectTicks() async {
          expect(ticks(tester), <String, bool?>{
            'zeta': true,
            'docs': false,
            'clash': false,
            'gone': false,
            'v1': false,
          });
          expect(find.byType(ZsSkeleton), findsOneWidget, reason: "the tag's direction stays open");
          for (final (int index, String id) in early.indexed) {
            expect(
              tester.getSemantics(_id('$id-check')),
              isSemantics(hasCheckedState: true, isChecked: index == 0, hasEnabledState: true, isEnabled: false),
              reason: id,
            );
            await tester.tap(_id('$id-check'));
          }
          await settle(tester);
          expect(_command(tester), 'jj git push');
          expect(places(tester), placesBefore);
          expect(texts(), textsBefore);
        }

        bare.complete();
        await settle(tester);
        await expectTicks();
        await answer(tester, rig);
        await expectTicks();

        change.complete();
        await settle(tester);
        expect(rows(tester), <String>['push-row-bookmark-zeta', 'push-row-bookmark-docs', 'push-row-tag-v1']);
        expect(textOf(tester, 'push-row-tag-v1'), contains('has no description'));
        expect(find.byType(ZsSkeleton), findsNothing);
        await tester.tap(_id('push-row-bookmark-docs-check'));
        await tester.pump();
        expect(_command(tester), 'jj git push --bookmark zeta --bookmark docs');
        rig.dispose();
        semantics.dispose();
      },
    );

    testWidgets(
      'another mode shows the Skeletons at once until its own dry run answers; back to the bare push its ticks '
      'are there',
      (tester) async {
        final _Rig rig = await opening(
          tester,
          remotes: <String>['origin', 'upstream'],
          configure: (sync) => movedTag(sync)
            ..pushAnswer = byMode
            ..dryRunGates['jj git push --dry-run'] = (Completer<void>()..complete())
            ..dryRunGates['jj git push --deleted --dry-run'] = Completer<void>(),
        );
        const bare = <String, bool?>{'zeta': true, 'docs': false, 'clash': false, 'gone': false, 'v1': false};
        await tester.pump(const Duration(milliseconds: 300));
        expect(ticks(tester), bare);
        await tester.tap(_id('push-mode-all'));
        await tester.pump();
        expect(ticks(tester).values, everyElement(isNull));
        expect(find.byType(ZsSkeleton), findsNWidgets(6));

        await answer(tester, rig);
        expect(ticks(tester), <String, bool?>{'zeta': true, 'docs': true, 'clash': false, 'gone': false, 'v1': false});
        await tester.tap(_id('push-mode-bare'));
        await tester.pump();
        expect(ticks(tester), bare);
        rig.dispose();
      },
    );

    testWidgets('a change of the remotes lists the refs of the chosen ones in the next frame', (tester) async {
      final _Rig rig = await opening(
        tester,
        configure: (sync) => sync.names = <String>['origin', 'upstream'],
      );
      expect(rows(tester), <String>[early[0], early[2], early[3], early[4]]);
      await tester.tap(_id('push-remote-upstream'));
      await tester.pump();
      expect(rows(tester), early);
      await tester.tap(_id('push-remote-origin'));
      await tester.pump();
      expect(rows(tester), <String>[early[1], early[2], early[4]]);
      expect(textOf(tester, early[1]), 'docs\nnew on upstream, at dnewdnew ${'c' * 12}');
      rig.dispose();
    });

    testWidgets('a change of the remotes starts the 300 ms anew, before the first answer and after all of them', (
      tester,
    ) async {
      final _Rig rig = await opening(
        tester,
        configure: (sync) => sync.names = <String>['origin', 'upstream'],
      );
      Future<void> expectWait() async {
        expect(ticks(tester).values, everyElement(isNull));
        expect(find.byType(ZsSkeleton), findsNothing);
        await tester.pump(const Duration(milliseconds: 299));
        expect(find.byType(ZsSkeleton), findsNothing);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump();
        expect(find.byType(ZsSkeleton), findsWidgets);
      }

      await expectWait();
      await tester.tap(_id('push-remote-upstream'));
      await tester.pump();
      await expectWait();

      await answer(tester, rig);
      expect(rows(tester), everyElement(startsWith('push-row-')));
      rig.sync.dryRunGate = Completer<void>();
      await tester.tap(_id('push-remote-origin'));
      await tester.pump();
      expect(rows(tester), <String>[early[1], early[2], early[4]]);
      await expectWait();
      rig.dispose();
    });

    testWidgets('names picked by hand stay in the footer and ticked when the remotes change', (tester) async {
      final _Rig rig = await opening(
        tester,
        configure: (sync) => sync.names = <String>['origin', 'upstream'],
      );
      await answer(tester, rig);
      await tester.tap(_id('push-row-bookmark-main-check'));
      await settle(tester);
      expect(_command(tester), 'jj git push --bookmark zeta --tag v1');
      rig.sync.dryRunGate = Completer<void>();
      await tester.tap(_id('push-remote-upstream'));
      await tester.pump();
      expect(_command(tester), '$command --bookmark zeta --tag v1');
      expect(ticks(tester), <String, bool?>{'zeta': true, 'docs': false, 'clash': false, 'gone': false, 'v1': true});
      rig.dispose();
    });

    testWidgets('no remote and no mode can be chosen while the push runs and once it failed in part', (tester) async {
      final _Rig rig = await opening(
        tester,
        configure: (sync) {
          final PushAnswer plans = sync.pushAnswer;
          sync
            ..names = <String>['origin', 'upstream']
            ..pushGate = Completer<void>()
            ..pushAnswer = (request) => request.dryRun
                ? plans(request)
                : pushResult(
                    <String, List<PushRef>>{
                      'origin': <PushRef>[pushRef('zeta', status: PushRefStatus.pushed)],
                    },
                    recorded: true,
                    failure: const PushFailure(
                      kind: PushFailureKind.someRefsFailed,
                      message: 'Failed to push some refs',
                    ),
                  );
        },
      );
      expect(openChips(tester), hasLength(6));
      await tester.tap(_id('push-submit'));
      await settle(tester);
      expect(openChips(tester), isEmpty);
      await answer(tester, rig);
      rig.sync.pushGate!.complete();
      await settle(tester);
      expect(rig.model.pushSheet!.phase, PushSheetPhase.done);
      expect(_id('push-remote-upstream'), findsOneWidget);
      expect(openChips(tester), isEmpty);
      rig.dispose();
    });

    testWidgets('no remote and no mode can be chosen while the remotes are read', (tester) async {
      final names = Completer<void>();
      final _Rig rig = await opening(
        tester,
        configure: (sync) => sync.names = <String>['origin', 'upstream'],
      );
      await answer(tester, rig);
      rig.sync.namesGate = names;
      unawaited(rig.model.pushSheet!.reloadRemotes());
      await settle(tester);
      expect(openChips(tester), isEmpty);
      rig.sync.namesGate = null;
      names.complete();
      await settle(tester);
      expect(openChips(tester), hasLength(6));
      rig.dispose();
    });

    testWidgets('dry runs that answer within the 300 ms: no Skeleton, not even later', (tester) async {
      final _Rig rig = await opening(tester);
      await tester.pump(const Duration(milliseconds: 200));
      await answer(tester, rig);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(ZsSkeleton), findsNothing);
      }
      rig.dispose();
    });

    testWidgets('the row of @ is at its place under the rows, its checkbox off and disabled', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await opening(tester);
      expect(
        tester.getSemantics(_id('push-change-check')),
        isSemantics(hasCheckedState: true, isChecked: false, hasEnabledState: true, isEnabled: false),
      );
      expect(tester.getRect(_id('push-change')).top, greaterThan(tester.getRect(_id(early.last)).bottom));
      rig.dispose();
      semantics.dispose();
    });

    for (final (String how, Future<void> Function(WidgetTester) press)
        in <(String, Future<void> Function(WidgetTester))>[
          ('a click on Push', (tester) => tester.tap(_id('push-submit'))),
          ('↩', (tester) => tester.sendKeyEvent(LogicalKeyboardKey.enter)),
        ]) {
      testWidgets('$how sends at once exactly the command that the footer shows', (tester) async {
        final _Rig rig = await opening(
          tester,
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushGate = Completer<void>(),
        );
        expect(_command(tester), 'jj git push');
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');
        await press(tester);
        await settle(tester);
        expect(rig.sync.pushes, <String>['jj git push']);
        expect(_id('push-progress'), findsOneWidget);
        expect(find.text('Checked with --dry-run'), findsNothing, reason: 'nothing checked it yet');

        await answer(tester, rig);
        expect(_id('push-progress'), findsOneWidget, reason: 'the dry runs answered; the push goes on');
        expect(find.descendant(of: _id('push-cancel'), matching: find.text('Stop')), findsOneWidget);
        rig.dispose();
      });

      testWidgets('another remote, then "All", chosen before any answer: the footer follows each click, and $how sends '
          'its command', (tester) async {
        final _Rig rig = await opening(
          tester,
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushGate = Completer<void>(),
        );
        await tester.tap(_id('push-remote-upstream'));
        await tester.pump();
        expect(_command(tester), command);
        await tester.tap(_id('push-mode-all'));
        await tester.pump();
        expect(_command(tester), '$command --all');
        for (final id in <String>['push-remote-upstream', 'push-mode-all']) {
          expect(tester.widget<ZsChip>(find.ancestor(of: _id(id), matching: find.byType(ZsChip))).on, isTrue);
        }
        await press(tester);
        await settle(tester);
        expect(rig.sync.pushes, <String>['$command --all']);
        rig.dispose();
      });
    }

    for (final early in <bool>[true, false]) {
      testWidgets('while the push runs the footer says what was checked, never "Checking…" (pushed before the dry runs '
          'answered: $early)', (tester) async {
        final _Rig rig = await opening(tester, configure: (sync) => sync.pushGate = Completer<void>());
        if (!early) {
          await answer(tester, rig);
        }
        final Finder checked = find.text('Checked with --dry-run');
        final Finder checking = find.text('Checking…');
        expect(early ? checking : checked, findsOneWidget);
        final Rect cancel = tester.getRect(_id('push-cancel'));
        await tester.tap(_id('push-submit'));
        await settle(tester);
        void expectFooter() {
          expect(_id('push-progress'), findsOneWidget);
          expect(checking, findsNothing);
          expect(checked, early ? findsNothing : findsOneWidget);
        }

        expectFooter();
        if (early) {
          await answer(tester, rig);
          expectFooter();
        }
        expect(tester.getRect(_id('push-cancel')).top, cancel.top);
        rig.dispose();
      });
    }

    testWidgets('a ↩ held down since before the window opened pushes nothing; a new press does', (tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      final _Rig rig = await opening(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await settle(tester);
      }
      expect(rig.sync.pushes, isEmpty);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(rig.sync.pushes, hasLength(1));
      rig.dispose();
    });

    testWidgets('an early push that sends nothing: the window stays and says so, without a toast', (tester) async {
      final _Rig rig = await opening(
        tester,
        configure: (sync) => sync
          ..bookmarkRows = const <Bookmark>[]
          ..tagRows = const <Tag>[]
          ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{}, nothingChanged: !request.dryRun),
      );
      await tester.tap(_id('push-submit'));
      await answer(tester, rig);
      expect(rig.sync.pushes, hasLength(1));
      expect(_id('push-nothing'), findsOneWidget);
      expect(rig.toasts.messages, isEmpty);
      expect(find.text('Checking…'), findsNothing);
      rig.dispose();
    });

    testWidgets("jj refuses an early push: its text stands over the dry runs' rows, and the window is usable", (
      tester,
    ) async {
      final _Rig rig = await opening(
        tester,
        remotes: <String>['origin', 'upstream'],
        configure: (sync) {
          final PushAnswer plans = sync.pushAnswer;
          sync
            ..pushRemoteNames = <String>['origin']
            ..pushAnswer = (request) =>
                request.dryRun ? plans(request) : throw const ZanshinFfiException('jj.invalid_input', 'No luck');
        },
      );
      await tester.tap(_id('push-submit'));
      await answer(tester, rig);
      expect(
        find.descendant(of: _id('push-error'), matching: find.textContaining('No luck', findRichText: true)),
        findsOneWidget,
      );
      expect(tester.getRect(_id('push-error')).bottom, lessThan(tester.getRect(_id('push-row-bookmark-zeta')).top));
      expect(find.text('Checking…'), findsNothing);
      await tester.tap(_id('push-remote-upstream'));
      await settle(tester);
      expect(_command(tester), command);
      expect(_id('push-error'), findsNothing);
      rig.dispose();
    });
  });

  testWidgets(
    'a list higher than the window scrolls; the footer stays in view at the bottom, also under a short list',
    (
      tester,
    ) async {
      useShellWindow(tester);
      final sync = FakeRemoteSync()
        ..dryRunGate = Completer<void>()
        ..bookmarkRows = <Bookmark>[localRow('b0', 'new')]
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[for (var i = 0; i < 30; i++) pushRef('b$i')],
        });
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      addTearDown(model.dispose);
      await tester.pumpWidget(
        shellHost(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: pushWindowSpec.size!.width,
              height: 360,
              child: PushSheet(model: model),
            ),
          ),
        ),
      );
      unawaited(model.load());
      await tester.pump();
      await tester.pump();
      final Rect footer = tester.getRect(_id('push-submit'));
      expect(footer.bottom, inInclusiveRange(330, 360), reason: 'one row: the list fills the window all the same');
      expect(tester.getRect(_id('push-early-bookmark-b0')).bottom, lessThan(footer.top));

      sync.dryRunGate!.complete();
      sync.dryRunGate = null;
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(_id('push-submit')), footer);
      expect(tester.getRect(_id('push-row-bookmark-b29')).top, greaterThan(360));
      await tester.drag(find.text('b1'), const Offset(0, -2000));
      await tester.pump();
      expect(tester.getRect(_id('push-row-bookmark-b29')).bottom, lessThan(footer.top));
      expect(tester.getRect(_id('push-submit')), footer);
    },
  );

  testWidgets('a closed handle while it plans: the sheet leaves "Checking…" and shows no error', (tester) async {
    final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = (_) => throw RepoHandleClosedError());
    expect(find.text('Checking…'), findsNothing);
    expect(_id('push-plan-error'), findsNothing);
    rig.dispose();
  });

  testWidgets('focus starts on Push; ↩ pushes, but not from the name field', (tester) async {
    final _Rig rig = await open(tester);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');

    // The change row ticked, its name field focused: ↩ there does not push.
    await tester.tap(_id('push-change-check'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText)));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(rig.sync.pushes, isEmpty);

    // Back on Push: ↩ pushes.
    tester
        .widget<ZsButton>(find.ancestor(of: _id('push-submit'), matching: find.byType(ZsButton)).first)
        .focusNode!
        .requestFocus();
    await tester.pump();
    final FocusNode? focusOnPush = FocusManager.instance.primaryFocus;
    expect(focusOnPush?.debugLabel, 'Push');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final List<String> pushesAfterEnter = rig.sync.pushes;
    expect(pushesAfterEnter, hasLength(1));
    rig.dispose();
  });

  testWidgets('two reasons on the change show the chip row', (tester) async {
    final _Rig rig = await open(
      tester,
      configure: (sync) => sync.pushAnswer = (request) => request.changes.isEmpty
          ? _bare(request)
          : pushResult(
              <String, List<PushRef>>{
                'origin': <PushRef>[
                  pushRef(
                    'push-ovknlmro',
                    path: PushPath.abort,
                    rejection: rejected(<PushRejectReason>[
                      PushRejectReason.noDescription,
                      PushRejectReason.conflicts,
                    ]),
                  ),
                ],
              },
              created: const <PushCreatedBookmark>[PushCreatedBookmark(name: 'push-ovknlmro', changeId: 'ovknlmro')],
            ),
    );
    expect(_id('push-allow-emptyDescription'), findsOneWidget);
    expect(_id('push-allow-conflicts'), findsOneWidget);
    expect(find.text('Allow empty descriptions'), findsOneWidget);
    final ZsTooltip allowTip = tester.widget<ZsTooltip>(
      find.ancestor(of: _id('push-allow-emptyDescription'), matching: find.byType(ZsTooltip)).first,
    );
    expect(
      (allowTip.message, allowTip.cmd),
      (
        'Pushes commits without a description anyway.',
        '--allow-empty-description',
      ),
    );
    expect(find.text('Allow'), findsNothing, reason: 'no short inline chip with two reasons');
    expect(find.text('push-ovknlmro'), findsOneWidget, reason: 'the name field stays below');
    rig.dispose();
  });

  group('Story 11.22 help for Git switchers', () {
    const untracked = PushRefusal(
      kind: PushRefusalKind.remoteUntracked,
      message: 'Non-tracking remote bookmark main@origin exists',
      hint: 'Run `jj bookmark track main@origin` to import the remote bookmark.',
    );
    const fresh = PushRefusal(
      kind: PushRefusalKind.newRemote,
      message: 'Refusing to create new remote bookmark fresh@origin',
      hint: 'Run `jj bookmark track fresh@origin` and try again.',
    );
    String text(WidgetTester tester, String id) =>
        tester.widget<Text>(find.descendant(of: _id(id), matching: find.byType(Text)).first).data!;

    testWidgets('a non-tracking remote: jj\'s text, the explanation and Track; Track re-plans with the tracked ref', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = ralphUnclassified(fake = sync));
      expect(
        text(tester, 'push-row-bookmark-main-refused'),
        'Non-tracking remote bookmark main@origin exists\n'
        'Run `jj bookmark track main@origin` to import the remote bookmark.',
      );
      expect(text(tester, 'push-row-bookmark-main-refused-help'), startsWith('In Git, main would follow origin/main.'));
      expect(find.text('Track main@origin'), findsOneWidget);
      final ZsTooltip tip = tester.widget<ZsTooltip>(
        find.ancestor(of: _id('push-fix-bookmark-main'), matching: find.byType(ZsTooltip)).first,
      );
      expect(tip.cmd, 'jj bookmark track main@origin');
      expect(
        tip.message,
        'Keeps your bookmark in step with main@origin, so the push can move it (Git: upstream tracking).',
      );
      // The chip stands at the refusal's start edge at its own width, not stretched across the column.
      final Rect refusalRect = tester.getRect(_id('push-row-bookmark-main-refused'));
      final Rect chipRect = tester.getRect(_id('push-fix-bookmark-main'));
      expect(chipRect.left, refusalRect.left);
      expect(chipRect.width, lessThan(refusalRect.width));

      await tester.tap(find.text('Track main@origin'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log, contains('track main@origin'));
      // Tracking merged the conflicted main@origin into main, which jj then refuses to push.
      expect(text(tester, 'push-row-bookmark-main-refused'), startsWith('Bookmark main is conflicted'));
      expect(find.text('Track main@origin'), findsNothing);
      rig.dispose();
      semantics.dispose();
    });

    for (final (PushRefusalKind kind, String help) in const <(PushRefusalKind, String)>[
      (PushRefusalKind.remoteUntracked, 'jj links them only once you track fix/#123@origin — then'),
      (PushRefusalKind.newRemote, 'Tracking fix/#123@origin sets that up'),
    ]) {
      testWidgets('${kind.name} of a bookmark jj quotes: its name shows without quotes, the command keeps them', (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        const command = '''jj bookmark track '"fix/#123"@origin\'''';
        final refusal = PushRefusal(kind: kind, message: 'Refused', hint: 'Run `$command`.');
        late FakeRemoteSync fake;
        final _Rig rig = await open(
          tester,
          configure: (sync) => (fake = sync).pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[
              if (request.mode == PushMode.bare)
                pushRef(
                  'fix/#123',
                  actionKind: null,
                  path: PushPath.skip,
                  refusal: refusal,
                  explicitRefusal: refusal,
                ),
            ],
          }),
        );
        expect(text(tester, 'push-row-bookmark-fix/#123-refused-help'), contains(help));
        final Finder track = find.text('Track fix/#123@origin');
        final ZsTooltip tip = tester.widget<ZsTooltip>(
          find.ancestor(of: track, matching: find.byType(ZsTooltip)).first,
        );
        expect(tip.message, startsWith('Keeps your bookmark in step with fix/#123@origin, so'));
        expect(tip.cmd, command);
        await tester.tap(track);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(fake.log, contains('track "fix/#123"@origin'));
        rig.dispose();
        semantics.dispose();
      });
    }

    testWidgets('as jj git push: the refusal shows at once; the new bookmark has none and ticks with --bookmark', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = ralphUnclassified(sync));
      expect(rig.model.pushSheet!.mode, PushMode.bare);
      final String refused = text(tester, 'push-row-bookmark-main-refused');
      expect(refused, startsWith('Non-tracking remote bookmark main@origin exists'));
      expect(_id('push-row-bookmark-fresh-refused'), findsNothing, reason: 'a new bookmark is no refusal');
      expect(_id('push-fix-bookmark-fresh'), findsNothing, reason: 'no Track for a new remote bookmark');
      expect(find.textContaining('Like a Git branch without an upstream'), findsNothing);

      await tester.tap(_id('push-row-bookmark-fresh-check'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final PushSheetModel? sheetAfterTick = rig.model.pushSheet;
      expect(sheetAfterTick?.mode, PushMode.custom);
      expect(_command(tester), 'jj git push --bookmark fresh');
      expect(sheetAfterTick?.canPush, isTrue, reason: 'the check passed');
      expect(text(tester, 'push-row-bookmark-main-refused'), refused);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('the line of a new bookmark names the change id before the dimmed commit id', (tester) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            pushRef(
              'main',
              actionKind: PushActionKind.add,
              after: '2d0dbb65bad8${'0' * 28}',
              afterChangeId: 'ksxypqwmzz',
            ),
          ],
        }),
      );
      expect(_line('new on origin, at ksxypqwm 2d0dbb65bad8'), findsOneWidget);
      rig.dispose();
    });

    testWidgets('a forward move names both change ids, their prefixes bold, before the dimmed commit ids', (
      tester,
    ) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            pushRef(
              'main',
              before: 'a' * 40,
              after: 'b' * 40,
              beforeChangeId: 'qpvuntsmwlqt',
              afterChangeId: 'ksxypqwmzzzz',
              changePrefixLen: 2,
            ),
          ],
        }),
      );
      const line = 'move forward from qpvuntsm aaaaaaaaaaaa to ksxypqwm bbbbbbbbbbbb';
      final Finder moveLine = _line(line);
      expect(moveLine, findsOneWidget);
      final Text text = tester.widget<Text>(moveLine);
      expect(
        _spaced(boldMarks(text.textSpan!)),
        'move forward from *qp*vuntsm aaaaaaaaaaaa to *ks*xypqwm bbbbbbbbbbbb',
      );
      final List<TextSpan> spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      final ZsColors colors = ZsColors.of(tester.element(moveLine));
      for (final commit in <String>['a' * 12, 'b' * 12]) {
        expect(spans.singleWhere((span) => span.text == commit).style?.color, colors.textDim, reason: commit);
      }
      rig.dispose();
    });

    testWidgets('a divergent commit shows its /n in the move, the skipped commits and the change row, which runs with '
        'its commit id', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      const change = 'xsytzwlpqyyrxxymnunsotsyzwqylrpm';
      final commit = '6f0da20758eb${'0' * 28}';
      final _Rig rig = await open(
        tester,
        change: (shown: const ZsChangeId(change, prefix: 2, offset: 1), rev: commit),
        configure: (sync) => sync
          ..config = const PushConfig(signOnPushRevset: '~signed() & mine()')
          ..pushAnswer = (request) => pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[
                pushRef(
                  'main',
                  before: 'a' * 40,
                  after: 'b' * 40,
                  beforeChangeId: change,
                  afterChangeId: change,
                  changePrefixLen: 2,
                  beforeChangeOffset: 1,
                  afterChangeOffset: 0,
                ),
              ],
            },
            created: <PushCreatedBookmark>[
              if (request.changes.isNotEmpty) const PushCreatedBookmark(name: 'push-x', changeId: change),
            ],
            signPlan: PushSignPlan(
              toSign: const <UnsignedCommit>[],
              skipped: <UnsignedCommit>[
                UnsignedCommit(commitId: commit, changeId: change, changePrefixLen: 2, changeOffset: 1),
              ],
            ),
          ),
      );
      expect(
        paintedMarks(tester).map(_spaced),
        containsAll(<String>[
          'move forward from *xs*ytzwlp*/1* aaaaaaaaaaaa to *xs*ytzwlp*/0* bbbbbbbbbbbb',
          '*xs*ytzwlp*/1* 6f0da20758eb',
          'Push *xs*ytzwlp*/1* as a new bookmark',
        ]),
      );
      expect(
        tester.getSemantics(_id('push-change-check')).getSemanticsData().label,
        'Push xsytzwlp/1 as a new bookmark',
      );
      await tester.tap(_id('push-change-check'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('push-command-text'))).data,
        endsWith('--change xsytzwlp/1'),
      );
      expect(rig.model.pushSheet!.request.changes, <String>[commit]);
      rig.model.pushSheet!.setName('mine');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('push-command-text'))).data,
        endsWith('--named mine=xsytzwlp/1'),
      );
      expect(rig.model.pushSheet!.request.named, <String>['mine=$commit']);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('the revsets.git-sign-on-push note explains signing in Git terms', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.config = const PushConfig(signOnPushRevset: '~signed() & mine()'),
      );
      expect(find.textContaining('Like git commit -S, but at push time'), findsOneWidget);
      // Story 11.30: a check result without a sign plan keeps the general sentence.
      expect(find.textContaining('signs the mutable commits it sends'), findsOneWidget);
      expect(find.textContaining('immutable commits go out unsigned'), findsOneWidget);
      expect(_id('push-signing-skipped'), findsNothing);
      rig.dispose();
      semantics.dispose();
    });

    UnsignedCommit unsigned(String change, String commit) =>
        UnsignedCommit(commitId: commit * 40, changeId: change * 12, changePrefixLen: 2);

    testWidgets('Story 11.30: the dry run\'s sign plan names what is signed and lists what stays unsigned', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..config = const PushConfig(signOnPushRevset: '~signed() & mine()')
          ..pushAnswer = (request) => pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main')],
            },
            signPlan: PushSignPlan(
              toSign: <UnsignedCommit>[unsigned('k', 'a'), unsigned('l', 'b')],
              skipped: <UnsignedCommit>[unsigned('q', 'c'), unsigned('r', 'd'), unsigned('s', 'e')],
            ),
          ),
      );
      final Finder signing = find.descendant(of: _id('push-signing'), matching: find.byType(Text));
      expect(tester.widget<Text>(signing.first).data, startsWith('Signs 2 commits'));
      final Finder skipped = _id('push-signing-skipped');
      expect(find.descendant(of: skipped, matching: find.textContaining('3 commits stay unsigned')), findsOneWidget);
      // Each skipped commit: its change id (prefix bold) first, then the 12-hex commit id dimmed.
      for (final (String change, String commit) in <(String, String)>[('q', 'c'), ('r', 'd'), ('s', 'e')]) {
        final Finder row = find.descendant(of: skipped, matching: _line('${change * 8} ${commit * 12}'));
        expect(row, findsOneWidget, reason: change);
        final InlineSpan shown = tester.widget<Text>(row).textSpan!;
        expect(_spaced(boldMarks(shown)), '*${change * 2}*${change * 6} ${commit * 12}');
        final List<TextSpan> spans = ((shown as TextSpan).children!).cast<TextSpan>();
        expect(spans.last.text, commit * 12);
        expect(spans.last.style?.color, ZsColors.of(tester.element(row)).textDim);
      }
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('Story 11.30: a plan with nothing to sign says so and shows no skipped note', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..config = const PushConfig(signOnPushRevset: '~signed() & mine()')
          ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main')],
          }, signPlan: const PushSignPlan(toSign: <UnsignedCommit>[], skipped: <UnsignedCommit>[])),
      );
      final Finder signing = find.descendant(of: _id('push-signing'), matching: find.byType(Text));
      expect(tester.widget<Text>(signing.first).data, startsWith('Signs nothing'));
      expect(_id('push-signing-skipped'), findsNothing);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('without revsets.git-sign-on-push there is no note about signing, whatever plan the dry run brings', (
      tester,
    ) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main')],
        }, signPlan: PushSignPlan(toSign: const <UnsignedCommit>[], skipped: <UnsignedCommit>[unsigned('q', 'c')])),
      );
      expect(_id('push-row-bookmark-main'), findsOneWidget);
      expect(_id('push-signing'), findsNothing);
      expect(_id('push-signing-skipped'), findsNothing);
      rig.dispose();
    });

    testWidgets('Story 11.30: the skipped list shows 10 commits and how many more', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final letters = <String>[for (var i = 0; i < 12; i++) String.fromCharCode(0x61 + i)];
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..config = const PushConfig(signOnPushRevset: '~signed() & mine()')
          ..pushAnswer = (request) => pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main')],
            },
            signPlan: PushSignPlan(
              toSign: const <UnsignedCommit>[],
              skipped: <UnsignedCommit>[for (final String letter in letters) unsigned(letter, letter)],
            ),
          ),
      );
      final Finder skipped = _id('push-signing-skipped');
      for (final (int i, String letter) in letters.indexed) {
        final Finder row = find.descendant(of: skipped, matching: _line('${letter * 8} ${letter * 12}'));
        expect(row, i < 10 ? findsOneWidget : findsNothing, reason: letter);
      }
      expect(find.descendant(of: skipped, matching: find.text('and 2 more')), findsOneWidget);
      rig.dispose();
      semantics.dispose();
    });

    group('the notes below the rows', () {
      final movable = RegExp(r'^push-((early|row)-bookmark-b\d+|change)$');

      /// The top of each part that [parts] names, in order from top to bottom; a row has one name, early or not.
      Map<String, double> tops(WidgetTester tester, RegExp parts) {
        final found = <(String, double)>[
          for (final Element element
              in find
                  .byWidgetPredicate(
                    (widget) => widget is Semantics && parts.hasMatch(widget.properties.identifier ?? ''),
                  )
                  .evaluate())
            (
              (element.widget as Semantics).properties.identifier!.replaceFirst('-early-', '-row-'),
              (element.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
            ),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        return <String, double>{for (final (String id, double top) in found) id: top};
      }

      /// Shows the next frames; in each of them the rows and the change row stand where [before] has them.
      Future<void> expectStill(WidgetTester tester, Map<String, double> before) async {
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump();
          expect(tops(tester, movable), before, reason: 'frame $frame');
        }
      }

      /// Scrolls the list to its end, where the part [above] shows, and says where the rows stand then. The drag starts
      /// on the row [from].
      Future<Map<String, double>> scrollToEnd(WidgetTester tester, {required String above, String from = 'b1'}) async {
        await tester.drag(find.text(from), const Offset(0, -3000));
        await tester.pump();
        final ScrollPosition position = Scrollable.of(tester.element(_id(above))).position;
        expect((position.extentBefore > 0, position.extentAfter), (true, 0));
        return tops(tester, movable);
      }

      /// A plan that signs a commit and skips [skipped].
      PushSignPlan signing(int skipped) => PushSignPlan(
        toSign: <UnsignedCommit>[unsigned('z', 'f')],
        skipped: <UnsignedCommit>[
          for (final String letter in 'klmnopqr'.split('').take(skipped)) unsigned(letter, 'a'),
        ],
      );

      /// The window's content at its first size, its dry runs held out. `jj git push` sends the first of the
      /// [bookmarks] bookmarks `b0`, `b1`, … to the first of the [remotes], all of them defaults; the other bookmarks
      /// are sent there once ticked. With a [plan] sign-on-push is set and the dry runs sign as it says; [push] answers
      /// the real push.
      Future<FakeRemoteSync> opening(
        WidgetTester tester, {
        required int bookmarks,
        ValueGetter<PushSignPlan>? plan,
        PushChangeTarget? change = const (shown: ZsChangeId('@'), rev: '@'),
        PushAnswer push = _bare,
        ValueListenable<double>? width,
        List<String> remotes = const <String>['origin'],
      }) async {
        useShellWindow(tester);
        await loadAppFonts(tester);
        final all = <String>[for (var i = 0; i < bookmarks; i++) 'b$i'];
        final sync = FakeRemoteSync()
          ..names = remotes
          ..pushRemoteNames = remotes
          ..dryRunGate = Completer<void>()
          ..config = PushConfig(signOnPushRevset: plan == null ? null : '~signed() & mine()')
          ..bookmarkRows = <Bookmark>[for (final String name in all) localRow(name, 'new', synced: false)]
          ..pushAnswer = (request) => !request.dryRun
              ? push(request)
              : pushResult(<String, List<PushRef>>{
                  remotes.first: <PushRef>[
                    for (final String name in switch (request.mode) {
                      PushMode.bare || PushMode.tracked => all.take(1),
                      PushMode.all => all,
                      PushMode.deleted => const <String>[],
                      PushMode.custom => request.bookmarks,
                    })
                      pushRef(name),
                  ],
                  for (final String remote in remotes.skip(1)) remote: const <PushRef>[],
                }, signPlan: plan?.call());
        final model = PushSheetModel(sync: sync, change: change, onPushed: (_) {}, fetch: ({remotes}) async {});
        addTearDown(model.dispose);
        await tester.pumpWidget(
          shellHost(
            Align(
              alignment: Alignment.topLeft,
              child: ValueListenableBuilder<double>(
                valueListenable: width ?? AlwaysStoppedAnimation<double>(pushWindowSpec.size!.width),
                builder: (context, width, child) =>
                    SizedBox(width: width, height: pushWindowSpec.size!.height, child: child),
                child: PushSheet(model: model),
              ),
            ),
          ),
        );
        unawaited(model.load());
        return sync;
      }

      void answer(FakeRemoteSync sync) {
        sync.dryRunGate!.complete();
        sync.dryRunGate = null;
      }

      for (final skipped in <int>[0, 3]) {
        testWidgets(
          'no row moves from the first frame on when the dry runs answer, also after a tick ($skipped commits '
          'stay unsigned)',
          (tester) async {
            final FakeRemoteSync sync = await opening(tester, bookmarks: 3, plan: () => signing(skipped));
            Map<String, double> rows() => tops(tester, movable);
            for (var frame = 0; frame < 8 && rows().length < 4; frame++) {
              await tester.pump();
            }
            final Map<String, double> before = rows();
            expect(before.keys, <String>[for (var i = 0; i < 3; i++) 'push-row-bookmark-b$i', 'push-change']);
            await expectStill(tester, before);
            answer(sync);
            await expectStill(tester, before);
            expect(_id('push-signing-skipped'), skipped == 0 ? findsNothing : findsOneWidget);

            sync.dryRunGate = Completer<void>();
            await tester.tap(_id('push-row-bookmark-b1-check'));
            await expectStill(tester, before);
            expect(_command(tester), 'jj git push --bookmark b0 --bookmark b1');
            expect(_id('push-signing-skipped'), findsNothing, reason: 'the dry run of the new command is out');
            answer(sync);
            await expectStill(tester, before);
            expect(_id('push-signing-skipped'), skipped == 0 ? findsNothing : findsOneWidget);
          },
        );
      }

      testWidgets('in a list scrolled to its end no row moves when the notes get shorter, then longer', (tester) async {
        var skipped = 3;
        final FakeRemoteSync sync = await opening(tester, bookmarks: 30, plan: () => signing(skipped), change: null);
        answer(sync);
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump();
        }
        final Map<String, double> before = await scrollToEnd(tester, above: 'push-signing');

        sync.dryRunGate = Completer<void>();
        await tester.tap(_id('push-row-bookmark-b28-check'));
        await expectStill(tester, before);
        expect(_id('push-signing-skipped'), findsNothing);
        skipped = 8;
        answer(sync);
        await expectStill(tester, before);
        expect(_id('push-signing-skipped'), findsOneWidget);
      });

      testWidgets(
        'in a list scrolled to its end no row moves when a tick takes the note about empty remotes away and the '
        'dry run brings it back',
        (tester) async {
          final FakeRemoteSync sync = await opening(
            tester,
            bookmarks: 30,
            change: null,
            remotes: const <String>['origin', 'upstream'],
          );
          answer(sync);
          for (var frame = 0; frame < 8; frame++) {
            await tester.pump();
          }
          final Map<String, double> before = await scrollToEnd(tester, above: 'push-empty-remotes');

          // The first tick turns the mode custom.
          for (final name in <String>['b28', 'b27']) {
            sync.dryRunGate = Completer<void>();
            await tester.tap(_id('push-row-bookmark-$name-check'));
            await expectStill(tester, before);
            expect(_id('push-empty-remotes'), findsNothing);
            answer(sync);
            await expectStill(tester, before);
            expect(_id('push-empty-remotes'), findsOneWidget);
          }
        },
      );

      testWidgets('in a list scrolled to its end no row moves when a tick takes "Nothing to push" away', (
        tester,
      ) async {
        final FakeRemoteSync sync = await opening(tester, bookmarks: 30, change: null);
        answer(sync);
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump();
        }
        await tester.tap(_id('push-row-bookmark-b0-check'));
        await tester.pump();
        final Map<String, double> before = await scrollToEnd(tester, above: 'push-nothing');

        for (final nothing in <bool>[false, true]) {
          await tester.tap(_id('push-row-bookmark-b28-check'));
          await expectStill(tester, before);
          expect(_id('push-nothing'), nothing ? findsOneWidget : findsNothing);
        }
      });

      for (final (what, ticked) in <(String, List<String>)>[
        ('takes the command out of the footer', <String>['b28']),
        ('makes the command a line shorter', <String>['b25', 'b26', 'b27', 'b29', 'b28']),
      ]) {
        testWidgets('in a list scrolled to its end no row moves when an untick $what', (tester) async {
          final FakeRemoteSync sync = await opening(tester, bookmarks: 30, change: null);
          answer(sync);
          for (var frame = 0; frame < 8; frame++) {
            await tester.pump();
          }
          // "Nothing to push" showed once: its room is there already and does not make up for the lower footer.
          await tester.tap(_id('push-row-bookmark-b0-check'));
          await tester.pump();
          await scrollToEnd(tester, above: 'push-nothing');
          for (final name in ticked) {
            await tester.tap(_id('push-row-bookmark-$name-check'));
            await tester.pump();
          }
          final Map<String, double> before = await scrollToEnd(tester, above: 'push-row-bookmark-b29', from: 'b27');
          final double footer = tester.getSize(_id('push-command')).height;

          await tester.tap(_id('push-row-bookmark-${ticked.last}-check'));
          await expectStill(tester, before);
          final Finder command = _id('push-command');
          expect(command.evaluate().isEmpty ? 0 : tester.getSize(command).height, lessThan(footer));
        });
      }

      testWidgets('a tick that takes the note about empty remotes away leaves the note about signing as it is', (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        final FakeRemoteSync sync = await opening(
          tester,
          bookmarks: 2,
          plan: () => signing(0),
          remotes: const <String>['origin', 'upstream'],
        );
        answer(sync);
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump();
        }
        expect(_id('push-empty-remotes'), findsOneWidget);
        final int note = tester.getSemantics(_id('push-signing')).id;

        sync.dryRunGate = Completer<void>();
        await tester.tap(_id('push-row-bookmark-b1-check'));
        await tester.pump();
        expect(_id('push-empty-remotes'), findsNothing);
        // A live region that takes over another note's node is a change VoiceOver may read out.
        expect(tester.getSemantics(_id('push-signing')).id, note);
        answer(sync);
        await tester.pump();
        semantics.dispose();
      });

      testWidgets('the room they keep when they get shorter goes once the window has another width', (tester) async {
        final width = ValueNotifier<double>(pushWindowSpec.size!.width);
        addTearDown(width.dispose);
        final FakeRemoteSync sync = await opening(tester, bookmarks: 2, plan: () => signing(3), width: width);

        /// The height left empty below the notes.
        double room() {
          final RenderBox notes = tester.renderObject(
            find.ancestor(of: _id('push-signing'), matching: find.byType(Column)).first,
          );
          return (notes.parent! as RenderBox).size.height - notes.size.height;
        }

        answer(sync);
        await tester.pump();
        await tester.pump();
        expect(_id('push-signing-skipped'), findsOneWidget);
        expect(room(), 0);
        sync.dryRunGate = Completer<void>();
        await tester.tap(_id('push-row-bookmark-b1-check'));
        await tester.pump();
        expect(_id('push-signing-skipped'), findsNothing);
        expect(room(), greaterThan(0));

        width.value += 100;
        await tester.pump();
        expect(room(), 0);
        answer(sync);
        await tester.pump();
      });

      testWidgets("they stand below the rows and the change row; jj's text and the note after a push stay above", (
        tester,
      ) async {
        final parts = RegExp(
          r'^push-(error|done-note|(row|result)-bookmark-b\d+|change|signing|signing-skipped)$',
        );
        var refuse = true;
        final FakeRemoteSync sync = await opening(
          tester,
          bookmarks: 2,
          plan: () => signing(3),
          push: (_) => refuse
              ? throw _broken
              : pushResult(
                  <String, List<PushRef>>{
                    'origin': <PushRef>[pushRef('b0', status: PushRefStatus.remoteRejected)],
                  },
                  failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Failed to push some bookmarks'),
                ),
        );
        Future<void> settle() async {
          for (var frame = 0; frame < 8; frame++) {
            await tester.pump();
          }
        }

        answer(sync);
        await settle();
        await tester.tap(_id('push-submit'));
        await settle();
        expect(tops(tester, parts).keys, <String>[
          'push-error',
          'push-row-bookmark-b0',
          'push-row-bookmark-b1',
          'push-change',
          'push-signing',
          'push-signing-skipped',
        ]);

        refuse = false;
        await tester.tap(_id('push-submit'));
        await settle();
        expect(tops(tester, parts).keys, <String>[
          'push-done-note',
          'push-result-bookmark-b0',
          'push-signing',
          'push-signing-skipped',
        ]);
      });
    });

    /// One refused row per refusal kind, but for a deleted ref, which no row shows as refused, and one rejected row per
    /// reason kind: each shows its explanation.
    const localConflicted = PushRefusal(
      kind: PushRefusalKind.localConflicted,
      message: 'Bookmark main is conflicted',
    );
    const remoteConflicted = PushRefusal(
      kind: PushRefusalKind.remoteConflicted,
      message: 'Bookmark main@origin is conflicted',
    );
    final cases = <(String, PushRef, String)>[
      (
        'local conflicted',
        pushRef(
          'main',
          actionKind: null,
          path: PushPath.skip,
          refusal: localConflicted,
          explicitRefusal: localConflicted,
        ),
        'Your main points at more than one commit',
      ),
      (
        'remote conflicted',
        pushRef(
          'main',
          actionKind: null,
          path: PushPath.skip,
          refusal: remoteConflicted,
          explicitRefusal: remoteConflicted,
        ),
        "origin's main moved two ways since your last fetch.",
      ),
      (
        // No class: one of its targets is not a single commit.
        'remote untracked',
        pushRef(
          'main',
          actionKind: null,
          path: PushPath.skip,
          refusal: untracked,
          explicitRefusal: untracked,
        ),
        'In Git, main would follow origin/main.',
      ),
      (
        'new remote, tracked on another remote',
        pushRef(
          'fresh',
          actionKind: PushActionKind.add,
          path: PushPath.skip,
          refusal: fresh,
          explicitRefusal: fresh,
        ),
        'Like a Git branch without an upstream',
      ),
      (
        'no description',
        pushRef('wip', path: PushPath.skip, rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription])),
        'Describe it first, or allow it.',
      ),
      (
        'no description on @',
        pushRef(
          'wip',
          path: PushPath.skip,
          rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription], workingCopy: true),
        ),
        '@ is your working copy',
      ),
      (
        'no author',
        pushRef('wip', path: PushPath.skip, rejection: rejected(<PushRejectReason>[PushRejectReason.noAuthor])),
        'Git would take your name from user.name and user.email',
      ),
      (
        'conflicts',
        pushRef('wip', path: PushPath.skip, rejection: rejected(<PushRejectReason>[PushRejectReason.conflicts])),
        'jj keeps conflicts inside commits',
      ),
      (
        'private',
        pushRef('wip', path: PushPath.skip, rejection: rejected(<PushRejectReason>[PushRejectReason.private])),
        'Your git.private-commits setting keeps this commit off remotes.',
      ),
    ];
    for (final (String name, PushRef row, String help) in cases) {
      testWidgets('$name: the explanation shows', (tester) async {
        final _Rig rig = await open(
          tester,
          configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[if (request.mode == PushMode.bare) row],
          }),
        );
        expect(find.textContaining(help), findsOneWidget);
        rig.dispose();
      });
    }

    testWidgets('a conflicted remote fetches', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(
        tester,
        configure: (sync) => (fake = sync).pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            if (request.mode == PushMode.bare)
              pushRef(
                'main',
                actionKind: null,
                path: PushPath.skip,
                refusal: remoteConflicted,
                explicitRefusal: remoteConflicted,
              ),
          ],
        }),
      );
      expect(find.text('Fetch'), findsOneWidget);
      await tester.tap(_id('push-fix-bookmark-main'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log, contains('fetch'));
      rig.dispose();
      semantics.dispose();
    });
  });

  group('push without thinking about tracking', () {
    PushRefusal untrackedRefusal(String name, {bool tag = false}) => PushRefusal(
      kind: PushRefusalKind.remoteUntracked,
      message: 'Non-tracking remote ${tag ? 'tag' : 'bookmark'} $name@origin exists',
    );
    PushRef untracked(String name, PushUntracked kind, {PushRefKind refKind = PushRefKind.bookmark}) => pushRef(
      name,
      kind: refKind,
      actionKind: kind == PushUntracked.localAhead ? PushActionKind.forward : null,
      path: PushPath.skip,
      untracked: kind,
      refusal: untrackedRefusal(name, tag: refKind == PushRefKind.tag),
      explicitRefusal: untrackedRefusal(name, tag: refKind == PushRefKind.tag),
    );

    /// `main` to push; `fresh` new; untracked same-name refs on origin: `side` equal, `ahead` behind the local one,
    /// `docs` ahead of it, `fix` and the tag `v1` diverged.
    GitPushResult plan(PushRequest request) => pushResult(<String, List<PushRef>>{
      'origin': <PushRef>[
        if (request.mode == PushMode.bare) ...<PushRef>[
          pushRef('main'),
          pushRef(
            'fresh',
            actionKind: PushActionKind.add,
            path: PushPath.skip,
            refusal: const PushRefusal(
              kind: PushRefusalKind.newRemote,
              message: 'Refusing to create new remote bookmark fresh@origin',
            ),
          ),
          untracked('side', PushUntracked.equal),
          untracked('ahead', PushUntracked.localAhead),
          untracked('docs', PushUntracked.remoteAhead),
          untracked('fix', PushUntracked.diverged),
          untracked('v1', PushUntracked.diverged, refKind: PushRefKind.tag),
        ],
        if (request.mode == PushMode.custom) ...<PushRef>[
          for (final String name in request.bookmarks) pushRef(name),
          for (final String name in request.tags) pushRef(name, kind: PushRefKind.tag),
        ],
      ],
    });
    String text(WidgetTester tester, String id) =>
        tester.widget<RichText>(find.descendant(of: _id(id), matching: find.byType(RichText)).first).text.toPlainText();

    /// The message and the command of [child]'s tooltip.
    (String, String?) tipOf(WidgetTester tester, Finder child) {
      final ZsTooltip tooltip = tester.widget<ZsTooltip>(
        find.ancestor(of: child, matching: find.byType(ZsTooltip)).first,
      );
      return (tooltip.message, tooltip.cmd);
    }

    /// [row]'s checkbox: ticked, enabled, and why not.
    ({bool? value, bool enabled, String? reason}) checkbox(WidgetTester tester, String row) {
      final ZsCheckbox box = tester.widget<ZsCheckbox>(
        find.ancestor(of: _id('push-row-$row-check'), matching: find.byType(ZsCheckbox)),
      );
      // A reason disables the control even with a callback (ZsControlCore).
      return (
        value: box.value,
        enabled: box.onChanged != null && box.disabledReason == null,
        reason: box.disabledReason,
      );
    }

    testWidgets('the list section reads BOOKMARKS without a tag', (tester) async {
      final _Rig rig = await open(tester);
      expect(find.text('BOOKMARKS'), findsOneWidget);
      expect(find.text('BOOKMARKS AND TAGS'), findsNothing);
      rig.dispose();
    });

    testWidgets('the list section reads BOOKMARKS AND TAGS once a tag is listed', (tester) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = plan);
      expect(find.text('BOOKMARKS AND TAGS'), findsOneWidget);
      expect(find.text('BOOKMARKS'), findsNothing);
      rig.dispose();
    });

    testWidgets('as jj git push ticks only the bare plan\'s pushed rows and stays bare', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = plan);
      expect(_command(tester), 'jj git push');
      expect(checkbox(tester, 'bookmark-main').value, isTrue);
      for (final row in <String>['fresh', 'side', 'ahead', 'docs', 'fix']) {
        expect(checkbox(tester, 'bookmark-$row').value, isFalse, reason: row);
      }
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('an untracked bookmark that is equal or behind ticks; the footer and Push track it first', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(tester, configure: (sync) => (fake = sync).pushAnswer = plan);
      expect(_id('push-row-bookmark-side-refused'), findsNothing, reason: 'no refusal for a row that ticks');
      await tester.tap(_id('push-row-bookmark-side-check'));
      await tester.pump();
      await tester.tap(_id('push-row-bookmark-ahead-check'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.descendant(
          of: _id('push-row-bookmark-ahead'),
          matching: _line('move forward from kkkkkkkk aaaaaaaaaaaa to llllllll bbbbbbbbbbbb'),
        ),
        findsWidgets,
        reason: 'the local-ahead row\'s remote line, from the bare plan',
      );
      expect(
        _command(tester),
        'jj bookmark track side@origin\n'
        'jj bookmark track ahead@origin\n'
        'jj git push --bookmark main --bookmark side --bookmark ahead',
      );
      expect(
        fake.log.last,
        'jj git push --bookmark main --bookmark side --bookmark ahead (track side@origin ahead@origin) --dry-run',
        reason: 'the check dry-runs the push after the tracking',
      );

      await tester.tap(_id('push-submit'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final List<String> ran = fake.log.where((entry) => !entry.endsWith('--dry-run')).toList();
      expect(ran, <String>[
        'track side@origin',
        'track ahead@origin',
        'jj git push --bookmark main --bookmark side --bookmark ahead',
      ]);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('Push on a row just ticked: the tracking is sent at once, the push once the check ended', (
      tester,
    ) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = plan);
      final Completer<void> check = rig.sync.dryRunGate = Completer<void>();
      await tester.tap(_id('push-row-bookmark-side-check'));
      await tester.pump();
      expect(_command(tester), 'jj bookmark track side@origin\njj git push --bookmark main --bookmark side');
      Iterable<String> sent() => rig.sync.log.where((entry) => !entry.endsWith('--dry-run'));
      await tester.tap(_id('push-submit'));
      await tester.pump();
      expect(sent(), <String>['track side@origin'], reason: 'jj runs it after the dry run');
      rig.sync.dryRunGate = null;
      check.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(sent(), <String>['track side@origin', 'jj git push --bookmark main --bookmark side']);
      rig.dispose();
    });

    testWidgets('an untracked ref the remote is ahead of, or diverged from, cannot be ticked and offers its actions', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(tester, configure: (sync) => (fake = sync).pushAnswer = plan);
      const behind = 'origin’s docs is ahead of yours — there is nothing to push.';
      expect(text(tester, 'push-row-bookmark-docs-untracked'), behind);
      expect(checkbox(tester, 'bookmark-docs'), (value: false, enabled: false, reason: behind));
      expect(find.text('behind'), findsOneWidget);
      expect(_id('push-rename-docs'), findsNothing, reason: 'only a diverged bookmark renames');
      expect(tipOf(tester, _id('push-bring-bookmark-docs')), (
        'Moves your docs forward to origin’s.',
        'jj bookmark track docs@origin',
      ));

      expect(text(tester, 'push-row-bookmark-fix-untracked'), 'origin already has a different fix.');
      expect(tipOf(tester, _id('push-bring-bookmark-fix')), (
        'Your fix then holds both, as a conflict you resolve in the graph.',
        'jj bookmark track fix@origin',
      ));
      expect(checkbox(tester, 'bookmark-fix').enabled, isFalse);
      expect(find.text('diverged'), findsNWidgets(2), reason: 'fix and the tag v1');
      expect(tipOf(tester, _id('push-rename-fix')), (
        'Pushes yours under another name.',
        'jj bookmark rename fix fix-2',
      ));
      expect(_id('push-rename-v1'), findsNothing, reason: 'a tag has no rename');
      expect(tipOf(tester, _id('push-bring-tag-v1')).$2, 'jj tag track v1@origin');

      rig.model.pushSheet!.toggle((kind: PushRefKind.bookmark, name: 'docs'));
      expect(rig.model.pushSheet!.mode, PushMode.bare, reason: 'the blocked row does not tick');

      final int before = fake.log.length;
      await tester.tap(_id('push-bring-bookmark-docs'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log[before], 'track docs@origin');
      expect(fake.log.skip(before + 1), contains('jj git push --dry-run'), reason: 'the sheet re-plans');
      await tester.ensureVisible(_id('push-bring-tag-v1'));
      await tester.pump();
      await tester.tap(_id('push-bring-tag-v1'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log, contains('track tags v1@origin'));
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('Rename mine… opens the name popover; its confirm renames the bookmark and re-plans', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(tester, configure: (sync) => (fake = sync).pushAnswer = plan);
      await tester.tap(_id('push-rename-fix'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final Finder sheet = find.byType(GraphNameSheet);
      expect(sheet, findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark rename fix fix-2',
        reason: 'the proposed name, the one the chip tooltip showed',
      );
      await tester.enterText(find.descendant(of: sheet, matching: find.byType(EditableText)), 'fix-mine');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark rename fix fix-mine',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log, contains('rename fix fix-mine'));
      expect(find.byType(GraphNameSheet), findsNothing);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets("Rename mine… shows the command its popover shows, with jj's quotes only where a name needs them", (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (_) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            untracked('fix/#123', PushUntracked.diverged),
            untracked('ümlaut', PushUntracked.diverged),
          ],
        }),
      );
      expect(tipOf(tester, _id('push-rename-ümlaut')).$2, "jj bookmark rename 'ümlaut' 'ümlaut-2'");
      const command = '''jj bookmark rename '"fix/#123"' '"fix/#123-2"\'''';
      expect(tipOf(tester, _id('push-rename-fix/#123')).$2, command);
      await tester.tap(_id('push-rename-fix/#123'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data, command);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('each bulk chip\'s tooltip says what it picks, then its command', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = plan);
      (String, String?) tip(PushMode mode) => tipOf(tester, _id('push-mode-${mode.name}'));

      expect(tip(PushMode.bare), (
        'What jj git push sends without options: the bookmarks and tags you track, on the commits between origin '
            'and @.',
        'jj git push',
      ));
      expect(tip(PushMode.tracked), (
        'Every bookmark or tag you track that has something to send — on any branch, not only up to @.',
        'jj git push --tracked',
      ));
      expect(tip(PushMode.all), (
        'Every bookmark or tag that has something to send, new ones too — jj tracks them.',
        'jj git push --all',
      ));
      expect(tip(PushMode.deleted), (
        'Deletes on origin the bookmarks and tags you deleted here (only the ones you track).',
        'jj git push --deleted',
      ));
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('with two remotes chosen, each bulk chip\'s command names them', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.names = <String>['origin', 'upstream']);
      await tester.tap(_id('push-remote-upstream'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tipOf(tester, _id('push-mode-tracked')).$2, 'jj git push --remote origin --remote upstream --tracked');
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('a row tracked on one remote and new on the other says why it cannot be ticked, the name without '
        'quotes', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[untracked('fix/#123', PushUntracked.equal)],
            'upstream': <PushRef>[
              pushRef(
                'fix/#123',
                actionKind: PushActionKind.add,
                path: PushPath.skip,
                refusal: const PushRefusal(
                  kind: PushRefusalKind.newRemote,
                  message: 'Refusing to create new remote bookmark "fix/#123"@upstream',
                ),
              ),
            ],
          }),
      );
      await tester.tap(_id('push-remote-upstream'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      const note =
          "fix/#123 is new on upstream: once it tracks fix/#123@origin, jj won't create it on upstream. Push to one "
          'remote at a time.';
      expect(text(tester, 'push-row-bookmark-fix/#123-split'), note);
      expect(checkbox(tester, 'bookmark-fix/#123').reason, note);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('jj\'s default revsets.git-push reads as "between origin and @"', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.config = const PushConfig(gitPushRevset: 'remote_bookmarks(remote=exact:remote)..@'),
      );
      expect(
        tipOf(tester, _id('push-mode-bare')).$1,
        'What jj git push sends without options: the bookmarks you track, on the commits between origin and @.',
      );
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('a configured revsets.git-push is named in the bare chip\'s tooltip', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.config = const PushConfig(gitPushRevset: 'trunk()..@'),
      );
      expect(
        tipOf(tester, _id('push-mode-bare')).$1,
        'What jj git push sends without options: the bookmarks you track, on the commits in trunk()..@.',
      );
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('nothing to push says so, never jj\'s "Nothing changed."', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (_) => pushResult(const <String, List<PushRef>>{}),
      );
      expect(text(tester, 'push-nothing'), 'Nothing to push. Tick a bookmark, or push @ as a new one.');
      expect(find.text('Nothing changed.'), findsNothing);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('nothing to push names a divergent change with its /n, and the check of its row runs with the commit '
        'id', (tester) async {
      final commit = '6f0da20758eb${'0' * 28}';
      final checked = <List<String>>[];
      final _Rig rig = await open(
        tester,
        change: (shown: const ZsChangeId('xsytzwlpqyyrxxymnunsotsyzwqylrpm', prefix: 2, offset: 1), rev: commit),
        configure: (sync) => sync.pushAnswer = (request) {
          if (request.dryRun) {
            checked.add(request.changes);
          }
          return pushResult(const <String, List<PushRef>>{});
        },
      );
      expect(
        paintedMarks(tester, of: _id('push-nothing')),
        contains('Nothing to push. Tick a bookmark, or push *xs*ytzwlp*/1* as a new one.'),
      );
      expect(checked.expand((changes) => changes).toSet(), <String>{commit});
      rig.dispose();
    });

    testWidgets('nothing to push with a change that cannot be pushed offers no change', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (request) => request.changes.isEmpty
            ? pushResult(const <String, List<PushRef>>{})
            : pushResult(<String, List<PushRef>>{
                'origin': <PushRef>[
                  pushRef(
                    'push-ovknlmro',
                    path: PushPath.skip,
                    explicitRefusal: const PushRefusal(
                      kind: PushRefusalKind.newRemote,
                      message: 'Refusing to create new remote bookmark push-ovknlmro@origin',
                    ),
                  ),
                ],
              }),
      );
      expect(rig.model.pushSheet!.changeTickable, isFalse);
      expect(text(tester, 'push-nothing'), 'Nothing to push. Tick a bookmark.');
      rig.dispose();
      semantics.dispose();
    });
  });

  group('Allow, rename and keys', () {
    final PushCommitRejection wipRejection = rejected(<PushRejectReason>[PushRejectReason.noDescription]);
    final PushCommitRejection changeRejection = rejected(<PushRejectReason>[
      PushRejectReason.noDescription,
    ], workingCopy: true);
    const newRemote = PushRefusal(
      kind: PushRefusalKind.newRemote,
      message: 'Refusing to create new remote bookmark fresh@origin',
    );

    /// `main` to push; `wip` skipped by the bulk modes for its commit without a description; `fresh` new (ticked, it
    /// pushes); @ without a description unless [cleanChange]; untracked same-name refs on origin per [untracked].
    PushAnswer answer({bool cleanChange = false, Map<String, PushUntracked> untracked = const {}}) => (request) {
      if (request.changes.isNotEmpty) {
        final bool refused = !cleanChange && !request.allowEmptyDescription;
        return pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[
              pushRef(
                'push-ovknlmro',
                actionKind: PushActionKind.add,
                path: refused ? PushPath.abort : PushPath.push,
                rejection: cleanChange ? null : changeRejection,
              ),
            ],
          },
          created: const <PushCreatedBookmark>[PushCreatedBookmark(name: 'push-ovknlmro', changeId: 'ovknlmro')],
        );
      }
      PushRef blocked(String name, PushUntracked kind) {
        final refusal = PushRefusal(
          kind: PushRefusalKind.remoteUntracked,
          message: 'Non-tracking remote bookmark $name@origin exists',
        );
        return pushRef(
          name,
          actionKind: null,
          path: PushPath.skip,
          untracked: kind,
          refusal: refusal,
          explicitRefusal: refusal,
        );
      }

      return pushResult(<String, List<PushRef>>{
        'origin': <PushRef>[
          if (request.mode == PushMode.custom)
            for (final String name in request.bookmarks) pushRef(name)
          else if (request.mode != PushMode.deleted) ...<PushRef>[
            pushRef('main'),
            pushRef('wip', path: PushPath.skip, rejection: wipRejection),
            if (request.mode == PushMode.bare) ...<PushRef>[
              pushRef(
                'fresh',
                actionKind: PushActionKind.add,
                path: PushPath.skip,
                refusal: newRemote,
              ),
              for (final MapEntry<String, PushUntracked>(:key, :value) in untracked.entries) blocked(key, value),
            ],
          ],
        ],
      });
    };

    Finder allowIn(String row) => find.descendant(of: _id(row), matching: _id('push-allow-emptyDescription'));
    bool chipOn(WidgetTester tester, Finder chip) =>
        tester.widget<ZsChip>(find.ancestor(of: chip, matching: find.byType(ZsChip)).first).on;

    /// The checkbox [id] as the user meets it: ticked, enabled, and the reason it shows.
    ({bool value, bool enabled, String? reason}) box(WidgetTester tester, String id) {
      final SemanticsData data = tester.getSemantics(_id(id)).getSemanticsData();
      final ZsCheckbox widget = tester.widget<ZsCheckbox>(
        find.ancestor(of: _id(id), matching: find.byType(ZsCheckbox)),
      );
      return (
        value: data.flagsCollection.isChecked == CheckedState.isTrue,
        enabled: data.flagsCollection.isEnabled == Tristate.isTrue,
        reason: widget.disabledReason,
      );
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('Allow frees a ref row: its checkbox turns on and enabled, the reason only while disabled', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      expect(box(tester, 'push-row-bookmark-wip-check'), (value: false, enabled: false, reason: wipRejection.message));

      await tester.tap(allowIn('push-row-bookmark-wip'));
      await settle(tester);
      expect(chipOn(tester, allowIn('push-row-bookmark-wip')), isTrue);
      expect(
        box(tester, 'push-row-bookmark-wip-check'),
        (value: true, enabled: true, reason: null),
        reason: 'the bare push sends it with the flag',
      );
      expect(_command(tester), 'jj git push --allow-empty-description');

      // By hand: the first tap leaves it out, the second sends it.
      await tester.tap(_id('push-row-bookmark-wip-check'));
      await settle(tester);
      await tester.tap(_id('push-row-bookmark-wip-check'));
      await settle(tester);
      expect(box(tester, 'push-row-bookmark-wip-check'), (value: true, enabled: true, reason: null));
      expect(_command(tester), 'jj git push --bookmark main --bookmark wip --allow-empty-description');
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('Allow frees the change row: its checkbox ticks and the command carries the flag', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      expect(box(tester, 'push-change-check'), (value: false, enabled: false, reason: changeRejection.message));

      await tester.tap(allowIn('push-change'));
      await settle(tester);
      expect(box(tester, 'push-change-check'), (value: false, enabled: true, reason: null));
      await tester.tap(_id('push-change-check'));
      await settle(tester);
      expect(box(tester, 'push-change-check'), (value: true, enabled: true, reason: null));
      expect(_command(tester), allOf(contains('--change @'), endsWith('--allow-empty-description')));
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('a second tap on Allow takes it back: refusals return and the freed checkboxes turn off', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      await tester.tap(allowIn('push-row-bookmark-wip'));
      await settle(tester);
      await tester.tap(_id('push-row-bookmark-wip-check'));
      await settle(tester);
      await tester.tap(_id('push-row-bookmark-wip-check'));
      await settle(tester);
      await tester.tap(_id('push-change-check'));
      await settle(tester);
      expect(_command(tester), contains('--allow-empty-description'));
      expect(chipOn(tester, allowIn('push-change')), isTrue, reason: 'one flag covers every commit');

      await tester.tap(allowIn('push-row-bookmark-wip'));
      await settle(tester);
      for (final row in <String>['push-row-bookmark-wip', 'push-change']) {
        expect(chipOn(tester, allowIn(row)), isFalse, reason: row);
      }
      expect(
        find.descendant(of: _id('push-row-bookmark-wip'), matching: find.text(wipRejection.message)),
        findsOneWidget,
      );
      expect(find.descendant(of: _id('push-change'), matching: find.text(changeRejection.message)), findsOneWidget);
      expect(box(tester, 'push-row-bookmark-wip-check'), (value: false, enabled: false, reason: wipRejection.message));
      expect(box(tester, 'push-change-check'), (value: false, enabled: false, reason: changeRejection.message));
      expect(_command(tester), 'jj git push --bookmark main');
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('two reasons: a long Allow chip stays and shows on, a second tap takes it back', (tester) async {
      final PushCommitRejection twoReasons = rejected(<PushRejectReason>[
        PushRejectReason.noDescription,
        PushRejectReason.conflicts,
      ]);
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (request) => request.changes.isEmpty
            ? _bare(request)
            : pushResult(
                <String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('push-ovknlmro', path: PushPath.abort, rejection: twoReasons)],
                },
                created: const <PushCreatedBookmark>[PushCreatedBookmark(name: 'push-ovknlmro', changeId: 'ovknlmro')],
              ),
      );
      final Finder description = _id('push-allow-emptyDescription');
      final Finder conflicts = _id('push-allow-conflicts');

      await tester.tap(description);
      await settle(tester);
      expect(description, findsOneWidget);
      expect(conflicts, findsOneWidget);
      expect((chipOn(tester, description), chipOn(tester, conflicts)), (true, false));

      await tester.tap(description);
      await settle(tester);
      expect(chipOn(tester, description), isFalse);
      expect(find.descendant(of: _id('push-change'), matching: find.text(twoReasons.message)), findsOneWidget);
      rig.dispose();
    });

    testWidgets('a row ticked with the pointer: Push keeps the focus, and ↩ pushes it while its check still runs', (
      tester,
    ) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');
      rig.sync.dryRunGate = Completer<void>();
      await tester.tap(_id('push-row-bookmark-fresh-check'));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(rig.sync.pushes, <String>['jj git push --bookmark main --bookmark fresh']);
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await settle(tester);
      rig.dispose();
    });

    group("jj's text of a refused push", () {
      const refusal = 'No luck';
      Finder text(String id, String words) =>
          find.descendant(of: _id(id), matching: find.textContaining(words, findRichText: true));

      /// Pushes with a click; jj answers the dry runs by [plans] and refuses the push.
      Future<void> pushRefused(WidgetTester tester, _Rig rig, PushAnswer plans) async {
        rig.sync.pushAnswer = (request) =>
            request.dryRun ? plans(request) : throw const ZanshinFfiException('jj.invalid_input', refusal);
        await tester.tap(_id('push-submit'));
        await settle(tester);
        expect(text('push-error', refusal), findsOneWidget);
      }

      final PushAnswer plans = answer(cleanChange: true);
      Finder nameField() => find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText));
      final choices = <({String what, PushAnswer plans, String? before, WidgetTesterCallback choose, String command})>[
        (
          what: 'another remote',
          plans: _bare,
          before: null,
          choose: (tester) => tester.tap(_id('push-remote-upstream')),
          command: 'jj git push --remote origin --remote upstream',
        ),
        (
          what: 'a row',
          plans: plans,
          before: null,
          choose: (tester) => tester.tap(_id('push-row-bookmark-fresh-check')),
          command: 'jj git push --bookmark main --bookmark fresh',
        ),
        (
          what: 'a bulk mode',
          plans: plans,
          before: null,
          choose: (tester) => tester.tap(_id('push-mode-tracked')),
          command: 'jj git push --tracked',
        ),
        (
          what: 'Allow',
          plans: plans,
          before: null,
          choose: (tester) => tester.tap(allowIn('push-row-bookmark-wip')),
          command: 'jj git push --allow-empty-description',
        ),
        (
          what: 'the change',
          plans: plans,
          before: null,
          choose: (tester) => tester.tap(_id('push-change-check')),
          command: 'jj git push --bookmark main --change @',
        ),
        (
          what: "the change's name",
          plans: plans,
          before: 'push-change-check',
          choose: (tester) => tester.enterText(nameField(), 'polish'),
          command: 'jj git push --bookmark main --named polish=@',
        ),
      ];
      for (final choice in choices) {
        testWidgets('${choice.what} chosen takes it away, and the new command is checked', (tester) async {
          final _Rig rig = await open(
            tester,
            configure: (sync) => sync
              ..names = <String>['origin', 'upstream']
              ..pushAnswer = choice.plans,
          );
          if (choice.before case final String id) {
            await tester.tap(_id(id));
            await settle(tester);
          }
          await pushRefused(tester, rig, choice.plans);

          final Completer<void> check = rig.sync.dryRunGate = Completer<void>();
          await choice.choose(tester);
          await tester.pump();
          expect(find.text('Checking…'), findsOneWidget);
          expect(_id('push-error'), findsNothing, reason: 'it goes before the dry run answers');
          rig.sync.dryRunGate = null;
          check.complete();
          await settle(tester);
          expect((_command(tester), find.text('Checked with --dry-run').evaluate().length), (choice.command, 1));
          expect(_id('push-error'), findsNothing);
          rig.dispose();
        });
      }

      /// The window over two default remotes, with jj's text of a refused push above the rows and the note that upstream
      /// gets nothing below them. A choice takes both away in one frame while its dry run is out.
      Future<_Rig> openBetweenNotes(WidgetTester tester, {bool change = false}) async {
        GitPushResult originOnly(PushRequest request) {
          final GitPushResult plan = plans(request);
          return pushResult(
            <String, List<PushRef>>{'origin': plan.remotes.single.refs, 'upstream': const <PushRef>[]},
            created: plan.createdBookmarks,
          );
        }

        final _Rig rig = await open(
          tester,
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushRemoteNames = <String>['origin', 'upstream']
            ..pushAnswer = originOnly,
        );
        if (change) {
          await tester.tap(_id('push-change-check'));
          await settle(tester);
        }
        await pushRefused(tester, rig, originOnly);
        expect(_id('push-empty-remotes'), findsOneWidget);
        return rig;
      }

      void expectNoNotes() {
        expect(_id('push-error'), findsNothing);
        expect(_id('push-empty-remotes'), findsNothing);
      }

      testWidgets('a row ticked with Space takes it away and keeps the focus: Space again unticks it', (tester) async {
        final _Rig rig = await openBetweenNotes(tester);
        await tabTo(tester, 'push-row-bookmark-fresh-check');
        rig.sync.dryRunGate = Completer<void>();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(_command(tester), 'jj git push --bookmark main --bookmark fresh');
        expectNoNotes();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(_command(tester), 'jj git push --bookmark main');
        expect(focusedIdentifier(), 'push-row-bookmark-fresh-check');
        rig.dispose();
      });

      testWidgets('the first letter of a name takes it away, and the field takes the next one', (tester) async {
        final _Rig rig = await openBetweenNotes(tester, change: true);
        await tester.tap(nameField());
        await tester.pump();
        rig.sync.dryRunGate = Completer<void>();
        // Not tester.enterText, which connects the field to the keyboard again before each text.
        tester.testTextInput.enterText('p');
        await tester.pump();
        expectNoNotes();
        tester.testTextInput.enterText('po');
        await tester.pump();
        expect(_command(tester), 'jj git push --bookmark main --named po=@');
        rig.dispose();
      });

      testWidgets('a fetch in the project window, after which the window plans again, leaves it', (tester) async {
        final _Rig rig = await open(tester);
        await pushRefused(tester, rig, _bare);
        rig.sync.log.clear();
        unawaited(rig.model.fetch());
        await settle(tester);
        expect(rig.sync.log, containsAllInOrder(<String>['fetch', 'jj git push --dry-run']));
        expect(find.text('Checked with --dry-run'), findsOneWidget);
        expect(text('push-error', refusal), findsOneWidget);
        rig.dispose();
      });

      for (final lands in <bool>[true, false]) {
        testWidgets('a fix-it ${lands ? 'that lands takes it away' : 'that fails leaves it'}', (tester) async {
          final _Rig rig = await open(
            tester,
            configure: (sync) => sync.pushAnswer = answer(
              untracked: <String, PushUntracked>{'docs': PushUntracked.remoteAhead},
            ),
          );
          await pushRefused(
            tester,
            rig,
            // Once tracked, `docs` is where origin has it: nothing to push.
            (request) => answer(
              untracked: <String, PushUntracked>{
                if (!lands || !rig.sync.log.contains('track docs@origin')) 'docs': PushUntracked.remoteAhead,
              },
            )(request),
          );
          rig.sync.trackError = lands ? null : const ZanshinFfiException('jj.invalid_input', 'No such bookmark');
          await tester.tap(_id('push-bring-bookmark-docs'));
          await settle(tester);
          expect(rig.sync.log, contains('track docs@origin'));
          expect(_id('push-row-bookmark-docs'), lands ? findsNothing : findsOneWidget);
          expect((_command(tester), find.text('Checked with --dry-run').evaluate().length), ('jj git push', 1));
          expect(_id('push-error'), lands ? findsNothing : findsOneWidget);
          rig.dispose();
        });
      }
    });

    group('a check that answers late', () {
      const checked = 'Checked with --dry-run';
      const both = 'jj git push --bookmark main --bookmark fresh';
      const onlyMain = 'jj git push --bookmark main';
      const bothError = 'both refused';
      const mainError = 'main refused';

      bool pushOn(WidgetTester tester) =>
          tester.getSemantics(_id('push-submit')).getSemanticsData().flagsCollection.isEnabled == Tristate.isTrue;
      bool checking() => find.text('Checking…').evaluate().isNotEmpty;

      /// The sheet with the check of `main` and `fresh` answered, then `fresh` unticked and the check of `main` alone
      /// held. The checks listed in [errors] by their command fail with its text.
      Future<_Rig> mainHeld(WidgetTester tester, {Map<String, String> errors = const <String, String>{}}) async {
        final PushAnswer plans = answer();
        final _Rig rig = await open(
          tester,
          configure: (sync) => sync.pushAnswer = (request) {
            final String? error = errors[request.command];
            return error == null ? plans(request) : throw ZanshinFfiException('jj.invalid_input', error);
          },
        );
        await tester.tap(_id('push-row-bookmark-fresh-check'));
        await settle(tester);
        expect((_command(tester), find.text(checked).evaluate().length), (both, 1));
        rig.sync.dryRunGate = Completer<void>();
        await tester.tap(_id('push-row-bookmark-fresh-check'));
        await settle(tester);
        expect((_command(tester), pushOn(tester), checking()), (onlyMain, true, true));
        return rig;
      }

      Future<void> answerHeld(WidgetTester tester, _Rig rig) async {
        rig.sync.dryRunGate!.complete();
        rig.sync.dryRunGate = null;
        await settle(tester);
      }

      for (final fails in <bool>[false, true]) {
        testWidgets('the command changed back meanwhile: Push is on and stays on (the late check fails: $fails)', (
          tester,
        ) async {
          final SemanticsHandle semantics = tester.ensureSemantics();
          final _Rig rig = await mainHeld(
            tester,
            errors: <String, String>{if (fails) onlyMain: mainError},
          );
          await tester.tap(_id('push-row-bookmark-fresh-check'));
          await tester.pump();
          expect(_command(tester), both);
          expect(
            (push: pushOn(tester), checking: checking()),
            (push: true, checking: false),
            reason: 'this command is checked already',
          );

          await answerHeld(tester, rig);
          expect(
            (push: pushOn(tester), checking: checking()),
            (push: true, checking: false),
            reason: 'the late check is of another command',
          );
          expect(find.text(mainError), findsNothing);
          await tester.tap(_id('push-submit'));
          await settle(tester);
          expect(rig.sync.pushes, <String>[both]);
          rig.dispose();
          semantics.dispose();
        });
      }

      testWidgets("the command changed back to a refused one meanwhile: jj's error stays and Push is off", (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        final _Rig rig = await mainHeld(tester, errors: <String, String>{both: bothError});
        expect(find.text(bothError), findsNothing, reason: 'the error is of another command');
        await tester.tap(_id('push-row-bookmark-fresh-check'));
        await tester.pump();
        expect(find.text(bothError), findsOneWidget);
        expect((push: pushOn(tester), checking: checking()), (push: false, checking: false));

        await answerHeld(tester, rig);
        expect(find.text(bothError), findsOneWidget);
        expect((push: pushOn(tester), checking: checking()), (push: false, checking: false));
        rig.dispose();
        semantics.dispose();
      });

      for (final fails in <bool>[false, true]) {
        testWidgets('the command is still the one it checks: Push follows it (it fails: $fails)', (tester) async {
          final SemanticsHandle semantics = tester.ensureSemantics();
          final _Rig rig = await mainHeld(
            tester,
            errors: fails ? <String, String>{onlyMain: mainError} : <String, String>{both: bothError},
          );
          await answerHeld(tester, rig);
          expect(pushOn(tester), !fails);
          expect(find.text(mainError), fails ? findsOneWidget : findsNothing);
          expect(find.text(bothError), findsNothing);
          expect(find.text(checked), findsOneWidget);
          rig.dispose();
          semantics.dispose();
        });
      }
    });

    testWidgets('↩ on a row checkbox reached with Tab pushes and leaves the checkbox as it is', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      await tabTo(tester, 'push-row-bookmark-fresh-check');
      expect(box(tester, 'push-row-bookmark-fresh-check').value, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      // The push replaces the rows; that it went as the bare push, without `--bookmark fresh`, shows ↩ left the
      // checkbox unticked.
      expect(rig.sync.pushes, <String>['jj git push']);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('↩ with the focus on Cancel pushes', (tester) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      await tabTo(tester, 'push-cancel');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(rig.sync.pushes, <String>['jj git push']);
      rig.dispose();
    });

    testWidgets('↩ on a row checkbox while the check runs pushes and leaves the checkbox as it is', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer());
      rig.sync.dryRunGate = Completer<void>();
      await tester.tap(_id('push-row-bookmark-fresh-check'));
      await tester.pump();
      await tabTo(tester, 'push-row-bookmark-main-check');
      expect(box(tester, 'push-row-bookmark-main-check').value, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(box(tester, 'push-row-bookmark-main-check').value, isTrue, reason: '↩ is not the checkbox\'s');
      expect(rig.sync.pushes, <String>['jj git push --bookmark main --bookmark fresh']);
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await settle(tester);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('Esc closes the sheet from the name field', (tester) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer(cleanChange: true));
      await tester.tap(_id('push-change-check'));
      await settle(tester);
      await tester.tap(find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText)));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push bookmark name');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(rig.model.pushSheet, isNull);
      rig.dispose();
    });

    testWidgets('a name typed while the check runs keeps focus in the name field, and ↩ there does not push', (
      tester,
    ) async {
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = answer(cleanChange: true));
      await tester.tap(_id('push-change-check'));
      await settle(tester);
      final Finder field = find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText));
      await tester.tap(field);
      await tester.pump();
      rig.sync.dryRunGate = Completer<void>();
      await tester.enterText(field, 'ralph/polish');
      await tester.pump();
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await settle(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push bookmark name');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(rig.sync.pushes, isEmpty);
      rig.dispose();
    });

    testWidgets('while a fix-it runs the remote, mode and Allow chips and the change checkbox are off', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..pushAnswer = answer(
            cleanChange: true,
            untracked: <String, PushUntracked>{'docs': PushUntracked.remoteAhead},
          )
          ..trackGate = Completer<void>(),
      );
      const controls = <String>[
        'push-remote-origin',
        'push-remote-upstream',
        'push-mode-bare',
        'push-mode-tracked',
        'push-mode-all',
        'push-mode-deleted',
        'push-allow-emptyDescription',
        'push-change-check',
      ];
      for (final id in controls) {
        expect(tester.getSemantics(_id(id)), isSemantics(isEnabled: true), reason: '$id before');
      }
      await tester.tap(_id('push-bring-bookmark-docs'));
      await tester.pump();
      for (final id in controls) {
        expect(tester.getSemantics(_id(id)), isSemantics(isEnabled: false), reason: id);
      }
      rig.sync.trackGate!.complete();
      await settle(tester);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('a rename confirmed while the sheet re-plans runs, and the sheet re-plans after it', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) =>
            sync.pushAnswer = answer(untracked: <String, PushUntracked>{'fix': PushUntracked.diverged}),
      );
      await tester.tap(_id('push-rename-fix'));
      await settle(tester);
      await tester.enterText(
        find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(EditableText)),
        'mine',
      );
      await tester.pump();
      rig.sync.dryRunGate = Completer<void>();
      unawaited(rig.model.pushSheet!.replan());
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(rig.sync.log, contains('rename fix mine'));
      final int renamed = rig.sync.log.indexOf('rename fix mine');
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await settle(tester);
      expect(rig.sync.log.skip(renamed + 1), contains('jj git push --dry-run'), reason: 'the sheet re-plans');
      expect(rig.model.pushSheet!.phase, PushSheetPhase.ready);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('Rename mine… confirms its proposed name with ↩', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) =>
            sync.pushAnswer = answer(untracked: <String, PushUntracked>{'fix': PushUntracked.diverged}),
      );
      await tester.tap(_id('push-rename-fix'));
      await settle(tester);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(rig.sync.log, contains('rename fix fix-2'));
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('the rename popover reopened for another row while it fades shows that row\'s name', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = answer(
          untracked: <String, PushUntracked>{'fix': PushUntracked.diverged, 'feat': PushUntracked.diverged},
        ),
      );
      await tester.tap(_id('push-rename-fix'));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.tap(_id('push-rename-feat'));
      await settle(tester);
      expect(tester.widget<EditableText>(find.byType(EditableText).last).controller.text, 'feat-2');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark rename feat feat-2',
      );
      rig.dispose();
      semantics.dispose();
    });

    group('a line says what the push does to the ref on its remote', () {
      const from = 'kkkkkkkk aaaaaaaaaaaa';
      const to = 'llllllll bbbbbbbbbbbb';

      /// The texts of the row [id] after its name, which VoiceOver reads too, and the colour of each that names a commit.
      List<(String, Color?)> linesOf(WidgetTester tester, String id) {
        final lines = <(String, Color?)>[
          for (final RichText(:InlineSpan text) in tester.widgetList<RichText>(
            find.descendant(of: _id(id), matching: find.byType(RichText)),
          ))
            (_spaced(text.toPlainText()), text.toPlainText().contains(RegExp('[ab]{12}')) ? text.style?.color : null),
        ];
        expect(_spaced(tester.getSemantics(_id(id)).label).split('\n'), <String>[
          for (final (String text, _) in lines) text,
        ]);
        return lines.sublist(1);
      }

      testWidgets(
        'new and deleted on the remote, a move in jj\'s words, in the colour of its kind; with several remotes '
        'the remote stands once, at the start',
        (tester) async {
          final SemanticsHandle semantics = tester.ensureSemantics();
          final _Rig rig = await open(
            tester,
            configure: (sync) => sync
              ..names = <String>['origin', 'upstream']
              ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
                for (final String remote in request.remotes ?? const <String>['origin'])
                  remote: <PushRef>[
                    if (request.mode == PushMode.bare) ...<PushRef>[
                      // Upstream has only the ref that is deleted here.
                      for (final PushActionKind kind in PushActionKind.values)
                        pushRef(
                          kind.name,
                          actionKind: remote == 'origin' || kind == PushActionKind.delete ? kind : PushActionKind.add,
                        ),
                      pushRef('v1', kind: PushRefKind.tag, actionKind: PushActionKind.add),
                    ],
                  ],
              }),
          );
          final ZsColors colors = ZsColors.of(tester.element(find.byType(PushSheet)));
          final moves = <(PushActionKind, Color)>[
            (PushActionKind.forward, colors.textMuted),
            (PushActionKind.backward, colors.warn),
            (PushActionKind.sideways, colors.warn),
          ];
          expect(linesOf(tester, 'push-row-bookmark-add'), <(String, Color?)>[('new on origin, at $to', colors.add)]);
          expect(linesOf(tester, 'push-row-tag-v1'), <(String, Color?)>[
            ('TAG', null),
            ('new on origin, at $to', colors.add),
          ]);
          expect(linesOf(tester, 'push-row-bookmark-delete'), <(String, Color?)>[
            ('delete on origin, was at $from', colors.warn),
          ]);
          for (final (PushActionKind kind, Color color) in moves) {
            expect(linesOf(tester, 'push-row-bookmark-${kind.name}'), <(String, Color?)>[
              ('move ${kind.name} from $from to $to', color),
            ]);
          }

          await tester.tap(_id('push-remote-upstream'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(linesOf(tester, 'push-row-bookmark-add'), <(String, Color?)>[
            ('origin', null),
            ('new, at $to', colors.add),
            ('upstream', null),
            ('new, at $to', colors.add),
          ]);
          expect(linesOf(tester, 'push-row-bookmark-delete'), <(String, Color?)>[
            ('origin', null),
            ('delete, was at $from', colors.warn),
            ('upstream', null),
            ('delete, was at $from', colors.warn),
          ]);
          for (final (PushActionKind kind, Color color) in moves) {
            expect(linesOf(tester, 'push-row-bookmark-${kind.name}'), <(String, Color?)>[
              ('origin', null),
              ('move ${kind.name} from $from to $to', color),
              ('upstream', null),
              ('new, at $to', colors.add),
            ]);
          }
          rig.dispose();
          semantics.dispose();
        },
      );

      testWidgets('once the push failed in part, the lines stay beside what became of each ref', (tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        GitPushResult answer({required bool ran}) => pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[
              pushRef(
                'fresh',
                actionKind: PushActionKind.add,
                status: ran ? PushRefStatus.pushed : PushRefStatus.notReached,
              ),
              pushRef(
                'old',
                actionKind: PushActionKind.delete,
                status: ran ? PushRefStatus.remoteRejected : PushRefStatus.notReached,
              ),
              pushRef('main', status: ran ? PushRefStatus.leaseRejected : PushRefStatus.notReached),
            ],
          },
          recorded: ran,
          failure: ran
              ? const PushFailure(kind: PushFailureKind.someRefsFailed, message: 'Failed to push some bookmarks')
              : null,
        );
        final _Rig rig = await open(
          tester,
          configure: (sync) => sync.pushAnswer = (request) => answer(ran: !request.dryRun),
        );
        await tester.tap(_id('push-submit'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(rig.model.pushSheet!.phase, PushSheetPhase.done);
        final ZsColors colors = ZsColors.of(tester.element(find.byType(PushSheet)));
        expect(linesOf(tester, 'push-result-bookmark-fresh'), <(String, Color?)>[
          ('new on origin, at $to', colors.add),
          ('pushed', null),
        ]);
        expect(linesOf(tester, 'push-result-bookmark-old'), <(String, Color?)>[
          ('delete on origin, was at $from', colors.warn),
          ('rejected', null),
        ]);
        expect(linesOf(tester, 'push-result-bookmark-main'), <(String, Color?)>[
          ('move forward from $from to $to', colors.textMuted),
          ('moved on origin', null),
        ]);
        rig.dispose();
        semantics.dispose();
      });
    });
  });

  group('a bookmark or a tag deleted here', () {
    const at = 'kkkkkkkk aaaaaaaaaaaa';
    const rows = <String>[
      'bookmark-away',
      'bookmark-b1',
      'bookmark-b2',
      'bookmark-b3',
      'bookmark-b4',
      'bookmark-solo',
      'tag-v0',
    ];

    /// `away` and the tag `v0` are deleted here, and `solo`, which only origin has; `b1` and `b2` moved, `b3` and `b4`
    /// are new. As jj: the bare push names no deleted ref, Tracked and All skip one with a warning, and Deleted and
    /// naming it delete it.
    GitPushResult plan(PushRequest request, List<String> remotes) {
      final named = request.mode == PushMode.custom;
      PushRef? deleted(String name, {PushRefKind kind = PushRefKind.bookmark}) => switch (request.mode) {
        PushMode.bare => null,
        PushMode.deleted || PushMode.custom => pushRef(name, kind: kind, actionKind: PushActionKind.delete),
        PushMode.tracked || PushMode.all => pushRef(
          name,
          kind: kind,
          actionKind: PushActionKind.delete,
          path: PushPath.skip,
          refusal: PushRefusal(
            kind: PushRefusalKind.deleted,
            message: 'Refusing to push deleted ${kind.name} $name',
            hint: kind == PushRefKind.tag
                ? 'Push deleted tags with --deleted.'
                : 'Push deleted bookmarks with --deleted or forget the bookmark to suppress this warning.',
          ),
        ),
      };
      PushRef? moved(String name) => request.mode == PushMode.deleted ? null : pushRef(name);
      PushRef? fresh(String name, String remote) => switch (request.mode) {
        PushMode.tracked || PushMode.deleted => null,
        PushMode.all || PushMode.custom => pushRef(name, actionKind: PushActionKind.add),
        PushMode.bare => pushRef(
          name,
          actionKind: PushActionKind.add,
          path: PushPath.skip,
          refusal: PushRefusal(
            kind: PushRefusalKind.newRemote,
            message: 'Refusing to create new remote bookmark $name@$remote',
          ),
        ),
      };
      return pushResult(<String, List<PushRef>>{
        for (final remote in remotes)
          remote: <PushRef>[
            for (final PushRef? ref in <PushRef?>[
              deleted('away'),
              moved('b1'),
              moved('b2'),
              fresh('b3', remote),
              fresh('b4', remote),
              if (remote == 'origin') deleted('solo'),
              deleted('v0', kind: PushRefKind.tag),
            ])
              if (ref != null && (!named || request.bookmarks.contains(ref.name) || request.tags.contains(ref.name)))
                ref,
          ],
      });
    }

    Future<void> tap(WidgetTester tester, String id) async {
      await tester.tap(_id(id));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// The window with [plan] over [remotes], in [mode].
    Future<_Rig> openIn(
      WidgetTester tester,
      PushMode mode, {
      List<String> remotes = const <String>['origin'],
    }) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..names = remotes
          ..pushRemoteNames = remotes
          ..pushAnswer = ((request) => plan(request, request.remotes ?? remotes))
          ..bookmarkRows = <Bookmark>[
            localRow('away', null, synced: false),
            for (final name in <String>['b1', 'b2', 'b3', 'b4']) localRow(name, 'l' * 32, synced: false),
            localRow('solo', null, synced: false),
          ],
      );
      await tap(tester, 'push-mode-${mode.name}');
      return rig;
    }

    /// Every text of the row [id], as VoiceOver reads it.
    List<String> textsOf(WidgetTester tester, String id) => <String>[
      for (final RichText(:InlineSpan text) in tester.widgetList<RichText>(
        find.descendant(of: _id('push-row-$id'), matching: find.byType(RichText)),
      ))
        _spaced(text.toPlainText()),
    ];

    for (final mode in <PushMode>[PushMode.bare, PushMode.tracked, PushMode.all, PushMode.deleted]) {
      testWidgets(
        '${mode.name}: its row has its name and what the push does on each remote that has it, nothing else',
        (
          tester,
        ) async {
          final _Rig rig = await openIn(tester, mode);
          expect(textsOf(tester, 'bookmark-away'), <String>['away', 'delete on origin, was at $at']);
          expect(textsOf(tester, 'tag-v0'), <String>['v0', 'TAG', 'delete on origin, was at $at']);
          expect(find.descendant(of: _id('push-row-bookmark-away'), matching: find.byType(ZsChip)), findsNothing);
          rig.dispose();
          await tester.pumpWidget(const SizedBox());

          final _Rig two = await openIn(tester, mode, remotes: <String>['origin', 'upstream']);
          const onBoth = <String>['origin', 'delete, was at $at', 'upstream', 'delete, was at $at'];
          expect(textsOf(tester, 'bookmark-away'), <String>['away', ...onBoth]);
          expect(textsOf(tester, 'tag-v0'), <String>['v0', 'TAG', ...onBoth]);
          expect(
            textsOf(tester, 'bookmark-solo'),
            <String>['solo', 'origin', 'delete, was at $at', 'upstream', '', 'not sent'],
            reason: 'upstream has nothing to delete',
          );
          two.dispose();
        },
      );

      testWidgets(
        '${mode.name}: ticking or unticking another row, then this one, moves no row; the command names what is '
        'ticked',
        (tester) async {
          List<double> tops() => <double>[for (final id in rows) tester.getRect(_id('push-row-$id')).top];
          final (String first, String second) = switch (mode) {
            PushMode.all => (
              '--bookmark b1 --bookmark b2 --bookmark b4',
              '--bookmark away --bookmark b1 --bookmark b2 '
                  '--bookmark b4',
            ),
            PushMode.deleted => (
              '--bookmark away --bookmark b3 --bookmark solo --tag v0',
              '--bookmark b3 --bookmark solo --tag v0',
            ),
            _ => (
              '--bookmark b1 --bookmark b2 --bookmark b3',
              '--bookmark away --bookmark b1 --bookmark b2 '
                  '--bookmark b3',
            ),
          };
          for (final remotes in <List<String>>[
            <String>['origin'],
            <String>['origin', 'upstream'],
          ]) {
            final _Rig rig = await openIn(tester, mode, remotes: remotes);
            final List<double> before = tops();
            await tap(tester, 'push-row-bookmark-b3-check');
            expect(_command(tester), 'jj git push $first');
            expect(tops(), before, reason: '$remotes');
            await tap(tester, 'push-row-bookmark-away-check');
            expect(_command(tester), 'jj git push $second');
            expect(tops(), before, reason: '$remotes');
            rig.dispose();
            await tester.pumpWidget(const SizedBox());
          }
        },
      );
    }

    testWidgets('VoiceOver reads its name and its line, and whether it is ticked', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await openIn(tester, PushMode.all);
      for (final ticked in <bool>[false, true]) {
        if (ticked) {
          await tap(tester, 'push-row-bookmark-away-check');
        }
        expect(
          _spaced(tester.getSemantics(_id('push-row-bookmark-away')).label),
          'away\ndelete on origin, was at $at',
        );
        expect(
          tester.getSemantics(_id('push-row-bookmark-away-check')),
          isSemantics(label: 'away', hasCheckedState: true, isChecked: ticked, isEnabled: true, hasTapAction: true),
        );
      }
      rig.dispose();
      semantics.dispose();
    });
  });

  group('a line that does not fit in one row', () {
    const from = 'kkkkkkkk aaaaaaaaaaaa';
    const to = 'llllllll bbbbbbbbbbbb';
    const move = <String>['move forward from $from', 'to $to'];

    /// The rows in which [text] is drawn, each with its place; an open direction as "…". What an ellipsis cuts is
    /// drawn in none.
    List<(String, Rect)> drawnRows(RenderParagraph text) {
      final rows = <double, (String, Rect)>{};
      final String plain = text.text.toPlainText();
      for (var i = 0; i < plain.length; i++) {
        final List<TextBox> boxes = text.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1),
          boxHeightStyle: BoxHeightStyle.max,
        );
        if (boxes.firstOrNull?.toRect() case final Rect box) {
          final (String before, Rect place) = rows[box.top] ?? ('', box);
          rows[box.top] = ('$before${plain[i]}', place.expandToInclude(box));
        }
      }
      return <(String, Rect)>[
        for (final (String row, Rect place) in rows.values)
          (
            _spaced(row).trim().replaceAll(String.fromCharCode(PlaceholderSpan.placeholderCodeUnit), '…'),
            place.shift(text.localToGlobal(Offset.zero)),
          ),
      ];
    }

    /// The rows of each text of the row [id] after its name.
    List<List<(String, Rect)>> drawn(WidgetTester tester, String id) => <List<(String, Rect)>>[
      for (final RenderParagraph text in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: _id(id), matching: find.byType(RichText)),
      ))
        drawnRows(text),
    ].sublist(id.contains('tag') ? 2 : 1);

    List<List<String>> textsIn(List<List<(String, Rect)>> texts) => <List<String>>[
      for (final List<(String, Rect)> rows in texts) <String>[for (final (String row, _) in rows) row],
    ];

    /// The window [width] wide over [remotes], its dry runs held out. Every remote has the bookmark `main` a commit
    /// behind, `old`, which is deleted here, and the tag `v1` on another commit, so no list tells where the tag moves.
    /// The first remote moved `main` and `v1` meanwhile and rejects `old`. With [divergent] `main` is sideways of every
    /// remote's, and both changes are divergent: no id of 8 characters makes a longer line.
    Future<_Rig> opening(WidgetTester tester, List<String> remotes, {double? width, bool divergent = false}) async {
      useShellWindow(tester);
      await loadAppFonts(tester);
      final rig = _Rig(
        width: width,
        configure: (sync) => sync
          ..names = remotes
          ..pushRemoteNames = remotes
          ..dryRunGate = Completer<void>()
          ..bookmarkRows = <Bookmark>[
            localRow('main', 'l' * 32, synced: false, commit: 'b' * 40, offset: divergent ? 0 : null),
            localRow('old', null, synced: false),
            for (final remote in remotes) ...<Bookmark>[
              remoteRow(
                'main',
                remote,
                'k' * 32,
                synced: false,
                commit: 'a' * 40,
                ahead: divergent ? _one : _none,
                behind: _one,
                offset: divergent ? 1 : null,
              ),
              remoteRow('old', remote, 'k' * 32, synced: false, commit: 'a' * 40),
            ],
          ]
          ..tagRows = <Tag>[
            localTag('v1', 'l' * 32, commit: 'b' * 40),
            for (final remote in remotes) remoteTag('v1', remote, 'k' * 32, commit: 'a' * 40),
          ]
          ..pushAnswer = (request) {
            final bool ran = !request.dryRun;
            PushRef ref(String name, String remote, PushRefStatus first, {PushRefKind kind = PushRefKind.bookmark}) =>
                pushRef(
                  name,
                  kind: kind,
                  actionKind: switch (name) {
                    'old' => PushActionKind.delete,
                    'main' when divergent => PushActionKind.sideways,
                    _ => PushActionKind.forward,
                  },
                  beforeChangeOffset: name == 'main' && divergent ? 1 : null,
                  afterChangeOffset: name == 'main' && divergent ? 0 : null,
                  status: !ran
                      ? PushRefStatus.notReached
                      : remote == remotes.first
                      ? first
                      : PushRefStatus.pushed,
                );
            return pushResult(
              <String, List<PushRef>>{
                for (final remote in remotes)
                  remote: <PushRef>[
                    if (request.mode != PushMode.deleted) ref('main', remote, PushRefStatus.leaseRejected),
                    if (request.mode == PushMode.deleted || ran) ref('old', remote, PushRefStatus.remoteRejected),
                    if (request.mode != PushMode.deleted)
                      ref('v1', remote, PushRefStatus.leaseRejected, kind: PushRefKind.tag),
                  ],
              },
              recorded: ran,
              failure: ran
                  ? const PushFailure(kind: PushFailureKind.someRefsFailed, message: 'Failed to push some bookmarks')
                  : null,
            );
          },
      );
      await tester.pumpWidget(rig.host());
      rig.model.openPush();
      await tester.pump();
      await tester.pump();
      return rig;
    }

    /// Answers the dry runs.
    Future<void> answer(WidgetTester tester, _Rig rig) async {
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> push(WidgetTester tester) async {
      await tester.tap(_id('push-submit'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('a move breaks before "to", which stands under "move", beside its remote and before what became of it: '
        'from the first frame on, with the dry runs and after the push', (tester) async {
      final _Rig rig = await opening(tester, <String>['origin', 'upstream']);

      /// The line of the row [id] on origin shows [text], beside "origin" and [pill].
      void expectLine(String id, List<String> text, {String? pill}) {
        final List<List<(String, Rect)>> texts = drawn(tester, id);
        expect(textsIn(texts).take(pill == null ? 2 : 3), <List<String>>[
          <String>['origin'],
          text,
          if (pill != null) <String>[pill],
        ], reason: id);
        final [(_, Rect first), (_, Rect second)] = texts[1];
        expect(second.left, moreOrLessEquals(first.left, epsilon: .5), reason: id);
        expect(second.top, moreOrLessEquals(first.bottom, epsilon: .5), reason: id);
        for (final beside in <int>[0, if (pill != null) 2]) {
          expect(texts[beside].single.$2.top, moreOrLessEquals(first.top, epsilon: .5), reason: id);
        }
        if (pill != null) {
          expect(texts[2].single.$2.left, greaterThan(first.right), reason: id);
        }
      }

      const open = <String>['move … from $from', 'to $to'];
      expectLine('push-early-bookmark-main', move);
      expectLine('push-early-tag-v1', open);
      expect(find.byType(ZsSkeleton), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(ZsSkeleton), findsWidgets);
      expectLine('push-early-tag-v1', open);

      final before = <double>[
        for (final id in <String>['bookmark-main', 'bookmark-old', 'tag-v1']) tester.getRect(_id('push-early-$id')).top,
      ];
      await answer(tester, rig);
      expectLine('push-row-bookmark-main', move);
      expectLine('push-row-tag-v1', move);
      expect(<double>[
        for (final id in <String>['bookmark-main', 'bookmark-old', 'tag-v1']) tester.getRect(_id('push-row-$id')).top,
      ], before);

      await push(tester);
      expectLine('push-result-bookmark-main', move, pill: 'moved on origin');
      expectLine('push-result-tag-v1', move, pill: 'moved on origin');
      rig.dispose();
    });

    testWidgets('the longest move, sideways between two divergent changes, breaks nowhere but before "to", at every '
        'width, and stays in one row as soon as it fits', (tester) async {
      const longest = <String>['move sideways from kkkkkkkk/1 aaaaaaaaaaaa', 'to llllllll/0 bbbbbbbbbbbb'];
      // With "origin" and its gap the line is 505 wide, and 91 of the window are not its own.
      for (final width in <double>[560, 575, 594, 598, 760]) {
        final _Rig rig = await opening(tester, <String>['origin', 'upstream'], width: width, divergent: true);
        final rows = width < 596 ? longest : <String>[longest.join(' ')];
        expect(textsIn(drawn(tester, 'push-early-bookmark-main'))[1], rows, reason: 'early, $width');
        final double height = tester.getSize(_id('push-early-bookmark-main')).height;
        await answer(tester, rig);
        expect(textsIn(drawn(tester, 'push-row-bookmark-main'))[1], rows, reason: '$width');
        expect(tester.getSize(_id('push-row-bookmark-main')).height, height, reason: '$width');
        await push(tester);
        // "moved on origin" takes the room of the second half at any of these widths but the last.
        expect(
          textsIn(drawn(tester, 'push-result-bookmark-main'))[1],
          width == 760 ? rows : longest,
          reason: 'result, $width',
        );
        rig.dispose();
        await tester.pumpWidget(const SizedBox());
      }
    });

    for (final (String remote, bool above) in <(String, bool)>[
      ('ralph-bergmann', false),
      ('ralphbergmannsecondmirror', false),
      // So long that it is the place of an open direction that takes the last room.
      ('ralphbergmannmirrorofallmyproject', true),
    ]) {
      testWidgets('with a remote named "$remote" the result has a row of its own, at the right, and the name '
          '${above ? 'one above the line' : 'stays before the line'}', (tester) async {
        final _Rig rig = await opening(tester, <String>[remote, 'upstream']);
        List<Rect> placesOf(String id, {String direction = 'forward', String? pill}) {
          final List<List<(String, Rect)>> texts = drawn(tester, id);
          final start = 'move $direction from $from';
          expect(textsIn(texts).take(pill == null ? 2 : 3), <List<String>>[
            <String>[remote],
            // Below its remote the line has the whole row and fits.
            if (above) <String>['$start to $to'] else <String>[start, 'to $to'],
            if (pill != null) <String>[pill],
          ], reason: id);
          final Rect name = texts[0].single.$2;
          final Rect first = texts[1].first.$2;
          expect(name.top, above ? lessThan(first.top) : moreOrLessEquals(first.top, epsilon: .5));
          expect(first.left, above ? moreOrLessEquals(name.left, epsilon: .5) : greaterThan(name.right));
          return <Rect>[texts[1].last.$2, if (pill != null) texts[2].single.$2];
        }

        placesOf('push-early-bookmark-main');
        placesOf('push-early-tag-v1', direction: '…');
        await answer(tester, rig);
        placesOf('push-row-bookmark-main');
        await push(tester);
        final [Rect last, Rect pill] = placesOf('push-result-bookmark-main', pill: 'moved on $remote');
        expect(pill.top, greaterThanOrEqualTo(last.bottom - .5));
        expect(
          pill.right,
          moreOrLessEquals(tester.getRect(_id('push-result-bookmark-main')).right - 10, epsilon: .5),
        );
        rig.dispose();
      });
    }

    testWidgets('a remote name wider than the row breaks too, and so does the result with it', (tester) async {
      final String remote = 'mirror' * 18;
      final _Rig rig = await opening(tester, <String>[remote, 'upstream']);
      await answer(tester, rig);
      await push(tester);
      final List<List<String>> texts = textsIn(drawn(tester, 'push-result-bookmark-main'));
      expect(texts[0].join(), remote);
      expect(texts[1], <String>[move.join(' ')]);
      expect(texts[2].join(' ').replaceAll(' ', ''), 'movedon$remote');
      rig.dispose();
    });

    testWidgets('a sentence breaks between its words, and a change id stays with its commit id', (tester) async {
      const remote = 'ralphbergmannmirrorforeveryrepositoryofmine';
      final _Rig rig = await opening(tester, <String>[remote]);
      const sentence = <String>['delete on $remote, was at', from];
      expect(textsIn(drawn(tester, 'push-early-bookmark-old')), <List<String>>[sentence]);
      await answer(tester, rig);
      expect(textsIn(drawn(tester, 'push-row-bookmark-old')), <List<String>>[sentence]);
      rig.dispose();
    });

    for (final (String name, List<String> remotes, double? width) in <(String, List<String>, double?)>[
      ('with one remote', <String>['origin'], null),
      ('with two remotes in a wide window', <String>['origin', 'upstream'], 760),
    ]) {
      testWidgets('$name it fits and stays in one row', (tester) async {
        final _Rig rig = await opening(tester, remotes, width: width);
        void expectOneRow(String id, String text) => expect(
          textsIn(drawn(tester, id)).take(remotes.length == 1 ? 1 : 2),
          <List<String>>[
            if (remotes.length > 1) <String>['origin'],
            <String>[text],
          ],
          reason: id,
        );
        expectOneRow('push-early-bookmark-main', move.join(' '));
        expectOneRow('push-early-tag-v1', 'move … from $from to $to');
        await answer(tester, rig);
        expectOneRow('push-row-bookmark-main', move.join(' '));
        expectOneRow('push-row-bookmark-old', 'delete${remotes.length == 1 ? ' on origin' : ''}, was at $from');
        rig.dispose();
      });
    }
  });

  testWidgets('the Fetch tooltip has no shortcut; a stale working copy disables both with its reason', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    useShellWindow(tester);
    final rig = _Rig();
    await tester.pumpWidget(rig.host());
    await tester.pump();
    final Finder fetchButton = _id('sync-fetch');
    final ZsTooltip fetch = tester.widget<ZsTooltip>(
      find.ancestor(of: fetchButton, matching: find.byType(ZsTooltip)).first,
    );
    expect(fetch.shortcut, isNull);
    expect(fetch.cmd, 'jj git fetch');
    expect(tester.getSemantics(fetchButton), isSemantics(isEnabled: true));

    rig.graph.init(ScriptedGraphSource()..respond = (_) => throw staleError('stale'));
    await tester.pump();
    await tester.pump();
    expect(rig.model.stale, isTrue);
    for (final id in <String>['sync-fetch', 'sync-push']) {
      final ZsIconButton button = tester.widget<ZsIconButton>(
        find.ancestor(of: _id(id), matching: find.byType(ZsIconButton)).first,
      );
      expect(button.onPressed, isNull, reason: id);
      expect(button.disabledReason, 'Working copy is stale', reason: id);
    }
    rig.dispose();
    semantics.dispose();
  });

  testWidgets('the island shows the poll badge, the changes per remote, the fetch progress, and "No remote"', (
    tester,
  ) async {
    useShellWindow(tester);
    ZsIconButton button(String id) =>
        tester.widget<ZsIconButton>(find.ancestor(of: _id(id), matching: find.byType(ZsIconButton)).first);
    ZsTooltip tip(String id) =>
        tester.widget<ZsTooltip>(find.ancestor(of: _id(id), matching: find.byType(ZsTooltip)).first);
    RemoteRefChange moved(String name) => RemoteRefChange(
      kind: RemoteRefKind.bookmark,
      name: name,
      change: RemoteRefChangeKind.moved,
      oldCommitIds: const <String>['a'],
      newCommitId: 'b',
    );
    final rig = _Rig(
      poll: RemotePollSetting.fiveMinutes,
      configure: (sync) => sync.changes['origin'] = <RemoteRefChange>[moved('main'), moved('x')],
    );
    await tester.pumpWidget(rig.host());
    await tester.pump();
    await rig.model.poll();
    await tester.pump();
    final ZsIconButton fetchAfterPoll = button('sync-fetch');
    expect(fetchAfterPoll.badge, 2);
    final ZsTooltip tipAfterPoll = tip('sync-fetch');
    expect(
      tipAfterPoll.message,
      'Downloads new commits and bookmarks from origin; your own changes stay as they are.\nmain, x changed on origin',
    );

    rig.sync.fetchGate = Completer<void>();
    final Future<void> fetch = rig.model.fetch();
    await tester.pump();
    rig.sync.emitProgress(const ProgressEvent(1, 'fetch', 0.4, ''));
    await tester.pump();
    final ZsIconButton fetchWhileFetching = button('sync-fetch');
    expect(fetchWhileFetching.busy, isTrue);
    final ZsTooltip tipWhileFetching = tip('sync-fetch');
    expect(tipWhileFetching.message, 'Fetching… 40%\nClick to stop.');
    rig.sync.fetchGate!.complete();
    await fetch;
    await tester.pump();
    final ZsIconButton fetchAfterFetch = button('sync-fetch');
    expect(fetchAfterFetch.busy, isFalse);
    rig.dispose();
    await tester.pumpWidget(const SizedBox());

    final none = _Rig(
      configure: (sync) => sync
        ..fetchRemoteNames = <String>[]
        ..pushRemoteNames = <String>[]
        ..names = <String>[],
    );
    await tester.pumpWidget(none.host());
    await tester.pump();
    for (final id in <String>['sync-fetch', 'sync-push']) {
      final ZsIconButton disabled = button(id);
      expect(disabled.onPressed, isNull, reason: id);
      expect(disabled.disabledReason, 'No remote', reason: id);
    }
    none.dispose();
  });

  group('why Fetch or Push is disabled', () {
    const unreadable = 'The remotes could not be read';
    const fetchTip = 'Downloads new commits and bookmarks; your own changes stay as they are.\njj git fetch';
    const pushTip = 'Choose what to push\njj git push';
    const fetchOrigin =
        'Downloads new commits and bookmarks from origin; your own changes stay as they are.\njj git fetch';
    const pushOrigin = 'Choose what to push to origin\njj git push';

    Future<_Rig> pump(
      WidgetTester tester,
      ValueChanged<FakeRemoteSync> configure, {
      RemotePollSetting poll = RemotePollSetting.off,
    }) async {
      useShellWindow(tester);
      final rig = _Rig(configure: configure, poll: poll);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      return rig;
    }

    void none(FakeRemoteSync sync) => sync
      ..fetchRemoteNames = <String>[]
      ..pushRemoteNames = <String>[]
      ..names = <String>[];

    for (final (String name, ValueChanged<FakeRemoteSync> configure, _Heard fetch, _Heard push)
        in <(String, ValueChanged<FakeRemoteSync>, _Heard, _Heard)>[
          (
            'jj refuses every read',
            (sync) => sync.remotesError = _broken,
            (enabled: false, reason: unreadable, tooltip: fetchTip),
            (enabled: false, reason: unreadable, tooltip: pushTip),
          ),
          (
            'the project has no remote',
            none,
            (enabled: false, reason: 'No remote', tooltip: fetchTip),
            (enabled: false, reason: 'No remote', tooltip: pushTip),
          ),
          (
            'the project has no Git backend',
            (sync) => sync.remotesError = const ZanshinFfiException('jj.not_a_git_repo'),
            (enabled: false, reason: 'No remote', tooltip: fetchTip),
            (enabled: false, reason: 'No remote', tooltip: pushTip),
          ),
          (
            'the project has remotes, none of them the default',
            (sync) => sync
              ..fetchRemoteNames = <String>[]
              ..pushRemoteNames = <String>[]
              ..names = <String>['fork', 'mirror'],
            (enabled: false, reason: 'No default remote to fetch from', tooltip: fetchTip),
            (enabled: true, reason: '', tooltip: pushTip),
          ),
          (
            'jj refuses only the default fetch remotes',
            (sync) => sync.fetchRemotesError = _broken,
            (enabled: false, reason: unreadable, tooltip: fetchTip),
            (enabled: true, reason: '', tooltip: pushOrigin),
          ),
          (
            "jj refuses only the remotes' names, without a default",
            (sync) => sync
              ..fetchRemoteNames = <String>[]
              ..pushRemoteNames = <String>[]
              ..namesError = _broken,
            (enabled: false, reason: unreadable, tooltip: fetchTip),
            (enabled: false, reason: unreadable, tooltip: pushTip),
          ),
          (
            "jj refuses only the remotes' names, with a default",
            (sync) => sync.namesError = _broken,
            (enabled: true, reason: '', tooltip: fetchOrigin),
            (enabled: false, reason: unreadable, tooltip: pushOrigin),
          ),
        ]) {
      testWidgets(name, (tester) async {
        final _Rig rig = await pump(tester, configure);
        expect(_heard(tester, 'sync-fetch'), fetch);
        expect(_heard(tester, 'sync-push'), push);
        rig.dispose();
      });
    }

    testWidgets('before the first answer neither gives a reason, and no tooltip has a gap', (tester) async {
      final gate = Completer<void>();
      final _Rig rig = await pump(tester, (sync) => sync.fetchRemotesGate = gate);
      expect(_heard(tester, 'sync-fetch'), (enabled: false, reason: '', tooltip: fetchTip));
      expect(_heard(tester, 'sync-push'), (enabled: false, reason: '', tooltip: pushTip));

      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(_heard(tester, 'sync-fetch'), (enabled: true, reason: '', tooltip: fetchOrigin));
      expect(_heard(tester, 'sync-push'), (enabled: true, reason: '', tooltip: pushOrigin));
      rig.dispose();
    });

    testWidgets('a refusal stays the reason until the read after it answers; then both name the remote', (
      tester,
    ) async {
      final _Rig rig = await pump(tester, (sync) => sync.remotesError = _broken);
      final source = ScriptedGraphSource()..respond = (_) => throw _broken;
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      expect(rig.graph.error, _broken);

      final gate = Completer<void>();
      rig.sync
        ..remotesError = null
        ..fetchRemotesGate = gate;
      source.respond = bookmarkLayout;
      rig.graph.retry();
      await tester.pump();
      await tester.pump();
      expect(rig.graph.error, isNull);
      for (final id in <String>['sync-fetch', 'sync-push']) {
        expect(_heard(tester, id).reason, unreadable, reason: '$id: the read is still out');
      }

      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(_heard(tester, 'sync-fetch'), (enabled: true, reason: '', tooltip: fetchOrigin));
      expect(_heard(tester, 'sync-push'), (enabled: true, reason: '', tooltip: pushOrigin));
      rig.dispose();
    });

    for (final (String what, ValueChanged<FakeRemoteSync> refuse) in <(String, ValueChanged<FakeRemoteSync>)>[
      ('every read', (sync) => sync.remotesError = _broken),
      ("only the remotes' names", (sync) => sync.namesError = _broken),
      ('only the default push remotes', (sync) => sync.pushRemotesError = _broken),
    ]) {
      testWidgets('jj refused $what: the next poll reads again, then both name the remote', (tester) async {
        final _Rig rig = await pump(tester, refuse, poll: RemotePollSetting.fifteenMinutes);
        expect(_heard(tester, 'sync-push'), isNot((enabled: true, reason: '', tooltip: pushOrigin)));

        // The config file is repaired in an editor: no operation is written.
        rig.sync
          ..remotesError = null
          ..namesError = null
          ..pushRemotesError = null;
        await rig.model.poll();
        await tester.pump();
        expect(_heard(tester, 'sync-fetch'), (enabled: true, reason: '', tooltip: fetchOrigin));
        expect(_heard(tester, 'sync-push'), (enabled: true, reason: '', tooltip: pushOrigin));
        rig.dispose();
      });
    }

    testWidgets('a stale working copy is the reason, also while jj refuses the remotes', (tester) async {
      final _Rig rig = await pump(tester, (sync) => sync.remotesError = staleError('stale'));
      rig.graph.init(ScriptedGraphSource()..respond = (_) => throw staleError('stale'));
      await tester.pump();
      await tester.pump();
      for (final id in <String>['sync-fetch', 'sync-push']) {
        expect(_heard(tester, id).reason, 'Working copy is stale', reason: id);
      }
      rig.dispose();
    });
  });
}

/// jj's refusal of every command while the config has a broken template.
const _broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');

/// What VoiceOver gets of an island button: whether it is enabled, why not (its hint), and its tooltip.
typedef _Heard = ({bool enabled, String reason, String tooltip});

_Heard _heard(WidgetTester tester, String id) {
  final SemanticsData data = tester.getSemantics(_id(id)).getSemanticsData();
  return (enabled: data.flagsCollection.isEnabled == Tristate.isTrue, reason: data.hint, tooltip: data.tooltip);
}

GitPushResult _bare(PushRequest request) => pushResult(<String, List<PushRef>>{
  for (final String remote in request.remotes ?? const <String>['origin'])
    remote: <PushRef>[if (request.mode != PushMode.deleted) pushRef('main')],
});

/// jj's counts of the commits that only one side of a tracked bookmark has.
const _none = RefDistance(lower: 0, upper: 0);
const _one = RefDistance(lower: 1, upper: 1);

Finder _id(String identifier) => find.bySemanticsIdentifier(identifier);

/// [text] as it is seen: the spaces no line breaks at as plain ones, and without the joiners, which have no width.
String _spaced(String text) => text.replaceAll('\u{A0}', ' ').replaceAll('\u{FEFF}', '');

/// The text [_spaced] as [text].
Finder _line(String text) =>
    find.byWidgetPredicate((widget) => widget is Text && _spaced(widget.textSpan?.toPlainText() ?? '') == text);

/// The footer's command, every line of it.
String? _command(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey<String>('push-command-text'))).data;
