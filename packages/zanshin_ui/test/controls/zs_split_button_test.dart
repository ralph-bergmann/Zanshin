// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_button.dart';
import 'package:zanshin_ui/src/controls/zs_menu_anchor.dart';
import 'package:zanshin_ui/src/controls/zs_menu_panel.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

const ZsMotion _m = ZsMotion.full;

void main() {
  setUpIconRegistry();
  useMacFocus();

  late ZsMenuController menuController;
  setUp(() => menuController = ZsMenuController());
  tearDown(() => menuController.dispose());

  testWidgets('a click on the label runs it; the chevron opens the menu below the button', (tester) async {
    var split = 0;
    var commit = 0;
    await tester.pumpWidget(_host(menu: menuController, onSplit: () => split++, onCommit: () => commit++));
    await tester.tap(find.text('Split'));
    await tester.pump();
    expect(split, 1);
    expect(find.byType(ZsMenuPanel), findsNothing);

    await tester.tap(_part('composer-run-more'));
    await _settleMenu(tester);
    final Rect button = tester.getRect(find.byType(ZsSplitButton));
    final Rect menu = tester.getRect(find.byType(ZsMenuPanel));
    expect(menu.left, button.left);
    expect(menu.top, button.bottom + 4);
    await tester.tap(find.text('Commit'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(commit, 1);
    expect(split, 1);
  });

  testWidgets('30 high at md, 26 at sm', (tester) async {
    await tester.pumpWidget(_host(menu: menuController));
    final Finder button = find.byType(ZsSplitButton);
    final Size md = tester.getSize(button);
    expect(md.height, 30);
    await tester.pumpWidget(_host(menu: menuController, size: ZsSplitButtonSize.sm));
    final Size sm = tester.getSize(button);
    expect(sm.height, 26);
  });

  testWidgets('Tab reaches the label, then the chevron; Space and Return on the chevron open the menu', (tester) async {
    for (final key in <LogicalKeyboardKey>[LogicalKeyboardKey.space, LogicalKeyboardKey.enter]) {
      var split = 0;
      final before = FocusNode();
      addTearDown(before.dispose);
      await tester.pumpWidget(_host(menu: menuController, onSplit: () => split++, before: before));
      before.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(split, 1, reason: 'the label has focus first ($key)');
      final Finder menu = find.byType(ZsMenuPanel);
      expect(menu, findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(key);
      await _settleMenu(tester);
      expect(split, 1);
      expect(find.text('Commit'), findsOneWidget, reason: '$key');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(menu, findsNothing);
    }
  });

  testWidgets('a disabled label keeps the chevron working', (tester) async {
    var split = 0;
    await tester.pumpWidget(_host(menu: menuController, onSplit: () => split++, disabledReason: 'Another action runs'));
    await tester.tap(find.text('Split'), warnIfMissed: false);
    await tester.pump();
    expect(split, 0);
    await tester.tap(_part('composer-run-more'));
    await _settleMenu(tester);
    expect(find.text('Commit'), findsOneWidget);
  });

  testWidgets('quiet: the part with keyboard focus shows --text without a hover fill, the other --text-muted', (
    tester,
  ) async {
    const ZsColors c = ZsColors.night;
    final before = FocusNode();
    addTearDown(before.dispose);
    await tester.pumpWidget(_host(menu: menuController, before: before, variant: ZsButtonVariant.quiet));
    before.requestFocus();
    await tester.pump();
    Color label() => tester.widget<Text>(find.text('Split')).style!.color!;
    Color glyph() => tester.widget<ZanshinIcon>(find.byType(ZanshinIcon)).color!;
    Color dim(Color color) => color.withValues(alpha: color.a * .8);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(label(), c.text, reason: 'the focused label part');
    expect(glyph(), dim(c.textMuted), reason: 'the chevron part without focus');
    expect(_part('composer-run'), isNot(paints..something(rrectOf(color: c.flOn))), reason: 'no hover fill');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(label(), c.textMuted);
    expect(glyph(), dim(c.text), reason: 'the focused chevron part');
    expect(_part('composer-run-more'), isNot(paints..something(rrectOf(color: c.flOn))));
    await tester.pumpWidget(_host(menu: menuController, before: before));
    await tester.pumpAndSettle();
    expect(label(), c.text, reason: 'the primary stays --text');
  });

  testWidgets('a focused label part disabled keeps its focus and takes no key', (tester) async {
    var split = 0;
    final before = FocusNode();
    addTearDown(before.dispose);
    await tester.pumpWidget(_host(menu: menuController, onSplit: () => split++, before: before));
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final FocusNode? label = FocusManager.instance.primaryFocus;
    await tester.pumpWidget(
      _host(menu: menuController, onSplit: () => split++, before: before, disabledReason: 'Another action runs'),
    );
    await tester.pump();
    expect(label?.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(split, 0);
  });

  testWidgets('VoiceOver: the label is a button named by it, the chevron "More Split actions"', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(menu: menuController));
    expect(
      tester.getSemantics(_part('composer-run')),
      matchesSemantics(
        label: 'Split',
        isButton: true,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(tester.getSemantics(_part('composer-run-more')).label, 'More Split actions');
    semantics.dispose();
  });
}

Widget _host({
  required ZsMenuController menu,
  VoidCallback? onSplit,
  VoidCallback? onCommit,
  String? disabledReason,
  ZsSplitButtonSize? size,
  FocusNode? before,
  ZsButtonVariant variant = ZsButtonVariant.primary,
}) => zsHost(
  ColoredBox(
    color: const Color(0x00000000),
    child: SizedBox.expand(
      child: Align(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Focus(focusNode: before, child: const SizedBox.square(dimension: 4)),
            ZsSplitButton(
              label: 'Split',
              controller: menu,
              variant: variant,
              size: size ?? ZsSplitButtonSize.md,
              onPressed: onSplit ?? () {},
              disabledReason: disabledReason,
              identifier: 'composer-run',
              entries: <ZsMenuEntry>[
                ZsMenuItem(label: 'Commit', cmd: 'jj commit', onSelected: onCommit),
              ],
            ),
          ],
        ),
      ),
    ),
  ),
  overlay: true,
  icons: true,
);

Finder _part(String identifier) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == identifier);

Future<void> _settleMenu(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(_m.durMenu);
}
