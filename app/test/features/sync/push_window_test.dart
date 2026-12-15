// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart' show isWindowingEnabled;
import 'package:flutter/src/widgets/_window.dart' show DialogWindowController, WindowEntry, WindowRegistry;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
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
  _Windows({required super.followDialog}) : super(createController: FakeWindowFactory().call, exitProcess: () async {});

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
  final display = FakeProjectDisplay();
  late final windows = _Windows(followDialog: display.follow);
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

  /// Creates a real dialog window for the Push window to bind (windowing on for this test); unless [keyed], a
  /// confirmation window opens right after it and takes the key, as when the Push window never becomes key.
  Future<void> bindWindow({bool keyed = true}) async {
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
    if (!keyed) {
      final WindowEntry confirmation = await windows.create(
        key: 'confirm-1',
        title: 'Confirm',
        builder: (_) => const SizedBox(),
        dialog: confirmWindowSpec,
      );
      addTearDown(confirmation.controller.destroy);
    }
  }

  Future<void> setUp(WidgetTester tester, {bool bound = false, bool keyed = true}) async {
    useShellWindow(tester);
    if (bound) {
      await bindWindow(keyed: keyed);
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
    final pushWindow = PushWindow(graph: active, windows: windows, settings: store);
    await tester.pumpWidget(
      shellHost(
        Center(
          child: window == null
              ? SizedBox(width: PushSheet.width, height: 700, child: pushWindow)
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

  /// The user calls the open Push window again while the project window is on a display [displayHeight] high.
  Future<void> callAgain(WidgetTester tester, {required double displayHeight}) async {
    display.height = displayHeight;
    await windows.openOrActivate(
      key: pushWindowKey,
      title: 'Push',
      builder: (_) => const SizedBox(),
      dialog: pushWindowSpec,
    );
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

  _testWindow('a bound window: 560 wide, its height follows the list until the user resizes it, its minimum '
      '560 × 360 scales with the zoom', (tester, rig) async {
    final DialogWindowController window = rig.window!;
    await rig.settle(tester);
    expect(window.contentSize.width, 560);
    final double short = window.contentSize.height;
    expect(short, inInclusiveRange(360, 740));

    await rig.replan(tester, 30);
    final double tall = window.contentSize.height;
    expect(tall, greaterThan(short), reason: 'the height follows the longer list');
    expect(tall, lessThanOrEqualTo(740));

    window.setSize(const Size(600, 500));
    await rig.settle(tester);
    await rig.replan(tester, 1);
    expect(window.contentSize, const Size(600, 500), reason: 'after a user resize the window keeps its size');

    // The test controller keeps its constraints private; a request below them shows the minimum.
    window.setSize(Size.zero);
    expect(window.contentSize, pushWindowMinimum);

    await tester.runAsync(() => rig.store.update((s) => s.copyWith.appearance(zoom: 125)));
    await rig.settle(tester);
    window.setSize(Size.zero);
    expect(window.contentSize, pushWindowMinimum * 1.25);
  }, bound: true);

  _testWindow('on a display too low for the list the window shows its footer, the list scrolls, and the height goes on '
      'following the list', (tester, rig) async {
    final DialogWindowController window = rig.window!;
    await rig.settle(tester);
    limitWindowHeight(window, 480);
    await rig.replan(tester, 30);
    expect(window.contentSize, const Size(560, 480), reason: 'the runner limits the height');
    Rect shown() => tester.getRect(find.byType(PushWindow));
    Rect cancel() => tester.getRect(_id('push-cancel'));
    expect(cancel().bottom, lessThan(shown().bottom), reason: 'the footer is in the window');
    await tester.pumpAndSettle();

    final Finder last = _id('push-row-bookmark-feature/29-check');
    final ScrollPosition list = Scrollable.of(tester.element(last)).position;
    final double end = list.maxScrollExtent;
    expect(end, greaterThan(0));
    list.jumpTo(end);
    await tester.pump();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(list.pixels, math.min(end, list.maxScrollExtent), reason: 'the list stays where the user scrolled it');

    await rig.replan(tester, 1);
    expect(window.contentSize.height, lessThan(480), reason: 'shrinks to a short list');
    await rig.replan(tester, 30);
    expect(window.contentSize, const Size(560, 480), reason: 'grows to the limit again');

    await tester.tap(_id('push-cancel'));
    await rig.settle(tester);
    expect(rig.windows.closed, <String>[pushWindowKey]);
  }, bound: true);

  _testWindow('a size call that blocks for 500 ms or longer leaves one record: its time and the heights, no name', (
    tester,
    rig,
  ) async {
    final DialogWindowController window = rig.window!;
    await rig.settle(tester);
    final records = <LogRecord>[];
    final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
    addTearDown(logs.cancel);
    await rig.replan(tester, 4);
    expect(records.where((record) => record.loggerName == 'zanshin.window'), isEmpty, reason: 'a quick call');

    // As the engine does while it waits for a frame of the new size.
    var blocks = true;
    window.addListener(() {
      if (blocks) {
        blocks = false;
        sleep(const Duration(milliseconds: 500));
      }
    });
    final double before = window.contentSize.height;
    await rig.replan(tester, 30);
    final double after = window.contentSize.height;
    final LogRecord record = records.singleWhere((record) => record.loggerName == 'zanshin.window');
    expect(record.level, Level.INFO);
    expect(record.message, matches('^a size call blocked for \\d+ ms: ${before.round()} to ${after.round()} high\$'));
  }, bound: true);

  _testWindow(
    'called again while the project window is on a display too low for it, the window shows its footer and goes '
    'on following the list; called back, it is as high as before',
    (tester, rig) async {
      final DialogWindowController window = rig.window!;
      await rig.settle(tester);
      await rig.replan(tester, 30);
      final Size tall = window.contentSize;
      expect(tall.height, greaterThan(480));

      await rig.callAgain(tester, displayHeight: 480);
      expect(window.contentSize, const Size(560, 480), reason: 'the runner limits the height');
      final Rect shown = tester.getRect(find.byType(PushWindow));
      expect(tester.getRect(_id('push-cancel')).bottom, lessThan(shown.bottom), reason: 'the footer is in the window');

      await rig.replan(tester, 1);
      expect(window.contentSize.height, lessThan(480), reason: 'shrinks to a short list');
      await rig.replan(tester, 30);
      expect(window.contentSize, const Size(560, 480), reason: 'grows to the limit again');

      await rig.callAgain(tester, displayHeight: 1000);
      expect(window.contentSize, tall);
    },
    bound: true,
  );

  _testWindow('a limited window called again on the display it is on asks for no size', (tester, rig) async {
    final DialogWindowController window = rig.window!;
    await rig.settle(tester);
    await rig.replan(tester, 30);
    // Before the display limits the window, so it hears of an asked height too.
    final heights = <double>{};
    window.addListener(() => heights.add(window.contentSize.height));
    await rig.callAgain(tester, displayHeight: 480);
    expect(window.contentSize, const Size(560, 480));
    expect(heights, contains(greaterThan(480)), reason: 'after the move it asks for its full height');
    heights.clear();

    await rig.callAgain(tester, displayHeight: 480);
    expect(heights.difference(<double>{480}), isEmpty, reason: 'asking would move a window the user dragged down');
  }, bound: true);

  _testWindow('a window the user resized keeps its size when it is called again onto another display with room for it, '
      'and goes on not following', (tester, rig) async {
    final DialogWindowController window = rig.window!;
    await rig.settle(tester);
    await rig.replan(tester, 30);
    expect(window.contentSize.height, greaterThan(500));
    window.setSize(const Size(600, 500));
    await rig.settle(tester);

    await rig.callAgain(tester, displayHeight: 1000);
    expect(window.contentSize, const Size(600, 500));
    await rig.replan(tester, 1);
    expect(window.contentSize, const Size(600, 500), reason: 'a shorter list changes nothing');
  }, bound: true);

  _testWindow(
    'a window that never became key follows its list from its first frame on, with its minimum',
    (
      tester,
      rig,
    ) async {
      final DialogWindowController window = rig.window!;
      expect(window.isActivated, isFalse, reason: 'the confirmation took the key');
      // The engine sizes the window to its first frame's content: a short "Checking…" sheet.
      window.setSize(const Size(560, 279));
      await rig.settle(tester);
      expect(window.contentSize.width, 560);
      expect(window.contentSize.height, inInclusiveRange(360, 740), reason: 'the minimum and the list set the height');
    },
    bound: true,
    keyed: false,
  );

  _testWindow('the content going drops the sheet and its close handler', (tester, rig) async {
    await tester.pumpWidget(const SizedBox());
    expect(rig.model.pushSheet, isNull);
    expect(rig.windows.redButton, isNull, reason: 'the close handler went with it');
  });
}

void _testWindow(String description, _Body body, {bool bound = false, bool keyed = true}) =>
    testWidgets(description, (tester) async {
      final rig = _Rig();
      await rig.setUp(tester, bound: bound, keyed: keyed);
      await body(tester, rig);
      await rig.done(tester);
    });

Finder _id(String identifier) => find.bySemanticsIdentifier(identifier);

GitPushResult _bare(PushRequest request) => pushResult(<String, List<PushRef>>{
  for (final String remote in request.remotes ?? const <String>['origin']) remote: <PushRef>[pushRef('main')],
});
