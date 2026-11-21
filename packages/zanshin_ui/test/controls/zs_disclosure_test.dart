// SPDX-License-Identifier: MIT

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_disclosure.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

/// A disclosure whose open state the host keeps, as a caller does.
Widget _disclosure({
  FocusNode? inside,
  ValueChanged<bool>? onToggle,
  ZsAppearance appearance = const ZsAppearance(),
}) {
  var open = false;
  return zsHost(
    SizedBox(
      width: 300,
      child: StatefulBuilder(
        builder: (context, setState) => ZsDisclosure(
          label: 'Conflicts',
          meta: '3',
          open: open,
          onToggle: (next) => setState(() {
            open = next;
            onToggle?.call(next);
          }),
          identifier: 'disclosure',
          child: Focus(
            focusNode: inside,
            child: const SizedBox(height: 120, child: Text('body')),
          ),
        ),
      ),
    ),
    appearance: appearance,
    icons: true,
  );
}

void main() {
  setUpIconRegistry();
  useMacFocus();
  const ZsColors c = ZsColors.night;

  testWidgets('a click opens the section on --dur-expand; a closed body takes no focus and is hidden', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final inside = FocusNode();
    addTearDown(inside.dispose);
    final toggles = <bool>[];
    await tester.pumpWidget(_disclosure(inside: inside, onToggle: toggles.add));
    final Finder disclosure = find.byType(ZsDisclosure);
    final Size closed = tester.getSize(disclosure);
    expect(closed.height, 30);
    final Finder body = find.bySemanticsLabel('body');
    expect(body, findsNothing);
    inside.requestFocus();
    await tester.pump();
    expect(inside.hasFocus, isFalse);
    await tester.tap(find.text('Conflicts'));
    await tester.pump();
    await tester.pump(ZsMotion.full.durExpand ~/ 2);
    final Size halfway = tester.getSize(disclosure);
    final double half = halfway.height;
    expect(half, greaterThan(30));
    expect(half, lessThan(150));
    await tester.pumpAndSettle();
    final Size open = tester.getSize(disclosure);
    expect(open.height, 150);
    expect(toggles, <bool>[true]);
    expect(body, findsOneWidget);
    handle.dispose();
  });

  testWidgets('→ opens, ← closes, Space toggles', (tester) async {
    final toggles = <bool>[];
    await tester.pumpWidget(_disclosure(onToggle: toggles.add));
    Focus.of(tester.element(find.text('Conflicts'))).requestFocus();
    await tester.pump();
    // ignore: prefer-moving-to-variable, presses the key again after a state change
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // ignore: prefer-moving-to-variable, presses the key again after a state change
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(toggles, <bool>[true, false, true]);
  });

  testWidgets('it shows what open says and reports → ← and activation through onToggle', (tester) async {
    final toggles = <bool>[];
    await tester.pumpWidget(
      zsHost(
        SizedBox(
          width: 300,
          child: ZsDisclosure(
            label: 'Conflicts',
            open: true,
            onToggle: toggles.add,
            child: const SizedBox(height: 120, child: Text('body')),
          ),
        ),
        icons: true,
      ),
    );
    final Finder header = find.text('Conflicts');
    Focus.of(tester.element(header)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(toggles, <bool>[false, false, false]);
    expect(tester.getSize(find.byType(ZsDisclosure)).height, 150);
  });

  testWidgets('without onToggle activation changes nothing', (tester) async {
    await tester.pumpWidget(
      zsHost(
        const SizedBox(
          width: 300,
          child: ZsDisclosure(label: 'Conflicts', open: false, child: SizedBox(height: 120)),
        ),
        icons: true,
      ),
    );
    await tester.tap(find.text('Conflicts'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ZsDisclosure)).height, 30);
  });

  testWidgets('under reduce motion the height jumps', (tester) async {
    await tester.pumpWidget(_disclosure(appearance: const ZsAppearance(reduceMotion: true)));
    await tester.tap(find.text('Conflicts'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.getSize(find.byType(ZsDisclosure)).height, 150);
  });

  testWidgets('hover is --fl-hover with the label --text', (tester) async {
    await tester.pumpWidget(_disclosure());
    final Finder title = find.text('Conflicts');
    final Text atRest = tester.widget<Text>(title);
    expect(atRest.style?.color, c.textMuted);
    await hover(tester, title);
    await tester.pumpAndSettle();
    final Text hovered = tester.widget<Text>(title);
    expect(hovered.style?.color, c.text);
    expect(find.byType(ZsDisclosure), paints..something(rrectOf(color: c.flHover)));
  });

  testWidgets('VoiceOver: a button, collapsed then expanded, with its count', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_disclosure());
    final Finder disclosure = find.bySemanticsIdentifier('disclosure');
    final SemanticsNode collapsed = tester.getSemantics(disclosure);
    expect(
      collapsed,
      isSemantics(label: 'Conflicts', value: '3', isButton: true, hasExpandedState: true, isExpanded: false),
    );
    await tester.tap(find.text('Conflicts'));
    await tester.pumpAndSettle();
    final SemanticsNode expanded = tester.getSemantics(disclosure);
    expect(
      expanded,
      isSemantics(isExpanded: true),
    );
    handle.dispose();
  });
}
