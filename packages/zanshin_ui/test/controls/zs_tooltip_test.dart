// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_change_id.dart';
import 'package:zanshin_ui/src/controls/zs_control_core.dart';
import 'package:zanshin_ui/src/controls/zs_control_text.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip_bubble.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/design/zs_type.dart';

import '../helpers/bold_marks.dart';
import '../helpers/controls.dart';
import '../helpers/zs_host.dart';

const ZsMotion _m = ZsMotion.full;

/// jj's words and the diagram its parser draws under them.
const _diagramWords = 'Syntax error';
const _diagramLines = '1 | glob:(\n  |       ^---';
const _diagram = '$_diagramWords\n$_diagramLines';

void main() {
  useMacFocus();

  testWidgets('it shows after --delay-tooltip of rest, label, shortcut and command', (tester) async {
    await tester.pumpWidget(_window(at: const Offset(300, 200)));
    final TestGesture mouse = await hover(tester, find.byType(ZsControlCore));
    await tester.pump(_m.delayTooltip - const Duration(milliseconds: 10));
    final Finder label = find.text('New change');
    expect(label, findsNothing);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget);
    expect(find.text('⌘N'), findsOneWidget);
    expect(find.text('jj new'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pump(_m.durExit);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets('the shortcut keeps to the right edge above a wider command (`justify-content:space-between`)', (
    tester,
  ) async {
    const cmd = 'jj new --insert-after main';
    await tester.pumpWidget(_window(at: const Offset(300, 200), cmd: cmd));
    final TestGesture mouse = await hover(tester, find.byType(ZsControlCore));
    await tester.pump(_m.delayTooltip);
    await _fade(tester, _m.durHover);
    // DS components/controls/controls.css:44 (`.zs-tip-l`).
    expect(tester.getRect(find.text('⌘N')).right, tester.getRect(find.text(cmd)).right);
    await mouse.moveTo(Offset.zero);
    await tester.pump(_m.durExit);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets("mono shows jj's text in mono --fs-sm, its lines and leading spaces kept (DS .zs-tip.is-mono)", (
    tester,
  ) async {
    await tester.pumpWidget(
      zsHost(const ZsTooltipBubble(animation: kAlwaysCompleteAnimation, message: _diagram, mono: true)),
    );
    final TextStyle mono = tester.widget<Text>(find.text(_diagramWords)).style!;
    expect(mono.fontFamily, zsMono(ZsType.fsSm).fontFamily);
    expect(mono.fontSize, ZsType.fsSm);
    expect(tester.widget<Text>(find.text(_diagramLines)).style, mono);

    await tester.pumpWidget(zsHost(const ZsTooltipBubble(animation: kAlwaysCompleteAnimation, message: 'New change')));
    expect(tester.widget<Text>(find.text('New change')).style!.fontFamily, isNot(mono.fontFamily));
  });

  testWidgets("a mono bubble draws jj's diagram lines without wrapping and lets its words wrap", (tester) async {
    await tester.pumpWidget(
      zsHost(const ZsTooltipBubble(animation: kAlwaysCompleteAnimation, message: _diagram, mono: true)),
    );
    expect(tester.widget<Text>(find.text(_diagramLines)).softWrap, isFalse);
    expect(tester.widget<Text>(find.text(_diagramWords)).softWrap, isNot(isFalse));
  });

  testWidgets('a change id in the sentence shows its bold prefix and /n', (tester) async {
    const id = ZsChangeId('xsytzwlpqrst', prefix: 2, offset: 1);
    final message = 'It starts on ${id.short()}.';
    await tester.pumpWidget(
      zsHost(ZsTooltipBubble(animation: kAlwaysCompleteAnimation, message: message, changeId: id)),
    );
    final RichText text = tester.widget(find.byType(RichText));
    expect(boldMarks(text.text), 'It starts on *xs*ytzwlp*/1*.');
  });

  testWidgets('within the warm window the next one shows at once', (tester) async {
    await tester.pumpWidget(_window(at: const Offset(300, 200)));
    final TestGesture mouse = await hover(tester, find.byType(ZsControlCore));
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    await mouse.moveTo(Offset.zero);
    await _fade(tester, _m.durExit);
    final Finder label = find.text('New change');
    expect(label, findsNothing);
    await mouse.moveTo(tester.getCenter(find.byType(ZsControlCore)));
    await tester.pump();
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget, reason: 'warm: no --delay-tooltip');
    await mouse.moveTo(Offset.zero);
    await tester.pump(_m.durExit);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets("a bubble host's markClosed warms the next tooltip for the warm window it names", (tester) async {
    ZsTooltip.resetWarmWindow();
    addTearDown(ZsTooltip.resetWarmWindow);
    await tester.pumpWidget(_window(at: const Offset(300, 200)));
    final Finder label = find.text('New change');
    ZsTooltip.markClosed(_m.durTooltipWarm);
    await tester.pump();
    final TestGesture mouse = await hover(tester, find.byType(ZsControlCore));
    await tester.pump();
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget, reason: 'warm: no --delay-tooltip');
    await mouse.moveTo(Offset.zero);
    await _fade(tester, _m.durExit);
    await tester.pump(_m.durTooltipWarm);

    ZsTooltip.markClosed(_m.durTooltipWarm);
    await tester.pump(_m.durTooltipWarm);
    await mouse.moveTo(tester.getCenter(find.byType(ZsControlCore)));
    await tester.pump();
    await tester.pump(_m.durHover);
    expect(label, findsNothing, reason: 'cold: the warm window is over');
    await mouse.moveTo(Offset.zero);
    await tester.pump(_m.delayTooltip);
  });

  testWidgets('Esc hides it; pressing the control hides it', (tester) async {
    await tester.pumpWidget(_window(at: const Offset(300, 200)));
    final Finder control = find.byType(ZsControlCore);
    final TestGesture mouse = await hover(tester, control);
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    final Finder label = find.text('New change');
    expect(label, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _fade(tester, _m.durExit);
    expect(label, findsNothing);
    await tester.pump(_m.durTooltipWarm);
    await mouse.moveTo(Offset.zero);
    final Offset centerToHover = tester.getCenter(control);
    await mouse.moveTo(centerToHover);
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget);
    final Offset centerToPress = tester.getCenter(control);
    await mouse.down(centerToPress);
    await _fade(tester, _m.durExit);
    expect(label, findsNothing, reason: 'a press hides it');
    await mouse.up();
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets('below by default, 8 px from the control', (tester) async {
    await tester.pumpWidget(_window(at: const Offset(300, 200)));
    await hover(tester, find.byType(ZsControlCore));
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    final Rect control = tester.getRect(find.byType(ZsControlCore));
    expect(_bubble(tester).top, control.bottom + 8);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets(
    'at the bottom edge it flips above; at the right edge it is clamped 8 px inside, never over its control',
    (tester) async {
      await tester.pumpWidget(_window(at: const Offset(735, 565)));
      await hover(tester, find.byType(ZsControlCore));
      await tester.pump(_m.delayTooltip);
      await tester.pump(_m.durHover);
      final Rect control = tester.getRect(find.byType(ZsControlCore));
      final Rect bubble = _bubble(tester);
      expect(bubble.bottom, control.top - 8);
      expect(bubble.right, 800 - 8);
      expect(bubble.overlaps(control), isFalse);
      await tester.pump(_m.durTooltipWarm);
    },
  );

  testWidgets('right of a rail button flips left at the window edge', (tester) async {
    await tester.pumpWidget(_window(at: const Offset(735, 200), placement: ZsTooltipPlacement.right));
    await hover(tester, find.byType(ZsControlCore));
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    final Rect control = tester.getRect(find.byType(ZsControlCore));
    expect(_bubble(tester).right, control.left - 8);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets('keyboard focus shows it after the same delay, blur hides it', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(_window(at: const Offset(300, 200), focusNode: node));
    node.requestFocus();
    await tester.pump();
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    final Finder label = find.text('New change');
    expect(label, findsOneWidget);
    node.unfocus();
    await tester.pump();
    await _fade(tester, _m.durExit);
    expect(label, findsNothing);
    await tester.pump(_m.durTooltipWarm);
  });

  test('the default timing is --delay-tooltip and a 5 s hide', () {
    expect(const ZsTooltipTiming().delay, ZsMotion.full.delayTooltip);
    expect(const ZsTooltipTiming().delay, ZsMotion.reduced.delayTooltip);
    expect(const ZsTooltipTiming().hide, const Duration(seconds: 5));
    expect(const ZsAppearance().withOverride(null).tooltips, const ZsTooltipTiming());
  });

  testWidgets('it shows after the appearance delay, hides after the hide time while the pointer stays, and shows '
      'again only after the pointer left and came back', (tester) async {
    ZsTooltip.resetWarmWindow();
    addTearDown(ZsTooltip.resetWarmWindow);
    const show = Duration(milliseconds: 1500);
    const hide = Duration(seconds: 3);
    await tester.pumpWidget(
      _window(
        at: const Offset(300, 200),
        tooltips: const ZsTooltipTiming(delay: show, hide: hide),
      ),
    );
    final Finder control = find.byType(ZsControlCore);
    final Finder label = find.text('New change');
    final TestGesture mouse = await hover(tester, control);
    await tester.pump(show - const Duration(milliseconds: 10));
    expect(label, findsNothing, reason: 'not before 1.5 s');
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget, reason: 'shown at 1.5 s');

    await tester.pump(hide - _m.durHover - const Duration(milliseconds: 10));
    expect(label, findsOneWidget, reason: 'still shown just before 4.5 s');
    await tester.pump(const Duration(milliseconds: 10));
    await _fade(tester, _m.durExit);
    expect(label, findsNothing, reason: 'hidden at 4.5 s though the pointer stays');
    await tester.pump(const Duration(seconds: 10));
    expect(label, findsNothing, reason: 'stays hidden while the pointer stays');

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await mouse.moveTo(tester.getCenter(control));
    await tester.pump(show);
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget, reason: 'leave and return shows it again');
    await tester.pump(hide - _m.durHover);
    await _fade(tester, _m.durExit);
    expect(label, findsNothing, reason: 'the second showing hides after the hide time too');
    await mouse.moveTo(Offset.zero);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets('with hide Never it stays while the pointer stays', (tester) async {
    await tester.pumpWidget(
      _window(
        at: const Offset(300, 200),
        tooltips: const ZsTooltipTiming(hide: null),
      ),
    );
    final TestGesture mouse = await hover(tester, find.byType(ZsControlCore));
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    await tester.pump(const Duration(seconds: 60));
    expect(find.text('New change'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await _fade(tester, _m.durExit);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets('a tooltip keyboard focus showed hides after the hide time and shows again only when focus returns', (
    tester,
  ) async {
    ZsTooltip.resetWarmWindow();
    addTearDown(ZsTooltip.resetWarmWindow);
    final node = FocusNode();
    addTearDown(node.dispose);
    const hide = Duration(seconds: 3);
    await tester.pumpWidget(
      _window(
        at: const Offset(300, 200),
        focusNode: node,
        tooltips: const ZsTooltipTiming(hide: hide),
      ),
    );
    final Finder label = find.text('New change');
    node.requestFocus();
    await tester.pump();
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget);
    await tester.pump(hide);
    await _fade(tester, _m.durExit);
    expect(label, findsNothing, reason: 'hidden after 3 s though focus stays');
    await tester.pump(const Duration(seconds: 10));
    expect(label, findsNothing);

    node.unfocus();
    await tester.pump(_m.durTooltipWarm);
    node.requestFocus();
    await tester.pump();
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    expect(label, findsOneWidget, reason: 'focus left and came back');
    node.unfocus();
    await tester.pump();
    await _fade(tester, _m.durExit);
    await tester.pump(_m.durTooltipWarm);
  });

  testWidgets('a bubble hides when the list under it scrolls, and the next row waits the full delay', (tester) async {
    ZsTooltip.resetWarmWindow();
    addTearDown(ZsTooltip.resetWarmWindow);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      zsHost(
        ListView(
          controller: scroll,
          children: <Widget>[
            for (var i = 0; i < 40; i++)
              ZsTooltip(
                message: 'row $i',
                child: ZsControlCore(
                  identifier: 'row-$i',
                  onActivate: () {},
                  semantics: const SemanticsProperties(button: true),
                  builder: (context, status) => const SizedBox(height: 30),
                ),
              ),
          ],
        ),
        overlay: true,
      ),
    );
    final TestGesture mouse = await hover(tester, find.bySemanticsIdentifier('row-2'));
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    expect(find.text('row 2'), findsOneWidget);

    scroll.jumpTo(30);
    await _fade(tester, _m.durExit);
    expect(find.text('row 2'), findsNothing, reason: 'hidden, not sliding with its row');
    expect(ZsTooltip.isWarm, isFalse, reason: 'the rows passing under the pointer wait the full delay');
    await mouse.moveBy(const Offset(0, 1));
    await tester.pump();
    expect(find.text('row 3'), findsNothing);
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    expect(find.text('row 3'), findsOneWidget, reason: 'after the full delay');
  });

  testWidgets("its text joins the control's semantics node, not a node of its own", (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_window(at: const Offset(300, 200)));
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('control')),
      isSemantics(label: 'New', tooltip: 'New change\njj new'),
    );
    handle.dispose();
  });
}

/// A 60 × 30 Zs control at [at] inside an 800 × 600 window.
Widget _window({
  required Offset at,
  ZsTooltipPlacement placement = ZsTooltipPlacement.below,
  String message = 'New change',
  String cmd = 'jj new',
  FocusNode? focusNode,
  VoidCallback? onActivate,
  ZsTooltipTiming tooltips = const ZsTooltipTiming(),
}) => zsHost(
  appearance: ZsAppearance(tooltips: tooltips),
  SizedBox.expand(
    child: Stack(
      children: <Widget>[
        Positioned(
          left: at.dx,
          top: at.dy,
          child: ZsTooltip(
            message: message,
            shortcut: '⌘N',
            cmd: cmd,
            placement: placement,
            child: ZsControlCore(
              identifier: 'control',
              focusNode: focusNode,
              onActivate: onActivate ?? () {},
              semantics: const SemanticsProperties(button: true, label: 'New'),
              builder: (context, status) => const SizedBox(width: 60, height: 30),
            ),
          ),
        ),
      ],
    ),
  ),
  overlay: true,
);

/// Lets a fade of [duration] finish: an animation is done only once more than its duration has passed.
Future<void> _fade(WidgetTester tester, Duration duration) async {
  await tester.pump();
  await tester.pump(duration + const Duration(milliseconds: 1));
  await tester.pump();
}

Rect _bubble(WidgetTester tester) =>
    tester.getRect(find.ancestor(of: find.text('New change'), matching: find.byType(ConstrainedBox)).first);
