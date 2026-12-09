// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_button.dart';
import 'package:zanshin_ui/src/controls/zs_confirm_dialog.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';
import 'package:zanshin_ui/src/materials/zs_sheet.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

/// The calls the dialog made, in order.
final _calls = <String>[];

void main() {
  setUpIconRegistry();
  useMacFocus();
  setUp(_calls.clear);
  const ZsColors c = ZsColors.night;

  testWidgets('destructive: 420 wide, focus starts on Cancel, ↩ cancels, ⌘↩ confirms', (tester) async {
    await tester.pumpWidget(_dialog());
    await tester.pump();
    expect(tester.widget<ZsSheet>(find.byType(ZsSheet)).width, 420);
    expect(find.text('⌘↩ confirms'), findsOneWidget);
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['cancel']);
    await _cmdEnter(tester);
    expect(_calls, <String>['cancel', 'confirm']);
    expect(
      tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Clear history')).variant,
      ZsButtonVariant.destructive,
    );
  });

  testWidgets('standard: the gold primary has focus and ↩ confirms; ⌘↩ is the destructive key only', (tester) async {
    await tester.pumpWidget(_dialog(tone: ZsConfirmTone.standard));
    await tester.pump();
    expect(_buttonFocus(tester, 'Clear history').hasPrimaryFocus, isTrue);
    expect(find.text('⌘↩ confirms'), findsNothing);
    expect(tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Clear history')).variant, ZsButtonVariant.primary);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['confirm']);
  });

  testWidgets('standard, focus tabbed to Cancel: ↩ still confirms, Space cancels', (tester) async {
    await tester.pumpWidget(_dialog(tone: ZsConfirmTone.standard));
    await tester.pump();
    await _shiftTab(tester);
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['confirm']);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(_calls, <String>['confirm', 'cancel']);
  });

  testWidgets('warn: ↩ confirms, and still confirms with the focus tabbed to Cancel', (tester) async {
    await tester.pumpWidget(_dialog(tone: ZsConfirmTone.warn));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['confirm']);
    await _shiftTab(tester);
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['confirm', 'confirm']);
  });

  testWidgets('destructive, focus tabbed to the red button: ↩ cancels, Space confirms', (tester) async {
    await tester.pumpWidget(_dialog());
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_buttonFocus(tester, 'Clear history').hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['cancel']);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(_calls, <String>['cancel', 'confirm']);
  });

  testWidgets('warn puts the conflict mark in --warn before the title', (tester) async {
    await tester.pumpWidget(_dialog(tone: ZsConfirmTone.warn));
    final ZanshinIcon mark = tester.widget<ZanshinIcon>(find.byType(ZanshinIcon));
    expect(mark.color, c.warn);
  });

  testWidgets('Esc cancels', (tester) async {
    await tester.pumpWidget(_dialog());
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(_calls, <String>['cancel']);
  });

  testWidgets('while busy ⌘↩, ↩, Esc and Cancel do nothing', (tester) async {
    await tester.pumpWidget(_dialog(busy: true));
    await tester.pump();
    await _cmdEnter(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tap(find.text('Cancel'));
    expect(_calls, isEmpty);
  });

  testWidgets('a secondary choice sits between Cancel and the confirm button; focus stays on Cancel', (tester) async {
    await tester.pumpWidget(_dialog(secondary: true));
    await tester.pump();
    expect(
      <String>[for (final ZsButton button in tester.widgetList<ZsButton>(find.byType(ZsButton))) button.label],
      <String>['Cancel', 'Later', 'Clear history'],
    );
    expect(tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Later')).variant, ZsButtonVariant.quiet);
    expect(find.text('⌘↩ confirms'), findsNothing, reason: 'the secondary choice takes its room');
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);

    await tester.tap(find.text('Later'));
    await _cmdEnter(tester);
    expect(_calls, <String>['secondary', 'confirm']);
  });

  testWidgets('without a confirm button focus starts on Cancel, ↩ cancels from either button and ⌘↩ does nothing', (
    tester,
  ) async {
    await tester.pumpWidget(_dialog(tone: ZsConfirmTone.standard, secondary: true, confirm: false));
    await tester.pump();
    expect(find.widgetWithText(ZsButton, 'Clear history'), findsNothing);
    expect(find.text('⌘↩ confirms'), findsNothing);
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);

    await _cmdEnter(tester);
    expect(_calls, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['cancel']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_buttonFocus(tester, 'Later').hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, <String>['cancel', 'cancel']);
  });

  testWidgets('a standard question that turns destructive while it shows moves the focus to Cancel', (tester) async {
    await tester.pumpWidget(_dialog(tone: ZsConfirmTone.standard));
    await tester.pump();
    expect(_buttonFocus(tester, 'Clear history').hasPrimaryFocus, isTrue);
    await tester.pumpWidget(_dialog());
    await tester.pump();
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(_calls, <String>['cancel'], reason: 'Space presses the safe choice');
  });

  testWidgets('VoiceOver: the sheet is named by the title', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_dialog());
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Clear the operation history?')),
      isSemantics(label: 'Clear the operation history?', scopesRoute: true, namesRoute: true),
    );
    handle.dispose();
  });
}

Widget _dialog({
  ZsConfirmTone tone = ZsConfirmTone.destructive,
  bool busy = false,
  bool secondary = false,
  bool confirm = true,
}) => zsHost(
  SizedBox.expand(
    child: Stack(
      children: <Widget>[
        ZsConfirmDialog(
          title: 'Clear the operation history?',
          body: const Text('Undo can no longer reach the operations before now.'),
          cmd: 'jj op abandon ..@-',
          confirmLabel: confirm ? 'Clear history' : null,
          secondaryLabel: secondary ? 'Later' : null,
          onSecondary: secondary ? () => _calls.add('secondary') : null,
          tone: tone,
          busy: busy,
          onConfirm: confirm ? () => _calls.add('confirm') : null,
          onCancel: () => _calls.add('cancel'),
          identifier: 'confirm',
        ),
      ],
    ),
  ),
  icons: true,
);

FocusNode _buttonFocus(WidgetTester tester, String label) =>
    Focus.of(tester.element(find.descendant(of: find.widgetWithText(ZsButton, label), matching: find.text(label))));

Future<void> _shiftTab(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pump();
}

Future<void> _cmdEnter(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
}
