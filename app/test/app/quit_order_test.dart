// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';

import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/revset_configs/revset_configs_window.dart';
import 'package:zanshin/src/features/projects/projects_work.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart' show SettingsTarget;
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_settings/zanshin_settings.dart'
    show GraphSettings, RemotePollSetting, RevsetConfiguration, RevsetRule, RevsetRuleFunction, SettingsStore;

import '../helpers/fake_remote_sync.dart';
import '../helpers/fake_windows.dart';
import '../helpers/icon_registry.dart';
import '../helpers/settings_rig.dart';
import '../helpers/settle_settings.dart';
import '../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();
  late bool windowingWasEnabled;

  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
  });

  tearDown(() => isWindowingEnabled = windowingWasEnabled);

  testWidgets(
    'a quit with a fetch in the project window in front and config edits in Settings behind asks the fetch first, '
    'then brings Settings to the front and asks there',
    (tester) async {
      // The project window lies in front of Settings, as after a click on Fetch.
      final registry = WindowRegistry();
      final windows = AppWindows(
        createController: FakeWindowFactory().call,
        exitProcess: () async {},
        stackWindows: (open) async => <String>[mainWindowKey, settingsWindowKey],
      )..attach(registry);
      addTearDown(() {
        for (final WindowEntry entry in registry.windows) {
          entry.controller.destroy();
        }
      });
      await windows.openOrActivate(
        key: settingsWindowKey,
        title: 'Settings',
        builder: (_) => const SizedBox(),
        dialog: settingsWindowSpec,
      );
      await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: (_) => const SizedBox());
      final settingsWindow = windows.controllerOf(settingsWindowKey)! as DialogWindowController;
      final rig = SettingsRig(tester, windows: windows);
      rig.env.configFileTexts['/Users/me/.config/jj/config.toml'] = '[ui]\npager = "less -FRX"\n';
      await rig.pump(target: SettingsTarget.general);
      await rig.tap('settings-config-edit');
      await tester.enterText(find.byType(EditableText), 'a = 1\n');
      await rig.settle();

      final sync = FakeRemoteSync()..fetchGate = Completer<void>();
      final graph = GraphViewModel();
      final toasts = ShellToasts();
      final model = SyncModel(sync: sync, graph: graph, toasts: toasts, pollSetting: () => RemotePollSetting.off);
      final sheet = LeaveSheetModel(sync: model, windows: windows);
      addTearDown(() {
        sheet.dispose();
        model.dispose();
        toasts.dispose();
        graph.dispose();
      });
      // The model reads the remotes first.
      await rig.settle();
      unawaited(model.fetch());
      await rig.settle();

      bool? quit;
      unawaited(windows.mayClose(kind: LeaveKind.quit).then((answer) => quit = answer));
      await rig.settle();
      final Finder discard = find.text('Discard your edits to config.toml?');
      expect((sheet.shown, sheet.window), (true, mainWindowKey), reason: 'the fetch question first');
      expect(discard, findsNothing);
      expect(settingsWindow.isActivated, isFalse);

      sheet.stop();
      await rig.settle();
      expect(settingsWindow.isActivated, isTrue, reason: 'Settings comes to the front before it asks');
      expect(discard, findsOneWidget);
      expect(quit, isNull);

      await tester.tap(find.text('Discard edits').last);
      await tester.pumpAndSettle();
      expect(quit, isTrue);
    },
  );

  testWidgets('a quit with edits in the Configurations window in front and a fetch in the project window behind asks '
      'in Configurations first', (tester) async {
    final AppWindows windows = _windows(<String>[revsetConfigsWindowKey, mainWindowKey]);
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('quit_order_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    final SettingsStore store = (await tester.runAsync(() async {
      final SettingsStore store = await SettingsStore.load(File('${dir.path}/settings.json'));
      await store.update(
        (s) => s.copyWith(
          graph: const GraphSettings(
            revsetConfigs: <RevsetConfiguration>[
              RevsetConfiguration(
                id: 'c1',
                name: 'Mine',
                rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
              ),
            ],
          ),
        ),
      );
      return store;
    }))!;
    addTearDown(() => settleSettingsWrites(tester, store));
    final graph = ActiveGraph();
    addTearDown(graph.dispose);
    // A close guard of the project window added first, as the unsaved descriptions' question is: only the Configurations
    // guard's own window puts it ahead.
    var projectAsked = false;
    windows.addCloseGuard(() async => projectAsked = true, window: mainWindowKey, beforeLeaveGuards: true);
    useShellWindow(tester);
    await tester.pumpWidget(
      shellHost(
        Center(
          child: SizedBox(
            width: 880,
            height: 580,
            child: RevsetConfigsWindow(settings: store, graph: graph, windows: windows, openUrl: (_) async {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('revset-configs-item-c1'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('revset-configs-default'));
    await tester.pumpAndSettle();
    final LeaveSheetModel sheet = await _heldFetch(tester, windows);

    bool? quit;
    unawaited(windows.mayClose(kind: LeaveKind.quit).then((answer) => quit = answer));
    await tester.pumpAndSettle();
    expect(find.text('Discard your edits?'), findsOneWidget, reason: 'the window in front asks first');
    expect((projectAsked, sheet.shown), (false, false));

    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect((quit, projectAsked, sheet.shown), (false, false, false), reason: 'Cancel refuses before the others ask');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a quit during a clone in the Projects window in front and with config edits in Settings behind asks '
      'about the clone in the Projects window first', (tester) async {
    final AppWindows windows = _windows(<String>[projectsWindowKey, settingsWindowKey]);
    await windows.openOrActivate(
      key: settingsWindowKey,
      title: 'Settings',
      builder: (_) => const SizedBox(),
      dialog: settingsWindowSpec,
    );
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: (_) => const SizedBox(),
      dialog: projectsWindowSpec,
    );
    final rig = SettingsRig(tester, windows: windows);
    rig.env.configFileTexts['/Users/me/.config/jj/config.toml'] = '[ui]\npager = "less -FRX"\n';
    await rig.pump(target: SettingsTarget.general);
    await rig.tap('settings-config-edit');
    await tester.enterText(find.byType(EditableText), 'a = 1\n');
    await rig.settle();
    final LeaveSheetModel sheet = await _heldFetch(tester, windows, fetch: false);
    sheet.startWork(
      ProjectsOperation(
        kind: ProjectsOperationKind.clone,
        folder: '~/repo',
        url: 'https://example.com/repo.git',
        stop: () {},
      ),
    );

    unawaited(windows.mayClose(kind: LeaveKind.quit));
    await rig.settle();
    expect((sheet.shown, sheet.window), (true, projectsWindowKey));
    expect(find.text('Discard your edits to config.toml?'), findsNothing, reason: 'Settings lies behind');
    sheet.cancel();
    await rig.settle();
  });
}

/// The app's windows over a fake factory, whose runner reports [front] as the stack, front first.
AppWindows _windows(List<String> front) {
  final registry = WindowRegistry();
  final windows = AppWindows(
    createController: FakeWindowFactory().call,
    exitProcess: () async {},
    stackWindows: (open) async => front,
  )..attach(registry);
  addTearDown(() {
    for (final WindowEntry entry in registry.windows) {
      entry.controller.destroy();
    }
  });
  return windows;
}

/// The leave sheet over [windows], with a fetch held in the project window unless not [fetch].
Future<LeaveSheetModel> _heldFetch(WidgetTester tester, AppWindows windows, {bool fetch = true}) async {
  final sync = FakeRemoteSync()..fetchGate = Completer<void>();
  final graph = GraphViewModel();
  final toasts = ShellToasts();
  final model = SyncModel(sync: sync, graph: graph, toasts: toasts, pollSetting: () => RemotePollSetting.off);
  final sheet = LeaveSheetModel(sync: model, windows: windows);
  addTearDown(() {
    sync.fetchGate!.complete();
    sheet.dispose();
    model.dispose();
    toasts.dispose();
    graph.dispose();
  });
  // The model reads the remotes first.
  await tester.pump();
  if (fetch) {
    unawaited(model.fetch());
    await tester.pump();
  }
  return sheet;
}
