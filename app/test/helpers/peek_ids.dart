// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsTooltipBubble;

/// The clipboard's answer to a write of [text].
typedef ClipboardWrite = FutureOr<void> Function(String text);

/// The popover a refused copy of the commit id in a peek opens.
Finder refusedCommitId() => _identified('peek-commit-id-popover');

/// Both ids of a peek: the change id's control and the commit id's.
final peekIds = <String, Finder>{
  'jj': _identified('peek-change-id'),
  'git': _identified('peek-commit-id'),
};

/// Answers every clipboard write with [onCopy], which may throw or take its time, until the test ends.
void answerClipboard(WidgetTester tester, ClipboardWrite onCopy) {
  final TestDefaultBinaryMessenger messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        await onCopy((call.arguments as Map<Object?, Object?>)['text']! as String);
      }
      return null;
    });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
}

/// A clipboard that refuses every write, until the test ends.
void refuseClipboard(WidgetTester tester) => answerClipboard(tester, (_) => throw PlatformException(code: 'clipboard'));

/// What VoiceOver was told since, until the test ends.
List<String> recordAnnouncements(WidgetTester tester) {
  final messages = <String>[];
  final TestDefaultBinaryMessenger messenger = tester.binding.defaultBinaryMessenger
    ..setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (message) async {
      final event = message! as Map<Object?, Object?>;
      if (event['type'] == 'announce') {
        messages.add((event['data']! as Map<Object?, Object?>)['message']! as String);
      }
      return null;
    });
  addTearDown(() => messenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
  return messages;
}

/// Clicks [at] with a [mouse] that is already in the window.
Future<void> clickAt(WidgetTester tester, TestGesture mouse, Offset at) async {
  await mouse.moveTo(at);
  await tester.pump();
  await mouse.down(at);
  await mouse.up();
  await tester.pump();
  await tester.pump();
}

/// Checks in the open peek, with the [mouse] that opened it, what its two ids do: `jj` and `git` stand after them,
/// resting on one shows "Click to copy" over its full text ([change], [commit]), and a click copies exactly that text,
/// shows "Copied" under the id and announces it, while the peek stays.
Future<void> checkPeekIds(
  WidgetTester tester,
  TestGesture mouse, {
  required String change,
  required String commit,
}) async {
  final copied = <String>[];
  answerClipboard(tester, copied.add);
  final List<String> announced = recordAnnouncements(tester);
  Finder bubble(String message) => find.byWidgetPredicate((w) => w is ZsTooltipBubble && w.message == message);
  for (final (String tool, String full) in <(String, String)>[('jj', change), ('git', commit)]) {
    final Finder id = peekIds[tool]!;
    expect(id, findsOneWidget);
    expect(find.descendant(of: id, matching: find.text(tool)), findsOneWidget);
    final Rect at = tester.getRect(id);
    await mouse.moveTo(at.center);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<ZsTooltipBubble>(bubble('Click to copy')).cmd, full);
    await clickAt(tester, mouse, at.center);
    await tester.pump(const Duration(milliseconds: 200));
    expect((copied.last, announced.last), (full, 'Copied'));
    expect(tester.getTopLeft(bubble('Copied')), within(distance: 3, from: at.bottomLeft + const Offset(0, 8)));
    expect(find.byType(GraphPeek), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bubble('Copied'), findsNothing);
  }
  expect(copied, <String>[change, commit]);
  expect(announced, <String>['Copied', 'Copied']);
}

/// Clicks the commit id of the open peek while the clipboard refuses, then rests on the popover that answers: the full
/// [commit] stands there as selectable text inside the window, and stays when the peek goes. Esc closes it and gives
/// the focus back to what had it.
Future<void> checkRefusedPeekCopy(WidgetTester tester, TestGesture mouse, {required String commit}) async {
  refuseClipboard(tester);
  final FocusNode? before = FocusManager.instance.primaryFocus;
  await clickAt(tester, mouse, tester.getCenter(peekIds['git']!));
  final Finder popover = refusedCommitId();
  expect(find.descendant(of: popover, matching: find.text(commit)), findsOneWidget);
  expect(find.descendant(of: popover, matching: find.byType(SelectableRegion)), findsOneWidget);
  final Rect shown = tester.getRect(popover);
  final Rect window = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  expect(window.expandToInclude(shown), window);
  expect(FocusManager.instance.primaryFocus, isNot(before));

  await mouse.moveTo(shown.bottomCenter - const Offset(0, 2));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  expect(find.byType(GraphPeek), findsNothing);
  expect(popover, findsOneWidget);

  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pump();
  expect(popover, findsNothing);
  expect(FocusManager.instance.primaryFocus, before);
}

/// A mouse resting at [at].
Future<TestGesture> restingMouse(WidgetTester tester, Offset at) async {
  final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: at);
  await tester.pump();
  return mouse;
}

Finder _identified(String identifier) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == identifier);
