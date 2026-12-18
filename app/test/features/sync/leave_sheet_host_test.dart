// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/rendering.dart' show SemanticsAction, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/projects/projects_work.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/notification_rows.dart';
import '../../helpers/push_repo.dart';
import '../../helpers/shell_host.dart';

/// The leave sheet's host over a sync model with a fake port and a fetch held at [FakeRemoteSync.fetchGate].
class _Rig {
  _Rig({FakeRemoteSync? sync}) : sync = sync ?? FakeRemoteSync();

  final FakeRemoteSync sync;
  final windows = AppWindows(exitProcess: () async {});
  final graph = GraphViewModel();
  final toasts = ShellToasts();
  late final model = SyncModel(
    sync: sync,
    graph: graph,
    toasts: toasts,
    pollSetting: () => RemotePollSetting.off,
  );
  late final sheet = LeaveSheetModel(sync: model, windows: windows);

  /// The answer of the leave asked last; null while the sheet holds it.
  bool? answer;

  /// Shows the host, starts a fetch and asks for the [kind] of leave.
  Future<void> ask(WidgetTester tester, {LeaveKind kind = LeaveKind.close}) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(LeaveSheetHost(model: sheet, child: const SizedBox.expand())));
    await tester.pump();
    sync.fetchGate = Completer<void>();
    unawaited(model.fetch());
    await tester.pump();
    answer = null;
    unawaited(windows.mayClose(kind: kind).then((leave) => answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Ends the held fetch, refused by jj when [failed].
  Future<void> endFetch(WidgetTester tester, {bool failed = false}) async {
    if (failed) {
      sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'no route to host');
    }
    sync.fetchGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Shows the host, asks for a close while a push without the window runs, waits for it and lets origin reject it;
  /// then starts a fetch held at [FakeRemoteSync.fetchGate].
  Future<void> failPushThenFetch(WidgetTester tester) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(LeaveSheetHost(model: sheet, child: const SizedBox.expand())));
    await tester.pump();
    sync
      ..pushGate = Completer<void>()
      ..pushAnswer = (_) => pushResult(
        <String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
        },
        failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected'),
      );
    unawaited(
      model.pushNow(const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main'])),
    );
    await tester.pump();
    answer = null;
    unawaited(windows.mayClose().then((leave) => answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _click(tester, 'Wait and Close');
    sync.pushGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    sync.fetchGate = Completer<void>();
    unawaited(model.fetch());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// The labels of the sheet's buttons.
  List<String> buttons(WidgetTester tester) => <String>[
    for (final ZsButton button in tester.widgetList<ZsButton>(find.byType(ZsButton))) button.label,
  ];

  void dispose() {
    sheet.dispose();
    model.dispose();
    toasts.dispose();
    graph.dispose();
  }
}

/// A way to press a button of the sheet.
typedef _Press = Future<void> Function(WidgetTester tester, String label);

/// A test's body over its rig.
typedef _SheetBody = Future<void> Function(WidgetTester tester, _Rig rig);

void main() {
  setUpIconRegistry();

  _sheetTest('it asks with what runs; Wait and Close has the focus', (tester, rig) async {
    await rig.ask(tester);
    expect(find.text('Close while the fetch runs?'), findsOneWidget);
    expect(find.text('Fetching from origin.'), findsOneWidget);
    expect(
      <String>[for (final ZsButton button in tester.widgetList<ZsButton>(find.byType(ZsButton))) button.label],
      <String>['Cancel', 'Stop and Close', 'Wait and Close'],
    );
    expect(_focusOf(tester, 'Wait and Close').hasPrimaryFocus, isTrue);
    expect(rig.answer, isNull);
  });

  _sheetTest('the verbs follow a quit and a switch', (tester, rig) async {
    await rig.ask(tester, kind: LeaveKind.quit);
    expect(find.text('Quit while the fetch runs?'), findsOneWidget);
    expect(find.widgetWithText(ZsButton, 'Stop and Quit'), findsOneWidget);
    expect(find.widgetWithText(ZsButton, 'Wait and Quit'), findsOneWidget);
  });

  for (final (String how, _Press press) in <(String, _Press)>[
    ('a click', _click),
    (
      'Space',
      (tester, _) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
      },
    ),
    (
      '↩',
      (tester, _) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      },
    ),
    ('VoiceOver', _voiceOver),
  ]) {
    _sheetTest('$how on Wait and Close waits, and the fetch\'s end closes', (tester, rig) async {
      await rig.ask(tester);
      await press(tester, 'Wait and Close');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Waiting for the fetch from origin…'), findsOneWidget);
      expect(find.bySemanticsIdentifier('leave-progress'), findsOneWidget);
      expect(rig.answer, isNull);
      await rig.endFetch(tester);
      expect(rig.answer, isTrue);
      expect(find.byType(ZsConfirmDialog), findsNothing, reason: 'the sheet left');
    });
  }

  for (final (String how, _Press press) in <(String, _Press)>[('a click', _click), ('VoiceOver', _voiceOver)]) {
    _sheetTest('$how on Stop and Close stops the fetch and closes', (tester, rig) async {
      await rig.ask(tester);
      await press(tester, 'Stop and Close');
      await tester.pump();
      expect(rig.sync.log, contains('cancel fetch'));
      expect(rig.answer, isTrue);
    });
  }

  _sheetTest('Esc and Cancel keep the project open; the fetch runs on', (tester, rig) async {
    await rig.ask(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(rig.answer, isFalse);
    expect(rig.model.fetching, isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ZsConfirmDialog), findsNothing);

    rig.answer = null;
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _click(tester, 'Cancel');
    expect(rig.answer, isFalse);
  });

  _sheetTest('Esc and Cancel while it waits keep the project open; the fetch runs on', (tester, rig) async {
    await rig.ask(tester);
    await _click(tester, 'Wait and Close');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(rig.answer, isFalse);
    expect(rig.model.fetching, isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ZsConfirmDialog), findsNothing);

    rig.answer = null;
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _click(tester, 'Wait and Close');
    await _click(tester, 'Cancel');
    expect(rig.answer, isFalse);
    await rig.endFetch(tester);
    expect(rig.answer, isFalse, reason: "the fetch's end leaves nothing");
    expect(rig.sync.log, isNot(contains('cancel fetch')));
  });

  _sheetTest("a host handed the next project's leave sheet shows that one", (tester, rig) async {
    final next = _Rig();
    try {
      useShellWindow(tester);
      await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
      await tester.pump();
      await tester.pumpWidget(shellHost(LeaveSheetHost(model: next.sheet, child: const SizedBox.expand())));
      await tester.pump();
      next.sync.fetchGate = Completer<void>();
      unawaited(next.model.fetch());
      await tester.pump();
      unawaited(next.windows.mayClose().then((leave) => next.answer = leave));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Close while the fetch runs?'), findsOneWidget);
      await _click(tester, 'Cancel');
      expect(next.answer, isFalse);
    } finally {
      next.dispose();
    }
  });

  _sheetTest("a failure shows git's reason; Keep Open has the focus, so ↩ and Space keep the project open", (
    tester,
    rig,
  ) async {
    await rig.ask(tester);
    await _click(tester, 'Wait and Close');
    await rig.endFetch(tester, failed: true);
    expect(find.text('The fetch failed. Close anyway?'), findsOneWidget);
    expect(find.text('no route to host'), findsOneWidget);
    expect(find.text('jj recorded nothing.'), findsOneWidget);
    expect(
      <String>[for (final ZsButton button in tester.widgetList<ZsButton>(find.byType(ZsButton))) button.label],
      <String>['Keep Open', 'Retry', 'Close Anyway'],
    );
    expect(_focusOf(tester, 'Keep Open').hasPrimaryFocus, isTrue);
    expect(rig.answer, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.answer, isFalse);
  });

  _sheetTest("git's text of a failed fetch ends with a line break: the reason ends with its last line", (
    tester,
    rig,
  ) async {
    await rig.ask(tester);
    await _click(tester, 'Wait and Close');
    rig.sync.fetchAnswer = () => throw gitFetchRefusal('ssh: Could not resolve host\nfatal: Could not read\n');
    await rig.endFetch(tester);
    final List<String?> texts = tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList();
    final int question = texts.indexOf('The fetch failed. Close anyway?');
    expect(texts.sublist(question + 1, question + 3), <String>[
      'Git process failed: External git program failed:\nssh: Could not resolve host\nfatal: Could not read',
      'jj recorded nothing.',
    ]);
  });

  _sheetTest('↩ on a failure keeps the project open', (tester, rig) async {
    await rig.ask(tester);
    await _click(tester, 'Wait and Close');
    await rig.endFetch(tester, failed: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(rig.answer, isFalse);
  });

  _sheetTest('Retry fetches again and waits; Close Anyway closes after a failure', (tester, rig) async {
    await rig.ask(tester);
    await _click(tester, 'Wait and Close');
    await rig.endFetch(tester, failed: true);
    rig.sync
      ..fetchGate = Completer<void>()
      ..log.clear();
    await _click(tester, 'Retry');
    await tester.pump(const Duration(milliseconds: 400));
    expect(rig.sync.log, <String>['fetch']);
    expect(find.text('Waiting for the fetch from origin…'), findsOneWidget);
    await rig.endFetch(tester, failed: true);
    expect(find.text('The fetch failed. Close anyway?'), findsOneWidget);
    await _click(tester, 'Close Anyway');
    expect(rig.answer, isTrue);
  });

  _sheetTest('it asks about a running push and waits for it; ↩ while it waits changes nothing', (tester, rig) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
    await tester.pump();
    rig.sync.pushGate = Completer<void>();
    unawaited(
      rig.model.pushNow(
        const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main']),
      ),
    );
    await tester.pump();
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Close while the push runs?'), findsOneWidget);
    expect(find.text('Pushing to origin. A stopped push may already have reached it.'), findsOneWidget);

    await _click(tester, 'Wait and Close');
    expect(find.text('Waiting for the push to origin…'), findsOneWidget);
    expect(
      <String>[for (final ZsButton button in tester.widgetList<ZsButton>(find.byType(ZsButton))) button.label],
      <String>['Cancel', 'Stop and Close', 'Wait and Close'],
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Waiting for the push to origin…'), findsOneWidget);
    expect(rig.sync.log, isNot(contains(startsWith('cancel'))));
    expect(rig.answer, isNull);

    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.answer, isTrue);
  });

  _sheetTest(
    "the Push window's push goes to one of its two chosen remotes: the sheet names that one",
    sync: PushRepo(<RepoRef>[
      RepoRef('beta', on: const <String, OnRemote>{'origin': OnRemote.older}),
      RepoRef('main', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
    ]),
    (tester, rig) async {
      useShellWindow(tester);
      await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
      await tester.pump();
      rig.model.openPush();
      await tester.pump(const Duration(milliseconds: 400));
      final PushSheetModel window = rig.model.pushSheet!;
      await tester.pump();
      window.toggle((kind: PushRefKind.bookmark, name: 'main'));
      await tester.pump();
      expect(window.command, 'jj git push --remote origin --bookmark beta');
      rig.sync.pushGate = Completer<void>();
      unawaited(window.push());
      await tester.pump();
      unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Pushing to origin. A stopped push may already have reached it.'), findsOneWidget);
      rig.sync.pushGate!.complete();
      await tester.pump(const Duration(milliseconds: 400));
    },
  );

  _sheetTest("the Projects window's host shows nothing of a sheet on the project window, and its own sheet", (
    tester,
    rig,
  ) async {
    useShellWindow(tester);
    await tester.pumpWidget(
      shellHost(LeaveSheetHost(model: rig.sheet, window: projectsWindowKey, child: const SizedBox.expand())),
    );
    await tester.pump();
    rig.sync.fetchGate = Completer<void>();
    unawaited(rig.model.fetch());
    await tester.pump();
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(rig.sheet.shown, isTrue);
    expect(find.byType(ZsConfirmDialog), findsNothing);
    rig.sheet.cancel();
    await tester.pump(const Duration(milliseconds: 400));
    rig.sheet.closed();

    final clone = ProjectsOperation(kind: ProjectsOperationKind.clone, folder: '~/repo', url: 'https://x/repo.git');
    rig.sheet.startWork(clone);
    unawaited(rig.sheet.askProjectsClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Close while the clone runs?'), findsOneWidget);
    await _click(tester, 'Cancel');
    expect(rig.answer, isFalse);
    rig.sync.fetchGate!.complete();
  });

  _sheetTest('a host that mounts while the sheet already asks shows it', (tester, rig) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(const SizedBox.expand()));
    // Builds the models: the guard is registered and the remotes read.
    expect(rig.sheet.shown, isFalse);
    await tester.pump();
    rig.sync.fetchGate = Completer<void>();
    unawaited(rig.model.fetch());
    await tester.pump();
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    expect(rig.sheet.shown, isTrue);

    await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Close while the fetch runs?'), findsOneWidget);
    await _click(tester, 'Cancel');
    expect(rig.answer, isFalse);
  });

  _sheetTest('a push that jj recorded although it failed shows its reason without "jj recorded nothing."', (
    tester,
    rig,
  ) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
    await tester.pump();
    rig.sync
      ..pushGate = Completer<void>()
      ..pushAnswer = (_) => pushResult(
        <String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
        },
        recorded: true,
        failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected'),
      );
    unawaited(
      rig.model.pushNow(
        const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main']),
      ),
    );
    await tester.pump();
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _click(tester, 'Wait and Close');
    rig.sync.pushGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('The push failed. Close anyway?'), findsOneWidget);
    expect(find.text('rejected'), findsOneWidget);
    expect(find.text('jj recorded nothing.'), findsNothing);
  });

  for (final inWindow in <bool>[false, true]) {
    _sheetTest(
      "git's text of a failed push ${inWindow ? 'of the Push window' : 'without the Push window'} ends with line breaks: "
      "the reason ends with its last line; the toast and its row show only git's lines",
      (tester, rig) async {
        useShellWindow(tester);
        final ticks = ValueNotifier<int>(0);
        addTearDown(ticks.dispose);
        await tester.pumpWidget(
          shellHost(
            LeaveSheetHost(
              model: rig.sheet,
              child: Row(
                children: <Widget>[
                  Expanded(child: ShellToastView(toasts: rig.toasts)),
                  SizedBox(
                    width: 320,
                    child: NotificationsRailItem(AppLocalizationsEn(), rig.toasts, now: ticks).panel,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        const gitsLines = 'ssh: Could not resolve host\nfatal: Could not read';
        const said = 'Git process failed: External git program failed:\n$gitsLines';
        rig.sync.pushAnswer = (request) => pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main')],
          },
          failure: request.dryRun ? null : const PushFailure(kind: PushFailureKind.pushError, message: '$said\n\n'),
        );
        if (inWindow) {
          rig.model.openPush();
          await _settle(tester);
        }
        rig.sync.pushGate = Completer<void>();
        unawaited(
          inWindow
              ? rig.model.pushSheet!.push()
              : rig.model.pushNow(
                  const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main']),
                ),
        );
        await tester.pump();
        unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
        await _settle(tester);
        await _click(tester, 'Wait and Close');
        rig.sync.pushGate!.complete();
        await _settle(tester);
        expect(find.text('The push failed. Close anyway?'), findsOneWidget);
        final List<String?> texts = tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList();
        final int reason = texts.indexWhere((text) => text?.startsWith(said) ?? false);
        expect(texts.sublist(reason, reason + 2), <String>[said, 'jj recorded nothing.']);
        expect(
          tester.widget<ZsToast>(find.byType(ZsToast)).message.toPlainText(),
          'The push failed: $gitsLines',
        );
        expect(notificationTexts(tester).map(drawnText), <String>['The push failed: $gitsLines']);
      },
    );
  }

  _sheetTest("Retry after jj's default push remotes changed pushes nothing and says so; the next Retry pushes there", (
    tester,
    rig,
  ) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
    await tester.pump();
    var refuse = true;
    rig.sync.pushAnswer = (request) => !request.dryRun && refuse
        ? throw const ZanshinFfiException('jj.network_error', 'no route to host')
        : pushResult(<String, List<PushRef>>{
            for (final String remote in request.remotes ?? rig.sync.pushRemoteNames) remote: <PushRef>[pushRef('main')],
          });

    rig.model.openPush();
    await _settle(tester);
    rig.sync.pushGate = Completer<void>();
    unawaited(rig.model.pushSheet!.push());
    await tester.pump();
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await _settle(tester);
    await _click(tester, 'Wait and Close');
    rig.sync.pushGate!.complete();
    await _settle(tester);
    expect(find.text('no route to host'), findsOneWidget);

    refuse = false;
    rig.sync
      ..pushGate = null
      ..names = <String>['origin', 'upstream']
      ..pushRemoteNames = <String>['upstream']
      ..config = const PushConfig(gitPush: '"upstream"')
      ..log.clear();
    await _click(tester, 'Retry');
    await _settle(tester);
    expect(rig.sync.pushes, isEmpty);
    expect(rig.answer, isNull);
    expect(find.text('The push failed. Close anyway?'), findsOneWidget);
    expect(
      find.text('jj’s default push remotes changed, so nothing was pushed.\nThe Push window shows the new ones.'),
      findsOneWidget,
    );
    expect(find.text('jj recorded nothing.'), findsOneWidget);
    expect(rig.buttons(tester), <String>['Keep Open', 'Retry', 'Close Anyway']);
    expect(rig.model.pushSheet!.chosen, <String>['upstream']);

    await _click(tester, 'Retry');
    await _settle(tester);
    expect(rig.sync.pushes, <String>['jj git push']);
    expect(rig.answer, isTrue);
  });

  _sheetTest("Retry while the Push window still reads jj's new default push remotes waits for them and pushes there", (
    tester,
    rig,
  ) async {
    useShellWindow(tester);
    await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.sheet, child: const SizedBox.expand())));
    await tester.pump();
    rig.sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
      for (final String remote in request.remotes ?? rig.sync.pushRemoteNames) remote: <PushRef>[pushRef('main')],
    });

    rig.model.openPush();
    await _settle(tester);
    final Completer<void> names = rig.sync.namesGate = Completer<void>();
    rig.sync
      ..names = <String>['origin', 'upstream']
      ..pushRemoteNames = <String>['upstream']
      ..config = const PushConfig(gitPush: '"upstream"');
    unawaited(rig.model.pushSheet!.push());
    unawaited(rig.windows.mayClose().then((leave) => rig.answer = leave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('The push failed. Close anyway?'), findsOneWidget);
    expect(rig.model.pushSheet!.chosen, <String>['origin'], reason: 'the window still reads the remotes');

    await _click(tester, 'Retry');
    await _settle(tester);
    expect(rig.sync.pushes, isEmpty);
    expect(find.text('Waiting for the push to origin…'), findsOneWidget);
    final Completer<void> push = rig.sync.pushGate = Completer<void>();
    rig.sync.namesGate = null;
    names.complete();
    await _settle(tester);
    expect(rig.sync.pushes, <String>['jj git push']);
    expect(rig.model.pushSheet!.chosen, <String>['upstream']);
    expect(find.text('Waiting for the push to upstream…'), findsOneWidget);
    push.complete();
    await _settle(tester);
    expect(rig.answer, isTrue);
  });

  _sheetTest("a fetch that starts while the sheet shows a push's failure leaves the failure; its end closes nothing", (
    tester,
    rig,
  ) async {
    await rig.failPushThenFetch(tester);
    expect(rig.model.fetching, isTrue);
    expect(find.text('The push failed. Close anyway?'), findsOneWidget);
    expect(rig.buttons(tester), <String>['Keep Open', 'Retry', 'Close Anyway']);

    await rig.endFetch(tester);
    expect(rig.answer, isNull, reason: "the fetch's end leaves nothing");
    expect(find.text('The push failed. Close anyway?'), findsOneWidget);
    await _click(tester, 'Close Anyway');
    expect(rig.answer, isTrue, reason: 'with the fetch ended, Close Anyway closes');
  });

  _sheetTest('Close Anyway while that fetch runs asks about it; nothing closes until that sheet is answered', (
    tester,
    rig,
  ) async {
    await rig.failPushThenFetch(tester);
    await _click(tester, 'Close Anyway');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Close while the fetch runs?'), findsOneWidget);
    expect(rig.buttons(tester), <String>['Cancel', 'Stop and Close', 'Wait and Close']);
    expect(rig.answer, isNull);

    await _click(tester, 'Wait and Close');
    expect(rig.answer, isNull);
    await rig.endFetch(tester);
    expect(rig.answer, isTrue);
  });

  for (final (String how, _Press press) in <(String, _Press)>[
    ('a click on Keep Open', _click),
    (
      '↩',
      (tester, _) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      },
    ),
    (
      'Esc',
      (tester, _) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
      },
    ),
  ]) {
    _sheetTest("$how on a push's failure keeps the project open; the fetch that started meanwhile runs on", (
      tester,
      rig,
    ) async {
      await rig.failPushThenFetch(tester);
      expect(find.text('The push failed. Close anyway?'), findsOneWidget);
      await press(tester, 'Keep Open');
      expect(rig.answer, isFalse);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ZsConfirmDialog), findsNothing);
      expect(rig.model.fetching, isTrue);
      expect(rig.sync.log, isNot(contains('cancel fetch')));
    });
  }

  _sheetTest("a fetch that fails meanwhile shows in the notifications; the sheet keeps only the push's failure", (
    tester,
    rig,
  ) async {
    await rig.failPushThenFetch(tester);
    await rig.endFetch(tester, failed: true);
    expect(
      <ShellToastKind?>[for (final message in rig.toasts.messages) message.entry.kind],
      contains(ShellToastKind.syncFetchFailed),
    );
    expect(find.text('The push failed. Close anyway?'), findsOneWidget);
    expect(find.text('rejected'), findsOneWidget);
    expect(find.text('no route to host'), findsNothing);
    expect(rig.answer, isNull);
    await _click(tester, 'Close Anyway');
    expect(rig.answer, isTrue, reason: 'the failed fetch has ended');
  });
}

/// Lets the reads and dry runs of the Push window run, then the sheet's animation.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _click(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(ZsButton, label));
  await tester.pump();
}

Future<void> _voiceOver(WidgetTester tester, String label) async {
  final SemanticsNode node = tester.getSemantics(find.widgetWithText(ZsButton, label));
  expect(node.label, label);
  expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
  node.owner!.performAction(node.id, SemanticsAction.tap);
  await tester.pump();
}

void _sheetTest(String description, _SheetBody body, {FakeRemoteSync? sync}) => testWidgets(description, (
  tester,
) async {
  final SemanticsHandle semantics = tester.ensureSemantics();
  final rig = _Rig(sync: sync);
  try {
    await body(tester, rig);
  } finally {
    rig.dispose();
    semantics.dispose();
  }
});

FocusNode _focusOf(WidgetTester tester, String label) =>
    Focus.of(tester.element(find.descendant(of: find.widgetWithText(ZsButton, label), matching: find.text(label))));
