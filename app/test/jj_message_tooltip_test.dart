// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'helpers/app_fonts.dart';
import 'helpers/icon_registry.dart';
import 'helpers/jj_marker.dart';
import 'helpers/shell_host.dart';

/// A source line of 63 characters, about 420 px in JetBrains Mono at `--fs-sm`.
final String _medium = _fetchFailed('author(substring:"lena") & description(x) & ');

void main() {
  setUpIconRegistry();

  final Finder bubble = find.byType(ZsTooltipBubble);

  /// A failed fetch's toast near the bottom of a window [size] wide, its text hovered until its [tooltip] shows.
  Future<void> hoverToast(WidgetTester tester, String tooltip, {bool mono = true, Size size = shellWindow}) async {
    await loadAppFonts(tester);
    useShellWindow(tester, size);
    await tester.pumpWidget(
      shellHost(
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: ZsToast(
              message: const TextSpan(text: 'Fetch failed'),
              tone: ZsToastTone.error,
              tooltip: tooltip,
              tooltipMono: mono,
            ),
          ),
        ),
      ),
    );
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Fetch failed')));
    await tester.pump(const ZsTooltipTiming().delay);
    await tester.pump(ZsMotion.full.durHover);
    expect(bubble, findsOneWidget);
  }

  void expectMarkerUnderNope(WidgetTester tester) =>
      expectMarkerUnder(tester, box: bubble, marker: '^-----^', faulty: 'nope(x)');

  testWidgets(
    "a mono tooltip with jj's diagram is as wide as the diagram, the marker under the faulty part, the words wrapped",
    (tester) async {
      const hint = '\nHint: a hint of jj that is longer than any bubble may be wide, so its words wrap at the edge';
      await hoverToast(tester, _fetchFailed('author(substring:"lena") & description(x) & ', hint: hint));
      expectMarkerUnderNope(tester);
      final double width = tester.getSize(bubble).width;
      expect(width, greaterThan(300));
      expect(width, lessThanOrEqualTo(640));
      final Finder drawn = find.descendant(
        of: bubble,
        matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('^-----^')),
      );
      expect(
        width,
        moreOrLessEquals(tester.getSize(drawn).width + 18, epsilon: 1),
        reason: 'the diagram is drawn whole',
      );
      expect(find.descendant(of: bubble, matching: find.byType(ClipRect)), findsNothing);
      final Finder words = find.descendant(of: bubble, matching: find.textContaining('Hint:'));
      expect(tester.getRect(words).right, lessThanOrEqualTo(tester.getRect(bubble).right));
      expect(
        tester.getSize(words).height,
        greaterThan(2.5 * ZsType.fsSm * 1.35),
        reason: 'its two lines take three or more',
      );
    },
  );

  testWidgets('in a narrow window the bubble keeps 8 px inside it and the marker under the faulty part', (
    tester,
  ) async {
    await hoverToast(tester, _medium, size: const Size(300, 600));
    final Rect rect = tester.getRect(bubble);
    expect(rect.left, greaterThanOrEqualTo(8));
    expect(rect.right, lessThanOrEqualTo(300 - 8));
    expectMarkerUnderNope(tester);
  });

  testWidgets('a diagram wider than any bubble is cut and opens with the marker and the faulty part in view', (
    tester,
  ) async {
    await hoverToast(tester, 'Fetch failed: $wideJjError');
    expect(tester.getSize(bubble).width, moreOrLessEquals(640));
    final Finder clip = find.descendant(of: bubble, matching: find.byType(ClipRect));
    expect(clip, findsOneWidget);
    final Rect inside = tester.getRect(bubble);
    final Rect cut = tester.getRect(clip);
    expect(inside.contains(cut.topLeft) && inside.contains(cut.bottomRight - const Offset(.01, .01)), isTrue);
    expectMarkerUnder(tester, box: clip, marker: '^-----^', faulty: 'nope(x)');
    final RenderParagraph drawn = tester.renderObject(find.descendant(of: clip, matching: find.byType(RichText)));
    final int at = drawn.text.toPlainText().indexOf('^-----^');
    final double markerRight = drawn
        .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + '^-----^'.length))
        .first
        .toRect()
        .shift(drawn.localToGlobal(Offset.zero))
        .right;
    expect(cut.right - markerRight, moreOrLessEquals(16, epsilon: .01), reason: 'opens as JjDiagram: 16 px free');
  });

  testWidgets('a mono tooltip with a short diagram and long words is 300 wide', (tester) async {
    await hoverToast(tester, _fetchFailed('', hint: '\nHint: a hint of jj that is longer than 300 px, so it wraps'));
    expect(tester.getSize(bubble).width, moreOrLessEquals(300, epsilon: 1));
    expectMarkerUnderNope(tester);
  });

  testWidgets('a mono tooltip with two diagrams is as wide as the wider one', (tester) async {
    const before = 'author(substring:"lena") & description(x) & ';
    await hoverToast(
      tester,
      'Fetch failed: Failed to parse revset: In alias `bad`\nCaused by:\n1:  --> 1:5\n  |\n1 | x | bad\n  |     ^-^\n'
      '  |\n  = In alias `bad`\n2:  --> 1:${before.length + 1}\n  |\n1 | ${before}nope(x) & all()\n'
      '  | ${' ' * before.length}^-----^\n  |\n  = Function `nope` is unknown',
    );
    final Finder wider = find.descendant(
      of: bubble,
      matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('^-----^')),
    );
    expect(tester.getSize(bubble).width, moreOrLessEquals(tester.getSize(wider).width + 18, epsilon: 1));
    expectMarkerUnderNope(tester);
  });

  testWidgets('a tooltip without mono stays at most 300 wide', (tester) async {
    await hoverToast(tester, 'A sentence that is longer than 300 px, so it wraps. ' * 4, mono: false);
    expect(tester.getSize(bubble).width, lessThanOrEqualTo(300));
  });

  testWidgets('a mono tooltip without a diagram stays at most 300 wide', (tester) async {
    await hoverToast(tester, 'a@origin is a remote bookmark whose name is longer than the bubble is wide\nb@origin');
    expect(tester.getSize(bubble).width, lessThanOrEqualTo(300));
  });
}

/// jj's error for a revset with `nope(x)` after [before], as a failed fetch's toast shows it in its tooltip.
String _fetchFailed(String before, {String hint = ''}) =>
    'Fetch failed: Failed to parse revset: Syntax error\nCaused by:  --> 1:${before.length + 1}\n  |\n'
    '1 | ${before}nope(x) & all()\n  | ${' ' * before.length}^-----^\n  |\n  = Function `nope` is unknown$hint';
