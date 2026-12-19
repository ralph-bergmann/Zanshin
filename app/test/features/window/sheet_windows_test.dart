// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show SemanticsFlag, SemanticsNode;
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_window_manager.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/sheet_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/recording_shell.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_component.dart';

const ZsMotion _m = ZsMotion.full;

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late bool windowingWasEnabled;
  late RecordingShell shell;

  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
    ZanshinShellPlatform.instance = shell = RecordingShell();
  });

  tearDown(() async {
    isWindowingEnabled = windowingWasEnabled;
    await shell.close();
  });

  testWidgets('each confirmation takes the lowest free key; a close request asks the sheet; a close before the window '
      'exists destroys it unshown', (tester) async {
    final registry = WindowRegistry();
    final factory = FakeWindowFactory();
    final windows = AppWindows(createController: factory.call, exitProcess: () async {})..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    final sheets = SheetWindows(windows, root: (key, child) => child);
    final requests = <String>[];
    final ZsSheetWindow first = sheets.open(ownerView: 0, title: 'One', onCloseRequested: () => requests.add('one'));
    final ZsSheetWindow second = sheets.open(ownerView: 0, title: 'Two', onCloseRequested: () => requests.add('two'));
    await tester.pump();
    expect(
      <String>[for (final AppWindowRequest request in factory.requests) request.key],
      <String>[
        'confirm-1',
        'confirm-2',
      ],
    );

    windows.requestClose('confirm-2');
    // The close handler runs on a timer (AppWindows).
    await tester.pump(const Duration(milliseconds: 1));
    expect(requests, <String>['two']);
    expect(windows.isOpen('confirm-2'), isTrue, reason: 'the sheet decides');

    first.close();
    second.close();
    final ZsSheetWindow third = sheets.open(ownerView: 0, title: 'Three', onCloseRequested: () {});
    expect(factory.requests.last.key, 'confirm-1', reason: 'the lowest free key again');
    third.close();
    await tester.pump();
    expect(registry.windows, isEmpty);
    expect(windows.isOpen('confirm-1'), isFalse);
  });

  testWidgets('a confirmation closes its window outside a frame, closing or gone', (tester) async {
    final registry = WindowRegistry();
    addTearDown(registry.dispose);
    final windows = _PhaseWindows()..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    Widget host({required bool closing, bool shown = true}) => shellHost(
      ZsSheetWindowScope(
        windows: SheetWindows(windows, root: (key, child) => child),
        child: shown
            ? ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, child: const SizedBox())
            : const SizedBox(),
      ),
    );
    for (final (bool closing, bool shown) in <(bool, bool)>[(true, true), (false, false)]) {
      await tester.pumpWidget(host(closing: false));
      await tester.pump();
      await tester.pumpWidget(host(closing: closing, shown: shown));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    // The native window's destroy draws the app's other views at once, which a frame must not be running for.
    expect(windows.closePhases, <SchedulerPhase>[SchedulerPhase.idle, SchedulerPhase.idle]);
  });

  testWidgets('a confirmation whose window cannot be created cancels, so its question does not wait forever', (
    tester,
  ) async {
    final registry = WindowRegistry();
    addTearDown(registry.dispose);
    final windows = AppWindows(
      createController: (_) async => throw StateError('no window'),
      exitProcess: () async {},
    )..attach(registry);
    var cancels = 0;
    await tester.pumpWidget(
      shellHost(
        ZsSheetWindowScope(
          windows: SheetWindows(windows, root: (key, child) => child),
          child: ZsSheet(semanticLabel: 'Discard changes?', onCancel: () => cancels++, child: const SizedBox()),
        ),
      ),
    );
    await _pumpFrames(tester);
    expect(cancels, 1);
    expect(windows.isOpen('confirm-1'), isFalse);
    await tester.pumpWidget(const SizedBox());
    await _pumpFrames(tester);
  });

  testWidgets('a switch during a held push, with the Push window open, asks in a modal window of its own over the '
      'project window, and nothing of it shows in the project window', (tester) async {
    final _HeldSwitch rig = await _switchDuringHeldPush(tester, shell);

    final AppWindowRequest request = rig.factory.requests.last;
    expect(request.key, 'confirm-1');
    expect(request.dialog, same(confirmWindowSpec));
    expect(request.over, same(rig.windows.controllerOf(mainWindowKey)));
    expect(
      (confirmWindowSpec.level, confirmWindowSpec.chrome),
      (WindowLevel.modalWhileActive, WindowChromeKind.alert),
    );
    // The confirmation's content: its title, and the button that answers it.
    expect(_textIn('confirm-1', 'Switch while the push runs?'), findsOneWidget);
    expect(_textIn(mainWindowKey, 'Switch while the push runs?'), findsNothing);
    expect(find.text('Switch while the push runs?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await _pumpFrames(tester);
    expect(rig.leave(), isFalse);
    expect(rig.windows.isOpen('confirm-1'), isFalse, reason: 'the answer closes its window');
  });

  testWidgets('the leave sheet stays in one confirmation window from asking through waiting to the failure', (
    tester,
  ) async {
    final _HeldSwitch rig = await _switchDuringHeldPush(tester, shell);
    rig.sync.pushAnswer = (_) => pushResult(
      <String, List<PushRef>>{
        'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
      },
      failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected', hint: 'Fetch first'),
    );

    await tester.tap(_textIn('confirm-1', 'Wait and Switch'));
    await _pumpFrames(tester);
    rig.sync.pushGate!.complete();
    await _pumpFrames(tester);

    expect(
      <String>[
        for (final AppWindowRequest request in rig.factory.requests)
          if (isConfirmWindowKey(request.key)) request.key,
      ],
      <String>['confirm-1'],
      reason: 'waiting and the failure reuse the window',
    );
    expect(rig.windows.isOpen('confirm-1'), isTrue);
    expect(_textIn('confirm-1', 'The push failed. Switch anyway?'), findsOneWidget);
    expect(_textIn(mainWindowKey, 'The push failed. Switch anyway?'), findsNothing);
    expect(rig.leave(), isNull, reason: 'the failure asks again');
    await tester.pumpWidget(const SizedBox());
    await _pumpFrames(tester);
  });

  testWidgets(
    'VoiceOver finds only the newest dialog: after its answer the older one, and after both answers the windows '
    'again, their content kept',
    (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final _Ask ask = await _askingWindows(tester, shell, FakeWindowFactory().call);
      expect(_voiceOverButtons(), unorderedEquals(<String>['main', 'projects']));
      final Element content = tester.element(find.byKey(const ValueKey<String>('main')));

      await ask(mainWindowKey, true);
      expect(_voiceOverButtons(), <String>['Answer main']);

      await ask(projectsWindowKey, true);
      expect(_voiceOverButtons(), <String>['Answer projects']);

      await ask(projectsWindowKey, false);
      expect(_voiceOverButtons(), <String>['Answer main']);

      await ask(mainWindowKey, false);
      expect(_voiceOverButtons(), unorderedEquals(<String>['main', 'projects']));
      expect(tester.element(find.byKey(const ValueKey<String>('main'))), same(content));
      semantics.dispose();
    },
  );

  testWidgets('a dialog whose window cannot be created hides no window from VoiceOver', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final factory = FakeWindowFactory();
    final _Ask ask = await _askingWindows(
      tester,
      shell,
      (request) async => isConfirmWindowKey(request.key) ? throw StateError('no window') : await factory(request),
    );

    await ask(mainWindowKey, true);
    expect(_voiceOverButtons(), unorderedEquals(<String>['main', 'projects']));
    await ask(mainWindowKey, false);
    semantics.dispose();
  });

  testWidgets('while "Delete group" asks, Projects takes no folder from the Finder', (tester) async {
    final windows = AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {});
    final TestComponent component = await testComponent(tester, windows: windows);
    addTearDown(component.tracker.dispose);
    addTearDown(component.session.dispose);
    const projects = ProjectsSettings(
      groups: <ProjectGroup>[ProjectGroup(id: 'g1', name: 'Work')],
      projects: <ProjectEntry>[ProjectEntry(path: '/r/one', name: 'one', order: 1)],
    );
    await tester.runAsync(() => component.settings.update((settings) => settings.copyWith(projects: projects)));
    final Widget content = component.projectsWindowFactory.create();
    await _showWindows(tester, shell, windows, <WindowEntry>[
      await windows.create(
        key: projectsWindowKey,
        title: projectsWindowTitle,
        builder: (_) => component.rootFactory.create(
          windowKey: projectsWindowKey,
          child: SizedBox(width: 900, height: 640, child: content),
        ),
        dialog: projectsWindowSpec,
      ),
    ]);
    final int view = windows.viewIdOf(projectsWindowKey)!;
    final Offset row = tester.getCenter(find.text('one'));
    const folders = <String>['/r/new'];
    final Finder landing = find.text('Drop to add folder');
    Future<bool> drag(FolderDragEvent event) async {
      final bool taken = shell.folderDragHandler!(event);
      await tester.pump();
      return taken;
    }

    await tester.tap(find.text('WORK'), buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(_m.durMenu);
    await tester.tap(find.bySemanticsIdentifier('projects-menu-delete'));
    // The menu asks the question once it has left: the drag is over the row before that.
    expect(await drag(FolderDragEntered(viewId: view, position: row, paths: folders)), isTrue);
    expect(landing, findsOneWidget);
    await tester.pump(_m.durBlink * 2);
    await tester.pump(_m.durExit);
    await _pumpFrames(tester);
    expect(_textIn('confirm-1', 'Delete the group Work?'), findsOneWidget);

    expect(await drag(FolderDragUpdated(viewId: view, position: row)), isFalse);
    expect(landing, findsNothing, reason: 'the row the drag was over got its exit');
    expect(await drag(FolderDropped(viewId: view, position: row, paths: folders)), isFalse);
    expect(await drag(FolderDragEntered(viewId: view, position: row, paths: folders)), isFalse);
    expect(landing, findsNothing);
    expect(await drag(FolderDropped(viewId: view, position: row, paths: folders)), isFalse);
    await _pumpFrames(tester);
    expect(component.settings.value.projects, projects);

    await tester.tap(_textIn('confirm-1', 'Cancel'));
    await _pumpFrames(tester);
    expect(
      await drag(FolderDragEntered(viewId: view, position: row, paths: folders)),
      isTrue,
      reason: 'answered',
    );
    expect(landing, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pumpFrames(tester);
  });
}

/// The names of the buttons VoiceOver finds in all windows.
List<String> _voiceOverButtons() => <String>[
  for (final SemanticsNode node in find.semantics.byFlag(SemanticsFlag.isButton).evaluate()) node.label,
];

/// Asks in the window `key`, or takes the question away.
typedef _Ask = Future<void> Function(String key, bool asking);

/// The project window and Projects, each with a button of its key's name under a real window root, and while it asks a
/// dialog with the button "Answer" and the key.
Future<_Ask> _askingWindows(WidgetTester tester, RecordingShell shell, AppWindowFactory createController) async {
  final windows = AppWindows(createController: createController, exitProcess: () async {});
  final TestComponent component = await testComponent(tester, windows: windows);
  addTearDown(component.tracker.dispose);
  final asks = <String, ValueNotifier<bool>>{
    for (final key in <String>[mainWindowKey, projectsWindowKey]) key: ValueNotifier<bool>(false),
  };
  Widget button(String label) => Semantics(
    key: ValueKey<String>(label),
    container: true,
    button: true,
    label: label,
    child: const SizedBox.square(dimension: 20),
  );
  Widget content(String key) => component.rootFactory.create(
    windowKey: key,
    child: SizedBox(
      width: 900,
      height: 640,
      child: ValueListenableBuilder<bool>(
        valueListenable: asks[key]!,
        builder: (context, asking, child) => Stack(
          children: <Widget>[
            child!,
            if (asking) ZsSheet(semanticLabel: 'Question', onCancel: () {}, child: button('Answer $key')),
          ],
        ),
        child: button(key),
      ),
    ),
  );
  await _showWindows(tester, shell, windows, <WindowEntry>[
    await windows.create(key: mainWindowKey, title: 'Zanshin', builder: (_) => content(mainWindowKey)),
    await windows.create(
      key: projectsWindowKey,
      title: projectsWindowTitle,
      builder: (_) => content(projectsWindowKey),
      dialog: projectsWindowSpec,
    ),
  ]);
  return (key, asking) async {
    asks[key]!.value = asking;
    await _pumpFrames(tester);
  };
}

/// Shows [entries], the open windows of [windows], each in a view of its own.
Future<void> _showWindows(
  WidgetTester tester,
  RecordingShell shell,
  AppWindows windows,
  List<WindowEntry> entries,
) async {
  addTearDown(() {
    for (final key in <String>['confirm-2', 'confirm-1', projectsWindowKey, mainWindowKey]) {
      windows.controllerOf(key)?.destroy();
    }
  });
  await tester.pumpWidget(AppWindowManager(windows: windows, initialWindows: entries), wrapWithView: false);
  shell.theme.complete(const ShellTheme(brightness: Brightness.dark, accentColor: Color(0xFF4757A1)));
  await _pumpFrames(tester);
}

/// The confirmation's text [text] inside the window [key].
Finder _textIn(String key, String text) =>
    find.descendant(of: find.byKey(ValueKey<String>('window:$key')), matching: find.text(text));

Future<void> _pumpFrames(WidgetTester tester) async {
  // A duration lets the timer a confirmation closes its window on run.
  for (var i = 0; i < 6; i++) {
    await tester.pump(Duration.zero);
  }
}

/// Windows over a fake factory that record the scheduler phase of each close.
class _PhaseWindows extends AppWindows {
  _PhaseWindows() : super(createController: FakeWindowFactory().call, exitProcess: () async {});

  final closePhases = <SchedulerPhase>[];

  @override
  void close(String key) {
    closePhases.add(SchedulerBinding.instance.schedulerPhase);
    super.close(key);
  }
}

/// What [_switchDuringHeldPush] leaves for the test: `leave` gives the answer once there is one.
typedef _HeldSwitch = ({FakeWindowFactory factory, AppWindows windows, FakeRemoteSync sync, ValueGetter<bool?> leave});

/// Opens the project window with the leave sheet and the Push window, holds a push, and asks to switch projects.
Future<_HeldSwitch> _switchDuringHeldPush(WidgetTester tester, RecordingShell shell) async {
  final factory = FakeWindowFactory();
  final windows = AppWindows(createController: factory.call, exitProcess: () async {});
  final TestComponent component = await testComponent(tester, windows: windows);
  addTearDown(component.tracker.dispose);
  final sync = FakeRemoteSync()..pushGate = Completer<void>();
  final graph = GraphViewModel();
  final toasts = ShellToasts();
  final model = SyncModel(sync: sync, graph: graph, toasts: toasts, pollSetting: () => RemotePollSetting.off);
  final sheet = LeaveSheetModel(sync: model, windows: windows);
  final WindowEntry main = await windows.create(
    key: mainWindowKey,
    title: 'Zanshin',
    builder: (_) => component.rootFactory.create(
      windowKey: mainWindowKey,
      // A fixed size: the test window's view takes any size from its minimum up.
      child: SizedBox(
        width: 1000,
        height: 700,
        child: LeaveSheetHost(model: sheet, child: const SizedBox.expand()),
      ),
    ),
  );
  addTearDown(() {
    for (final key in <String>['confirm-1', pushWindowKey, mainWindowKey]) {
      windows.controllerOf(key)?.destroy();
    }
    sheet.dispose();
    model.dispose();
    toasts.dispose();
    graph.dispose();
  });
  await tester.pumpWidget(AppWindowManager(windows: windows, initialWindows: <WindowEntry>[main]), wrapWithView: false);
  shell.theme.complete(const ShellTheme(brightness: Brightness.dark, accentColor: Color(0xFF4757A1)));
  await tester.pump();
  await windows.openOrActivate(
    key: pushWindowKey,
    title: 'Push',
    builder: (_) => const SizedBox(),
    dialog: pushWindowSpec,
  );
  await tester.pump();
  unawaited(
    model.pushNow(const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main'])),
  );
  await tester.pump();
  bool? leave;
  unawaited(windows.mayClose(kind: LeaveKind.switchProject).then((answer) => leave = answer));
  await _pumpFrames(tester);
  return (factory: factory, windows: windows, sync: sync, leave: () => leave);
}
