// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';

/// Story 11.8's island and sheet in a floating shell over a fake port.
class _Rig {
  _Rig({void Function(FakeRemoteSync sync)? configure, RemotePollSetting poll = RemotePollSetting.off}) {
    configure?.call(sync);
    model = SyncModel(
      sync: sync,
      graph: graph,
      toasts: toasts,
      pollSetting: () => poll,
      changeTarget: () => (id: 'ovknlmro', rev: '@'),
    );
  }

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
          Positioned(left: 40, top: 60, width: PushSheet.width, height: 700, child: _PushWindowStandIn(model)),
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

GitPushResult _bare(PushRequest request) => pushResult(<String, List<PushRef>>{
  for (final String remote in request.remotes ?? const <String>['origin'])
    remote: <PushRef>[if (request.mode != PushMode.deleted) pushRef('main')],
});

Finder _id(String identifier) => find.bySemanticsIdentifier(identifier);

void main() {
  setUpIconRegistry();

  Future<_Rig> open(WidgetTester tester, {void Function(FakeRemoteSync sync)? configure}) async {
    useShellWindow(tester);
    final rig = _Rig(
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

  testWidgets('Esc while pushing and a click in the project window do nothing; the push closes the sheet', (
    tester,
  ) async {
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
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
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

  testWidgets('a partial push with nothing exported shows no Undo sentence and names the remote that stopped it', (
    tester,
  ) async {
    final _Rig rig = await open(tester, configure: (sync) => sync.names = <String>['origin', 'upstream']);
    await tester.tap(_id('push-remote-upstream'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    rig.sync.pushAnswer = (request) => request.dryRun
        ? _bare(request)
        : pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
              'upstream': <PushRef>[pushRef('main')],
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

    /// Ralph's repository: `fresh` new (the bare push skips it, naming it pushes it) and `main` beside an untracked
    /// `main@origin` (refused named, too) — tracked once the fake saw the Track.
    GitPushResult Function(PushRequest) ralph(FakeRemoteSync sync) => (request) {
      final bool tracked = sync.log.contains('track main@origin');
      return pushResult(<String, List<PushRef>>{
        'origin': <PushRef>[
          if (request.mode == PushMode.bare)
            pushRef('fresh', action: 'add to 2d0dbb65bad8', path: PushPath.skip, refusal: fresh)
          else if (request.mode != PushMode.deleted)
            pushRef('fresh', action: 'add to 2d0dbb65bad8'),
          if (tracked)
            pushRef('main')
          else if (request.mode == PushMode.all)
            pushRef('main', action: null, path: PushPath.skip, refusal: untracked, explicitRefusal: untracked),
        ],
      });
    };

    testWidgets('a non-tracking remote: jj\'s text, the explanation and Track; Track re-plans to a forward move', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = ralph(fake = sync));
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

      await tester.tap(find.text('Track main@origin'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log, contains('track main@origin'));
      expect(_id('push-row-bookmark-main-refused'), findsNothing);
      expect(find.text('move forward from aaaaaaaaaaaa to bbbbbbbbbbbb'), findsWidgets);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('as jj git push: the refusal shows at once, and ticking the new bookmark leaves it as it was', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.pushAnswer = ralph(sync));
      expect(rig.model.pushSheet!.mode, PushMode.bare);
      final String refused = text(tester, 'push-row-bookmark-main-refused');
      expect(refused, startsWith('Non-tracking remote bookmark main@origin exists'));
      expect(
        text(tester, 'push-row-bookmark-fresh-skipped'),
        'Refusing to create new remote bookmark fresh@origin — tick it to push it anyway\n'
        'Run `jj bookmark track fresh@origin` and try again.',
      );
      expect(_id('push-fix-bookmark-fresh'), findsOneWidget, reason: 'Track for a new remote bookmark');

      await tester.tap(_id('push-row-bookmark-fresh-check'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final PushSheetModel? sheetAfterTick = rig.model.pushSheet;
      expect(sheetAfterTick?.mode, PushMode.custom);
      expect(text(tester, 'push-row-bookmark-main-refused'), refused);
      rig.dispose();
      semantics.dispose();
    });

    testWidgets('an action names the change id before the dimmed commit id', (tester) async {
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            pushRef(
              'main',
              action: 'add to 2d0dbb65bad8',
              after: '2d0dbb65bad8${'0' * 28}',
              afterChangeId: 'ksxypqwmzz',
            ),
          ],
        }),
      );
      expect(find.text('add to ksxypqwm 2d0dbb65bad8'), findsOneWidget);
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
      final Finder moveLine = find.text(line);
      expect(moveLine, findsOneWidget);
      final Text text = tester.widget<Text>(moveLine);
      final List<TextSpan> spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      final ZsColors colors = ZsColors.of(tester.element(moveLine));
      TextSpan span(String s) => spans.singleWhere((span) => span.text == s);
      for (final prefix in <String>['qp', 'ks']) {
        expect(span(prefix).style?.fontWeight, FontWeight.w600, reason: prefix);
      }
      for (final commit in <String>['a' * 12, 'b' * 12]) {
        expect(span(commit).style?.color, colors.textDim, reason: commit);
      }
      expect(spans.indexOf(span('qp')), lessThan(spans.indexOf(span('a' * 12))));
      expect(spans.indexOf(span('ks')), lessThan(spans.indexOf(span('b' * 12))));
      rig.dispose();
    });

    testWidgets('the git.sign-on-push note explains signing in Git terms', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Rig rig = await open(tester, configure: (sync) => sync.config = const PushConfig(signOnPush: true));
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
          ..config = const PushConfig(signOnPush: true)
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
        final Finder row = find.descendant(of: skipped, matching: find.text('${change * 8} ${commit * 12}'));
        expect(row, findsOneWidget, reason: change);
        final List<TextSpan> spans = ((tester.widget<Text>(row).textSpan! as TextSpan).children!).cast<TextSpan>();
        expect(spans.first.text, change * 2);
        expect(spans.first.style?.fontWeight, FontWeight.w600);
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
          ..config = const PushConfig(signOnPush: true)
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

    testWidgets('Story 11.30: the skipped list shows 10 commits and how many more', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final letters = <String>[for (var i = 0; i < 12; i++) String.fromCharCode(0x61 + i)];
      final _Rig rig = await open(
        tester,
        configure: (sync) => sync
          ..config = const PushConfig(signOnPush: true)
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
        final Finder row = find.descendant(of: skipped, matching: find.text('${letter * 8} ${letter * 12}'));
        expect(row, i < 10 ? findsOneWidget : findsNothing, reason: letter);
      }
      expect(find.descendant(of: skipped, matching: find.text('and 2 more')), findsOneWidget);
      rig.dispose();
      semantics.dispose();
    });

    /// One refused row per refusal kind and one rejected row per reason kind: each shows its explanation.
    final cases = <(String, PushRef, String)>[
      (
        'local conflicted',
        pushRef(
          'main',
          action: null,
          path: PushPath.skip,
          refusal: const PushRefusal(kind: PushRefusalKind.localConflicted, message: 'Bookmark main is conflicted'),
        ),
        'Your main points at more than one commit',
      ),
      (
        'remote conflicted',
        pushRef(
          'main',
          action: null,
          path: PushPath.skip,
          refusal: const PushRefusal(
            kind: PushRefusalKind.remoteConflicted,
            message: 'Bookmark main@origin is conflicted',
          ),
        ),
        "origin's main moved two ways since your last fetch.",
      ),
      (
        'remote untracked',
        pushRef('main', action: null, path: PushPath.skip, refusal: untracked),
        'In Git, main would follow origin/main.',
      ),
      ('new remote', pushRef('fresh', path: PushPath.skip, refusal: fresh), 'Like a Git branch without an upstream'),
      (
        'deleted',
        pushRef(
          'old',
          action: 'delete from aaaaaaaaaaaa',
          path: PushPath.skip,
          refusal: const PushRefusal(kind: PushRefusalKind.deleted, message: 'Refusing to push deleted bookmark old'),
        ),
        'You deleted old here.',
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

    testWidgets('a conflicted remote fetches; a deleted bookmark offers --deleted', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      late FakeRemoteSync fake;
      final _Rig rig = await open(
        tester,
        configure: (sync) => (fake = sync).pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            if (request.mode == PushMode.bare) ...<PushRef>[
              pushRef(
                'main',
                action: null,
                path: PushPath.skip,
                refusal: const PushRefusal(
                  kind: PushRefusalKind.remoteConflicted,
                  message: 'Bookmark main@origin is conflicted',
                ),
              ),
              pushRef(
                'old',
                action: 'delete from aaaaaaaaaaaa',
                path: PushPath.skip,
                refusal: const PushRefusal(
                  kind: PushRefusalKind.deleted,
                  message: 'Refusing to push deleted bookmark old',
                ),
              ),
            ],
          ],
        }),
      );
      expect(find.text('Fetch'), findsOneWidget);
      await tester.tap(_id('push-fix-bookmark-main'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(fake.log, contains('fetch'));
      expect(find.text('Push with --deleted'), findsOneWidget);
      await tester.tap(_id('push-fix-bookmark-old'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(rig.model.pushSheet!.mode, PushMode.deleted);
      rig.dispose();
      semantics.dispose();
    });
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
    expect(tipAfterPoll.message, 'Fetch from origin\nmain, x changed on origin');

    rig.sync.fetchGate = Completer<void>();
    final Future<void> fetch = rig.model.fetch();
    await tester.pump();
    rig.sync.emitProgress(const ProgressEvent(1, 'fetch', 0.4, ''));
    await tester.pump();
    final ZsIconButton fetchWhileFetching = button('sync-fetch');
    expect(fetchWhileFetching.busy, isTrue);
    final ZsTooltip tipWhileFetching = tip('sync-fetch');
    expect(tipWhileFetching.message, 'Fetching… 40%');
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
}
