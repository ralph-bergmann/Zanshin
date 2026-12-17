import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SystemTextScaler == TextScaler.noScaling is symmetric', (
    tester,
  ) async {
    await tester.pumpWidget(const App());
    final TextScaler system = MediaQuery.textScalerOf(
      tester.element(find.byType(Field)),
    );

    expect(TextScaler.noScaling == system, system == TextScaler.noScaling);
  });

  // The system's text scaler is what every app has. The linear one is the same size and shows the difference.
  for (final (String name, TextScaler? scaler) in [
    ("the system's text scaler", null),
    ('TextScaler.linear(1)', const TextScaler.linear(1)),
  ]) {
    testWidgets(
      'a rebuild that changes nothing asks for no layout, with $name',
      (tester) async {
        await tester.pumpWidget(App(textScaler: scaler));
        final RenderEditable editable = tester.allRenderObjects
            .whereType<RenderEditable>()
            .single;
        expect(editable.debugNeedsLayout, isFalse);

        tester.element(find.byType(EditableText)).markNeedsBuild();
        await tester.pump(null, EnginePhase.build);

        expect(editable.debugNeedsLayout, isFalse);
      },
    );

    testWidgets(
      'a bounce under the resting mouse pointer is smooth, with $name',
      (tester) async {
        await tester.pumpWidget(App(textScaler: scaler));
        final ScrollPosition position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();

        // The pointer rests near the end of the text, so the bounce moves the text out from under it and back.
        final Offset pointer =
            tester.getBottomLeft(find.byType(SingleChildScrollView)) +
            const Offset(100, -20);
        final TestGesture mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: pointer);
        await tester.pump();

        await tester.trackpadFlingFrom(pointer, const Offset(0, -100), 4000);
        double overscroll() => position.pixels - position.maxScrollExtent;
        final frames = <double>[overscroll()];
        while (tester.binding.hasScheduledFrame && frames.length < 300) {
          await tester.pump(const Duration(milliseconds: 16));
          frames.add(overscroll());
        }

        final String all = frames
            .map((double frame) => frame.round())
            .join(' ');
        debugPrint('Overscroll per frame, with $name: $all');
        final double peak = frames.reduce(math.max);
        expect(peak, greaterThan(40), reason: all);
        for (var i = 1; i < frames.length; i++) {
          expect(
            frames[i - 1] - frames[i],
            lessThan(peak / 4),
            reason: 'jumps back in frame $i: $all',
          );
        }
      },
    );
  }
}

/// A long text field in a scroll view. [textScaler] replaces the system's one.
class App extends StatelessWidget {
  const App({super.key, this.textScaler});

  final TextScaler? textScaler;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: textScaler),
    child: const Directionality(
      textDirection: TextDirection.ltr,
      child: SingleChildScrollView(
        physics: BouncingScrollPhysics(),
        child: Field(),
      ),
    ),
  );
}

/// Rebuilds when the mouse pointer enters or leaves it, as `TextField` does.
class Field extends StatefulWidget {
  const Field({super.key});

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  final controller = TextEditingController(text: 'line\n' * 100);
  final focusNode = FocusNode();

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() {}),
    onExit: (_) => setState(() {}),
    child: EditableText(
      controller: controller,
      focusNode: focusNode,
      maxLines: null,
      style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
      cursorColor: const Color(0xFF000000),
      backgroundCursorColor: const Color(0xFF000000),
    ),
  );
}
