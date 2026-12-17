// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter/rendering.dart' show BoxHitTestEntry, RenderBox;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/diff_side_scrolls.dart';
import 'package:zanshin/src/features/graph/diff_side_text_viewport.dart';

const _textKey = ValueKey<String>('text');
const _slot = Rect.fromLTWH(50, 40, 100, 20);

void main() {
  group('DiffSideTextViewport', () {
    ScrollController scrolledBy60() {
      final controller = ScrollController(initialScrollOffset: 60);
      addTearDown(controller.dispose);
      return controller;
    }

    testWidgets('a point anywhere in the slot hits the text moved by the scroll', (tester) async {
      await tester.pumpWidget(_slotted(controller: scrolledBy60()));
      for (final double x in const [0.5, 50, 95, 99.5]) {
        expect(_textHitAt(tester, _slot.topLeft + Offset(x, 10)), Offset(x + 60, 10), reason: 'slot x $x');
      }
    });

    testWidgets('a point outside the slot hits nothing inside it', (tester) async {
      await tester.pumpWidget(_slotted(controller: scrolledBy60()));
      expect(_textHitAt(tester, _slot.centerLeft - const Offset(5, 0)), isNull, reason: 'left of the slot');
      expect(_textHitAt(tester, _slot.centerRight + const Offset(5, 0)), isNull, reason: 'right of the slot');
    });

    testWidgets('the viewport is the slot\'s size and place; the text shows moved left by the scroll', (tester) async {
      await tester.pumpWidget(_slotted(controller: scrolledBy60()));
      expect(tester.getRect(find.byType(DiffSideTextViewport)), _slot);
      expect(tester.getRect(find.byKey(_textKey)), Rect.fromLTWH(_slot.left - 60, _slot.top, 300, 20));
    });

    testWidgets('it reports the text\'s overflow on its side and drops it when it goes', (tester) async {
      final widths = DiffSideWidths();
      addTearDown(widths.dispose);
      final ScrollController controller = scrolledBy60();
      await tester.pumpWidget(_slotted(controller: controller, widths: widths));
      widths.publish();
      expect((widths.overflow(left: true), widths.overflow(left: false)), (200, 0), reason: 'left');
      await tester.pumpWidget(_slotted(controller: controller, widths: widths, left: false));
      widths.publish();
      expect((widths.overflow(left: true), widths.overflow(left: false)), (0, 200), reason: 'right');
      await tester.pumpWidget(const SizedBox.shrink());
      widths.publish();
      expect((widths.overflow(left: true), widths.overflow(left: false)), (0, 0), reason: 'gone');
    });

    testWidgets('without a controller the text sits at the slot\'s left edge', (tester) async {
      await tester.pumpWidget(_slotted(controller: null));
      expect(tester.getTopLeft(find.byKey(_textKey)), _slot.topLeft);
      expect(_textHitAt(tester, _slot.topLeft + const Offset(95, 10)), const Offset(95, 10));
    });

    testWidgets('a scroll moves the text and repaints it', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(_slotted(controller: scroll, scroll: scroll));
      expect(tester.getTopLeft(find.byKey(_textKey)), _slot.topLeft);
      scroll.jumpTo(30);
      expect(tester.renderObject(find.byType(DiffSideTextViewport)).debugNeedsPaint, isTrue);
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(_textKey)), _slot.topLeft - const Offset(30, 0));
      expect(_textHitAt(tester, _slot.topLeft + const Offset(95, 10)), const Offset(125, 10));
    });

    testWidgets('a scroll past its left end moves the text right of its place; the gap beside it hits no text', (
      tester,
    ) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(_slotted(controller: scroll, scroll: scroll));
      scroll.jumpTo(-30);
      await tester.pump();
      expect(scroll.offset, -30, reason: 'still past the end');
      expect(tester.getTopLeft(find.byKey(_textKey)), _slot.topLeft + const Offset(30, 0));
      expect(_textHitAt(tester, _slot.topLeft + const Offset(95, 10)), const Offset(65, 10));
      expect(_textHitAt(tester, _slot.topLeft + const Offset(29, 10)), isNull, reason: 'in the gap');
    });

    testWidgets('a new controller moves the text from then on', (tester) async {
      final first = ScrollController();
      addTearDown(first.dispose);
      final second = ScrollController();
      addTearDown(second.dispose);
      await tester.pumpWidget(_slotted(controller: first, scroll: first));
      await tester.pumpWidget(_slotted(controller: second, scroll: second));
      second.jumpTo(30);
      expect(tester.renderObject(find.byType(DiffSideTextViewport)).debugNeedsPaint, isTrue);
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(_textKey)), _slot.topLeft - const Offset(30, 0));
      expect(_textHitAt(tester, _slot.topLeft + const Offset(95, 10)), const Offset(125, 10));
    });

    testWidgets('a scroll moves the text\'s semantics', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(_slotted(controller: scroll, scroll: scroll, label: 'text'));
      // The text node's origin in logical pixels: its transform holds the device pixel ratio of the root.
      double originX() =>
          MatrixUtils.transformPoint(
            tester.getSemantics(find.bySemanticsLabel('text')).transform ?? Matrix4.identity(),
            Offset.zero,
          ).dx /
          tester.view.devicePixelRatio;
      expect(originX(), _slot.left);
      scroll.jumpTo(30);
      await tester.pump();
      expect(originX(), _slot.left - 30);
      semantics.dispose();
    });

    testWidgets('its dry layout and dry baseline match its layout', (tester) async {
      const constraints = BoxConstraints(maxWidth: 100, maxHeight: 40);
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 100,
              height: 40,
              child: DiffSideTextViewport(
                controller: null,
                widths: null,
                left: true,
                // Its baseline depends on its width: at the slot's 100, the large run wraps off the first line.
                child: Text.rich(
                  TextSpan(
                    text: 'aaaa ',
                    style: TextStyle(fontSize: 10),
                    children: <TextSpan>[TextSpan(text: 'BBBB', style: TextStyle(fontSize: 30))],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final RenderBox viewport = tester.renderObject(find.byType(DiffSideTextViewport));
      expect(viewport.getDryLayout(BoxConstraints.tight(viewport.size)), viewport.size);
      expect(viewport.getDryLayout(constraints).width, 100);
      // The laid-out text's baseline, measured from the viewport's top.
      final RenderBox text = tester.renderObject(find.byType(RichText));
      final double baseline =
          tester.getTopLeft(find.byType(RichText)).dy -
          tester.getTopLeft(find.byType(DiffSideTextViewport)).dy +
          text.getDryBaseline(text.constraints, TextBaseline.alphabetic)!;
      expect(viewport.getDryBaseline(BoxConstraints.tight(viewport.size), TextBaseline.alphabetic), baseline);
      expect(
        const DiffSideTextViewport(controller: null, widths: null, left: true)
            .createRenderObject(tester.element(find.byType(DiffSideTextViewport)))
            .getDryLayout(const BoxConstraints(minWidth: 10, maxWidth: 100, minHeight: 5, maxHeight: 40)),
        const Size(10, 5),
        reason: 'no child',
      );
    });
  });
}

/// A 100 × 20 slot at [_slot], clipped, holding a 300-wide opaque text scrolled by [controller]; above it a horizontal
/// scroll view on [scroll], if given. The text's semantics carry [label], if given.
Widget _slotted({
  required ScrollController? controller,
  DiffSideWidths? widths,
  bool left = true,
  ScrollController? scroll,
  String? label,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Stack(
    children: <Widget>[
      if (scroll != null)
        Positioned(
          left: 0,
          top: 0,
          width: 200,
          height: 10,
          child: SingleChildScrollView(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            child: const SizedBox(width: 1000, height: 10),
          ),
        ),
      Positioned.fromRect(
        rect: _slot,
        child: ClipRect(
          child: DiffSideTextViewport(
            controller: controller,
            widths: widths,
            left: left,
            child: Listener(
              key: _textKey,
              behavior: HitTestBehavior.opaque,
              child: Semantics(container: label != null, label: label, child: const SizedBox(width: 300, height: 20)),
            ),
          ),
        ),
      ),
    ],
  ),
);

/// Where the text is hit at [at], in its own coordinates; null when it is not hit.
Offset? _textHitAt(WidgetTester tester, Offset at) {
  final RenderBox text = tester.renderObject(find.byKey(_textKey));
  final HitTestResult result = tester.hitTestOnBinding(at);
  for (final BoxHitTestEntry entry in result.path.whereType<BoxHitTestEntry>()) {
    if (identical(entry.target, text)) {
      return entry.localPosition;
    }
  }
  return null;
}
