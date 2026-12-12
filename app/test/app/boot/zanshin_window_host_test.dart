// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:io';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/app/boot/zanshin_window_host.dart';
import 'package:zanshin/src/app/menu/app_menu_model.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_search_focus.dart';
import 'package:zanshin/src/features/window/active_window_tracker.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart' show ZanshinShellPlatform;

import '../../helpers/fake_projects.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/recording_shell.dart';

const _projectsContent = SizedBox(key: ValueKey<String>('projects content'));
const _projectContent = SizedBox(key: ValueKey<String>('project content'));

void main() {
  late bool windowingWasEnabled;

  setUp(() {
    // The machine-global `flutter config --enable-windowing` decides this at
    // compile time; pin it so the test does not depend on the machine.
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
  });

  tearDown(() {
    isWindowingEnabled = windowingWasEnabled;
  });

  testWidgets('Projects first: its request, its content through runWidget, then the project window beside it', (
    tester,
  ) async {
    final factory = FakeWindowFactory();
    final exits = <String>[];
    // The exit is injected because `flutter_test`'s binding throws on a
    // required application exit rather than recording it.
    final windows = AppWindows(createController: factory.call, exitProcess: () async => exits.add('exit'));
    addTearDown(() {
      for (final key in <String>[mainWindowKey, projectsWindowKey]) {
        windows.controllerOf(key)?.destroy();
      }
    });
    final menuCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, (call) async {
      menuCalls.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, null));
    final host = ZanshinWindowHost(windows: windows);

    await host.openProjects(_projectsContent);

    final AppWindowRequest request = factory.requests.single;
    expect(request.key, projectsWindowKey);
    expect(request.title, 'Projects');
    // The spec's plan is pinned in app_windows_test.dart; the host's part is handing over this spec.
    expect(request.dialog, same(projectsWindowSpec));

    await tester.pump();
    expect(find.byKey(_projectsContent.key!), findsOneWidget, reason: 'the first window is the one runWidget got');
    Iterable<BaseWindowController> shown() =>
        tester.widgetList<Window>(find.byType(Window)).map((window) => window.controller);
    expect(shown().single, same(windows.controllerOf(projectsWindowKey)));
    expect(
      tester.widget<PlatformMenuBar>(find.byType(PlatformMenuBar)).menus.map((menu) => (menu as PlatformMenu).label),
      <String>['Zanshin', 'Window'],
      reason: "the boot's menu bar holds the system's items until the model arrives",
    );
    expect(menuCalls.map((call) => call.method), contains('Menu.setMenus'));

    await host.openMain(_projectContent);
    await tester.pump();

    expect(factory.requests.map((request) => request.key), <String>[projectsWindowKey, mainWindowKey]);
    final AppWindowRequest mainRequest = factory.requests.last;
    expect(mainRequest.title, mainWindowTitle);
    expect(mainRequest.dialog, isNull);
    expect(
      shown(),
      <BaseWindowController?>[windows.controllerOf(projectsWindowKey), windows.controllerOf(mainWindowKey)],
      reason: 'the later window goes through the registry, beside the first',
    );
    expect(find.byKey(_projectContent.key!), findsOneWidget);
    expect(find.byKey(_projectsContent.key!), findsOneWidget);

    windows.close(projectsWindowKey);
    await tester.pump();

    expect(shown().single, same(windows.controllerOf(mainWindowKey)), reason: 'the first window can go like any other');
    expect(find.byKey(_projectsContent.key!), findsNothing);
    expect(find.byKey(_projectContent.key!), findsOneWidget);
    expect(exits, isEmpty);
    // The menu bar's system items exist on macOS only.
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets("showMenu hands the menu bar the app's menus in place of the boot's system items", (tester) async {
    final windows = AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {});
    addTearDown(() => windows.controllerOf(projectsWindowKey)?.destroy());
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, null));
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('zanshin_window_host_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    final SettingsStore store = (await tester.runAsync(() => SettingsStore.load(File('${dir.path}/settings.json'))))!;
    final session = ProjectSession(registry: ProjectRegistry(store), repos: FakeProjectRepos());
    addTearDown(session.dispose);
    final tracker = ActiveWindowTracker();
    addTearDown(tracker.dispose);
    final graph = ActiveGraph();
    addTearDown(graph.dispose);
    // The menu follows the windows' full screen through the shell.
    final shell = RecordingShell();
    ZanshinShellPlatform.instance = shell;
    addTearDown(shell.close);
    final model = AppMenuModel(
      tracker,
      session,
      store,
      graph,
      ProjectsSearchFocus(),
      windows,
      FakeWindowActions(),
      (_) async {},
    );
    addTearDown(model.dispose);
    final host = ZanshinWindowHost(windows: windows);
    await host.openProjects(_projectsContent);
    await tester.pump();
    List<String> labels() => <String>[
      for (final PlatformMenuItem menu in tester.widget<PlatformMenuBar>(find.byType(PlatformMenuBar)).menus)
        menu.label,
    ];
    final List<String> bootLabels = labels();
    expect(bootLabels, <String>['Zanshin', 'Window'], reason: "the boot's system items");

    host.showMenu(model);
    await tester.pump();

    final List<String> appLabels = labels();
    expect(appLabels, <String>['Zanshin', 'File', 'Edit', 'View', 'Change', 'Go', 'Window', 'Help']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('closing the front window leaves the frontmost remaining window key, not the hidden next one', (
    tester,
  ) async {
    final _OpenWindows open = await _openWindows(tester);
    await open.engine.bringToFront(mainWindowKey);
    await open.engine.bringToFront(settingsWindowKey);
    expect(open.engine.order, <String>[settingsWindowKey, mainWindowKey, projectsWindowKey]);

    final List<String> requests = await open.engine.close(settingsWindowKey);

    expect(open.engine.key, mainWindowKey);
    expect(requests, isNot(contains(projectsWindowKey)), reason: 'nothing asks for the hidden Projects window');
    tester.testTextInput.enterText('typed');
    await tester.pump();
    expect(open.texts(), <String, String>{mainWindowKey: 'typed', projectsWindowKey: ''});
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('closing a window that is not key leaves the keys with the key window', (tester) async {
    final _OpenWindows open = await _openWindows(tester);
    await open.engine.bringToFront(mainWindowKey);

    final List<String> requests = await open.engine.close(settingsWindowKey);

    expect(open.engine.key, mainWindowKey);
    expect(requests, isEmpty);
    tester.testTextInput.enterText('typed');
    await tester.pump();
    expect(open.texts(), <String, String>{mainWindowKey: 'typed', projectsWindowKey: ''});
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // Guards a key that stays the same on every build; Flutter's own WindowManager passes it too.
  testWidgets('the window the close makes key keeps the field that had the focus', (tester) async {
    final _OpenWindows open = await _openWindows(tester, projectsAutofocus: false);
    open.fields[projectsWindowKey]!.focus.requestFocus();
    await open.engine.settle();
    await open.engine.bringToFront(settingsWindowKey);
    expect(open.engine.order, <String>[settingsWindowKey, projectsWindowKey, mainWindowKey]);

    await open.engine.close(settingsWindowKey);

    expect(open.engine.key, projectsWindowKey);
    tester.testTextInput.enterText('typed');
    await tester.pump();
    expect(open.texts(), <String, String>{mainWindowKey: '', projectsWindowKey: 'typed'});
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a window whose content asks for the focus without a close becomes key', (tester) async {
    final _OpenWindows open = await _openWindows(tester);
    await open.engine.bringToFront(settingsWindowKey);

    open.fields[mainWindowKey]!.focus.requestFocus();
    await open.engine.settle();

    expect(open.engine.key, mainWindowKey);
    tester.testTextInput.enterText('typed');
    await tester.pump();
    expect(open.texts()[mainWindowKey], 'typed');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}

/// The text field in a window.
class _Field {
  _Field(String key) : focus = FocusNode(debugLabel: key);

  final FocusNode focus;
  final text = TextEditingController();

  /// The window's content. The app has two kinds of window roots: a navigator takes the focus on its own whenever its
  /// place in the tree changes, a root without one never does.
  Widget content({bool autofocus = true}) {
    final field = EditableText(
      controller: text,
      focusNode: focus,
      autofocus: autofocus,
      style: const TextStyle(),
      cursorColor: const Color(0xFF000000),
      backgroundCursorColor: const Color(0xFF000000),
    );
    return SizedBox(
      width: 1000,
      height: 700,
      child: WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(settings, builder) =>
            PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
        home: autofocus ? field : null,
        builder: autofocus ? null : (_, _) => field,
      ),
    );
  }

  void dispose() {
    focus.dispose();
    text.dispose();
  }
}

/// The windows [_openWindows] opened: the text field in each, and which one is key.
class _OpenWindows {
  _OpenWindows(this.engine, this.fields);

  final _KeyWindows engine;
  final Map<String, _Field> fields;

  /// What the fields of the open windows hold.
  Map<String, String> texts() => <String, String>{
    for (final MapEntry<String, _Field>(:String key, :_Field value) in fields.entries)
      if (engine.order.contains(key)) key: value.text.text,
  };
}

/// Opens the project window, Settings and Projects in this order, each with a text field that takes the focus on its
/// own, Projects' only with [projectsAutofocus].
Future<_OpenWindows> _openWindows(WidgetTester tester, {bool projectsAutofocus = true}) async {
  final windows = AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {});
  final fields = <String, _Field>{
    for (final key in <String>[mainWindowKey, settingsWindowKey, projectsWindowKey]) key: _Field(key),
  };
  addTearDown(() {
    fields.keys.forEach(windows.close);
    for (final _Field field in fields.values) {
      field.dispose();
    }
  });
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, (_) async => null);
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, null));
  // Drops the focus requests of the tests before: their windows are gone.
  tester.platformDispatcher.resetFocusedViewTestValues();
  final host = ZanshinWindowHost(windows: windows);
  final engine = _KeyWindows(tester, windows);
  await host.openMain(fields[mainWindowKey]!.content());
  await engine.bringToFront(mainWindowKey);
  await windows.openOrActivate(
    key: settingsWindowKey,
    title: 'General',
    builder: (_) => fields[settingsWindowKey]!.content(),
    dialog: settingsWindowSpec,
  );
  await engine.bringToFront(settingsWindowKey);
  await host.openProjects(fields[projectsWindowKey]!.content(autofocus: projectsAutofocus));
  await engine.bringToFront(projectsWindowKey);
  return _OpenWindows(engine, fields);
}

/// Stands in for AppKit and the engine's view focus, after the log of a run on the real ones: a window that becomes key
/// takes the focus from the old key window, and a focus request from Flutter makes its window key without moving it.
class _KeyWindows {
  _KeyWindows(this._tester, this._windows);

  final WidgetTester _tester;
  final AppWindows _windows;

  /// The open windows front to back.
  final order = <String>[];

  /// The key window.
  String? key;

  /// How many of Flutter's focus requests were carried out.
  var _answered = 0;

  /// Puts the window [window] in front of the others and makes it key, as its first frame, a click or ⌘` does.
  Future<void> bringToFront(String window) async {
    await _tester.pump();
    order
      ..remove(window)
      ..insert(0, window);
    _makeKey(window);
    await settle();
  }

  /// Closes the window [window] and answers the windows Flutter asked to focus afterwards. When it was key, AppKit makes
  /// the frontmost remaining window key before Flutter hears that the window is gone, and the engine reports no lost
  /// focus for the closed one.
  Future<List<String>> close(String window) async {
    order.remove(window);
    if (window == key) {
      key = order.first;
      _report(order.first, ViewFocusState.focused);
      // Two events of the engine: Flutter has moved the focus by the second.
      await _tester.idle();
    }
    _windows.close(window);
    return settle();
  }

  /// Pumps until Flutter asks for no more focus, and answers the windows it asked for.
  Future<List<String>> settle() async {
    final requested = <String>[];
    while (true) {
      await _tester.pump();
      final List<ViewFocusEvent> requests = _tester.platformDispatcher.testFocusEvents.sublist(_answered);
      if (requests.isEmpty) {
        return requested;
      }
      _answered += requests.length;
      for (final request in requests) {
        final String window = _windows.keyOfView(request.viewId)!;
        requested.add(window);
        _makeKey(window);
      }
    }
  }

  void _makeKey(String window) {
    if (window == key) {
      return;
    }
    if (key case final String old) {
      _report(old, ViewFocusState.unfocused);
    }
    key = window;
    _report(window, ViewFocusState.focused);
  }

  void _report(String window, ViewFocusState state) => _tester.platformDispatcher.notifyViewFocusChanged(
    ViewFocusEvent(viewId: _windows.viewIdOf(window)!, state: state, direction: ViewFocusDirection.undefined),
  );
}
