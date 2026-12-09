// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_radio.dart';
import 'package:zanshin_ui/src/controls/zs_radio_group.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_metrics.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';

import '../helpers/controls.dart';
import '../helpers/zs_host.dart';

const _options = <ZsRadioOption<String>>[
  ZsRadioOption(value: 'new', label: 'Start a new change', hint: 'jj new'),
  ZsRadioOption(value: 'squash', label: 'Squash into @', hint: 'jj squash'),
  ZsRadioOption(value: 'ask', label: 'Ask every time', disabledReason: 'Needs Zanshin 0.25'),
];

void main() {
  useMacFocus();
  const ZsColors c = ZsColors.night;

  testWidgets('a 15 px circle: rest edge --text-faint; on --accent with the 6 px --accent-ink dot', (tester) async {
    await tester.pumpWidget(_group('new', (_) {}));
    final Finder radios = find.byType(ZsRadio<String>);
    expect(tester.getSize(radios.first), const Size.square(15));
    expect(
      radios.first,
      paints
        ..something(circleOf(radius: 7.5, color: c.accent))
        ..something(circleOf(color: c.accentLine))
        ..something(circleOf(radius: 3, color: c.accentInk)),
    );
    expect(radios.at(1), paints..something(circleOf(radius: 6.75, color: c.textFaint)));
  });

  testWidgets('the dot grows in on --dur-toggle', (tester) async {
    var value = 'new';
    await tester.pumpWidget(_group(value, (v) => value = v));
    await tester.tap(find.text('Squash into @'));
    await tester.pumpWidget(_group(value, (v) => value = v));
    await tester.pump();
    await tester.pump(ZsMotion.full.durToggle ~/ 2);
    final Finder second = find.byType(ZsRadio<String>).at(1);
    final PaintPattern fullDot = paints..something(circleOf(radius: 3));
    expect(second, isNot(fullDot));
    await tester.pump(ZsMotion.full.durToggle);
    expect(second, fullDot);
  });

  testWidgets('under reduce motion the dot is there at full size on the next frame', (tester) async {
    const reduced = ZsAppearance(reduceMotion: true);
    var value = 'new';
    await tester.pumpWidget(_group(value, (v) => value = v, appearance: reduced));
    await tester.tap(find.text('Squash into @'));
    await tester.pumpWidget(_group(value, (v) => value = v, appearance: reduced));
    expect(find.byType(ZsRadio<String>).at(1), paints..something(circleOf(radius: 3)));
  });

  testWidgets("hovering an option's label lifts its radio's edge to --text-muted", (tester) async {
    await tester.pumpWidget(_group('new', (_) {}));
    final Finder radio = find.byType(ZsRadio<String>).at(1);
    final TestGesture mouse = await hover(tester, find.text('Squash into @'));
    await tester.pumpAndSettle();
    expect(radio, paints..something(circleOf(radius: 6.75, color: c.textMuted)));
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await tester.pump(ZsMotion.full.durHover);
    expect(radio, paints..something(circleOf(radius: 6.75, color: c.textFaint)));
  });

  testWidgets('the chosen radio takes no hover from its row; its own circle hovered shows the veil', (tester) async {
    await tester.pumpWidget(_group('new', (_) {}));
    final Finder chosen = find.byType(ZsRadio<String>).first;
    final PaintPattern veil = paints..something(circleOf(radius: 6, color: c.fillOnHover));
    final TestGesture mouse = await hover(tester, find.text('Start a new change'));
    await tester.pumpAndSettle();
    expect(chosen, isNot(veil), reason: 'the row is hovered, not the circle');
    await mouse.moveTo(tester.getCenter(chosen));
    await tester.pumpAndSettle();
    expect(chosen, veil);
  });

  for (final mode in <FocusHighlightStrategy>[
    FocusHighlightStrategy.alwaysTouch,
    FocusHighlightStrategy.alwaysTraditional,
  ]) {
    testWidgets('a bare radio shows its own hover in the ${mode.name} highlight mode', (tester) async {
      FocusManager.instance.highlightStrategy = mode;
      await tester.pumpWidget(
        zsHost(
          RadioGroup<String>(
            groupValue: 'a',
            onChanged: (_) {},
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 20,
              children: <Widget>[
                ZsRadio<String>(value: 'a'),
                ZsRadio<String>(value: 'b'),
              ],
            ),
          ),
        ),
      );
      final Finder chosen = find.byType(ZsRadio<String>).first;
      final Finder other = find.byType(ZsRadio<String>).last;
      final TestGesture mouse = await hover(tester, other);
      await tester.pumpAndSettle();
      expect(other, paints..something(circleOf(radius: 6.75, color: c.textMuted)));
      await mouse.moveTo(tester.getCenter(chosen));
      await tester.pumpAndSettle();
      expect(chosen, paints..something(circleOf(radius: 6, color: c.fillOnHover)));
    });
  }

  testWidgets('a focused bare radio disabled in a live group takes no click', (tester) async {
    var value = 'a';
    Widget radios({bool enabled = true}) => zsHost(
      RadioGroup<String>(
        groupValue: value,
        onChanged: (v) => value = v!,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 20,
          children: <Widget>[
            const ZsRadio<String>(value: 'a'),
            ZsRadio<String>(value: 'b', enabled: enabled),
          ],
        ),
      ),
    );
    await tester.pumpWidget(radios());
    final Finder b = find.byType(ZsRadio<String>).last;
    tester
        .widget<Focus>(find.descendant(of: find.byType(RawRadio<String>).last, matching: find.byType(Focus)).first)
        .focusNode!
        .requestFocus();
    await tester.pump();
    final FocusNode? focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, 'ZsRadio');
    await tester.pumpWidget(radios(enabled: false));
    await tester.pump();
    expect(focused?.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
    await tester.tap(b, warnIfMissed: false);
    await tester.pump();
    expect(value, 'a', reason: 'a click on the disabled radio chooses nothing');
  });

  for (final withReason in <bool>[false, true]) {
    testWidgets('a focused radio disabled ${withReason ? 'with' : 'without'} a reason keeps its focus and ring and '
        'takes no key, pointer or activation', (tester) async {
      var value = 'squash';
      final before = FocusNode();
      addTearDown(before.dispose);
      Widget group({bool disabled = false}) => _group(
        value,
        (v) => value = v,
        before: before,
        disabledAll: disabled && !withReason,
        options: disabled && withReason
            ? const <ZsRadioOption<String>>[
                ZsRadioOption(value: 'new', label: 'Start a new change'),
                ZsRadioOption(value: 'squash', label: 'Squash into @', disabledReason: 'No parent'),
              ]
            : const <ZsRadioOption<String>>[
                ZsRadioOption(value: 'new', label: 'Start a new change'),
                ZsRadioOption(value: 'squash', label: 'Squash into @'),
              ],
      );
      await tester.pumpWidget(group());
      before.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final FocusNode? radio = FocusManager.instance.primaryFocus;
      expect(radio?.debugLabel, 'ZsRadio');
      // The focused radio chooses nothing it already shows; make the other one the chosen value.
      value = 'new';
      await tester.pumpWidget(group(disabled: true));
      await tester.pumpAndSettle();
      expect(radio?.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
      final Finder squash = find.byType(ZsRadio<String>).last;
      expect(squash, paints..something(ringOf(color: c.focusRing)), reason: 'and its ring');
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Squash into @')),
        isSemantics(
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          isChecked: false,
        ),
        reason: 'VoiceOver reads it dimmed and cannot press it',
      );
      handle.dispose();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.tap(squash, warnIfMissed: false);
      expect(value, 'new', reason: 'no key, click or activation chooses it');
      await tester.pumpWidget(group());
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(value, 'squash', reason: 'enabled again it acts at once');
    });
  }

  testWidgets('a focused radio disabled is no Tab stop once the focus left it', (tester) async {
    final before = FocusNode();
    final after = FocusNode();
    addTearDown(before.dispose);
    addTearDown(after.dispose);
    Widget group({bool disabled = false}) =>
        _group('squash', (_) {}, before: before, after: after, disabledAll: disabled);
    await tester.pumpWidget(group());
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final FocusNode? radio = FocusManager.instance.primaryFocus;
    expect(radio?.debugLabel, 'ZsRadio');
    await tester.pumpWidget(group(disabled: true));
    await tester.pump();
    expect(radio?.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(after.hasPrimaryFocus, isTrue, reason: 'Tab moves on from it');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(before.hasPrimaryFocus, isTrue, reason: 'Shift-Tab skips the disabled radio');
  });

  testWidgets('a focused radio disabled gets its focus back when the app is active again', (tester) async {
    suspendFocusWhileInactive();
    final before = FocusNode();
    final after = FocusNode();
    addTearDown(before.dispose);
    addTearDown(after.dispose);
    Widget group({bool disabled = false}) =>
        _group('squash', (_) {}, before: before, after: after, disabledAll: disabled);
    await tester.pumpWidget(group());
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final FocusNode? radio = FocusManager.instance.primaryFocus;
    expect(radio?.debugLabel, 'ZsRadio');
    await tester.pumpWidget(group(disabled: true));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(radio?.hasPrimaryFocus, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    after.requestFocus();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(
      before.hasPrimaryFocus,
      isTrue,
      reason: 'the focus went elsewhere meanwhile: Shift-Tab skips the disabled radio',
    );
  });

  testWidgets('focused: Space chooses, ↩ does not', (tester) async {
    var value = 'squash';
    final before = FocusNode();
    addTearDown(before.dispose);
    await tester.pumpWidget(_group(value, (v) => value = v, before: before));
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ZsRadio');
    // The focused radio is the chosen one; choose another, so that a key choosing the focused one would show.
    value = 'new';
    await tester.pumpWidget(_group(value, (v) => value = v, before: before));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    expect(value, 'new', reason: '↩ chooses nothing');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(value, 'squash');
  });

  testWidgets('a click on the label chooses', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_group('new', chosen.add));
    await tester.tap(find.text('Squash into @'));
    expect(chosen, <String>['squash']);
  });

  testWidgets('one Tab stop on the chosen radio; the arrows move, wrap and skip the disabled option', (tester) async {
    var value = 'squash';
    final before = FocusNode();
    addTearDown(before.dispose);
    await tester.pumpWidget(_group(value, (v) => value = v, before: before));
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(value, 'new', reason: 'past the disabled "ask", wrapping to the first');
    await tester.pumpWidget(_group(value, (v) => value = v, before: before));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(value, 'squash');
  });

  testWidgets('a disabled option sits at .4 and carries its reason', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_group('new', (_) {}));
    expect(find.byType(ZsTooltip), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Ask every time')),
      isSemantics(hint: 'Needs Zanshin 0.25', hasEnabledState: true, isEnabled: false),
    );
    double rowOpacity(String label) =>
        tester.widget<Opacity>(find.ancestor(of: find.text(label), matching: find.byType(Opacity)).first).opacity;
    expect(rowOpacity('Ask every time'), ZsMetrics.standard.disabledOpacity);
    expect(rowOpacity('Squash into @'), 1, reason: 'an enabled row at full opacity');
    handle.dispose();
  });

  testWidgets('VoiceOver: a radio group of radios, the chosen one checked', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_group('new', (_) {}));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Start a new change')),
      isSemantics(isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: true),
    );
    expect(find.bySemanticsLabel('When @ has changes'), findsOneWidget);
    handle.dispose();
  });
}

Widget _group(
  String? value,
  ValueChanged<String> onChanged, {
  FocusNode? before,
  FocusNode? after,
  ZsAppearance appearance = const ZsAppearance(),
  List<ZsRadioOption<String>> options = _options,
  bool disabledAll = false,
}) => zsHost(
  appearance: appearance,
  Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (before != null) Focus(focusNode: before, child: const SizedBox(width: 10, height: 10)),
      ZsRadioGroup<String>(
        options: options,
        value: value,
        onChanged: disabledAll ? null : onChanged,
        label: 'When @ has changes',
      ),
      if (after != null) Focus(focusNode: after, child: const SizedBox(width: 10, height: 10)),
    ],
  ),
  overlay: true,
);
