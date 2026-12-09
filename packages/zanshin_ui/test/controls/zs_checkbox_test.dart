// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_checkbox.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';

import '../helpers/controls.dart';
import '../helpers/zs_host.dart';

void main() {
  useMacFocus();
  const ZsColors c = ZsColors.night;
  final md = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 15, 15), const Radius.circular(4.5));

  testWidgets('rest: a 1.5 px --text-faint edge; hover --text-muted; pressed --fl-on under it', (tester) async {
    await tester.pumpWidget(_box(value: false));
    final Finder box = find.byType(ZsCheckbox);
    expect(box, paints..drrect(outer: md, inner: md.deflate(1.5), color: c.textFaint));
    await tester.pumpWidget(_box(value: false, states: <WidgetState>{WidgetState.pressed}));
    await tester.pumpAndSettle();
    expect(
      box,
      paints
        ..rrect(rrect: md, color: c.flOn)
        ..drrect(color: c.textMuted),
    );
  });

  testWidgets('on: --accent, an --accent-line edge and the --accent-ink check; on + hover veils it', (tester) async {
    await tester.pumpWidget(_box(value: true, states: <WidgetState>{WidgetState.hovered}));
    expect(
      find.byType(ZsCheckbox),
      paints
        ..rrect(rrect: md, color: c.accent)
        ..rrect(rrect: md.deflate(1.5), color: c.fillOnHover)
        ..drrect(color: c.accentLine)
        ..path(color: c.accentInk),
    );
  });

  testWidgets('sm is 13 at radius 3.5; the add tone fills --add with an --add-ink mark', (tester) async {
    await tester.pumpWidget(_box(value: true, size: ZsCheckboxSize.sm, tone: ZsCheckboxTone.add));
    final Finder box = find.byType(ZsCheckbox);
    expect(tester.getSize(box), const Size.square(13));
    expect(
      box,
      paints
        ..rrect(
          rrect: RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 13, 13), const Radius.circular(3.5)),
          color: c.add,
        )
        ..path(color: c.addInk),
    );
  });

  testWidgets('the check draws in on --dur-toggle; unchecking clears it at once', (tester) async {
    final Widget unchecked = _box(value: false);
    await tester.pumpWidget(unchecked);
    await tester.pumpWidget(_box(value: true));
    await tester.pump();
    final Finder box = find.byType(ZsCheckbox);
    final Matcher noCheck = isNot(paints..path());
    expect(box, noCheck);
    await tester.pump(ZsMotion.full.durToggle ~/ 2);
    expect(box, paints..path());
    await tester.pump(ZsMotion.full.durToggle);
    await tester.pumpWidget(unchecked);
    await tester.pump();
    expect(box, noCheck);
  });

  testWidgets('under reduce motion the check is simply there', (tester) async {
    const reduced = ZsAppearance(reduceMotion: true);
    await tester.pumpWidget(_box(value: false, appearance: reduced));
    await tester.pumpWidget(_box(value: true, appearance: reduced));
    await tester.pump();
    expect(find.byType(ZsCheckbox), paints..path(color: c.accentInk));
  });

  testWidgets('a click on a mixed box selects all; Space toggles', (tester) async {
    final values = <bool>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(_box(value: null, onChanged: values.add, focusNode: node));
    await tester.tap(find.byType(ZsCheckbox));
    expect(values, <bool>[true]);
    await tester.pumpWidget(_box(value: true, onChanged: values.add, focusNode: node));
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(values, <bool>[true, false]);
  });

  testWidgets('focused: Space toggles, ↩ leaves it to the default button', (tester) async {
    final values = <bool>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(_box(value: false, onChanged: values.add, focusNode: node));
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    expect(values, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(values, <bool>[true]);
  });

  testWidgets('a focused box disabled keeps its focus and ring and takes no key', (tester) async {
    final values = <bool>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget box({bool enabled = true}) => zsHost(
      ZsCheckbox(value: false, onChanged: enabled ? values.add : null, label: 'Viewed', focusNode: node),
      overlay: true,
    );
    await tester.pumpWidget(box());
    node.requestFocus();
    await tester.pumpAndSettle();
    await tester.pumpWidget(box(enabled: false));
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
    expect(find.byType(ZsCheckbox), paints..something(ringOf(color: ZsColors.night.focusRing)));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(values, isEmpty);
  });

  testWidgets('VoiceOver: checked, and mixed when partial', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_box(value: null));
    final Finder box = find.bySemanticsIdentifier('box');
    final SemanticsNode mixed = tester.getSemantics(box);
    expect(
      mixed,
      isSemantics(label: 'Select hunk', hasCheckedState: true, isCheckStateMixed: true),
    );
    await tester.pumpWidget(_box(value: true));
    final SemanticsNode checked = tester.getSemantics(box);
    expect(
      checked,
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    handle.dispose();
  });

  testWidgets('the label is the tooltip; without tooltip it stays the VoiceOver name only', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_box(value: false));
    expect(find.byType(ZsTooltip), findsOneWidget);
    await tester.pumpWidget(
      zsHost(ZsCheckbox(value: false, onChanged: (_) {}, label: 'a/b.dart', tooltip: false, identifier: 'box')),
    );
    expect(find.byType(ZsTooltip), findsNothing);
    expect(tester.getSemantics(find.bySemanticsIdentifier('box')), isSemantics(label: 'a/b.dart'));
    handle.dispose();
  });

  testWidgets('a presentational box takes no pointer and is hidden from VoiceOver', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(zsHost(const ZsCheckbox(value: true, presentational: true, label: 'Viewed')));
    expect(find.bySemanticsLabel('Viewed'), findsNothing);
    await hover(tester, find.byType(ZsCheckbox));
    expect(activeCursor(), SystemMouseCursors.basic);
    handle.dispose();
  });
}

Widget _box({
  required bool? value,
  ValueChanged<bool>? onChanged,
  ZsCheckboxSize size = ZsCheckboxSize.md,
  ZsCheckboxTone tone = ZsCheckboxTone.accent,
  ZsAppearance appearance = const ZsAppearance(),
  Set<WidgetState> states = const <WidgetState>{},
  FocusNode? focusNode,
}) {
  final controller = WidgetStatesController(states);
  addTearDown(controller.dispose);
  return zsHost(
    ZsCheckbox(
      value: value,
      tristate: true,
      onChanged: onChanged ?? (_) {},
      label: 'Select hunk',
      size: size,
      tone: tone,
      statesController: controller,
      focusNode: focusNode,
      identifier: 'box',
    ),
    appearance: appearance,
    overlay: true,
  );
}
