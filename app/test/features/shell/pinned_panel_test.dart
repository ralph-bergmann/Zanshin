// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/graph_insets.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_panel_motion.dart';
import 'package:zanshin/src/features/shell/shell_scope.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

void main() {
  setUpIconRegistry();

  testWidgets('the panel enters over 200 ms: a fade and a slide from −8 px on the glide curve', (tester) async {
    final _Rig rig = await _pump(tester);
    rig.controller.activate('bookmarks');
    await tester.pump();
    expect(_opacity(tester), 0);
    expect(_dx(tester), -8);
    await _ms(tester, 100);
    final double half = ZsMotion.full.easeGlide.transform(.5);
    expect(_opacity(tester), closeTo(half, 1e-6));
    expect(_dx(tester), closeTo(-8 * (1 - half), 1e-6));
    await _ms(tester, 100);
    expect(_opacity(tester), 1);
    expect(_dx(tester), 0);
    expect(_panel(tester), const Rect.fromLTWH(76, 68, 300, 900 - 68 - 12));
    final Finder panelTitle = find.descendant(of: find.byType(PinnedPanel), matching: find.text('Bookmarks'));
    expect(panelTitle, findsOneWidget);
    final TextStyle? title = tester.widget<Text>(panelTitle).style;
    expect(title?.fontSize, ZsType.panelTitle.fontSize);
  });

  testWidgets('under reduce motion the panel only fades, on the same timing', (tester) async {
    final _Rig rig = await _pump(tester, appearance: const ZsAppearance(reduceMotion: true));
    rig.controller.activate('bookmarks');
    await tester.pump();
    expect(_dx(tester), 0);
    await _ms(tester, 100);
    expect(_opacity(tester), closeTo(ZsMotion.full.easeGlide.transform(.5), 1e-6));
    expect(_dx(tester), 0);
    await tester.pumpAndSettle();
  });

  testWidgets('its close button unpins; it leaves over 180 ms drifting −8 px; switching the pin replays the entrance', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('panel-close'));
    await tester.pump();
    expect(rig.controller.pinnedId, isNull);
    await _ms(tester, 90);
    final double left = ZsMotion.full.easeExit.flipped.transform(.5);
    expect(_opacity(tester), closeTo(left, 1e-6));
    expect(_dx(tester), closeTo(-8 * (1 - left), 1e-6));
    await _ms(tester, 90);
    await tester.pump();
    expect(find.byType(PinnedPanel), findsNothing);

    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    rig.controller.activate('undo');
    await tester.pump();
    expect(_opacity(tester), 0, reason: 'a new panel replaces the old one and enters again');
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(PinnedPanel), matching: find.text('Undo Timeline')), findsOneWidget);
  });

  testWidgets(
    'the edge: the width follows the drag live with the left inset, stops where 320 of graph remain, is stored once on '
    'release',
    (tester) async {
      final _Rig rig = await _pump(tester);
      rig.controller.activate('bookmarks');
      await tester.pumpAndSettle();
      expect(tester.getRect(_edge), const Rect.fromLTRB(76 + 300 - 3, 68 + 16, 76 + 300 + 7, 900 - 12 - 16));
      final GraphInsets insetsAtRest = rig.insets.last;
      expect(insetsAtRest.left, 76 + 300 + 12);
      final MouseTracker mouseTracker = RendererBinding.instance.mouseTracker;
      final TestGesture drag = await tester.startGesture(tester.getCenter(_edge), kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(25, 0));
      await tester.pump();
      final Rect panelAfterDrag = _panel(tester);
      expect(panelAfterDrag.width, 325);
      final GraphInsets insetsAfterDrag = rig.insets.last;
      expect(insetsAfterDrag.left, 76 + 325 + 12, reason: 'the inset follows in the same frame');
      final MouseCursor? cursorWhileResizing = mouseTracker.debugDeviceActiveCursor(1);
      expect(cursorWhileResizing, SystemMouseCursors.resizeColumn);
      // Past the limit, still inside the window.
      await drag.moveBy(const Offset(800, 0));
      await tester.pump();
      // No maximum (Story 10.38): the limit keeps 320 of graph.
      final GraphInsets insetsPastLimit = rig.insets.last;
      final double limit = 1440 - 88 - insetsPastLimit.right - 320;
      final Rect panelPastLimit = _panel(tester);
      expect(panelPastLimit.width, limit);
      final MouseCursor? cursorAtLimit = mouseTracker.debugDeviceActiveCursor(1);
      expect(cursorAtLimit, SystemMouseCursors.resizeLeft);
      expect(rig.commits, isEmpty, reason: 'nothing is stored during the drag');
      await drag.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(rig.commits, <double>[limit]);
      expect(rig.controller.panelWidth, limit);
    },
  );

  testWidgets('with the inspector open the drag stops where 320 px of graph remain beside the inspector at 380', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1250, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final TestGesture drag = await tester.startGesture(tester.getCenter(_edge), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(300, 0));
    await tester.pump();
    expect(_panel(tester).width, 1250 - 88 - 404 - 320);
    expect(_inspectorWidth(tester), 380);
    final GraphInsets insets = rig.insets.last;
    expect(1250 - insets.left - insets.right, 320);
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('a widening window gives the width back in the same proportion, up to the remembered widths', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1192, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    await _expectWidths(tester, rig, window: 1052, panel: 240, inspector: 380);
    await _expectWidths(tester, rig, window: 1122, panel: 270, inspector: 420);
    await _expectWidths(tester, rig, window: 1192, panel: 300, inspector: 460);
    await _expectWidths(tester, rig, window: 1300, panel: 300, inspector: 460);
    expect(_graphWidth(rig, 1300), 1300 - 88 - 300 - 460 - 24, reason: 'the graph takes the rest');
  });

  testWidgets('a window resized in 1 pt steps ends at 270 / 420 at 1122, narrowing from 1192 and widening from 1052', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1192, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    for (var width = 1191; width >= 1122; width--) {
      useShellWindow(tester, Size(width.toDouble(), 900));
      await tester.pump();
    }
    expect(_panel(tester).width, closeTo(270, 1e-6), reason: 'narrowing');
    expect(_inspectorWidth(tester), closeTo(420, 1e-6), reason: 'narrowing');
    await _expectWidths(tester, rig, window: 1052, panel: 240, inspector: 380);
    for (var width = 1053; width <= 1122; width++) {
      useShellWindow(tester, Size(width.toDouble(), 900));
      await tester.pump();
    }
    expect(_panel(tester).width, closeTo(270, 1e-6), reason: 'widening');
    expect(_inspectorWidth(tester), closeTo(420, 1e-6), reason: 'widening');
  });

  testWidgets('at 1121 → on the panel edge remembers and commits 280', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1121, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final Element inner = tester.element(find.descendant(of: _edge, matching: find.byType(MouseRegion)).last);
    Focus.of(inner).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(rig.controller.panelWidth, 280);
    expect(rig.commits, <double>[280]);
  });

  testWidgets('at 1121 ← on the inspector edge remembers and commits 429', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1121, 900), inspector: true);
    final inspectorCommits = <double>[];
    rig.controller
      ..onInspectorWidthCommitted = inspectorCommits.add
      ..activate('bookmarks');
    await tester.pumpAndSettle();
    final Element inner = tester.element(
      find.descendant(of: _inspectorEdge, matching: find.byType(MouseRegion)).last,
    );
    Focus.of(inner).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(rig.controller.inspectorWidth, 429);
    expect(inspectorCommits, <double>[429]);
  });

  testWidgets(
    'dragging the inspector edge wider takes the room from the panel, which grows back as the inspector narrows',
    (tester) async {
      final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
      rig.controller.activate('bookmarks');
      await tester.pumpAndSettle();
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(_inspectorEdge),
        kind: PointerDeviceKind.mouse,
      );
      for (final (double inspector, double panel) in const <(double, double)>[(430, 260), (440, 250), (450, 240)]) {
        await drag.moveBy(const Offset(-10, 0));
        await tester.pump();
        expect(_inspectorWidth(tester), inspector, reason: 'it grows frame by frame');
        expect(_panel(tester).width, panel);
      }
      await drag.moveBy(const Offset(-200, 0));
      await tester.pump();
      expect(_inspectorWidth(tester), 450, reason: 'past the limit');
      expect(_panel(tester).width, 240);
      expect(_graphWidth(rig, 1122), 320);
      expect(rig.controller.inspectorWidth, 450);
      expect(rig.controller.panelWidth, 300, reason: 'the panel keeps its remembered width');

      await drag.moveBy(const Offset(250, 0));
      await tester.pump();
      expect(_inspectorWidth(tester), 400);
      expect(_panel(tester).width, 290);
      await drag.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(_inspectorWidth(tester), 380);
      expect(_panel(tester).width, 300);
      expect(_graphWidth(rig, 1122), 330, reason: 'the graph takes the other 10');
      await drag.up();
      await tester.pump(const Duration(milliseconds: 500));
    },
  );

  testWidgets('dragging the panel edge wider takes the room from the inspector, which comes back with the panel', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    TestGesture drag = await tester.startGesture(tester.getCenter(_edge), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(_panel(tester).width, 290);
    expect(_inspectorWidth(tester), 400);
    await drag.moveBy(const Offset(200, 0));
    await tester.pump();
    expect(_panel(tester).width, 310, reason: 'past the limit');
    expect(_inspectorWidth(tester), 380);
    expect(_graphWidth(rig, 1122), 320);
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(rig.commits, <double>[310]);
    expect(rig.controller.inspectorWidth, 460, reason: 'the inspector keeps its remembered width');

    drag = await tester.startGesture(tester.getCenter(_edge), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(_panel(tester).width, 270);
    expect(_inspectorWidth(tester), 420);
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('a drag on the squeezed panel edge that ends where it started commits the width it remembers', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 270);
    final TestGesture drag = await tester.startGesture(tester.getCenter(_edge), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(20, 0));
    await tester.pump();
    await drag.moveBy(const Offset(-20, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_panel(tester).width, 270);
    expect(rig.controller.panelWidth, 270);
    expect(rig.commits, <double>[270], reason: 'the saved width is the one in memory');
  });

  testWidgets('with room a drag takes from the graph first, then from the other side', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1300, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(_graphWidth(rig, 1300), 428);
    final TestGesture drag = await tester.startGesture(
      tester.getCenter(_inspectorEdge),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(-108, 0));
    await tester.pump();
    expect(_inspectorWidth(tester), 568);
    expect(_panel(tester).width, 300);
    expect(_graphWidth(rig, 1300), 320);
    await drag.moveBy(const Offset(-200, 0));
    await tester.pump();
    expect(_inspectorWidth(tester), 628, reason: 'past the limit');
    expect(_panel(tester).width, 240);
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('a window resize after a drag starts from the widths on screen', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final TestGesture drag = await tester.startGesture(
      tester.getCenter(_inspectorEdge),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(-200, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_inspectorWidth(tester), 450);
    expect(_panel(tester).width, 240);
    await _expectWidths(tester, rig, window: 1117, panel: 240, inspector: 445);
    await _expectWidths(tester, rig, window: 1182, panel: 300, inspector: 450);
    await _expectWidths(tester, rig, window: 1117, panel: 270, inspector: 415);
  });

  testWidgets('a closing inspector keeps its width in every frame of its exit', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(_inspectorWidth(tester), 420);
    await tester.pumpWidget(rig.shell());
    final Finder inspector = find.byKey(const Key('inspector'));
    var frames = 0;
    while (inspector.evaluate().isNotEmpty) {
      expect(_inspectorWidth(tester), 420, reason: 'frame $frames');
      frames++;
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(frames, greaterThan(1));
    expect(_panel(tester).width, 300);
  });

  testWidgets('an unpinning panel beside the inspector keeps its width in every frame of its exit', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 270);
    await tester.tap(find.bySemanticsIdentifier('panel-close'));
    await tester.pump();
    expect(rig.controller.pinnedId, isNull);
    var frames = 0;
    while (find.byType(PinnedPanel).evaluate().isNotEmpty) {
      expect(_panel(tester).width, 270, reason: 'frame $frames');
      frames++;
      // A rebuild in every frame: each layout of the exit must keep the width, not only the first.
      await tester.pumpWidget(rig.shell(inspector: true), duration: const Duration(milliseconds: 16));
    }
    expect(frames, greaterThan(1));
    expect(_inspectorWidth(tester), 460);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(
      _panel(tester).width,
      270,
      reason: 'pinned again, it starts from the remembered 300 / 460 and shares the room, not from the exit width',
    );
    expect(_inspectorWidth(tester), 420);
  });

  testWidgets('a panel squeezed by a narrow window and an unpinned flyout keep their widths in their exits', (
    tester,
  ) async {
    Future<void> expectExit(
      _Rig rig, {
      required String identifier,
      required double width,
      required bool inspector,
    }) async {
      var frames = 0;
      while (find.byType(PinnedPanel).evaluate().isNotEmpty) {
        expect(_panel(tester, identifier: identifier).width, width, reason: '$identifier, frame $frames');
        frames++;
        await tester.pumpWidget(rig.shell(inspector: inspector), duration: const Duration(milliseconds: 16));
      }
      expect(frames, greaterThan(1));
    }

    final _Rig narrow = await _pump(tester, window: const Size(700, 900));
    narrow.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 700 - 88 - 12 - 320);
    await tester.tap(find.bySemanticsIdentifier('panel-close'));
    await tester.pump();
    await expectExit(narrow, identifier: 'panel', width: 700 - 88 - 12 - 320, inspector: false);

    final _Rig flyout = await _pump(tester, window: const Size(1000, 900), inspector: true);
    flyout.controller
      ..panelWidth = 900
      ..activate('undo');
    await tester.pumpAndSettle();
    expect(_panel(tester, identifier: 'flyout').width, 1000 - 88 - 12 - 320);
    flyout.controller.activate('undo');
    await tester.pump();
    expect(flyout.controller.pinnedId, isNull);
    await expectExit(flyout, identifier: 'flyout', width: 1000 - 88 - 12 - 320, inspector: true);
  });

  testWidgets('a new window starts from the remembered widths and shares the room in proportion', (tester) async {
    useShellWindow(tester, const Size(1122, 900));
    final rig = _Rig();
    addTearDown(rig.controller.dispose);
    rig.controller.activate('bookmarks');
    await tester.pumpWidget(rig.shell(inspector: true));
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 270);
    expect(_inspectorWidth(tester), 420);
  });

  testWidgets('closing and reopening the inspector twice at 1122 gives 270 / 420 each time', (tester) async {
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    for (var round = 1; round <= 2; round++) {
      await tester.pumpWidget(rig.shell());
      await tester.pumpAndSettle();
      await tester.pumpWidget(rig.shell(inspector: true));
      await tester.pumpAndSettle();
      expect(_panel(tester).width, 270, reason: 'round $round');
      expect(_inspectorWidth(tester), 420, reason: 'round $round');
    }
  });

  for (final reduceMotion in <bool>[false, true]) {
    testWidgets('after a panel drag a double-click on the inspector edge widens it to 450 with the panel at 240 and '
        'remembers 460 (reduce motion: $reduceMotion)', (tester) async {
      final _Rig rig = await _pump(
        tester,
        window: const Size(1122, 900),
        inspector: true,
        appearance: ZsAppearance(reduceMotion: reduceMotion),
      );
      rig.controller.activate('bookmarks');
      await tester.pumpAndSettle();
      final TestGesture drag = await tester.startGesture(tester.getCenter(_edge), kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(200, 0));
      await tester.pump();
      await drag.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(_panel(tester).width, 310);
      expect(_inspectorWidth(tester), 380);

      await tester.tap(_inspectorEdge);
      await _ms(tester, 50);
      await tester.tap(_inspectorEdge);
      await tester.pumpAndSettle();
      expect(_inspectorWidth(tester), 450);
      expect(_panel(tester).width, 240);
      expect(rig.controller.inspectorWidth, 460);
      expect(rig.controller.panelWidth, 310);
    });
  }

  testWidgets('under reduce motion a double-click on the squeezed panel edge shows the panel at 300 and the '
      'inspector at 390', (tester) async {
    final _Rig rig = await _pump(
      tester,
      window: const Size(1122, 900),
      inspector: true,
      appearance: const ZsAppearance(reduceMotion: true),
    );
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final TestGesture drag = await tester.startGesture(
      tester.getCenter(_inspectorEdge),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(-200, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_panel(tester).width, 240);
    expect(rig.controller.panelWidth, 300);

    await tester.tap(_edge);
    await _ms(tester, 50);
    await tester.tap(_edge);
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 300);
    expect(_inspectorWidth(tester), 390);
  });

  testWidgets('End on the inspector edge and VoiceOver reach the limit beside the panel at 240; a panel reset gives '
      'way', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final _Rig rig = await _pump(tester, window: const Size(1122, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final Element inner = tester.element(
      find.descendant(of: _inspectorEdge, matching: find.byType(MouseRegion)).last,
    );
    Focus.of(inner).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(_inspectorWidth(tester), 450);
    expect(_panel(tester).width, 240);
    expect(tester.widget<ZsResizeEdge>(_inspectorEdge).max, 450);
    expect(tester.getSemantics(find.bySemanticsIdentifier('inspector-edge')).increasedValue, '450 points');

    await tester.tap(_edge);
    await _ms(tester, 50);
    await tester.tap(_edge);
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 300);
    expect(_inspectorWidth(tester), 390);
    handle.dispose();
  });

  testWidgets('a double-click resets to 300 over 200 ms; VoiceOver reads the edge as Panel width in points', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final _Rig rig = await _pump(tester);
    rig.controller
      ..panelWidth = 400
      ..activate('bookmarks');
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('panel-edge')),
      isSemantics(label: 'Panel width', value: '400 points', isSlider: true),
    );
    await tester.tap(_edge);
    await _ms(tester, 50);
    await tester.tap(_edge);
    await tester.pump();
    await _ms(tester, 100);
    final Rect panelMidReset = _panel(tester);
    expect(panelMidReset.width, allOf(greaterThan(300), lessThan(400)));
    await _ms(tester, 120);
    final Rect panelAfterReset = _panel(tester);
    expect(panelAfterReset.width, 300);
    expect(rig.commits, <double>[300]);
    await tester.pump(const Duration(milliseconds: 500));
    handle.dispose();
  });

  testWidgets('the collapse rule in the window: 1192 · 1122 · 1052, collapsed at 1051 keeping the pin, back at 1112', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1192, 900), inspector: true);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    await _expectWidths(tester, rig, window: 1192, panel: 300, inspector: 460);
    await _expectWidths(tester, rig, window: 1122, panel: 270, inspector: 420);
    await _expectWidths(tester, rig, window: 1052, panel: 240, inspector: 380);
    final Finder pinnedPanel = find.byType(PinnedPanel);
    useShellWindow(tester, const Size(1051, 900));
    await tester.pumpAndSettle();
    expect(pinnedPanel, findsNothing);
    expect(_edge, findsNothing);
    expect(rig.insets.last.left, 76);
    expect(rig.controller.pinnedId, 'bookmarks');
    expect(tester.widget<ZsIconButton>(_button('bookmarks')).active, isTrue);
    useShellWindow(tester, const Size(1111, 900));
    await tester.pumpAndSettle();
    expect(pinnedPanel, findsNothing);
    useShellWindow(tester, const Size(1112, 900));
    await tester.pumpAndSettle();
    expect(_panel(tester).width, 300);
    expect(_inspectorWidth(tester), 380);
    expect(rig.controller.panelWidth, 300, reason: 'a narrow window never changes the stored width');
    expect(rig.controller.inspectorWidth, 460);
    expect(rig.commits, isEmpty);
  });

  testWidgets(
    'at 1000 px a click on an unpinned item shows the flyout; Esc and a click outside close it, the pin stays',
    (tester) async {
      final _Rig rig = await _pump(tester, window: const Size(1000, 900), inspector: true);
      final ShellController controller = rig.controller..activate('undo');
      final Finder pinnedPanel = find.byType(PinnedPanel);
      final Finder bookmarksButton = _button('bookmarks');
      await tester.pumpAndSettle();
      expect(controller.flyoutOpen, isTrue, reason: 'a pin without room shows as the flyout');
      controller.closeFlyout();
      await tester.pumpAndSettle();
      expect(pinnedPanel, findsNothing);
      final GraphInsets before = rig.insets.last;

      await tester.tap(bookmarksButton);
      await tester.pumpAndSettle();
      expect(controller.pinnedId, 'bookmarks');
      expect(_panel(tester, identifier: 'flyout'), const Rect.fromLTWH(76, 68, 300, 900 - 80));
      expect(rig.insets.last, before, reason: 'the flyout changes no inset');
      expect(_edge, findsNothing);
      expect(
        find.ancestor(
          of: find.byWidgetPredicate((widget) => widget is PinnedPanel && widget.identifier == 'flyout'),
          matching: find.byType(BackdropGroup),
        ),
        findsNWidgets(2),
        reason: 'a backdrop group of its own inside the window group',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(pinnedPanel, findsNothing);
      expect(controller.pinnedId, 'bookmarks');

      await tester.tap(bookmarksButton);
      await tester.pumpAndSettle();
      expect(pinnedPanel, findsOneWidget);
      await tester.tapAt(const Offset(600, 500));
      await tester.pumpAndSettle();
      expect(pinnedPanel, findsNothing);
      expect(controller.pinnedId, 'bookmarks');

      await tester.tap(bookmarksButton);
      await tester.pumpAndSettle();
      await tester.tap(bookmarksButton);
      await tester.pumpAndSettle();
      expect(pinnedPanel, findsNothing);
      expect(controller.pinnedId, isNull, reason: 'a click on its button while it shows closes it and unpins');
    },
  );

  testWidgets('the flyout takes the remembered width, at least 240, at most what leaves 320 of the window', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, window: const Size(1000, 900), inspector: true);
    for (final (double remembered, double shown) in const <(double, double)>[
      (900, 1000 - 88 - 12 - 320),
      (500, 500),
      (100, 240),
    ]) {
      rig.controller
        ..panelWidth = remembered
        ..activate('undo');
      await tester.pumpAndSettle();
      expect(rig.controller.flyoutOpen, isTrue);
      expect(_panel(tester, identifier: 'flyout').width, shown, reason: 'remembered $remembered');
      rig.controller.unpin();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    "Tab reaches the panel's own controls, then its edge; also after the pin switched to another item and after "
    'it was unpinned and pinned',
    (tester) async {
      ShellRailItem item(String id) => ShellRailItem(
        id: id,
        label: id,
        icon: ZI.undo,
        preview: const SizedBox.shrink(),
        panel: Column(
          children: <Widget>[
            for (var i = 0; i < 2; i++) ZsButton(label: '$id $i', identifier: '$id-$i', onPressed: () {}),
          ],
        ),
      );
      final _Rig rig = await _pump(tester, railItems: <ShellRailItem>[item('one'), item('two')]);
      for (final id in <String>['one', 'two', 'one']) {
        rig.controller.activate(id);
        await tester.pumpAndSettle();
        await expectTabWalk(tester, 'panel-close', <String>['$id-0', '$id-1', 'panel-edge']);
      }
      rig.controller.unpin();
      await tester.pumpAndSettle();
      rig.controller.activate('two');
      await tester.pumpAndSettle();
      await expectTabWalk(tester, 'panel-close', <String>['two-0', 'two-1', 'panel-edge']);
    },
  );

  testWidgets("a scrolling item's panel is its own scroll view: it gets the panel's controller as the primary one", (
    tester,
  ) async {
    useShellWindow(tester);
    const item = ShellRailItem(
      id: 'list',
      label: 'List',
      icon: ZI.undo,
      preview: SizedBox.shrink(),
      panel: _PrimaryList(),
      scrolls: true,
    );
    await tester.pumpWidget(
      shellHost(
        SizedBox(
          width: 300,
          height: 400,
          child: PinnedPanel(item: item, onClose: () {}),
        ),
      ),
    );
    expect(find.byType(SingleChildScrollView), findsNothing);
    final ScrollController controller = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).controller!;
    expect(controller.hasClients, isTrue, reason: "the item's list attached to the panel's controller");
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump();
    expect(controller.offset, greaterThan(0));
  });

  testWidgets('Esc with nothing open is not handled', (tester) async {
    await _pump(tester);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.escape), isFalse);
  });
}

Future<void> _ms(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

Finder _button(String id) =>
    find.byWidgetPredicate((widget) => widget is ZsIconButton && widget.identifier == 'rail-$id');

Finder get _edge => find.byWidgetPredicate((widget) => widget is ZsResizeEdge && widget.identifier == 'panel-edge');

Finder get _inspectorEdge =>
    find.byWidgetPredicate((widget) => widget is ZsResizeEdge && widget.identifier == 'inspector-edge');

double _inspectorWidth(WidgetTester tester) => tester.getSize(find.byKey(const Key('inspector'))).width;

/// The graph's visible width in a [window] wide window, by the insets it read last.
double _graphWidth(_Rig rig, double window) => window - rig.insets.last.left - rig.insets.last.right;

/// Resizes the window to [window] and checks the panel's and the inspector's widths on screen.
Future<void> _expectWidths(
  WidgetTester tester,
  _Rig rig, {
  required double window,
  required double panel,
  required double inspector,
}) async {
  useShellWindow(tester, Size(window, 900));
  await tester.pumpAndSettle();
  expect(_panel(tester).width, panel, reason: '$window');
  expect(_inspectorWidth(tester), inspector, reason: '$window');
  expect(_graphWidth(rig, window), greaterThanOrEqualTo(320), reason: '$window');
}

Finder get _motion =>
    find.byWidgetPredicate((widget) => widget is ShellPanelMotion && widget.drift == ShellPanelMotion.panelDrift);

double _opacity(WidgetTester tester) =>
    tester.widget<ZsFade>(find.descendant(of: _motion, matching: find.byType(ZsFade)).first).opacity;

double _dx(WidgetTester tester) => tester
    .widget<Transform>(find.descendant(of: _motion, matching: find.byType(Transform)).first)
    .transform
    .getTranslation()
    .x;

/// The shell's test rig: the [railItems], a graph slot that records the insets it reads, an inspector slot on
/// request, the committed panel widths in [commits].
class _Rig {
  _Rig({this.railItems = demoRailItems}) {
    controller = ShellController(onPanelWidthCommitted: commits.add);
  }

  final List<ShellRailItem> railItems;
  late final ShellController controller;
  final commits = <double>[];
  final insets = <GraphInsets>[];

  Widget shell({bool inspector = false, ZsAppearance appearance = const ZsAppearance()}) => shellHost(
    FloatingShell(
      controller: controller,
      railItems: railItems,
      graph: Builder(
        builder: (context) {
          insets.add(ShellScope.insetsOf(context));
          return const SizedBox.expand();
        },
      ),
      inspector: inspector ? const SizedBox.expand(key: Key('inspector')) : null,
    ),
    appearance: appearance,
  );
}

/// The panel island's rect.
Rect _panel(WidgetTester tester, {String identifier = 'panel'}) => tester.getRect(
  find.descendant(
    of: find.byWidgetPredicate((widget) => widget is PinnedPanel && widget.identifier == identifier),
    matching: find.byType(ZsIsland),
  ),
);

Future<_Rig> _pump(
  WidgetTester tester, {
  Size window = shellWindow,
  bool inspector = false,
  ZsAppearance appearance = const ZsAppearance(),
  List<ShellRailItem> railItems = demoRailItems,
}) async {
  useShellWindow(tester, window);
  final rig = _Rig(railItems: railItems);
  addTearDown(rig.controller.dispose);
  await tester.pumpWidget(rig.shell(inspector: inspector, appearance: appearance));
  return rig;
}

class _PrimaryList extends StatelessWidget {
  const _PrimaryList();

  @override
  Widget build(BuildContext context) => ListView.builder(
    primary: true,
    itemCount: 100,
    itemExtent: 30,
    itemBuilder: (context, i) => Text('row $i'),
  );
}
