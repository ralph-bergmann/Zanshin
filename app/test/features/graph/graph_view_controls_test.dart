// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as material;
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_count.dart';
import 'package:zanshin/src/features/graph/graph_gap_legend.dart';
import 'package:zanshin/src/features/graph/graph_gaps.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_controls.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/new_change_button.dart';
import 'package:zanshin/src/features/shell/calm_controller.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

const ZsMotion _m = ZsMotion.full;

void main() {
  setUpIconRegistry();
  tearDown(ZsTooltip.resetWarmWindow);

  group('the count', () {
    testWidgets('filtered: "12 of 340", the number bold, the tooltip "12 of 340 changes shown"', (tester) async {
      await _start(tester, respond: (_) => _layout(12, total: 340));
      expect(_countText(tester), '12 of 340');
      final span =
          tester.widget<Text>(find.descendant(of: find.byType(GraphCount), matching: find.byType(Text))).textSpan!
              as TextSpan;
      final TextSpan number = span.children!.whereType<TextSpan>().firstWhere((s) => s.text == '12');
      expect(number.style?.fontWeight, FontWeight.w600);
      expect(
        find.descendant(
          of: find.byType(GraphViewControls),
          matching: find.byWidgetPredicate((w) => w is ZsTooltip && w.message == '12 of 340 changes shown'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('all shown: "340 changes"', (tester) async {
      await _start(tester, respond: (_) => _layout(340, total: 340));
      expect(_countText(tester), '340 changes');
    });

    testWidgets('total unknown: "12 changes", no tooltip', (tester) async {
      await _start(tester, respond: (_) => _layout(12));
      expect(_countText(tester), '12 changes');
      expect(find.descendant(of: find.byType(GraphCount), matching: find.byType(ZsTooltip)), findsNothing);
    });

    testWidgets('a total below the shown count reads as the shown count: "12 changes"', (tester) async {
      await _start(tester, respond: (_) => _layout(12, total: 5));
      expect(_countText(tester), '12 changes');
      expect(find.byWidgetPredicate((w) => w is ZsTooltip && w.message == '12 of 12 changes shown'), findsOneWidget);
    });

    for (final (int shown, int? total, String text, String? tooltip) in const <(int, int?, String, String?)>[
      (12502, 20000, '12,502 of 20,000', '12,502 of 20,000 changes shown'),
      (1502, 1502, '1,502 changes', '1,502 of 1,502 changes shown'),
      (1502, null, '1,502 changes', null),
      (999, 1000, '999 of 1,000', '999 of 1,000 changes shown'),
      (999, 999, '999 changes', '999 of 999 changes shown'),
    ]) {
      testWidgets('$shown of $total: "$text", the tooltip "$tooltip"', (tester) async {
        await _start(tester, respond: (_) => _layout(shown, total: total));
        expect(_countText(tester), text);
        final Iterable<ZsTooltip> tooltips = tester.widgetList<ZsTooltip>(
          find.descendant(of: find.byType(GraphCount), matching: find.byType(ZsTooltip)),
        );
        expect(tooltips.map((t) => t.message), <String>[?tooltip]);
      });
    }

    testWidgets('one change reads singular', (tester) async {
      await _start(tester, respond: (_) => _layout(1, total: 1));
      expect(_countText(tester), '1 change');
    });

    testWidgets('no layout: nothing', (tester) async {
      useShellWindow(tester);
      final rig = _Rig(tester, await _store());
      rig.source.hold = true;
      rig.model.reload();
      await tester.pumpWidget(rig.host());
      expect(find.descendant(of: find.byType(GraphCount), matching: find.byType(Text)), findsNothing);
    });

    testWidgets('at 1040 px the count and its separator are not built; the button stays; at 1041 they are', (
      tester,
    ) async {
      await _start(tester, window: const Size(1040, 900));
      final Finder count = find.byType(GraphCount);
      final Finder separator = find.descendant(
        of: find.byType(GraphViewControls),
        matching: find.byType(ZsIslandSeparator),
      );
      expect(count, findsNothing);
      expect(separator, findsNothing);
      expect(_optionsButton(), findsOneWidget);
      tester.view.physicalSize = const Size(1041, 900);
      await tester.pump();
      expect(count, findsOneWidget);
      expect(separator, findsOneWidget);
    });
  });

  group('the gap legend (Story 10.19)', () {
    GraphLayout design(GraphRequest request) => recording('design-default free');
    final Finder chip = find.byType(GraphGapLegend);

    testWidgets('the design-default recording: the chip shows its gap count; hidden at 1040 px, shown at 1041', (
      tester,
    ) async {
      final ({int dashed, int ends}) counts = graphGapCounts(recording('design-default free'));
      final int n = counts.dashed + counts.ends;
      expect(n, greaterThan(1));
      await _start(tester, window: const Size(1040, 900), respond: design);
      expect(find.byType(GraphGapLegend), findsNothing);
      tester.view.physicalSize = const Size(1041, 900);
      await tester.pump();
      expect(find.text('$n gaps'), findsOneWidget);
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('graph-gap-legend')),
        matchesSemantics(label: '$n gaps', isButton: true, hasTapAction: true, identifier: 'graph-gap-legend'),
      );
      semantics.dispose();
    });

    testWidgets('its popover hangs 6 under the chip from its left edge and is kept 8 inside the window', (
      tester,
    ) async {
      final _Rig rig = await _start(tester, window: const Size(1041, 900), respond: design);
      Finder popover() => find.ancestor(
        of: find.text('This revset leaves out part of the history'),
        matching: find.byType(ZsMenuMaterial),
      );
      Future<void> hover(TestGesture mouse) async {
        await mouse.moveTo(tester.getCenter(chip));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(_m.durPop);
      }

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 895));
      addTearDown(mouse.removePointer);
      // In the floating shell at 1041 px the chip sits in the centred VIEW island: room enough, no shift.
      await hover(mouse);
      final Finder menu = popover();
      final Rect centred = tester.getRect(menu);
      final Rect chipCentred = tester.getRect(chip);
      expect(centred.left, chipCentred.left);
      expect(centred.top, chipCentred.bottom + 6);
      expect(centred.right, lessThanOrEqualTo(1041 - 8));
      await mouse.moveTo(const Offset(5, 895));
      await tester.pump(const Duration(milliseconds: 210));
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));

      // A chip at the window's right edge: shifted left, 8 inside.
      await tester.pumpWidget(
        shellHost(
          Align(
            alignment: Alignment.topRight,
            child: GraphGapLegend(model: rig.model),
          ),
        ),
      );
      await tester.pump();
      await hover(mouse);
      final Rect shifted = tester.getRect(menu);
      final Rect chipAtEdge = tester.getRect(chip);
      expect(shifted.right, 1041 - 8);
      expect(shifted.top, chipAtEdge.bottom + 6);
      await mouse.moveTo(const Offset(5, 895));
      await tester.pump(const Duration(milliseconds: 210));
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    });

    testWidgets('no gaps: no chip', (tester) async {
      await _start(tester);
      expect(find.byType(GraphGapLegend), findsOneWidget);
      expect(find.textContaining('gap'), findsNothing);
    });

    testWidgets('its popover opens 90 ms after hover, lists the rows, closes 200 ms after leaving; Show all() '
        'switches to all() and re-centres on @', (tester) async {
      final _Rig rig = await _start(tester, respond: design);
      final ({int dashed, int ends}) counts = graphGapCounts(recording('design-default free'));
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 895));
      addTearDown(mouse.removePointer);
      final Finder titleText = find.text('This revset leaves out part of the history');
      final Offset chipCentre = tester.getCenter(chip);
      await mouse.moveTo(chipCentre);
      await tester.pump(const Duration(milliseconds: 80));
      expect(titleText, findsNothing);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(_m.durPop);
      expect(titleText, findsOneWidget);
      expect(find.text('Stacks never span a gap. Hover a marker for details.'), findsOneWidget);
      expect(find.textContaining('direct parent', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('commits in between are elided · ${counts.dashed}×', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('older history isn’t in the revset · ${counts.ends}×', findRichText: true),
        findsOneWidget,
      );
      await mouse.moveTo(const Offset(5, 895));
      await tester.pump(const Duration(milliseconds: 190));
      expect(titleText, findsOneWidget, reason: 'held 200 ms');
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
      expect(titleText, findsNothing);

      final Offset chipCentreAgain = tester.getCenter(chip);
      await mouse.moveTo(chipCentreAgain);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_m.durPop);
      final int requests = rig.source.requests.length;
      await tester.tap(find.text('Show all()'));
      await tester.pump();
      await tester.pump();
      expect(rig.source.requests, hasLength(requests + 1));
      expect(rig.source.requests.last.revset, 'all()');
      final GraphLayout layout = rig.model.layout!;
      expect(rig.model.reveal?.key, layout.keyOf(layout.workingCopyIndex!));
      await mouse.moveTo(const Offset(5, 895));
      await tester.pump(const Duration(seconds: 1));
    });

    const title = 'This revset leaves out part of the history';

    testWidgets('VoiceOver activation and Enter open the popover at once, and close it', (tester) async {
      await _start(tester, respond: design);
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pump();
      final SemanticsNode node = tester.getSemantics(find.bySemanticsIdentifier('graph-gap-legend'));
      final Finder titleText = find.text(title);
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pump();
      await tester.pump(_m.durPop);
      expect(titleText, findsOneWidget, reason: 'no hover delay');
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pump();
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
      expect(titleText, findsNothing);
      semantics.dispose();

      final FocusNode focus = Focus.of(
        tester.element(find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == 'graph-gap-legend')),
      )..requestFocus();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_m.durPop);
      expect(titleText, findsOneWidget, reason: 'focus opens it after the delay');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
      expect(titleText, findsNothing, reason: 'Enter closes it');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump(_m.durPop);
      expect(titleText, findsOneWidget, reason: 'Space opens it at once');
      focus.unfocus();
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('⌃↩ and ⌃Space are left unhandled and neither close nor open the popover', (tester) async {
      await _start(tester, respond: design);
      final FocusNode focus = Focus.of(
        tester.element(find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == 'graph-gap-legend')),
      )..requestFocus();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_m.durPop);
      final Finder titleText = find.text(title);
      expect(titleText, findsOneWidget);
      Future<void> passedOn(Matcher legend, String reason) async {
        for (final key in <LogicalKeyboardKey>[LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          final bool handled = await tester.sendKeyEvent(key);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(titleText, legend, reason: '${key.debugName}: $reason');
          expect(handled, isFalse, reason: key.debugName);
        }
      }

      await passedOn(findsOneWidget, 'it stays open');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
      expect(titleText, findsNothing, reason: '↩ closes it');
      await passedOn(findsNothing, 'it stays closed');
      focus.unfocus();
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('when the gaps go away the popover and a pending open go with them and do not come back', (
      tester,
    ) async {
      var gaps = true;
      final _Rig rig = await _start(tester, respond: (request) => gaps ? design(request) : _layout(3, total: 3));
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 895));
      addTearDown(mouse.removePointer);
      final Finder titleText = find.text(title);
      final Offset chipCentre = tester.getCenter(chip);
      await mouse.moveTo(chipCentre);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_m.durPop);
      expect(titleText, findsOneWidget);

      gaps = false;
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(titleText, findsNothing, reason: 'the shown popover goes');

      // A pending open: the pointer arrives, the gaps go before 90 ms.
      gaps = true;
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      await mouse.moveTo(const Offset(5, 895));
      await tester.pump(const Duration(seconds: 1));
      final Offset chipCentreAgain = tester.getCenter(chip);
      await mouse.moveTo(chipCentreAgain);
      await tester.pump(const Duration(milliseconds: 40));
      gaps = false;
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(titleText, findsNothing, reason: 'the pending open is dropped');

      await mouse.moveTo(const Offset(5, 895));
      gaps = true;
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(titleText, findsNothing, reason: 'unhovered, it does not reappear');
    });

    testWidgets('a focused chip whose gaps go away does not hold the popover open once they return', (tester) async {
      var gaps = true;
      final _Rig rig = await _start(tester, respond: (request) => gaps ? design(request) : _layout(3, total: 3));
      Focus.of(
        tester.element(find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == 'graph-gap-legend')),
      ).requestFocus();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_m.durPop);
      final Finder titleText = find.text(title);
      expect(titleText, findsOneWidget);

      gaps = false;
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      gaps = true;
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 895));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(chip));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_m.durPop);
      expect(titleText, findsOneWidget);
      await mouse.moveTo(const Offset(5, 895));
      await tester.pump(const Duration(milliseconds: 210));
      await tester.pump(_m.durExit + const Duration(milliseconds: 1));
      expect(titleText, findsNothing, reason: 'the lost focus no longer holds it open');
    });
  });

  group('the View options popover', () {
    testWidgets('opens 14 below the button, its right edge 5 right of it; the button is active while open', (
      tester,
    ) async {
      await _start(tester);
      final Finder optionsButton = _optionsButton();
      final Finder viewOptions = _popover();
      final ZsIconButton buttonBefore = tester.widget<ZsIconButton>(optionsButton);
      expect(buttonBefore.active, isFalse);
      await _openPopover(tester);
      expect(viewOptions, findsOneWidget);
      final ZsIconButton buttonOpen = tester.widget<ZsIconButton>(optionsButton);
      expect(buttonOpen.active, isTrue);
      final Rect button = tester.getRect(optionsButton);
      final Rect popover = tester.getRect(find.descendant(of: viewOptions, matching: find.byType(ZsMenuMaterial)));
      expect(popover.width, 340);
      expect(popover.top, button.bottom + 14);
      expect(popover.right, button.right + 5);
      expect(find.text('VIEW OPTIONS'), findsOneWidget);
      for (final label in <String>['Layout', 'Detailed cards', 'Group stacks', 'Card width']) {
        expect(find.descendant(of: viewOptions, matching: find.text(label)), findsOneWidget);
      }
      expect(
        find.byWidgetPredicate(
          (w) => w is ZsTooltip && w.message == 'Collapse linear runs of changes into one stack card',
        ),
        findsOneWidget,
      );
      final ZsSlider slider = tester.widget<ZsSlider>(find.byType(ZsSlider));
      expect((slider.min, slider.max, slider.step, slider.unit, slider.width), (160, 400, 10, 'px', 120));

      await tester.tap(optionsButton);
      await _settleClose(tester);
      expect(viewOptions, findsNothing);
      final ZsIconButton buttonClosed = tester.widget<ZsIconButton>(optionsButton);
      expect(buttonClosed.active, isFalse);
    });

    testWidgets('in a short window it stays 8 inside the bottom edge', (tester) async {
      await _start(tester, window: const Size(1440, 300));
      await _openPopover(tester);
      final Rect popover = tester.getRect(find.descendant(of: _popover(), matching: find.byType(ZsMenuMaterial)));
      expect(popover.bottom, lessThanOrEqualTo(300 - 8));
      expect(popover.top, greaterThanOrEqualTo(8));
    });

    testWidgets('a press outside closes it', (tester) async {
      await _start(tester);
      await _openPopover(tester);
      await tester.tapAt(const Offset(700, 600));
      await _settleClose(tester);
      expect(_popover(), findsNothing);
    });

    testWidgets('Esc closes it, is consumed, leaves the selection and returns focus to the button', (tester) async {
      final _Rig rig = await _start(tester);
      rig.model.select('k1');
      await tester.pump();
      await _openPopover(tester);
      final FocusNode? focusOpen = FocusManager.instance.primaryFocus;
      expect(focusOpen?.debugLabel, 'View options popover', reason: 'focus moved in');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settleClose(tester);
      expect(_popover(), findsNothing);
      expect(rig.model.selected, 'k1');
      expect(rig.escapes, 0, reason: 'the popover consumed the Esc');
      final FocusNode? focusClosed = FocusManager.instance.primaryFocus;
      expect(focusClosed?.context?.findAncestorWidgetOfExactType<ZsIconButton>()?.icon, ZI.viewOptions);
    });

    testWidgets('holds calm while open, its exit included; releases on close', (tester) async {
      final _Rig rig = await _start(tester);
      final CalmController calm = rig.shell.calm;
      await _openPopover(tester);
      expect(calm.held, isTrue);
      await _wheel(tester, 100);
      await tester.pump(const Duration(milliseconds: 100));
      expect(calm.value.calm, isFalse, reason: 'the open popover holds calm');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(calm.held, isTrue, reason: 'still leaving');
      await _settleClose(tester);
      expect(calm.held, isFalse);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('releases calm when unmounted while open', (tester) async {
      final _Rig rig = await _start(tester);
      final CalmController calm = rig.shell.calm;
      await _openPopover(tester);
      expect(calm.held, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(calm.held, isFalse);
    });

    testWidgets('Layout: one request, mode compact, re-centred on @, stored', (tester) async {
      final _Rig rig = await _start(tester);
      final int before = rig.source.requests.length;
      await _openPopover(tester);
      await tester.tap(find.descendant(of: _popover(), matching: find.text('Compact')));
      await tester.pump();
      expect(rig.source.requests, hasLength(before + 1));
      expect(rig.source.requests.last.mode, GraphMode.compact);
      expect(rig.model.reveal?.key, 'k0', reason: 're-centred on @');
      expect(rig.store.value.graph.layout, GraphLayoutSetting.compact);
      expect(rig.preferences.options.layout, GraphMode.compact);
    });

    testWidgets('Group stacks: one request with stacks off, no re-centre, stored', (tester) async {
      final _Rig rig = await _start(tester);
      expect(rig.source.requests.single.stacks, isTrue, reason: 'on by default');
      await _openPopover(tester);
      await tester.tap(_switch('Group stacks'));
      await tester.pump();
      expect(rig.source.requests, hasLength(2));
      expect(rig.source.requests.last.stacks, isFalse);
      expect(rig.model.reveal, isNull, reason: 'the anchor holds');
      expect(rig.store.value.graph.groupStacks, isFalse);
    });

    testWidgets('Detailed cards and Card width: no request, the view options change, stored', (tester) async {
      final _Rig rig = await _start(tester);
      await _openPopover(tester);
      await tester.tap(_switch('Detailed cards'));
      await tester.pump();
      final Finder slider = find.byType(ZsSlider);
      final ZsSlider sliderBefore = tester.widget<ZsSlider>(slider);
      sliderBefore.onChanged!(300);
      await tester.pump();
      expect(rig.source.requests, hasLength(1));
      final GraphViewOptions options = tester.widget<GraphCanvas>(find.byType(GraphCanvas)).options;
      expect(options.detailedCards, isFalse);
      expect(options.cardWidth, 300);
      final ZsSlider sliderAfter = tester.widget<ZsSlider>(slider);
      expect(sliderAfter.value, 300);
      final GraphSettings graph = rig.store.value.graph;
      expect(graph.detailedCards, isFalse);
      expect(graph.cardWidth, 300);
    });

    testWidgets('every control in the island and the popover is a Zs control; no material_ui widget is in the tree', (
      tester,
    ) async {
      await _start(tester);
      await _openPopover(tester);
      for (final type in <Type>[
        material.Material,
        material.Switch,
        material.Slider,
        material.SegmentedButton<Object>,
        material.Tooltip,
        material.IconButton,
        material.TextButton,
        material.FilledButton,
        material.ElevatedButton,
        material.InkWell,
      ]) {
        expect(find.byType(type), findsNothing, reason: '$type');
      }
      expect(find.byType(ZsSegmented<GraphMode>), findsOneWidget);
      expect(find.byType(ZsSwitch), findsNWidgets(2));
      expect(find.byType(ZsSlider), findsOneWidget);
      expect(find.byType(ZsOptionLink), findsOneWidget);
      expect(find.byType(ZsButton), findsWidgets);
    });

    testWidgets('"Appearance, diffs and more" is disabled without onSettings', (tester) async {
      await _start(tester);
      await _openPopover(tester);
      final ZsOptionLink link = tester.widget<ZsOptionLink>(find.byType(ZsOptionLink));
      expect(link.onPressed, isNull);
      expect((link.label, link.action, link.shortcut), ('Appearance, diffs and more', 'Settings…', null));
    });

    testWidgets('"Appearance, diffs and more" runs onSettings and closes the popover', (tester) async {
      final _Rig rig = await _start(tester, onSettings: true);
      await _openPopover(tester);
      await tester.tap(find.text('Appearance, diffs and more'));
      await _settleClose(tester);
      expect(rig.settings, 1);
      expect(_popover(), findsNothing);
    });

    testWidgets('Story 11.7: without onSettings, under the window actions it opens Settings on General', (
      tester,
    ) async {
      final actions = FakeWindowActions();
      await _start(tester, actions: actions);
      await _openPopover(tester);
      await tester.tap(find.text('Appearance, diffs and more'));
      await _settleClose(tester);
      expect(actions.settings, <SettingsTarget?>[SettingsTarget.general]);
    });
  });

  group('preferences', () {
    testWidgets('restored compact / stacks off / 300 px go into the first request and the view options', (
      tester,
    ) async {
      final _Rig rig = await _start(
        tester,
        stored: const GraphSettings(layout: GraphLayoutSetting.compact, groupStacks: false, cardWidth: 300),
      );
      final GraphRequest first = rig.source.requests.first;
      expect(first.mode, GraphMode.compact);
      expect(first.stacks, isFalse);
      expect(rig.preferences.options.cardWidth, 300);
      expect(tester.widget<GraphCanvas>(find.byType(GraphCanvas)).options.cardWidth, 300);
    });

    test('a non-finite width reads as 240', () {
      expect(GraphPreferences.snapCardWidth(double.infinity), 240);
      expect(GraphPreferences.snapCardWidth(double.negativeInfinity), 240);
      expect(GraphPreferences.snapCardWidth(double.nan), 240);
    });

    test('the card width is clamped to 160–400 and snapped to 10', () {
      expect(GraphPreferences.snapCardWidth(304), 300);
      expect(GraphPreferences.snapCardWidth(305), 310);
      expect(GraphPreferences.snapCardWidth(90), 160);
      expect(GraphPreferences.snapCardWidth(1000), 400);
    });

    test('a stored width out of range is clamped in the options', () async {
      final SettingsStore store = await _store(const GraphSettings(cardWidth: 900));
      addTearDown(() => store.settled);
      final preferences = GraphPreferences(store);
      addTearDown(preferences.dispose);
      expect(preferences.options.cardWidth, 400);
    });

    test('another writer of the store reaches the bound model and notifies', () async {
      final SettingsStore store = await _store();
      addTearDown(() => store.settled);
      final preferences = GraphPreferences(store);
      final source = ScriptedGraphSource();
      final model = GraphViewModel();
      preferences.init(model, source);
      addTearDown(() {
        preferences.dispose();
        model.dispose();
      });
      var notified = 0;
      preferences.addListener(() => notified++);
      await Future<void>.delayed(Duration.zero);
      unawaited(
        store
            .update((s) => s.copyWith.graph(layout: GraphLayoutSetting.compact, groupStacks: false))
            .onError<FileSystemException>((_, _) {}),
      );
      expect(notified, 1);
      expect(model.mode, GraphMode.compact);
      expect(model.stacks, isFalse);
    });

    test('init forwards the stack store: the first request carries its toggles (Story 10.17)', () async {
      final SettingsStore store = await _store();
      final preferences = GraphPreferences(store);
      final source = ScriptedGraphSource();
      final model = GraphViewModel();
      addTearDown(() {
        preferences.dispose();
        model.dispose();
      });
      preferences.init(model, source, stackStore: _Toggles());
      await Future<void>.delayed(Duration.zero);
      final GraphRequest first = source.requests.first;
      expect(first.expandedKeys, <String>{'up'});
      expect(first.collapsedKeys, <String>{'down'});
    });

    test('a failed write keeps the value in memory and throws nothing', () async {
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_view_controls');
      addTearDown(() => dir.deleteSync(recursive: true));
      final blocker = File('${dir.path}/blocker')..writeAsStringSync('');
      // The settings file's folder is a regular file: every write fails.
      final SettingsStore store = await SettingsStore.load(File('${blocker.path}/settings.json'));
      addTearDown(() => store.settled);
      final preferences = GraphPreferences(store);
      addTearDown(preferences.dispose);
      preferences.setCardWidth(300);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(preferences.options.cardWidth, 300);
      expect(store.value.graph.cardWidth, 300);
    });
  });

  group('New change', () {
    testWidgets('runs jj new on @ once; a selected @ moves to the born change', (tester) async {
      final _Rig rig = await _start(tester);
      rig.model.select('k0');
      // The reload after jj new shows the born change.
      rig.source.respond = (_) => keysLayout(<String>['born', 'k0', 'k1', 'k2'], at: 'born');
      await tester.pump();
      expect(find.text('New change'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is ZsTooltip && w.message == 'Starts an empty change on top of @.' && w.cmd == 'jj new k0',
        ),
        findsOneWidget,
      );
      final ZsButton button = tester.widget<ZsButton>(
        find.byWidgetPredicate((w) => w is ZsButton && w.icon == ZI.plus),
      );
      expect((button.variant, button.size, button.iconOnly), (ZsButtonVariant.primary, ZsButtonSize.lg, false));
      await tester.tap(find.text('New change'));
      await tester.pump();
      await tester.pump();
      expect(rig.actions.ran, hasLength(1));
      final action = rig.actions.ran.single as GraphNew;
      expect(action.parents, <String>['k0']);
      expect(action.command, 'jj new k0');
      expect(rig.model.selected, 'born');
    });

    ZsButton newChange(WidgetTester tester) =>
        tester.widget<ZsButton>(find.byWidgetPredicate((w) => w is ZsButton && w.icon == ZI.plus));

    testWidgets('disabled while an action runs', (tester) async {
      final _Rig rig = await _start(tester);
      rig.actions.gate = Completer<MutationResult>();
      await tester.tap(find.text('New change'));
      await tester.pump();
      final ZsButton whileRunning = newChange(tester);
      expect(whileRunning.onPressed, isNull);
      rig.actions.gate!.complete(
        const MutationResult(
          newOpId: 'op1',
          committed: true,
          newChangeIds: <String>[],
          abandonedChangeIds: <String>[],
          workingCopyChangeId: null,
          finish: null,
        ),
      );
      await tester.pump();
      await tester.pump();
      final ZsButton afterRun = newChange(tester);
      expect(afterRun.onPressed, isNotNull);
    });

    testWidgets('disabled while the working copy is stale', (tester) async {
      final _Rig rig = await _start(tester);
      final ZsButton fresh = newChange(tester);
      expect(fresh.onPressed, isNotNull);
      rig.source.respond = (_) => throw staleError('stale');
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      expect(rig.model.stale, isNotNull);
      final ZsButton stale = newChange(tester);
      expect(stale.onPressed, isNull);
    });

    testWidgets('disabled without GraphActions', (tester) async {
      await _start(tester, withActions: false);
      expect(newChange(tester).onPressed, isNull);
    });

    testWidgets('disabled without @ in the layout', (tester) async {
      await _start(tester, respond: (_) => _layout(3, total: 3, at: false));
      expect(newChange(tester).onPressed, isNull);
    });

    testWidgets('at 920 px only its icon shows, the tooltip stays; at 921 the label shows', (tester) async {
      await _start(tester, window: const Size(920, 900));
      final ZsButton narrow = newChange(tester);
      expect(narrow.iconOnly, isTrue);
      expect(
        find.byWidgetPredicate(
          (w) => w is ZsTooltip && w.message == 'Starts an empty change on top of @.' && w.cmd == 'jj new k0',
        ),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(921, 900);
      await tester.pump();
      final ZsButton wide = newChange(tester);
      expect(wide.iconOnly, isFalse);
    });
  });
}

/// Each run waits on [gate] while it is set, else writes one operation and gives birth to `born`.
class _Actions implements GraphActions {
  final ran = <GraphAction>[];
  Completer<MutationResult>? gate;

  @override
  Future<String> headOpId() async => 'op${ran.length}';

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    if (gate case final gate?) {
      return gate.future;
    }
    return MutationResult(
      newOpId: 'op${ran.length}',
      committed: true,
      newChangeIds: const <String>['born'],
      abandonedChangeIds: const <String>[],
      workingCopyChangeId: null,
      finish: null,
    );
  }

  @override
  Future<AbsorbResult> absorb(String from) async => AbsorbResult(
    mutation: await run(GraphAbsorb(from)),
    rewrittenChangeIds: const <String>[],
    sourceChangeId: from,
    numRebased: 0,
    skippedPaths: const <SkippedPath>[],
  );
}

/// The controls in a floating shell over a graph, on a store in a temp folder.
class _Rig {
  _Rig(WidgetTester tester, this.store, {bool withActions = true, GraphLayoutReply? respond}) {
    source.respond = respond ?? (_) => _layout(3, total: 3);
    preferences = GraphPreferences(store)
      ..init(model, source, actions: withActions ? actions : null, clock: () => DateTime.utc(2026, 10, 31));
    // Teardowns, not the end of the test body: they also run after a failure, and a later test cannot finish this
    // test's writes. The last one registered runs first: unmount (a failed test leaves its tree mounted), dispose (the
    // model's minute timer must not outlive the test), settle, and then [_store]'s teardown deletes the folder.
    addTearDown(() => settleSettingsWrites(tester, store));
    addTearDown(dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  final SettingsStore store;
  final source = ScriptedGraphSource();
  final actions = _Actions();
  final model = GraphViewModel();
  final shell = ShellController();
  late final GraphPreferences preferences;
  var settings = 0;

  /// The Esc presses that reached the window root.
  var escapes = 0;

  Widget host({bool onSettings = false, AppWindowActions? actions}) => shellHost(
    actions == null ? _focus(onSettings) : AppWindowActionsScope(actions: actions, child: _focus(onSettings)),
  );

  void dispose() {
    preferences.dispose();
    model.dispose();
    shell.dispose();
  }

  Widget _focus(bool onSettings) => Focus(
    onKeyEvent: _countEscape,
    child: _shell(onSettings: onSettings),
  );

  KeyEventResult _countEscape(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      escapes++;
    }
    return KeyEventResult.ignored;
  }

  Widget _shell({required bool onSettings}) => FloatingShell(
    controller: shell,
    graph: ListenableBuilder(
      listenable: preferences,
      builder: (context, _) => GraphView(model: model, options: preferences.options),
    ),
    view: GraphViewControls(
      model: model,
      preferences: preferences,
      onSettings: onSettings ? () => settings++ : null,
    ),
    newChange: NewChangeButton(model: model),
  );
}

/// A stack store holding one expanded and one collapsed toggle (Story 10.17).
class _Toggles implements GraphStackStore {
  @override
  GraphStackToggles load() => const GraphStackToggles(expanded: <String>{'up'}, collapsed: <String>{'down'});

  @override
  void save(GraphStackToggles toggles) {}

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// [shown] keys `k0` … newest first, @ at `k0` unless [at] is false; `|all()|` is [total].
GraphLayout _layout(int shown, {int? total, bool at = true}) => handLayout(
  <(String, int, int)>[for (var i = 0; i < shown; i++) ('k$i', shown - 1 - i, 0)],
  edges: <(int, int)>[for (var i = 0; i + 1 < shown; i++) (i, i + 1)],
  workingCopy: at ? 0 : null,
  totalCount: total,
);

/// A store on a missing file in a fresh temp folder, holding [graph]. Loading a missing file reads nothing, and the
/// value changes synchronously; the writes run in the background, their outcome unobserved.
Future<SettingsStore> _store([GraphSettings? graph]) async {
  final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_view_controls');
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });
  final SettingsStore store = await SettingsStore.load(File('${dir.path}/settings.json'));
  if (graph != null) {
    unawaited(store.update((s) => s.copyWith(graph: graph)).onError<FileSystemException>((_, _) {}));
  }
  return store;
}

Future<_Rig> _start(
  WidgetTester tester, {
  Size window = shellWindow,
  GraphSettings? stored,
  bool withActions = true,
  GraphLayoutReply? respond,
  bool onSettings = false,
  AppWindowActions? actions,
}) async {
  useShellWindow(tester, window);
  final rig = _Rig(tester, await _store(stored), withActions: withActions, respond: respond);
  await tester.pumpWidget(rig.host(onSettings: onSettings, actions: actions));
  await tester.pump();
  return rig;
}

Finder _popover() => find.byType(ZsPopover);
Finder _optionsButton() => find.byWidgetPredicate((w) => w is ZsIconButton && w.icon == ZI.viewOptions);

Finder _switch(String label) => find.byWidgetPredicate((w) => w is ZsSwitch && w.label == label);

Future<void> _openPopover(WidgetTester tester) async {
  await tester.tap(_optionsButton());
  await tester.pump();
  await tester.pump(_m.durPop + const Duration(milliseconds: 1));
}

Future<void> _settleClose(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(_m.durExit + const Duration(milliseconds: 1));
  await tester.pump();
}

String _countText(WidgetTester tester) => tester
    .widget<Text>(find.descendant(of: find.byType(GraphCount), matching: find.byType(Text)))
    .textSpan!
    .toPlainText();

Future<void> _wheel(WidgetTester tester, double dy) async {
  final pointer = TestPointer(9, PointerDeviceKind.mouse, 9);
  await tester.sendEventToBinding(pointer.addPointer(location: const Offset(700, 500)));
  await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
  await tester.sendEventToBinding(pointer.removePointer());
  await tester.pump();
}
