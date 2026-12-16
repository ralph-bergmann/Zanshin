// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart' show isWindowingEnabled;
import 'package:flutter/src/widgets/_window.dart' show DialogWindowController, WindowEntry, WindowRegistry;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/push_window.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';

/// Windows that record what the Push window asks of them; the close handler is the red button's.
class _Windows extends AppWindows {
  _Windows() : super(createController: FakeWindowFactory().call, exitProcess: () async {});

  final closed = <String>[];
  CloseHandler? redButton;

  @override
  void close(String key) => closed.add(key);

  @override
  void setCloseHandler(String key, CloseHandler? handler) {
    redButton = handler;
    super.setCloseHandler(key, handler);
  }
}

/// One test's body over its [_Rig].
typedef _Body = Future<void> Function(WidgetTester tester, _Rig rig);

/// A project window's sync with an open Push sheet, bound in [active], and the Push window over it.
class _Rig {
  final sync = FakeRemoteSync()..pushAnswer = _bare;
  final graph = GraphViewModel();
  final toasts = ShellToasts();
  final active = ActiveGraph();
  final windows = _Windows();
  late final SettingsStore store;
  late final GraphPreferences preferences;
  late final SyncModel model;

  /// The real dialog window under [pushWindowKey], once [bindWindow] created it.
  DialogWindowController? window;

  SyncModel newSync() => SyncModel(
    sync: sync,
    graph: graph,
    toasts: toasts,
    pollSetting: () => RemotePollSetting.off,
  );

  /// Creates a real dialog window for the Push window (windowing on for this test).
  Future<void> bindWindow() async {
    final bool windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
    addTearDown(() => isWindowingEnabled = windowingWasEnabled);
    final registry = WindowRegistry();
    addTearDown(registry.dispose);
    windows.attach(registry);
    final WindowEntry entry = await windows.create(
      key: pushWindowKey,
      title: 'Push',
      builder: (_) => const SizedBox(),
      dialog: pushWindowSpec,
    );
    addTearDown(entry.controller.destroy);
    window = entry.controller as DialogWindowController;
  }

  Future<void> setUp(WidgetTester tester, {bool bound = false}) async {
    useShellWindow(tester);
    if (bound) {
      await bindWindow();
    }
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('push_window_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    store = (await tester.runAsync(() => SettingsStore.load(File('${dir.path}/settings.json'))))!;
    final SettingsStore loaded = store;
    addTearDown(() => settleSettingsWrites(tester, loaded));
    preferences = GraphPreferences(store);
    model = newSync();
    await tester.pump();
    model.openPush();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    active.value = GraphMenuBinding(model: graph, preferences: preferences, sync: model);
    final DialogWindowController? window = this.window;
    final pushWindow = PushWindow(graph: active, windows: windows);
    await tester.pumpWidget(
      shellHost(
        Center(
          child: window == null
              ? SizedBox(width: pushWindowSpec.size!.width, height: 700, child: pushWindow)
              : ListenableBuilder(
                  listenable: window,
                  builder: (context, child) => SizedBox.fromSize(size: window.contentSize, child: child),
                  child: pushWindow,
                ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    model.dispose();
    preferences.dispose();
    graph.dispose();
    toasts.dispose();
    active.dispose();
  }

  /// Lets the window's microtasks and the sync's notifications run.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  /// The open sheet plans its push again and then lists [refs] bookmarks.
  Future<void> replan(WidgetTester tester, int refs) async {
    sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
      'origin': <PushRef>[for (var i = 0; i < refs; i++) pushRef('feature/$i')],
    });
    unawaited(model.pushSheet!.replan());
    await settle(tester);
  }
}

void main() {
  setUpIconRegistry();

  _testWindow('the window shows the project window\'s open Push sheet, focus on Push', (tester, rig) async {
    expect(find.byType(PushSheet), findsOneWidget);
    expect(tester.widget<PushSheet>(find.byType(PushSheet)).model, same(rig.model.pushSheet));
    expect(_id('push-window'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');
    expect(rig.windows.closed, isEmpty);
  });

  _testWindow('Esc cancels: the window closes and the sync drops the sheet', (tester, rig) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
    expect(rig.model.pushSheet, isNull);
    expect(find.byType(PushSheet), findsNothing);
  });

  testWidgets('Esc closes the window with nothing to push, while Push is off and the sheet itself holds focus', (
    tester,
  ) async {
    final rig = _Rig();
    rig.sync.pushAnswer = (_) => pushResult(const <String, List<PushRef>>{});
    await rig.setUp(tester);
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('Push'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
    expect(rig.model.pushSheet, isNull);
    await rig.done(tester);
  });

  _testWindow('the red button cancels', (tester, rig) async {
    await rig.windows.redButton!();
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
    expect(rig.model.pushSheet, isNull);
  });

  _testWindow('while pushing the red button does nothing; the finished push closes the window', (tester, rig) async {
    rig.sync
      ..pushGate = Completer<void>()
      ..pushAnswer = (request) => request.dryRun
          ? _bare(request)
          : pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
            }, recorded: true);
    await tester.tap(_id('push-submit'));
    await tester.pump();
    expect(rig.model.pushSheet?.phase, PushSheetPhase.pushing);
    expect((rig.model.canFetch, rig.model.canPush), (false, false), reason: 'the busy guards stay');
    await rig.windows.redButton!();
    await rig.settle(tester);
    expect(rig.windows.closed, isEmpty);
    expect(rig.sync.log, isNot(contains('cancel jj git push')), reason: 'closing the window does not stop the push');
    expect(rig.model.pushSheet?.phase, PushSheetPhase.pushing);

    rig.sync.pushGate!.complete();
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
    expect(rig.model.pushSheet, isNull);
    expect(rig.toasts.current, isNotNull, reason: 'the result toasts in the project window');
  });

  _testWindow('while pushing Esc stops the push: the window stays open with the note', (tester, rig) async {
    rig.sync.pushGate = Completer<void>();
    await tester.tap(_id('push-submit'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await rig.settle(tester);
    expect(rig.sync.log, contains('cancel jj git push'));
    expect(rig.windows.closed, isEmpty);
    expect(rig.model.pushSheet?.phase, PushSheetPhase.ready);
    expect(_id('push-stopped-note'), findsOneWidget);
    expect((rig.model.canFetch, rig.model.canPush), (true, true), reason: 'the busy guards are off again');
  });

  _testWindow('a failed push keeps the window open with the error', (tester, rig) async {
    rig.sync.pushAnswer = (request) =>
        request.dryRun ? _bare(request) : throw const ZanshinFfiException('jj.network_error', 'no route');
    await tester.tap(_id('push-submit'));
    await rig.settle(tester);
    expect(rig.windows.closed, isEmpty);
    expect(_id('push-error'), findsOneWidget);
    expect((rig.model.canPush, rig.model.canFetch), (true, true), reason: 'both back; a fetch holds the Push in it');
  });

  _testWindow('the project closing (no sync bound) closes the window and drops the sheet', (tester, rig) async {
    final PushSheetModel sheet = rig.model.pushSheet!;
    rig.active.value = null;
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
    expect(rig.model.pushSheet, isNull);
    expect(() => sheet.addListener(() {}), throwsFlutterError, reason: 'the old sheet is disposed');
  });

  _testWindow('another project replacing the sync closes the window', (tester, rig) async {
    final SyncModel other = rig.newSync();
    addTearDown(other.dispose);
    rig.active.value = GraphMenuBinding(model: rig.graph, preferences: rig.preferences, sync: other);
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
    expect(rig.model.pushSheet, isNull);
  });

  _testWindow('its content never sizes the window: a short list leaves room above the footer, a long one scrolls', (
    tester,
    rig,
  ) async {
    final DialogWindowController window = rig.window!;
    final asked = <Size>[];
    window.addListener(() => asked.add(window.contentSize));
    double room() => tester.getRect(find.byType(PushWindow)).bottom - tester.getRect(_id('push-cancel')).bottom;
    await rig.settle(tester);
    expect(asked, isEmpty, reason: 'it asks for no size of its own as it opens');
    expect(room(), inInclusiveRange(1, 30), reason: 'the footer is at the bottom');

    await rig.replan(tester, 30);
    expect(room(), inInclusiveRange(1, 30));
    final ScrollPosition list = Scrollable.of(
      tester.element(_id('push-row-bookmark-feature/29-check')),
    ).position;
    expect(list.maxScrollExtent, greaterThan(0));
    await rig.replan(tester, 1);
    expect(asked, isEmpty);
    expect(window.contentSize, const Size(560, 640));

    window.setSize(const Size(600, 500));
    await rig.settle(tester);
    expect(room(), inInclusiveRange(1, 30), reason: 'the body fills the size the user gave the window');
  }, bound: true);

  _testWindow('the content going drops the sheet and its close handler', (tester, rig) async {
    await tester.pumpWidget(const SizedBox());
    expect(rig.model.pushSheet, isNull);
    expect(rig.windows.redButton, isNull, reason: 'the close handler went with it');
  });
}

void _testWindow(String description, _Body body, {bool bound = false}) => testWidgets(description, (tester) async {
  final rig = _Rig();
  await rig.setUp(tester, bound: bound);
  await body(tester, rig);
  await rig.done(tester);
});

Finder _id(String identifier) => find.bySemanticsIdentifier(identifier);

GitPushResult _bare(PushRequest request) => pushResult(<String, List<PushRef>>{
  for (final String remote in request.remotes ?? const <String>['origin']) remote: <PushRef>[pushRef('main')],
});
