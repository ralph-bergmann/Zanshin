// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/remembered_dialog_window_controller.dart' show FollowsProjectWindow;
import 'package:zanshin/src/features/window/remembered_window_controller.dart' show windowFramesChannel;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_windows.dart';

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

  /// A registry, the windows over it, their factory and the log of process exits, with every window destroyed again
  /// when the test ends.
  (WindowRegistry, AppWindows, FakeWindowFactory, List<String>) newWindows() {
    final registry = WindowRegistry();
    final exits = <String>[];
    final factory = FakeWindowFactory();
    // The exit is injected because `flutter_test`'s binding throws on a
    // required application exit rather than recording it.
    final windows = AppWindows(createController: factory.call, exitProcess: () async => exits.add('exit'))
      ..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    return (registry, windows, factory, exits);
  }

  testWidgets("a project window created without constraints gets the project window's minimum, 880 × 560", (
    tester,
  ) async {
    final (_, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    windows.register(await windows.create(key: mainWindowKey, title: 'Zanshin', builder: _nothing));

    expect(defaultWindowConstraints, const BoxConstraints(minWidth: 880, minHeight: 560));
    final AppWindowRequest request = factory.requests.single;
    expect(request.constraints, defaultWindowConstraints);
    expect(request.size, defaultWindowSize);
    expect(request.dialog, isNull);
  });

  testWidgets('each dialog controller receives exactly the constraints it passed, never the project window minimum', (
    tester,
  ) async {
    final (WindowRegistry registry, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: projectsWindowTitle,
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    await windows.openOrActivate(
      key: revsetConfigsWindowKey,
      title: 'jj log Configurations',
      builder: _nothing,
      dialog: _configurations,
    );

    expect(
      factory.requests.map((request) => request.constraints),
      <BoxConstraints>[
        defaultWindowConstraints,
        const BoxConstraints(minWidth: 680, minHeight: 440),
        const BoxConstraints(maxWidth: 620, maxHeight: 740),
        const BoxConstraints(minWidth: 820, minHeight: 460),
      ],
    );
    expect(factory.requests.map((request) => request.size), <Size?>[
      defaultWindowSize,
      const Size(900, 640),
      null,
      const Size(880, 580),
    ]);
    expect(registry.windows.first.controller, isA<WindowController>());
    expect(registry.windows.skip(1).map((entry) => entry.controller), everyElement(isA<DialogWindowController>()));
    expect(projectsWindowSpec.size, const Size(900, 640));
    expect(projectsWindowSpec.resizable, isTrue);
    expect(projectsWindowSpec.frame, WindowFrameMode.full);
    expect(projectsWindowSpec.level, WindowLevel.normal);
    expect(projectsWindowSpec.keepsAppAlive, isTrue);
  });

  testWidgets("planNativeWindow names each request's controller, its size, constraints, resizability and restore", (
    tester,
  ) async {
    final (_, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    // Not the defaults, so a plan that ignored the request's size or constraints would fail.
    await windows.openOrActivate(
      key: mainWindowKey,
      title: 'Zanshin',
      builder: _nothing,
      size: const Size(1000, 700),
      constraints: const BoxConstraints(minWidth: 900, minHeight: 600),
    );
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: projectsWindowTitle,
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    await windows.openOrActivate(
      key: revsetConfigsWindowKey,
      title: 'jj log Configurations',
      builder: _nothing,
      dialog: _configurations,
    );
    final List<NativeWindowPlan> plans = factory.requests.map(planNativeWindow).toList();

    expect(
      AppWindows().createController,
      same(createRememberedWindow),
      reason: 'the real factory carries the plan out',
    );
    expect(
      AppWindows().placeButtons,
      same(placeRememberedWindowButtons),
      reason: "the real placer tells the runner a zoom change's line",
    );
    expect(
      AppWindows().followDialog,
      same(followRememberedDialog),
      reason: 'the real follower asks the runner to move a dialog called again',
    );
    expect(
      AppWindows().stackWindows,
      same(stackRememberedWindows),
      reason: 'the real stacking asks the runner for the order of the windows a quit asks in',
    );
    expect(
      AppWindows().markEdited,
      same(markRememberedWindowEdited),
      reason: "the real marker sets the NSWindow's edited state",
    );
    expect(plans, hasLength(4));
    final [NativeWindowPlan project, NativeWindowPlan projects, NativeWindowPlan settings, NativeWindowPlan configs] =
        plans;
    expect(
      project,
      isA<ProjectWindowPlan>()
          .having((plan) => plan.title, 'title', 'Zanshin')
          .having((plan) => plan.size, 'size', const Size(1000, 700))
          .having((plan) => plan.constraints, 'constraints', const BoxConstraints(minWidth: 900, minHeight: 600))
          .having((plan) => plan.resizable, 'resizable', isTrue),
    );
    expect(project.runnerArguments(window: 1), <String, Object>{
      'window': 1,
      'key': 'main',
      'chrome': 'main',
      'frame': 'full',
      'level': 'normal',
      'buttonMidY': 34.0,
    });

    final TypeMatcher<DialogWindowPlan> dialogPlan = isA<DialogWindowPlan>();
    expect(
      projects,
      dialogPlan
          .having((plan) => plan.title, 'title', 'Projects')
          .having((plan) => plan.size, 'size', const Size(900, 640))
          .having((plan) => plan.constraints, 'constraints', const BoxConstraints(minWidth: 680, minHeight: 440))
          .having((plan) => plan.resizable, 'resizable', isTrue),
    );
    expect(projects.runnerArguments(window: 2), <String, Object>{
      'window': 2,
      'key': 'projects',
      'chrome': 'secondary',
      'frame': 'full',
      'level': 'normal',
    });

    expect(
      settings,
      dialogPlan
          .having((plan) => plan.size, 'size', isNull)
          .having((plan) => plan.constraints, 'constraints', const BoxConstraints(maxWidth: 620, maxHeight: 740))
          .having((plan) => plan.resizable, 'resizable', isTrue),
      reason: 'content-sized, resizable (Story 11.19)',
    );
    expect(settingsWindowSpec.keepsAppAlive, isFalse);
    expect(settingsWindowMinimum, const Size(620, 420), reason: 'set after the first frame');
    expect(settings.runnerArguments(window: 3), <String, Object>{
      'window': 3,
      'key': 'settings',
      'chrome': 'secondary',
      'frame': 'position',
      'level': 'normal',
    });

    expect(
      configs,
      dialogPlan
          .having((plan) => plan.size, 'size', const Size(880, 580))
          .having((plan) => plan.constraints, 'constraints', const BoxConstraints(minWidth: 820, minHeight: 460))
          .having((plan) => plan.resizable, 'resizable', isTrue),
      reason: 'floating while active',
    );
    expect(configs.runnerArguments(window: 4), <String, Object>{
      'window': 4,
      'key': 'revset-configs',
      'chrome': 'secondary',
      'frame': 'full',
      'level': 'floating',
    });
  });

  testWidgets('a dialog window takes its size and constraints from its spec only', (tester) async {
    final (_, AppWindows windows, _, _) = newWindows();

    await expectLater(
      windows.create(
        key: settingsWindowKey,
        title: 'General',
        builder: _nothing,
        size: const Size(1, 1),
        dialog: _settings,
      ),
      throwsArgumentError,
    );
    await expectLater(
      windows.create(
        key: settingsWindowKey,
        title: 'General',
        builder: _nothing,
        constraints: const BoxConstraints(),
        dialog: _settings,
      ),
      throwsArgumentError,
    );
  });

  testWidgets('a window sized to its content takes no minimum: its first, empty view would be refused', (tester) async {
    final (_, AppWindows windows, FakeWindowFactory factory, _) = newWindows();

    await expectLater(
      windows.create(
        key: settingsWindowKey,
        title: 'General',
        builder: _nothing,
        dialog: const DialogWindowSpec(constraints: BoxConstraints(minWidth: 620, maxWidth: 620, maxHeight: 740)),
      ),
      throwsArgumentError,
    );
    expect(factory.requests, isEmpty);
    expect(windows.isOpen(settingsWindowKey), isFalse);
  });

  testWidgets('openOrActivate registers a new window', (tester) async {
    final (WindowRegistry registry, AppWindows windows, _, _) = newWindows();

    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    expect(registry.windows, hasLength(1));
    expect(windows.isOpen(projectsWindowKey), isTrue);
    expect(windows.controllerOf(projectsWindowKey), isA<DialogWindowController>());
  });

  testWidgets('a second open of the same key activates the window instead of creating another', (tester) async {
    final (WindowRegistry registry, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    final projects = windows.controllerOf(projectsWindowKey)! as DialogWindowController;

    // The window created last is the active one.
    expect(projects.isActivated, isFalse);

    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    expect(registry.windows, hasLength(2));
    expect(projects.isActivated, isTrue);
  });

  group('an open dialog called again', () {
    /// Windows whose follower runs [follow], over a registry torn down with the test.
    AppWindows followingWindows(DialogFollower follow) {
      final registry = WindowRegistry();
      final windows = AppWindows(
        createController: FakeWindowFactory().call,
        exitProcess: () async {},
        followDialog: follow,
      )..attach(registry);
      addTearDown(() {
        for (final WindowEntry entry in registry.windows) {
          entry.controller.destroy();
        }
      });
      return windows;
    }

    /// Opens the project window, Projects and Settings (the active one).
    Future<void> openThree(AppWindows windows) async {
      await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
      await windows.openOrActivate(
        key: projectsWindowKey,
        title: 'Projects',
        builder: _nothing,
        dialog: projectsWindowSpec,
      );
      await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    }

    Future<void> openProjects(AppWindows windows) => windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    testWidgets('follows the project window before it comes to the front; the project window is not followed', (
      tester,
    ) async {
      final followed = <(DialogWindowController, bool)>[];
      final AppWindows windows = followingWindows((dialog) async {
        followed.add((dialog, dialog.isActivated));
        return true;
      });
      await openThree(windows);
      expect(followed, isEmpty, reason: 'a first open places the window natively');
      final projects = windows.controllerOf(projectsWindowKey)! as DialogWindowController;

      await openProjects(windows);

      expect(followed, <(DialogWindowController, bool)>[(projects, false)], reason: 'followed while still behind');
      expect(projects.isActivated, isTrue);

      await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
      expect(followed, hasLength(1), reason: 'the project window is never followed');
      expect((windows.controllerOf(mainWindowKey)! as WindowController).isActivated, isTrue);
    });

    testWidgets('a dialog closed during the follow is not activated', (tester) async {
      late AppWindows windows;
      windows = followingWindows((dialog) async {
        windows.close(projectsWindowKey);
        return true;
      });
      await openThree(windows);
      final settings = windows.controllerOf(settingsWindowKey)! as DialogWindowController;

      await openProjects(windows);

      expect(windows.isOpen(projectsWindowKey), isFalse);
      expect(settings.isActivated, isTrue, reason: 'nothing else came to the front');
    });

    testWidgets("the dialog's move handler hears that the follow starts, then whether the window moved or stayed", (
      tester,
    ) async {
      final log = <Object>[];
      var moves = true;
      var fails = false;
      final AppWindows windows = followingWindows((dialog) async {
        log.add('follow');
        await null;
        log.add('answer');
        if (fails) {
          throw StateError('no runner');
        }
        return moves;
      });
      await openThree(windows);
      windows
        ..setMoveHandler(projectsWindowKey, log.add)
        ..setMoveHandler(settingsWindowKey, (_) => log.add('settings'));

      await openProjects(windows);
      expect(log, <Object>[DialogMove.started, 'follow', 'answer', DialogMove.moved]);

      log.clear();
      moves = false;
      await openProjects(windows);
      expect(log, <Object>[DialogMove.started, 'follow', 'answer', DialogMove.stayed]);

      log.clear();
      (moves, fails) = (true, true);
      await openProjects(windows);
      expect(log, <Object>[DialogMove.started, 'follow', 'answer', DialogMove.stayed], reason: 'a failed move is over');

      log.clear();
      windows.setMoveHandler(projectsWindowKey, null);
      await openProjects(windows);
      expect(log, <Object>['follow', 'answer']);
    });

    testWidgets('a dialog closed during the follow hears nothing more, nor does one opened in its place', (
      tester,
    ) async {
      final moves = <DialogMove>[];
      late AppWindows windows;
      windows = followingWindows((dialog) async {
        windows.close(projectsWindowKey);
        await openProjects(windows);
        return true;
      });
      await openThree(windows);
      windows.setMoveHandler(projectsWindowKey, moves.add);
      final BaseWindowController first = windows.controllerOf(projectsWindowKey)!;

      await openProjects(windows);

      expect(windows.controllerOf(projectsWindowKey), isNot(same(first)), reason: 'a new window under the same key');
      expect(moves, <DialogMove>[DialogMove.started]);
    });

    testWidgets('a failing follow is logged and the dialog still comes to the front', (tester) async {
      final AppWindows windows = followingWindows((dialog) async => throw StateError('no runner'));
      await openThree(windows);
      final projects = windows.controllerOf(projectsWindowKey)! as DialogWindowController;

      await openProjects(windows);

      expect(projects.isActivated, isTrue);
    });
  });

  testWidgets('the real follower and placer send nothing for a controller that is not a remembered one', (
    tester,
  ) async {
    final (_, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, null));

    expect(await followRememberedDialog(windows.controllerOf(projectsWindowKey)! as DialogWindowController), isFalse);
    await placeRememberedWindowButtons(windows.controllerOf(mainWindowKey)! as WindowController, 30);
    await markRememberedWindowEdited(windows.controllerOf(projectsWindowKey)!, true);

    expect(calls, isEmpty);
  });

  group('unsaved edits', () {
    /// Windows whose marker runs [mark], over a registry torn down with the test, with the project window and Settings
    /// open.
    Future<AppWindows> markingWindows(WindowEditedMarker mark) async {
      final registry = WindowRegistry();
      final windows = AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {}, markEdited: mark)
        ..attach(registry);
      addTearDown(() {
        for (final WindowEntry entry in registry.windows) {
          entry.controller.destroy();
        }
      });
      await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
      await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
      return windows;
    }

    testWidgets('setEdited marks the open window once per change, and isEdited follows', (tester) async {
      final marked = <(BaseWindowController, bool)>[];
      final AppWindows windows = await markingWindows((window, edited) async => marked.add((window, edited)));
      final BaseWindowController settings = windows.controllerOf(settingsWindowKey)!;

      windows
        ..setEdited(settingsWindowKey, edited: true)
        ..setEdited(settingsWindowKey, edited: true);
      expect(windows.isEdited(settingsWindowKey), isTrue);
      expect(windows.isEdited(mainWindowKey), isFalse, reason: 'only the window that reported');
      expect(marked, <(BaseWindowController, bool)>[(settings, true)], reason: 'a repeated report sends nothing');

      windows
        ..setEdited(settingsWindowKey, edited: false)
        ..setEdited(settingsWindowKey, edited: false);
      expect(windows.isEdited(settingsWindowKey), isFalse);
      expect(marked, <(BaseWindowController, bool)>[(settings, true), (settings, false)]);
    });

    testWidgets('a closed window forgets its edits and opens again clean; a window not open is not marked', (
      tester,
    ) async {
      final marked = <(BaseWindowController, bool)>[];
      final AppWindows windows = await markingWindows((window, edited) async => marked.add((window, edited)))
        ..setEdited(settingsWindowKey, edited: true)
        ..close(settingsWindowKey);
      expect(windows.isEdited(settingsWindowKey), isFalse, reason: "a closed window's key is forgotten");
      await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
      expect(windows.isEdited(settingsWindowKey), isFalse, reason: 'the reopened window starts clean');

      windows.setEdited(revsetConfigsWindowKey, edited: true);
      expect(windows.isEdited(revsetConfigsWindowKey), isTrue);
      expect(marked, hasLength(1), reason: 'a window that is not open has no native window to mark');
    });

    testWidgets('a failing marker is logged as a warning and the edited state still follows', (tester) async {
      final records = <LogRecord>[];
      final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
      addTearDown(logs.cancel);
      final AppWindows windows = await markingWindows((window, edited) async => throw MissingPluginException('none'));

      windows.setEdited(settingsWindowKey, edited: true);
      await tester.pump();

      expect(windows.isEdited(settingsWindowKey), isTrue);
      expect(
        records,
        contains(
          isA<LogRecord>()
              .having((r) => r.level, 'level', Level.WARNING)
              .having((r) => r.error, 'error', isA<MissingPluginException>()),
        ),
      );
      windows.setEdited(settingsWindowKey, edited: false);
      expect(windows.isEdited(settingsWindowKey), isFalse);
    });
  });

  test('the real follower moves a dialog that follows the project window and hands on its answer', () async {
    final dialog = _FollowingDialog();
    expect(await followRememberedDialog(dialog), isTrue);
    expect(dialog.follows, 1);
  });

  testWidgets('two opens of one key at once make one window', (tester) async {
    final (WindowRegistry registry, AppWindows windows, FakeWindowFactory factory, _) = newWindows();

    await Future.wait(<Future<void>>[
      windows.openOrActivate(key: projectsWindowKey, title: 'Projects', builder: _nothing, dialog: projectsWindowSpec),
      windows.openOrActivate(key: projectsWindowKey, title: 'Projects', builder: _nothing, dialog: projectsWindowSpec),
    ]);

    final Matcher oneEntry = hasLength(1);
    expect(factory.requests, oneEntry);
    expect(registry.windows, oneEntry);
  });

  testWidgets('a destroyed window unregisters itself and its key opens again', (tester) async {
    final (WindowRegistry registry, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    windows.controllerOf(projectsWindowKey)!.destroy();

    expect(registry.windows, hasLength(1));
    expect(windows.isOpen(projectsWindowKey), isFalse);

    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    expect(registry.windows, hasLength(2));
    expect(factory.requests, hasLength(3));
  });

  testWidgets('close destroys the window of a key; a key that is not open is left alone', (tester) async {
    final (WindowRegistry registry, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);

    windows
      ..close(settingsWindowKey)
      ..close(revsetConfigsWindowKey);

    expect(registry.windows, hasLength(1));
    expect(windows.isOpen(settingsWindowKey), isFalse);
  });

  testWidgets("a close request runs the key's handler instead of destroying; without one the window goes", (
    tester,
  ) async {
    final (WindowRegistry registry, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    var requests = 0;
    windows.setCloseHandler(mainWindowKey, () async => requests++);
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    final BaseWindowController main = windows.controllerOf(mainWindowKey)!;
    final BaseWindowController projects = windows.controllerOf(projectsWindowKey)!;

    factory.requestClose(main);
    // The handler runs from a timer, not from the native callback: after an isolateLocal callback Dart runs no
    // microtask until the next message, which an inactive app only gets on focus.
    expect(requests, 0);
    await tester.pump(Duration.zero);

    expect(requests, 1);
    expect(windows.isOpen(mainWindowKey), isTrue);

    windows.setCloseHandler(mainWindowKey, null);
    factory.requestClose(main);
    final bool mainOpenWithoutHandler = windows.isOpen(mainWindowKey);
    expect(mainOpenWithoutHandler, isFalse);

    factory.requestClose(projects);
    expect(windows.isOpen(projectsWindowKey), isFalse);
    expect(registry.windows, isEmpty);
  });

  testWidgets('the close guards are asked in order and the first refusal wins; a removed guard is not asked', (
    tester,
  ) async {
    final (_, AppWindows windows, _, _) = newWindows();
    final asked = <String>[];
    expect(await windows.mayClose(), isTrue, reason: 'no guard');

    final VoidCallback removeFirst = windows.addCloseGuard(() async {
      asked.add('first');
      return true;
    });
    windows
      ..addCloseGuard(() async {
        asked.add('second');
        return false;
      })
      ..addCloseGuard(() async {
        asked.add('third');
        return true;
      });

    expect(await windows.mayClose(), isFalse);
    expect(asked, <String>['first', 'second']);

    removeFirst();
    asked.clear();
    expect(await windows.mayClose(), isFalse);
    expect(asked, <String>['second']);
  });

  testWidgets(
    'the leave guards are asked with the kind of leaving, after every close guard and only when they agreed',
    (
      tester,
    ) async {
      final (_, AppWindows windows, _, _) = newWindows();
      final asked = <String>[];
      var refuse = true;
      // Added before the close guard, as a project opens before Settings adds its guard: still asked after it.
      final VoidCallback removeLeave = windows.addLeaveGuard((kind) async {
        asked.add('leave ${kind.name}');
        return true;
      });
      windows.addCloseGuard(() async {
        asked.add('close');
        return !refuse;
      });

      expect(await windows.mayClose(kind: LeaveKind.quit), isFalse);
      expect(asked, <String>['close'], reason: 'a refused close guard asks no leave guard');

      refuse = false;
      asked.clear();
      expect(await windows.mayClose(kind: LeaveKind.switchProject), isTrue);
      expect(await windows.mayClose(kind: LeaveKind.quit), isTrue);
      expect(await windows.mayClose(), isTrue);
      expect(asked, <String>['close', 'leave switchProject', 'close', 'leave quit', 'close', 'leave close']);

      windows.addLeaveGuard((_) async => false);
      expect(await windows.mayClose(), isFalse, reason: 'a refused leave guard refuses');
      removeLeave();
      asked.clear();
      expect(await windows.mayClose(), isFalse);
      expect(asked, <String>['close'], reason: 'a removed leave guard is not asked');
    },
  );

  testWidgets('a quit asks the guards front window first; close and switch keep the order they were added in', (
    tester,
  ) async {
    final registry = WindowRegistry();
    var front = <String>[mainWindowKey, settingsWindowKey, projectsWindowKey];
    final windows = AppWindows(
      createController: FakeWindowFactory().call,
      exitProcess: () async {},
      stackWindows: (open) async => <String>[
        for (final String key in front)
          if (open.containsKey(key)) key,
      ],
    )..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    for (final key in <String>[mainWindowKey, settingsWindowKey, projectsWindowKey]) {
      await windows.openOrActivate(
        key: key,
        title: key,
        builder: _nothing,
        dialog: key == mainWindowKey ? null : _settings,
      );
    }
    final asked = <String>[];
    windows
      ..addCloseGuard(() async {
        asked.add('settings');
        return true;
      }, window: settingsWindowKey)
      ..addCloseGuard(() async {
        asked.add('no window');
        return true;
      })
      ..addCloseGuard(() async {
        asked.add('configurations, not open');
        return true;
      }, window: revsetConfigsWindowKey)
      ..addLeaveGuard(
        (kind) async {
          asked.add('leave ${kind.name}');
          return true;
        },
        window: (kind) => kind == LeaveKind.quit ? projectsWindowKey : mainWindowKey,
      );

    expect(await windows.mayClose(kind: LeaveKind.quit), isTrue);
    expect(asked, <String>['settings', 'leave quit', 'no window', 'configurations, not open']);

    front = <String>[projectsWindowKey, settingsWindowKey, mainWindowKey];
    asked.clear();
    expect(await windows.mayClose(kind: LeaveKind.quit), isTrue);
    expect(asked, <String>['leave quit', 'settings', 'no window', 'configurations, not open']);

    asked.clear();
    expect(await windows.mayClose(kind: LeaveKind.switchProject), isTrue);
    expect(await windows.mayClose(), isTrue);
    expect(asked, <String>[
      ...<String>['settings', 'no window', 'configurations, not open', 'leave switchProject'],
      ...<String>['settings', 'no window', 'configurations, not open', 'leave close'],
    ]);
  });

  testWidgets('a quit asks a guard that comes before the leave guards no later than the first of them', (tester) async {
    var front = <String>[];
    String leaveWindow = mainWindowKey;
    final windows = AppWindows(
      createController: FakeWindowFactory().call,
      exitProcess: () async {},
      stackWindows: (open) async => front,
    );
    final asked = <String>[];
    windows
      ..addLeaveGuard((kind) async {
        asked.add('leave');
        return true;
      }, window: (_) => leaveWindow)
      ..addCloseGuard(() async {
        asked.add('settings');
        return true;
      }, window: settingsWindowKey)
      ..addCloseGuard(
        () async {
          asked.add('drafts');
          return true;
        },
        window: mainWindowKey,
        beforeLeaveGuards: true,
      );
    Future<List<String>> quit(List<String> order, {required String leave}) async {
      front = order;
      leaveWindow = leave;
      asked.clear();
      expect(await windows.mayClose(kind: LeaveKind.quit), isTrue);
      return <String>[...asked];
    }

    expect(
      await quit(<String>[projectsWindowKey, settingsWindowKey, mainWindowKey], leave: projectsWindowKey),
      <String>['drafts', 'leave', 'settings'],
      reason: 'the leave guard asks in front',
    );
    expect(
      await quit(<String>[mainWindowKey, settingsWindowKey, projectsWindowKey], leave: projectsWindowKey),
      <String>['drafts', 'settings', 'leave'],
      reason: 'its own window lies in front',
    );
    expect(
      await quit(<String>[settingsWindowKey, mainWindowKey], leave: mainWindowKey),
      <String>['settings', 'drafts', 'leave'],
      reason: 'both ask in one window behind',
    );
  });

  testWidgets('a refusal on quit ends the quit at that guard', (tester) async {
    final windows = AppWindows(
      createController: FakeWindowFactory().call,
      exitProcess: () async {},
      stackWindows: (open) async => <String>[mainWindowKey, settingsWindowKey],
    );
    final asked = <String>[];
    windows
      ..addCloseGuard(() async {
        asked.add('settings');
        return true;
      }, window: settingsWindowKey)
      ..addLeaveGuard((kind) async {
        asked.add('leave');
        return false;
      }, window: (_) => mainWindowKey);

    expect(await windows.mayClose(kind: LeaveKind.quit), isFalse);
    expect(asked, <String>['leave']);
  });

  testWidgets('a quit whose stacking order fails asks the guards in the order they were added', (tester) async {
    final windows = AppWindows(
      createController: FakeWindowFactory().call,
      exitProcess: () async {},
      stackWindows: (open) async => throw MissingPluginException('no runner'),
    );
    final asked = <String>[];
    windows
      ..addLeaveGuard((kind) async {
        asked.add('leave');
        return true;
      }, window: (_) => mainWindowKey)
      ..addCloseGuard(() async {
        asked.add('settings');
        return true;
      }, window: settingsWindowKey);

    expect(await windows.mayClose(kind: LeaveKind.quit), isTrue);
    expect(asked, <String>['settings', 'leave']);
  });

  testWidgets('a quit whose guards name one window keeps their order and does not ask the runner', (tester) async {
    var stacked = 0;
    final windows = AppWindows(
      createController: FakeWindowFactory().call,
      exitProcess: () async {},
      stackWindows: (open) async {
        stacked++;
        return <String>[settingsWindowKey];
      },
    );
    final asked = <String>[];
    windows
      ..addCloseGuard(() async {
        asked.add('no window');
        return true;
      })
      ..addCloseGuard(() async {
        asked.add('settings');
        return true;
      }, window: settingsWindowKey);

    expect(await windows.mayClose(kind: LeaveKind.quit), isTrue);
    expect(asked, <String>['no window', 'settings']);
    expect(stacked, 0, reason: 'one window has nothing to order');
  });

  testWidgets('a confirmation window: content-sized at most 480 wide, alert chrome, modal level, over its owner', (
    tester,
  ) async {
    final (_, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    windows.register(
      await windows.create(
        key: 'confirm-1',
        title: 'Discard?',
        builder: _nothing,
        dialog: confirmWindowSpec,
        over: mainWindowKey,
      ),
    );

    final AppWindowRequest request = factory.requests.last;
    expect(request.over, same(windows.controllerOf(mainWindowKey)));
    expect(
      (confirmWindowSpec.keepsAppAlive, confirmWindowSpec.resizable, request.size, request.constraints),
      (false, false, null, const BoxConstraints(maxWidth: 480, maxHeight: 740)),
    );
    final NativeWindowPlan plan = planNativeWindow(request);
    expect(plan.runnerArguments(window: 5, over: 1), <String, Object>{
      'window': 5,
      'key': 'confirm-1',
      'chrome': 'alert',
      'frame': 'position',
      'level': 'modal',
      'over': 1,
    });
    expect(factory.requests.first.over, isNull, reason: 'a window over nothing names none');
    expect(windows.ownerOf('confirm-1'), mainWindowKey);
    expect(windows.ownerOf(mainWindowKey), isNull, reason: 'it has no owner');
    windows.close('confirm-1');
    expect(windows.ownerOf('confirm-1'), isNull, reason: 'it is not open');
  });

  testWidgets('raise brings a minimised window back and to the front; a window that is not open is left alone', (
    tester,
  ) async {
    final (_, AppWindows windows, _, _) = newWindows();
    windows.raise(mainWindowKey);
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    final main = windows.controllerOf(mainWindowKey)! as WindowController..setMinimized(true);
    expect(main.isActivated, isFalse);

    windows.raise(mainWindowKey);
    expect(main.isMinimized, isFalse);
    expect(main.isActivated, isTrue);
  });

  testWidgets('the process exits when no window that keeps the app alive is left', (tester) async {
    final (_, AppWindows windows, _, List<String> exits) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    await windows.openOrActivate(
      key: revsetConfigsWindowKey,
      title: 'jj log Configurations',
      builder: _nothing,
      dialog: _configurations,
    );

    windows
      ..close(settingsWindowKey)
      ..close(revsetConfigsWindowKey);
    expect(exits, isEmpty, reason: 'Settings and Configurations close; the project window keeps the app alive');

    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    windows.close(mainWindowKey);

    expect(exits, <String>['exit'], reason: 'Settings alone does not keep the app alive');
  });

  testWidgets('closing Projects with no project window exits, even with Settings open; with one it does not', (
    tester,
  ) async {
    final (_, AppWindows windows, _, List<String> exits) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    windows.close(projectsWindowKey);
    expect(exits, isEmpty);

    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    windows.close(mainWindowKey);
    expect(exits, isEmpty, reason: 'Projects keeps the app alive');

    windows.close(projectsWindowKey);
    expect(exits, <String>['exit']);
  });

  testWidgets('opening Projects before the project window goes never counts zero lifelines', (tester) async {
    final (_, AppWindows windows, _, List<String> exits) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);

    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    windows.close(mainWindowKey);

    expect(exits, isEmpty);
  });

  testWidgets('a project window still being created keeps the app alive when Projects closes', (tester) async {
    final (WindowRegistry registry, AppWindows windows, FakeWindowFactory factory, List<String> exits) = newWindows();
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    final Completer<void> gate = factory.gate = Completer<void>();
    final Future<void> opening = windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await tester.pump();
    expect(windows.isOpen(mainWindowKey), isTrue, reason: 'on its way');

    windows.close(projectsWindowKey);
    expect(exits, isEmpty, reason: 'the project window on its way counts');

    gate.complete();
    await opening;

    expect(registry.windows.single.controller, same(windows.controllerOf(mainWindowKey)));
    expect(exits, isEmpty);
  });

  testWidgets('a window unregistered twice (destroy called again) unregisters once', (tester) async {
    final (WindowRegistry registry, AppWindows windows, _, List<String> exits) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    windows.controllerOf(projectsWindowKey)!
      ..destroy()
      ..destroy();

    expect(registry.windows, hasLength(1));
    expect(exits, isEmpty);
  });

  testWidgets('create leaves the window out of the registry until it is registered', (tester) async {
    final (WindowRegistry registry, AppWindows windows, _, _) = newWindows();

    final WindowEntry entry = await windows.create(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    expect(registry.windows, isEmpty);

    windows.register(entry);

    expect(registry.windows, <WindowEntry>[entry]);
  });

  testWidgets('create refuses a key that is already open', (tester) async {
    final (WindowRegistry _, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );

    await expectLater(
      windows.create(key: projectsWindowKey, title: 'Projects', builder: _nothing, dialog: projectsWindowSpec),
      throwsA(isA<StateError>()),
    );
  });

  testWidgets('requestClose runs the close handler, else destroys; views map to keys both ways', (tester) async {
    final (_, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: projectsWindowTitle,
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    final int main = windows.viewIdOf(mainWindowKey)!;
    final int projects = windows.viewIdOf(projectsWindowKey)!;
    expect(main, isNot(projects));
    expect(windows.keyOfView(main), mainWindowKey);
    expect(windows.keyOfView(projects), projectsWindowKey);
    expect(windows.keyOfView(-1), isNull);
    expect(windows.viewIdOf(settingsWindowKey), isNull);

    var asked = 0;
    windows
      ..setCloseHandler(mainWindowKey, () async => asked++)
      ..requestClose(mainWindowKey);
    await tester.pump(Duration.zero);
    expect(asked, 1);
    expect(windows.isOpen(mainWindowKey), isTrue);

    windows.requestClose(projectsWindowKey);
    await tester.pump();
    expect(windows.isOpen(projectsWindowKey), isFalse);
    windows.requestClose(settingsWindowKey);
  });

  testWidgets('register and unregister fail loudly while no registry is attached', (tester) async {
    // No attach(): a missing AppWindowManager must not silently leave a native
    // window unrendered, nor silently skip the exit rule.
    final factory = FakeWindowFactory();
    final windows = AppWindows(createController: factory.call, exitProcess: () async {});
    final WindowEntry entry = await windows.create(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    final Matcher throwsStateError = throwsA(isA<StateError>());
    expect(() => windows.register(entry), throwsStateError);
    expect(() => windows.unregister(entry), throwsStateError);

    final registry = WindowRegistry();
    addTearDown(registry.dispose);
    windows
      ..attach(registry)
      ..register(entry);
    expect(registry.windows, <WindowEntry>[entry]);
    entry.controller.destroy();
  });

  testWidgets('at a zoom a window is created with its constraints × the zoom and at least that minimum (Story 11.20)', (
    tester,
  ) async {
    final (_, AppWindows windows, FakeWindowFactory factory, _) = newWindows();
    windows.zoom = 1.5;
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    await windows.openOrActivate(
      key: revsetConfigsWindowKey,
      title: 'jj log Configurations',
      builder: _nothing,
      dialog: _configurations,
    );

    final [AppWindowRequest main, AppWindowRequest settings, AppWindowRequest configs] = factory.requests;
    expect(main.constraints, const BoxConstraints(minWidth: 1320, minHeight: 840));
    expect(main.size, const Size(1320, 840), reason: '1200 × 800 is below the zoomed minimum');
    expect(settings.constraints, const BoxConstraints(maxWidth: 930, maxHeight: 1110));
    expect(settings.size, isNull, reason: 'still sized to its content');
    expect(configs.constraints, const BoxConstraints(minWidth: 1230, minHeight: 690));
    expect(configs.size, const Size(1230, 690));
    expect(planNativeWindow(configs).constraints, configs.constraints, reason: 'the plan takes the zoomed values');
    // The project window's traffic lights open on the zoomed line: 34 × 1.5 (Story 11.27).
    expect(main.zoom, 1.5);
    expect(planNativeWindow(main).runnerArguments(window: 1)['buttonMidY'], 51);
    expect(planNativeWindow(settings).runnerArguments(window: 2), isNot(contains('buttonMidY')));
  });

  test('the project window line is --tl-mid-y × the zoom at every step: 30.6 · 34 · 37.4 · 42.5 · 51', () {
    final double lineAtOne = projectButtonMidY(1);
    expect(lineAtOne, ZsMetrics.standard.tlMidY);
    expect(lineAtOne, ZsMetrics.standard.chromeInset + ZsMetrics.standard.chromeH / 2);
    expect(<double>[0.9, 1, 1.1, 1.25, 1.5].map(projectButtonMidY), <Matcher>[
      for (final double line in <double>[30.6, 34, 37.4, 42.5, 51]) moreOrLessEquals(line),
    ]);
  });

  testWidgets('a zoom change moves the project window lights to the zoomed line, never a dialog window', (
    tester,
  ) async {
    final placed = <(WindowController, double)>[];
    final factory = FakeWindowFactory();
    final registry = WindowRegistry();
    final windows = AppWindows(
      createController: factory.call,
      exitProcess: () async {},
      placeButtons: (window, buttonMidY) async => placed.add((window, buttonMidY)),
    )..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: _nothing);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    final BaseWindowController project = windows.controllerOf(mainWindowKey)!;

    windows
      ..zoom = 1.1
      ..zoom = 1.5
      // The same zoom again moves nothing.
      ..zoom = 1.5;

    expect(placed.map((call) => call.$1), <BaseWindowController>[project, project], reason: 'the project window only');
    expect(placed.map((call) => call.$2), <Matcher>[moreOrLessEquals(37.4), moreOrLessEquals(51)]);
  });

  testWidgets('a zoom change grows a window below its new minimum, keeps a larger one and skips Settings', (
    tester,
  ) async {
    final (_, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(
      key: mainWindowKey,
      title: 'Zanshin',
      builder: _nothing,
      size: const Size(900, 600),
    );
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    await windows.openOrActivate(key: settingsWindowKey, title: 'General', builder: _nothing, dialog: _settings);
    // A zoom change resizes these windows; it never replaces their controllers.
    final BaseWindowController main = windows.controllerOf(mainWindowKey)!;
    final BaseWindowController settings = windows.controllerOf(settingsWindowKey)!;
    final Size settingsBefore = settings.contentSize;

    windows.zoom = 1.1;

    expect(
      main.contentSize,
      within(distance: 1e-6, from: const Size(968, 616)),
      reason: 'grown to 880 × 560 × 1.1',
    );
    expect(windows.controllerOf(projectsWindowKey)!.contentSize, const Size(900, 640), reason: 'above 748 × 484');
    expect(settings.contentSize, settingsBefore, reason: 'its follower scales it');

    windows.zoom = 1.25;
    expect(main.contentSize, const Size(1100, 700));
    windows.zoom = 1;
    expect(main.contentSize, const Size(1100, 700), reason: 'a larger frame is kept');
  });

  testWidgets('a zoom change grows a dialog window below its minimum and sets its constraints × the zoom', (
    tester,
  ) async {
    final (_, AppWindows windows, _, _) = newWindows();
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: _nothing,
      dialog: projectsWindowSpec,
    );
    final projects = windows.controllerOf(projectsWindowKey)! as DialogWindowController..setSize(const Size(700, 450));
    expect(projects.contentSize, const Size(700, 450));

    windows.zoom = 1.25;

    expect(projects.contentSize, const Size(850, 550), reason: 'grown to 680 × 440 × 1.25');
    // The test controller keeps its constraints private; a request below them shows the minimum.
    projects.setSize(Size.zero);
    expect(projects.contentSize, const Size(850, 550), reason: 'the minimum is 850 × 550');
  });
}

const DialogWindowSpec _settings = settingsWindowSpec;

const _configurations = DialogWindowSpec(
  size: Size(880, 580),
  constraints: BoxConstraints(minWidth: 820, minHeight: 460),
  level: WindowLevel.floatingWhileActive,
);

Widget _nothing(BuildContext context) => const SizedBox.shrink();

/// A dialog that follows the project window, standing in for a `RememberedDialogWindowController`, which needs a
/// native window; only [follow] is used.
class _FollowingDialog implements DialogWindowController, FollowsProjectWindow {
  var follows = 0;

  @override
  Future<bool> follow() async {
    follows++;
    return true;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
