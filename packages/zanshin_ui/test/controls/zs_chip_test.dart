// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_chip.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

void main() {
  setUpIconRegistry();
  useMacFocus();
  const ZsColors c = ZsColors.night;

  testWidgets('a toggle is neutral --fl-hover off and --accent-soft with --accent-text on; a click flips it', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(_host(ZsChip(label: 'Aa', onChanged: changes.add)));
    expect(find.byType(ZsChip), paints..something(rrectOf(color: c.flHover)));
    expect(_textColor(tester, 'Aa'), c.textMuted);
    expect(tester.getSize(find.byType(ZsChip)).height, 26);
    await tester.pumpWidget(_host(ZsChip(label: 'Aa', on: true, onChanged: changes.add)));
    await tester.pumpAndSettle();
    expect(find.byType(ZsChip), paints..something(rrectOf(color: c.accentSoft)));
    expect(_textColor(tester, 'Aa'), c.accentText);
    await tester.tap(find.byType(ZsChip));
    expect(changes, <bool>[false]);
  });

  testWidgets('focused, every kind takes Space and leaves ↩ to the default button', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      _host(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ZsChip(label: 'Aa', onChanged: (on) => calls.add('toggle $on')),
            ZsChip(label: '~', kind: ZsChipKind.not, onChanged: (on) => calls.add('not $on')),
            ZsChip(label: 'Add rule', kind: ZsChipKind.add, onPressed: () => calls.add('add')),
          ],
        ),
      ),
    );
    for (final label in <String>['Aa', '~', 'Add rule']) {
      Focus.of(tester.element(find.text(label))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      calls.add('↩ $label');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
    }
    expect(calls, <String>['↩ Aa', 'toggle true', '↩ ~', 'not true', '↩ Add rule', 'add']);
  });

  testWidgets('a not chip that is on is red: --rem-bg with --rem, the label --text on hover', (tester) async {
    await tester.pumpWidget(_host(ZsChip(label: '~', kind: ZsChipKind.not, on: true, onChanged: (_) {})));
    expect(find.byType(ZsChip), paints..something(rrectOf(color: c.remBg)));
    expect(_textColor(tester, '~'), c.rem);
    await hover(tester, find.byType(ZsChip));
    await tester.pumpAndSettle();
    expect(find.byType(ZsChip), paints..something(rrectOf(color: c.remBgHover)));
    expect(_textColor(tester, '~'), c.text);
  });

  testWidgets('a filter chip: Backspace removes it; its ✕ is its own Tab stop named "Remove …"', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    var removed = 0;
    await tester.pumpWidget(
      _host(
        ZsChip(label: 'author: ralph', kind: ZsChipKind.filter, onRemove: () => removed++, identifier: 'chip'),
      ),
    );
    expect(find.byType(ZsChip), paints..something(rrectOf(color: c.flOn)));
    Focus.of(tester.element(find.text('author: ralph'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(removed, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final Finder remove = find.bySemanticsLabel('Remove author: ralph');
    expect(
      tester.getSemantics(remove),
      isSemantics(isButton: true, isFocused: true),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(removed, 2);
    await tester.tap(remove);
    expect(removed, 3);
    handle.dispose();
  });

  testWidgets('a filter chip with a warning: a --warn tag glyph before its ✕, the sentence as tooltip and hint', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    const sentence = 'A tag is named main too.';
    await tester.pumpWidget(
      _host(
        ZsChip(label: 'main', kind: ZsChipKind.filter, onRemove: () {}, warning: sentence, identifier: 'chip'),
      ),
    );
    final Finder glyph = find.descendant(of: find.byType(ZsChip), matching: find.byType(ZanshinIcon));
    expect(tester.widgetList<ZanshinIcon>(glyph).map((icon) => (icon.name, icon.color)), <(String, Color?)>[
      (ZI.tag, c.warn),
      (ZI.close, c.textDim),
    ]);
    expect(tester.getRect(glyph.first).right, lessThanOrEqualTo(tester.getRect(glyph.last).left), reason: 'before ✕');
    expect(tester.widget<ZsTooltip>(find.byType(ZsTooltip)).message, sentence);
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('chip')),
      isSemantics(label: 'main', hint: sentence),
    );

    await tester.pumpWidget(_host(ZsChip(label: 'main', kind: ZsChipKind.filter, onRemove: () {})));
    expect(find.byType(ZsTooltip), findsNothing, reason: 'no warning, no glyph');
    expect(find.descendant(of: find.byType(ZsChip), matching: find.byType(ZanshinIcon)), findsOneWidget);
    handle.dispose();
  });

  testWidgets('an add chip is a dashed --border-strong pill that turns solid with --fl-hover', (tester) async {
    var added = 0;
    await tester.pumpWidget(_host(ZsChip(label: 'Add rule', kind: ZsChipKind.add, onPressed: () => added++)));
    expect(find.byType(ZsChip), paints..something((method, _) => method == #drawPath));
    await hover(tester, find.byType(ZsChip));
    await tester.pumpAndSettle();
    expect(
      find.byType(ZsChip),
      paints
        ..something(rrectOf(color: c.flHover))
        ..something(ringOf(color: c.borderStrong, inset: 1)),
    );
    await tester.tap(find.byType(ZsChip));
    expect(added, 1);
  });

  testWidgets('increased contrast edges a chip with --border-strong, a toggle that is on with --accent-line', (
    tester,
  ) async {
    const contrast = ZsAppearance(increasedContrast: true);
    final cc = ZsColors.resolve(contrast);
    await tester.pumpWidget(
      _host(
        ZsChip(label: 'Aa', onChanged: (_) {}),
        appearance: contrast,
      ),
    );
    final Finder chip = find.byType(ZsChip);
    expect(chip, paints..something(ringOf(color: cc.borderStrong, inset: 1)));
    await tester.pumpWidget(
      _host(
        ZsChip(label: 'Aa', on: true, onChanged: (_) {}),
        appearance: contrast,
      ),
    );
    await tester.pumpAndSettle();
    expect(chip, paints..something(ringOf(color: cc.accentLine, inset: 1)));
  });

  testWidgets('VoiceOver: a toggle is a button with its toggled state', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(ZsChip(label: 'Aa', on: true, onChanged: (_) {}, identifier: 'chip')));
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('chip')),
      isSemantics(label: 'Aa', isButton: true, hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });
}

Widget _host(Widget chip, {ZsAppearance appearance = const ZsAppearance()}) =>
    zsHost(chip, appearance: appearance, icons: true, overlay: true);

Color? _textColor(WidgetTester tester, String label) => tester.widget<Text>(find.text(label)).style?.color;
