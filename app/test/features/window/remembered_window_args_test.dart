// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/window/remembered_window_controller.dart';

void main() {
  test("the project window's restore: the main chrome, the full frame, the normal level", () {
    expect(
      restoreArguments(
        window: 42,
        key: 'main',
        chrome: WindowChromeKind.main,
        frame: WindowFrameMode.full,
        level: WindowLevel.normal,
      ),
      <String, Object>{'window': 42, 'key': 'main', 'chrome': 'main', 'frame': 'full', 'level': 'normal'},
    );
  });

  test("the project window's restore carries the traffic lights' line, which the runner requires for main", () {
    expect(
      restoreArguments(
        window: 42,
        key: 'main',
        chrome: WindowChromeKind.main,
        frame: WindowFrameMode.full,
        level: WindowLevel.normal,
        buttonMidY: 51,
      ),
      <String, Object>{
        'window': 42,
        'key': 'main',
        'chrome': 'main',
        'frame': 'full',
        'level': 'normal',
        'buttonMidY': 51.0,
      },
    );
  });

  test("a zoom change's placeButtons: the window handle and the new line", () {
    expect(placeButtonsArguments(window: 42, buttonMidY: 37.4), <String, Object>{'window': 42, 'buttonMidY': 37.4});
  });

  group('the sends on zanshin/window_frames', () {
    /// The calls the runner would get on [windowFramesChannel] while the test runs.
    List<MethodCall> recordCalls(WidgetTester tester) {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, null));
      return calls;
    }

    testWidgets("follow names the dialog's window handle", (tester) async {
      final List<MethodCall> calls = recordCalls(tester);

      await sendFollow(window: 7);

      expect(calls.single.method, 'follow');
      expect(calls.single.arguments, <String, Object>{'window': 7});
    });

    testWidgets("follow hands on the runner's answer, whether it moved the window; without one it is false", (
      tester,
    ) async {
      bool? answer;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, (call) async => answer);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, null));

      expect(await sendFollow(window: 7), isFalse);
      answer = false;
      expect(await sendFollow(window: 7), isFalse);
      answer = true;
      expect(await sendFollow(window: 7), isTrue);
    });

    testWidgets("placeButtons sends the window handle and the traffic lights' new line", (tester) async {
      final List<MethodCall> calls = recordCalls(tester);

      await sendPlaceButtons(window: 42, buttonMidY: 37.4);

      expect(calls.single.method, 'placeButtons');
      expect(calls.single.arguments, <String, Object>{'window': 42, 'buttonMidY': 37.4});
    });

    testWidgets('edited sends the window handle and whether it holds unsaved edits', (tester) async {
      final List<MethodCall> calls = recordCalls(tester);

      await sendEdited(window: 9, edited: true);
      await sendEdited(window: 9, edited: false);

      expect(calls.map((call) => call.method), <String>['edited', 'edited']);
      expect(calls.map((call) => call.arguments), <Object>[
        <String, Object>{'window': 9, 'edited': true},
        <String, Object>{'window': 9, 'edited': false},
      ]);
    });
  });

  test("a dialog window's restore names the secondary chrome, the position-only frame and the floating level", () {
    expect(
      restoreArguments(
        window: 7,
        key: 'settings',
        chrome: WindowChromeKind.secondary,
        frame: WindowFrameMode.position,
        level: WindowLevel.normal,
      ),
      <String, Object>{'window': 7, 'key': 'settings', 'chrome': 'secondary', 'frame': 'position', 'level': 'normal'},
    );
    expect(
      restoreArguments(
        window: 8,
        key: 'revset-configs',
        chrome: WindowChromeKind.secondary,
        frame: WindowFrameMode.full,
        level: WindowLevel.floatingWhileActive,
      )['level'],
      'floating',
    );
  });

  test("a confirmation window's restore names the alert chrome, the modal level and the window it lies over", () {
    expect(
      restoreArguments(
        window: 9,
        key: 'confirm-1',
        chrome: WindowChromeKind.alert,
        frame: WindowFrameMode.position,
        level: WindowLevel.modalWhileActive,
        over: 42,
      ),
      <String, Object>{
        'window': 9,
        'key': 'confirm-1',
        'chrome': 'alert',
        'frame': 'position',
        'level': 'modal',
        'over': 42,
      },
    );
  });

  test('every value is one of the names the runner parses (WindowFrameStore.swift)', () {
    // `flutter test` runs in `app/`.
    final String swift = File('macos/Runner/WindowFrameStore.swift').readAsStringSync();
    Set<String> casesOf(String swiftEnum) {
      final RegExpMatch body = RegExp('enum $swiftEnum: String \\{([^}]*)\\}').firstMatch(swift)!;
      return <String>{
        for (final RegExpMatch match in RegExp(r'case (\w+)').allMatches(body.group(1)!)) match.group(1)!,
      };
    }

    expect(casesOf('WindowChromeKind'), <String>{
      for (final WindowChromeKind kind in WindowChromeKind.values) kind.name,
    });
    expect(casesOf('WindowFrameMode'), <String>{for (final WindowFrameMode mode in WindowFrameMode.values) mode.name});
    expect(casesOf('WindowLevelMode'), <String>{
      for (final WindowLevel level in WindowLevel.values)
        restoreArguments(
              window: 0,
              key: '',
              chrome: WindowChromeKind.main,
              frame: WindowFrameMode.full,
              level: level,
            )['level']!
            as String,
    });
    expect(swift, contains('FlutterMethodChannel(name: "${windowFramesChannel.name}"'));
  });

  test('the runner answers the methods the controllers send, with the keys they send (WindowFrameStore.swift)', () {
    final String swift = File('macos/Runner/WindowFrameStore.swift').readAsStringSync();
    expect(swift, matches(RegExp(r'case "follow":\s*handleFollow\(')));
    expect(swift, matches(RegExp(r'case "placeButtons":\s*handlePlaceButtons\(')));

    /// The text of the Swift function [name], up to the next function: its body, whatever its indentation.
    String handler(String name) {
      final int start = swift.indexOf('func $name(');
      expect(start, isNonNegative, reason: 'WindowFrameStore.swift has no func $name');
      final int next = swift.indexOf(RegExp(r'\bfunc\s'), start + 1);
      return swift.substring(start, next < 0 ? swift.length : next);
    }

    Matcher reads(String key, String type) => matches(RegExp('args\\["$key"\\]\\s*as\\?\\s*$type\\b'));
    expect(handler('handleFollow'), reads('window', 'Int'));
    final String placeButtons = handler('handlePlaceButtons');
    expect(placeButtons, reads('window', 'Int'));
    expect(placeButtons, reads('buttonMidY', 'Double'));
    expect(handler('handleRestore'), reads('over', 'Int'));
    expect(swift, matches(RegExp(r'case "edited":\s*handleEdited\(')));
    final String edited = handler('handleEdited');
    expect(edited, reads('window', 'Int'));
    expect(edited, reads('edited', 'Bool'));
    expect(swift, matches(RegExp(r'case "order":\s*result\(')));
  });

  testWidgets('the stacking order asks the runner for its window handles, front first', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      windowFramesChannel,
      (call) async => call.method == 'order' ? <int>[3, 1, 2] : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(windowFramesChannel, null));

    expect(await sendOrder(), <int>[3, 1, 2]);
  });
}
