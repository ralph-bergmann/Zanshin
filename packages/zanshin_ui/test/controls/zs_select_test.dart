// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_confirm_dialog.dart';
import 'package:zanshin_ui/src/controls/zs_menu_panel.dart';
import 'package:zanshin_ui/src/controls/zs_select.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

const ZsMotion _m = ZsMotion.full;

void main() {
  setUpIconRegistry();
  useMacFocus();

  testWidgets('the chevron keeps to the trigger\'s right edge, however short the value', (tester) async {
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}));
    final Rect trigger = tester.getRect(find.byType(ZsSelect<String>));
    // `padding:0 5px 0 10px` inside the 1 px edge (DS components/forms/forms.css:112).
    expect(tester.getRect(_chevron()).right, trigger.right - 6);
  });

  testWidgets('a click opens the list over the trigger, the chosen row centred on it, its text at the trigger text', (
    tester,
  ) async {
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}));
    final Finder select = find.byType(ZsSelect<String>);
    final Rect trigger = tester.getRect(select);
    expect(trigger.height, 30);
    expect(trigger.width, greaterThanOrEqualTo(170));
    await tester.tap(select);
    await _settle(tester);
    final Finder menu = find.byType(ZsMenuPanel);
    final Finder chosen = find.descendant(of: menu, matching: find.text('remote-2'));
    final Rect row = tester.getRect(chosen);
    expect((row.center.dy - trigger.center.dy).abs(), lessThanOrEqualTo(1));
    expect(row.left, trigger.left + 11, reason: 'the list starts 29 left of the trigger');
    final Rect panel = tester.getRect(menu);
    expect(panel.width, greaterThanOrEqualTo(trigger.width + 40));
    expect(panel.width, lessThanOrEqualTo(360));
  });

  testWidgets('with short labels the list is the trigger + 40 wide', (tester) async {
    final options = <ZsSelectEntry<String>>[
      for (final String name in const <String>['a', 'b', 'c']) ZsSelectOption<String>(value: name, label: name),
    ];
    await tester.pumpWidget(_select(value: 'b', onChanged: (_) {}, options: options));
    final Finder select = find.byType(ZsSelect<String>);
    final Rect trigger = tester.getRect(select);
    expect(trigger.width, 170, reason: 'the narrowest trigger');
    await tester.tap(select);
    await _settle(tester);
    expect(tester.getRect(find.byType(ZsMenuPanel)).width, trigger.width + 40);
  });

  testWidgets('with very long labels the list is at most 360 wide', (tester) async {
    final options = <ZsSelectEntry<String>>[
      const ZsSelectOption<String>(value: 'origin', label: 'origin'),
      ZsSelectOption<String>(value: 'long', label: 'a-remote-with-a-very-long-name-' * 4),
    ];
    await tester.pumpWidget(_select(value: 'origin', onChanged: (_) {}, options: options));
    final Finder select = find.byType(ZsSelect<String>);
    expect(tester.getRect(select).width, 170);
    await tester.tap(select);
    await _settle(tester);
    expect(tester.getRect(find.byType(ZsMenuPanel)).width, 360);
  });

  testWidgets('near the top edge the whole list shifts down to stay 8 px inside the window', (tester) async {
    await tester.pumpWidget(_select(value: 'r4', onChanged: (_) {}, alignment: Alignment.topCenter));
    await tester.tap(find.byType(ZsSelect<String>));
    await _settle(tester);
    expect(tester.getRect(find.byType(ZsMenuPanel)).top, 8);
  });

  testWidgets('a list taller than the window scrolls so the chosen row stays at the trigger', (tester) async {
    await tester.pumpWidget(_select(value: 'r20', onChanged: (_) {}, count: 40));
    final Finder select = find.byType(ZsSelect<String>);
    final Rect trigger = tester.getRect(select);
    await tester.tap(select);
    await _settle(tester);
    final Finder menu = find.byType(ZsMenuPanel);
    final Rect panel = tester.getRect(menu);
    expect(panel.top, greaterThanOrEqualTo(8));
    expect(panel.bottom, lessThanOrEqualTo(600 - 8));
    final Rect row = tester.getRect(find.descendant(of: menu, matching: find.text('remote-20')));
    expect((row.center.dy - trigger.center.dy).abs(), lessThanOrEqualTo(1));
  });

  testWidgets('press – drag – release picks the row under the pointer', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(_select(value: 'r2', onChanged: picked.add));
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.byType(ZsSelect<String>)));
    await _settle(tester);
    final Offset target = tester.getCenter(
      find.descendant(of: find.byType(ZsMenuPanel), matching: find.text('remote-4')),
    );
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pump(_m.durBlink * 2 + const Duration(milliseconds: 1));
    expect(picked, <String>['r4']);
  });

  testWidgets('at comfy density the rows are 34 high and the chosen one still sits on the trigger', (tester) async {
    await tester.pumpWidget(
      _select(
        value: 'r3',
        onChanged: (_) {},
        appearance: const ZsAppearance(density: ZsDensity.comfy),
      ),
    );
    final Finder select = find.byType(ZsSelect<String>);
    final Rect trigger = tester.getRect(select);
    await tester.tap(select);
    await _settle(tester);
    final Finder menu = find.byType(ZsMenuPanel);
    final Rect row = tester.getRect(find.descendant(of: menu, matching: find.text('remote-3')));
    expect((row.center.dy - trigger.center.dy).abs(), lessThanOrEqualTo(1));
    final Rect next = tester.getRect(find.descendant(of: menu, matching: find.text('remote-4')));
    expect(next.center.dy - row.center.dy, 34 + 1, reason: 'a 34 row and the 1 gap');
  });

  testWidgets('under a window zoom, press – drag – release picks the row under the pointer', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(
      Transform.scale(
        scale: 1.5,
        alignment: Alignment.topLeft,
        child: _select(value: 'r0', onChanged: picked.add),
      ),
    );
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.byType(ZsSelect<String>)));
    await _settle(tester);
    // The label's lower right: inside the row as drawn, outside its unscaled size.
    final Finder label = find.descendant(of: find.byType(ZsMenuPanel), matching: find.text('remote-3'));
    await gesture.moveTo(tester.getBottomRight(label) - const Offset(1, 1));
    await tester.pump();
    await gesture.up();
    await tester.pump(_m.durBlink * 2 + const Duration(milliseconds: 1));
    expect(picked, <String>['r3']);
  });

  testWidgets('a click on the open trigger closes it', (tester) async {
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}, placement: ZsSelectPlacement.below));
    final Finder select = find.byType(ZsSelect<String>);
    await tester.tap(select);
    await _settle(tester);
    final Finder menu = find.byType(ZsMenuPanel);
    expect(menu, findsOneWidget);
    await tester.tap(select);
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(menu, findsNothing);
  });

  testWidgets('in a confirmation a click beside the open list closes only the list', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      zsHost(
        SizedBox.expand(
          child: ZsConfirmDialog(
            title: 'Ignore',
            body: Column(
              children: <Widget>[
                const Text('Beside it'),
                const SizedBox(height: 120),
                ZsSelect<String>(options: _options(4), value: 'r2', onChanged: calls.add),
                const SizedBox(height: 120),
              ],
            ),
            confirmLabel: 'Ignore it',
            tone: ZsConfirmTone.standard,
            onConfirm: () => calls.add('confirm'),
            onCancel: () => calls.add('cancel'),
          ),
        ),
        overlay: true,
        icons: true,
      ),
    );
    await tester.pumpAndSettle();
    final Finder menu = find.byType(ZsMenuPanel);
    // The text, and the button the click lands on: neither does anything but close the list.
    for (final beside in <Finder>[find.text('Beside it'), find.text('Ignore it')]) {
      await tester.tap(find.byType(ZsSelect<String>));
      await _settle(tester);
      expect(menu, findsOneWidget);
      await tester.tap(beside, warnIfMissed: false);
      await tester.pump();
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
      await tester.pump();
      expect(menu, findsNothing);
      expect(find.byType(ZsConfirmDialog), findsOneWidget);
    }
    expect(calls, isEmpty);
  });

  testWidgets('↓ opens it with the highlight on the chosen row; ↩ picks; Esc closes and refocuses the trigger', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final picked = <String>[];
    await tester.pumpWidget(_select(value: 'r2', onChanged: picked.add, focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _settle(tester);
    final Finder chosen = find.descendant(of: find.byType(ZsMenuPanel), matching: find.text('remote-2'));
    expect(chosen, findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('remote-2').last), isSemantics(isSelected: true));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.byType(ZsMenuPanel), findsNothing);
    expect(focus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(_m.durBlink * 2 + const Duration(milliseconds: 1));
    expect(picked, <String>['r3']);
    handle.dispose();
  });

  testWidgets('a key move scrolls the highlighted row fully into view; a visible one leaves the list; ↩ picks it', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final picked = <String>[];
    await tester.pumpWidget(_select(value: 'r20', onChanged: picked.add, count: 40, focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _settle(tester);
    for (final (LogicalKeyboardKey key, String row) in <(LogicalKeyboardKey, String)>[
      (LogicalKeyboardKey.end, 'remote-39'),
      (LogicalKeyboardKey.home, 'remote-0'),
      (LogicalKeyboardKey.arrowUp, 'remote-39'),
      (LogicalKeyboardKey.arrowDown, 'remote-0'),
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      await tester.pump();
      expect(_fullyVisible(tester, row), isTrue, reason: '$key to $row');
    }
    for (final key in <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyR,
      LogicalKeyboardKey.keyE,
      LogicalKeyboardKey.keyM,
      LogicalKeyboardKey.keyO,
      LogicalKeyboardKey.keyT,
      LogicalKeyboardKey.keyE,
      LogicalKeyboardKey.minus,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit5,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.pump();
    await tester.pump();
    expect(_fullyVisible(tester, 'remote-35'), isTrue, reason: 'typeahead to a far row');
    final double offset = _listOffset(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump();
    expect(_listOffset(tester), offset, reason: 'a move to a row already in view does not scroll');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(_m.durBlink * 2 + const Duration(milliseconds: 1));
    expect(picked, <String>['r34'], reason: '↩ picks the row the user sees highlighted');
    await tester.pump(_m.durTypeahead);
    handle.dispose();
  });

  testWidgets('End with the mouse resting on the list: the highlight stays on the last row and ↩ picks it', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final picked = <String>[];
    await tester.pumpWidget(_select(value: 'r20', onChanged: picked.add, count: 40));
    await hover(tester, find.byType(ZsSelect<String>));
    await tester.tap(find.byType(ZsSelect<String>), kind: PointerDeviceKind.mouse);
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    for (var i = 0; i < 3; i++) {
      await tester.pump();
    }
    expect(_fullyVisible(tester, 'remote-39'), isTrue);
    expect(tester.getSemantics(find.bySemanticsLabel('remote-39').last), isSemantics(isSelected: true));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(_m.durBlink * 2 + const Duration(milliseconds: 1));
    expect(picked, <String>['r39']);
    handle.dispose();
  });

  testWidgets('the list closes when its window stops being key; nothing is picked, focus is on the trigger', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final picked = <String>[];
    await tester.pumpWidget(_select(value: 'r2', onChanged: picked.add, focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pumpWidget(
      _select(value: 'r2', onChanged: picked.add, focusNode: focus, appearance: const ZsAppearance(inactive: true)),
    );
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.byType(ZsMenuPanel), findsNothing);
    expect(picked, isEmpty);
    await tester.pumpWidget(_select(value: 'r2', onChanged: picked.add, focusNode: focus));
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue, reason: 'as after Esc');
  });

  testWidgets('a focused select disabled keeps its focus and opens on no key', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}, focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}, focusNode: focus, disabled: true));
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue, reason: '↓ moves no focus away');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _settle(tester);
    expect(find.byType(ZsMenuPanel), findsNothing);
  });

  testWidgets('a click outside closes it without refocusing the trigger', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}, focusNode: focus));
    await tester.tap(find.byType(ZsSelect<String>));
    await _settle(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.byType(ZsMenuPanel), findsNothing);
    expect(focus.hasPrimaryFocus, isFalse);
  });

  testWidgets('below: 4 under the trigger, at least its width', (tester) async {
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}, placement: ZsSelectPlacement.below));
    final Finder select = find.byType(ZsSelect<String>);
    final Rect trigger = tester.getRect(select);
    await tester.tap(select);
    await _settle(tester);
    final Rect panel = tester.getRect(find.byType(ZsMenuPanel));
    expect(panel.top, trigger.bottom + 4);
    expect(panel.left, trigger.left);
    expect(panel.width, greaterThanOrEqualTo(trigger.width));
  });

  testWidgets('VoiceOver: a button named "label: value", expanded while open', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_select(value: 'r2', onChanged: (_) {}));
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('select')),
      isSemantics(label: 'Fetch from: remote-2', isButton: true, hasExpandedState: true, isExpanded: false),
    );
    handle.dispose();
  });
}

List<ZsSelectEntry<String>> _options(int count) => <ZsSelectEntry<String>>[
  for (var i = 0; i < count; i++) ZsSelectOption<String>(value: 'r$i', label: 'remote-$i'),
];

Widget _select({
  required String value,
  required ValueChanged<String> onChanged,
  int count = 5,
  List<ZsSelectEntry<String>>? options,
  Alignment alignment = Alignment.center,
  FocusNode? focusNode,
  ZsSelectPlacement placement = ZsSelectPlacement.over,
  ZsAppearance appearance = const ZsAppearance(),
  bool disabled = false,
}) => zsHost(
  appearance: appearance,
  // An opaque window background, as the app's window fill is: the outside click needs something to hit.
  ColoredBox(
    color: const Color(0x00000000),
    child: SizedBox.expand(
      child: Stack(
        children: <Widget>[
          Align(
            alignment: alignment,
            child: ZsSelect<String>(
              options: options ?? _options(count),
              value: value,
              onChanged: disabled ? null : onChanged,
              label: 'Fetch from',
              focusNode: focusNode,
              placement: placement,
              identifier: 'select',
            ),
          ),
        ],
      ),
    ),
  ),
  overlay: true,
  icons: true,
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(_m.durMenu + const Duration(milliseconds: 1));
}

/// The open list's scrolling viewport.
Finder _viewport() => find.descendant(of: find.byType(ZsMenuPanel), matching: find.byType(Scrollable)).first;

/// Whether the list row read as [label] lies wholly inside the list's viewport.
bool _fullyVisible(WidgetTester tester, String label) {
  final Rect view = tester.getRect(_viewport());
  final Rect row = tester.getRect(find.bySemanticsLabel(label).last);
  return row.top >= view.top - .01 && row.bottom <= view.bottom + .01;
}

/// The list's scroll offset.
double _listOffset(WidgetTester tester) => tester.state<ScrollableState>(_viewport()).position.pixels;

/// The trigger's up-down chevron.
Finder _chevron() => find.descendant(of: find.byType(ZsSelect<String>), matching: find.byType(ZanshinIcon));
