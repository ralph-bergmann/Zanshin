**Title:** EditableText lays out on every rebuild at the default text size, because SystemTextScaler's == is not symmetric

### Steps to reproduce

1. Save the code sample below as `test/text_scaler_layout_test.dart` in any Flutter project.
2. Run `flutter test`.

### Expected results

All five tests pass. A rebuild of an `EditableText` that changes nothing asks for no layout.

### Actual results

Every rebuild of an `EditableText` marks its `RenderEditable` for layout when the text size is the system's default (text
scale factor 1). The three tests with the system's text scaler fail. The same two widget tests pass with
`TextScaler.linear(1)`, which is the same size.

The cause:

- [`SystemTextScaler.==`](https://github.com/flutter/flutter/blob/5a1b24f9ad935817a3b474dfe3cde9ba2159ea7e/packages/flutter/lib/src/widgets/media_query.dart#L2614-L2627)
  says that a system scaler with factor 1 equals `TextScaler.noScaling`.
  [`_LinearTextScaler.==`](https://github.com/flutter/flutter/blob/5a1b24f9ad935817a3b474dfe3cde9ba2159ea7e/packages/flutter/lib/src/painting/text_scaler.dart#L103-L108)
  says that `TextScaler.noScaling` does not equal the system scaler.
- The [constructor of `RenderEditable`](https://github.com/flutter/flutter/blob/5a1b24f9ad935817a3b474dfe3cde9ba2159ea7e/packages/flutter/lib/src/rendering/editable.dart#L355-L357)
  therefore stores `TextScaler.linear(1.0)` in place of the system scaler.
- On each rebuild, the [`RenderEditable.textScaler` setter](https://github.com/flutter/flutter/blob/5a1b24f9ad935817a3b474dfe3cde9ba2159ea7e/packages/flutter/lib/src/rendering/editable.dart#L1034-L1040)
  asks `linear == system`, gets `false` and calls `markNeedsLayout()`. The
  [setter of `TextPainter`](https://github.com/flutter/flutter/blob/5a1b24f9ad935817a3b474dfe3cde9ba2159ea7e/packages/flutter/lib/src/painting/text_painter.dart#L947-L955)
  asks `system == linear`, gets `true` and keeps the linear scaler, so the next rebuild does the same again.

I tried one change on a copy of the framework: without the `TextScaler.noScaling` case in `SystemTextScaler.==`, all five
tests pass. I did not run Flutter's own tests with it.

I noticed this on macOS, where it is visible. A multi-line text field in a `SingleChildScrollView` rebuilds when a trackpad
bounce moves it out from under the resting mouse pointer. The layout then drops the overscroll, and the text jumps. The
third test shows it. These are the overscrolled pixels per 16 ms frame:

```text
system scaler:        47 0 0 29 0 0 5 9 10 11 11 10 9 9 8 7 …
TextScaler.linear(1): 47 47 96 122 133 134 129 121 112 101 91 81 72 63 55 48 …
```

Related issues:

- #145078 is about `SingleChildScrollView` dropping the overscroll on any layout. #191307 would fix the jump, but the
  layout on every rebuild would stay.
- #170649 has the same symptom, but its sample has another cause as well: a `TextField` with an `InputDecoration` also
  lays out on hover with `TextScaler.noScaling`, because its `InputDecorator` asks for it.

Workaround: put a `MediaQuery` with `TextScaler.linear(MediaQuery.textScalerOf(context).scale(1))` above the text field.
That is only right where the system scales text linearly, as on macOS.

### Code sample

<details open><summary>test/text_scaler_layout_test.dart</summary>

```dart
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
```

</details>

### Screenshots or Video

_No response_

### Logs

<details><summary>flutter test (shortened)</summary>

```console
00:00 +0: SystemTextScaler == TextScaler.noScaling is symmetric
Expected: <true>
  Actual: <false>
00:00 +0 -1: SystemTextScaler == TextScaler.noScaling is symmetric [E]
00:00 +0 -1: a rebuild that changes nothing asks for no layout, with the system's text scaler
Expected: false
  Actual: <true>
00:00 +0 -2: a rebuild that changes nothing asks for no layout, with the system's text scaler [E]
00:00 +0 -2: a bounce under the resting mouse pointer is smooth, with the system's text scaler
Expected: a value less than <11.787690809158676>
  Actual: <47.1507632366347>
00:00 +0 -3: a bounce under the resting mouse pointer is smooth, with the system's text scaler [E]
00:00 +0 -3: a rebuild that changes nothing asks for no layout, with TextScaler.linear(1)
00:00 +1 -3: a bounce under the resting mouse pointer is smooth, with TextScaler.linear(1)
00:00 +2 -3: Some tests failed.
```

</details>

### Flutter Doctor output

<details><summary>Doctor output</summary>

```console
[✓] Flutter (Channel master, 3.52.0-0.1.pre, on macOS 27.3 26C62 darwin-arm64, locale de-DE)
    • Flutter version 3.52.0-0.1.pre on channel master at /Users/.../flutter
    • Upstream repository https://github.com/flutter/flutter.git
    • Framework revision 5a1b24f9ad (2 weeks ago), 2026-12-01 11:43:25 +0000
    • Engine revision 92dd8d7b91
    • Dart version 3.15.0 (build 3.15.0-197.0.dev)
    • DevTools version 2.63.0-dev.0
    • Feature flags: enable-web, enable-linux-desktop, enable-macos-desktop, enable-windows-desktop, enable-android, enable-ios, cli-animations, enable-native-assets, enable-record-use, enable-swift-package-manager, omit-legacy-version-file, enable-windowing, enable-lldb-debugging, enable-uiscene-migration, enable-riscv64, enable-macos-arm64-only, enable-hcpp

[!] Xcode - develop for iOS and macOS (Xcode 27.3)
    • Xcode at /Applications/Xcode.app/Contents/Developer
    • Build 27C47
    ✗ Unable to get list of installed Simulator runtimes.
    • CocoaPods version 1.17.0
```

</details>

I ran this on master only. The comparisons quoted above are the same in the source of stable 3.50.3 and of master at
acc98cc1ec8 (2026-12-15).
