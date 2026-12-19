// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_shell/zanshin_shell.dart' show WindowDragArea;
import 'package:zanshin_ui/src/controls/zs_button.dart';
import 'package:zanshin_ui/src/controls/zs_confirm_dialog.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';
import 'package:zanshin_ui/src/materials/zs_sheet.dart';
import 'package:zanshin_ui/src/materials/zs_sheet_window_scope.dart';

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

  testWidgets('destructive: ⌃↩ and ⌃⌘↩ are left unhandled and neither confirm nor cancel; ⌘↩ still confirms', (
    tester,
  ) async {
    await tester.pumpWidget(_dialog());
    await tester.pump();
    for (final held in const <List<LogicalKeyboardKey>>[
      <LogicalKeyboardKey>[LogicalKeyboardKey.controlLeft],
      <LogicalKeyboardKey>[LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.metaLeft],
    ]) {
      for (final key in held) {
        await tester.sendKeyDownEvent(key);
      }
      final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      for (final LogicalKeyboardKey key in held.reversed) {
        await tester.sendKeyUpEvent(key);
      }
      expect(_calls, isEmpty, reason: '$held');
      expect(handled, isFalse, reason: 'AppKit turns only an unhandled ⌃↩ into its context-menu key');
    }
    await _cmdEnter(tester);
    expect(_calls, <String>['confirm']);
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

  testWidgets('destructive, focus tabbed to the red button: ⌃↩ is left unhandled and neither confirms nor cancels', (
    tester,
  ) async {
    await tester.pumpWidget(_dialog());
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_buttonFocus(tester, 'Clear history').hasPrimaryFocus, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(_calls, isEmpty);
    expect(handled, isFalse, reason: 'AppKit turns only an unhandled ⌃↩ into its context-menu key');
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

  testWidgets('a wider dialog, whose confirm button is off without onConfirm: ↩ and a click do nothing', (
    tester,
  ) async {
    Widget dialog({VoidCallback? onConfirm}) => zsHost(
      SizedBox.expand(
        child: ZsConfirmDialog(
          title: 'Ignore',
          width: 480,
          confirmLabel: 'Ignore it',
          tone: ZsConfirmTone.standard,
          onConfirm: onConfirm,
          onCancel: () => _calls.add('cancel'),
        ),
      ),
      icons: true,
    );
    await tester.pumpWidget(dialog());
    await tester.pumpAndSettle();
    expect(tester.widget<ZsSheet>(find.byType(ZsSheet)).width, 480);
    final Finder confirm = find.widgetWithText(ZsButton, 'Ignore it');
    expect(tester.widget<ZsButton>(confirm).onPressed, isNull, reason: 'it looks off');
    expect(_buttonFocus(tester, 'Ignore it').hasPrimaryFocus, isFalse);
    await tester.tap(confirm, warnIfMissed: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(_calls, isEmpty);

    await tester.pumpWidget(dialog(onConfirm: () => _calls.add('confirm')));
    await tester.tap(confirm);
    expect(_calls, <String>['confirm']);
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

  testWidgets('in a window too low for it the body and the command scroll between the title and the footer', (
    tester,
  ) async {
    final windows = _Windows();
    final lines = <Widget>[for (var i = 0; i < 20; i++) Text('Line $i')];
    await tester.pumpWidget(
      _windowed(
        windows,
        height: 220,
        body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines),
      ),
    );
    await tester.pumpAndSettle();
    final Rect window = tester.getRect(_windowArea);
    expect(window.height, 220);
    expect(tester.getRect(find.text('Clear the operation history?')).top, greaterThan(window.top));
    final Rect confirm = tester.getRect(find.widgetWithText(ZsButton, 'Clear history'));
    expect(confirm.bottom, lessThan(window.bottom), reason: 'the footer is in the window');
    final Finder command = find.text('jj op abandon ..@-');
    expect(command.hitTestable(), findsNothing, reason: 'below the fold');

    await tester.ensureVisible(command);
    await tester.pumpAndSettle();
    expect(command.hitTestable(), findsOneWidget);
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);
    await tester.tap(find.text('Clear history'));
    expect(_calls, <String>['confirm']);
  });

  testWidgets('in a window high enough the empty space beside the body moves the window, and nothing scrolls', (
    tester,
  ) async {
    final windows = _Windows();
    await tester.pumpWidget(
      _windowed(
        windows,
        height: 600,
        body: const Align(alignment: Alignment.centerLeft, child: Text('Short.')),
      ),
    );
    await tester.pumpAndSettle();
    final Iterable<RenderObject> dragAreas = find
        .descendant(of: find.byType(WindowDragArea), matching: find.byType(GestureDetector))
        .evaluate()
        .map((element) => element.renderObject!);
    bool drags(Offset at) =>
        tester.hitTestOnBinding(at).path.any((entry) => dragAreas.any((area) => identical(entry.target, area)));
    final Rect body = tester.getRect(find.text('Short.'));
    expect(drags(body.centerRight + const Offset(100, 0)), isTrue, reason: 'beside the body');
    expect(drags(body.center), isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_buttonFocus(tester, 'Clear history').hasPrimaryFocus, isTrue, reason: 'Tab stays on the buttons');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_buttonFocus(tester, 'Cancel').hasPrimaryFocus, isTrue);
  });

  testWidgets('VoiceOver: the sheet is named by the title and offers its body, the command and both buttons', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_dialog());
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Clear the operation history?')),
      isSemantics(label: 'Clear the operation history?', scopesRoute: true, namesRoute: true),
    );
    for (final offered in const <String>[
      'Undo can no longer reach the operations before now.',
      'jj op abandon ..@-',
      'Cancel',
      'Clear history',
    ]) {
      expect(find.bySemanticsLabel(offered), findsOneWidget, reason: offered);
    }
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

/// The one sheet window, which shows the panel it gets.
class _Windows implements ZsSheetWindows, ZsSheetWindow {
  final panel = ValueNotifier<Widget?>(null);

  @override
  ZsSheetWindow open({required int ownerView, required String title, required VoidCallback onCloseRequested}) => this;

  @override
  void show(Widget panel) => this.panel.value = panel;

  @override
  void close() => panel.value = null;
}

final Finder _windowArea = find.byKey(const ValueKey<String>('confirm-window'));

/// A destructive question over [body] in a window of its own on a display with room for [height]: the window is as
/// high as its content asks for, at most that.
Widget _windowed(_Windows windows, {required double height, required Widget body}) => zsHost(
  Column(
    children: <Widget>[
      ZsSheetWindowScope(
        windows: windows,
        child: ZsConfirmDialog(
          title: 'Clear the operation history?',
          body: body,
          cmd: 'jj op abandon ..@-',
          confirmLabel: 'Clear history',
          onConfirm: () => _calls.add('confirm'),
          onCancel: () => _calls.add('cancel'),
        ),
      ),
      ConstrainedBox(
        key: const ValueKey<String>('confirm-window'),
        constraints: BoxConstraints(maxWidth: 420, maxHeight: height),
        child: ValueListenableBuilder<Widget?>(
          valueListenable: windows.panel,
          builder: (context, panel, _) => panel ?? const SizedBox.shrink(),
        ),
      ),
    ],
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
