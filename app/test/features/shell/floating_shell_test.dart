// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/at_pill.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart' show GraphDirection;
import 'package:zanshin/src/features/shell/calm_controller.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/graph_insets.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_panels.dart';
import 'package:zanshin/src/features/shell/shell_scope.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

const _place = Key('place');
const _view = Key('view');
const _sync = Key('sync');
const _newChange = Key('new-change');
const _inspector = Key('inspector');
const _minimap = Key('minimap');
const _pill = Key('pill');
const _toast = Key('toast');
const _stale = Key('stale');
const _graph = Key('graph');

void main() {
  setUpIconRegistry();
  setUp(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional);
  tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

  testWidgets('31 px of wheel: the groups fade and drift within 180 ms, and return 650 ms later over 340 after 60', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig);
    final CalmController calm = rig.controller.calm;
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final rest = <Key, Offset>{
      for (final (Key key, _) in _aside) key: tester.getTopLeft(find.byKey(key)),
    };
    final Finder bookmarksButton = _button('bookmarks');
    final Finder pinnedPanel = find.byType(PinnedPanel);
    final Offset button = tester.getTopLeft(bookmarksButton);
    final Offset panel = tester.getTopLeft(pinnedPanel);
    expect(_fade(tester, _minimap), 0, reason: 'the minimap hides behind the inspector');

    await _wheel(tester, 30);
    await tester.pump();
    final bool calmAfter30 = calm.value.calm;
    expect(calmAfter30, isFalse);
    await _wheel(tester, 1);
    await tester.pump();
    final bool calmAfter31 = calm.value.calm;
    expect(calmAfter31, isTrue);
    await _ms(tester, 120);
    expect(_fade(tester, _pill), 0, reason: 'the @ pill fades out in 120 ms');
    await _ms(tester, 60);
    for (final (Key key, Offset drift) in _aside) {
      expect(_fade(tester, key), 0, reason: '$key');
      expect(tester.getTopLeft(find.byKey(key)), rest[key]! + drift, reason: '$key');
      expect(_ignored(tester, key), isTrue, reason: '$key ignores the pointer');
    }
    expect(tester.getTopLeft(bookmarksButton), button + const Offset(-8, 0));
    expect(tester.getTopLeft(pinnedPanel), panel + const Offset(-8, 0));
    expect(ZsFade.of(tester.element(pinnedPanel)), 0);
    await _ms(tester, 200);
    expect(_fade(tester, _minimap), 1, reason: 'the minimap comes forward while the inspector is aside');

    // The last counted event was at 0: calm ends at 650, the return runs from 710 to 1050.
    await _ms(tester, 650 - 380 - 1);
    final bool calmJustBeforeEnd = calm.value.calm;
    expect(calmJustBeforeEnd, isTrue);
    await _ms(tester, 1);
    expect(calm.value, CalmPhase.rest);
    await _ms(tester, 59);
    expect(_fade(tester, _place), 0, reason: 'the return waits --delay-calm-in');
    await _ms(tester, 170);
    expect(_fade(tester, _place), allOf(greaterThan(0), lessThan(1)));
    await _ms(tester, 171);
    for (final (Key key, _) in _aside) {
      expect(_fade(tester, key), 1, reason: '$key');
      expect(tester.getTopLeft(find.byKey(key)), rest[key], reason: '$key');
      expect(_ignored(tester, key), isFalse);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('the toast and the stale notice stay while the chrome steps aside', (tester) async {
    final rig = _Rig(toast: true, stale: true);
    await _pump(tester, rig);
    await tester.pumpAndSettle();
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(rig.controller.calm.value.calm, isTrue);
    expect(_fade(tester, _place), 0);
    expect(_fade(tester, _toast), 1);
    expect(_fade(tester, _stale), 1);
    await _ms(tester, 1100);
  });

  testWidgets('a trackpad pan counts like the wheel; ⌃-wheel, a pinch and a programmatic scroll never do', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig);
    final CalmController calm = rig.controller.calm;
    await tester.pumpAndSettle();
    final trackpad = TestPointer(2, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(trackpad.panZoomStart(const Offset(700, 500)));
    await tester.sendEventToBinding(
      trackpad.panZoomUpdate(const Offset(700, 500), pan: const Offset(0, 20), scale: 1.5),
    );
    await tester.sendEventToBinding(trackpad.panZoomUpdate(const Offset(700, 500), pan: const Offset(0, 60), scale: 2));
    await tester.sendEventToBinding(trackpad.panZoomEnd());
    await tester.pump();
    final bool calmAfterPinch = calm.value.calm;
    expect(calmAfterPinch, isFalse, reason: 'a pinch is never counted');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await _wheel(tester, 100);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    final bool calmAfterControlWheel = calm.value.calm;
    expect(calmAfterControlWheel, isFalse, reason: 'a ⌃-wheel is never counted');

    rig.scroll.animateTo(2000, duration: const Duration(milliseconds: 300), curve: Curves.linear);
    await tester.pumpAndSettle();
    expect(rig.scroll.offset, 2000);
    final bool calmAfterProgrammaticScroll = calm.value.calm;
    expect(calmAfterProgrammaticScroll, isFalse, reason: 'a programmatic scroll is never counted');

    await tester.sendEventToBinding(trackpad.panZoomStart(const Offset(700, 500)));
    await tester.sendEventToBinding(trackpad.panZoomUpdate(const Offset(700, 500), pan: const Offset(0, 31)));
    await tester.pump();
    final bool calmAfterPan = calm.value.calm;
    expect(calmAfterPan, isTrue);
    await tester.sendEventToBinding(trackpad.panZoomEnd());
    await _ms(tester, 1100);
  });

  testWidgets(
    'blocking states: Hide controls off, an open preview, the flyout, a surface, an edge drag, an item drag',
    (tester) async {
      final rig = _Rig();
      await _pump(tester, rig);
      await tester.pumpAndSettle();
      final ShellController shell = rig.controller;
      final CalmController calm = shell.calm;
      Future<void> expectStill(String reason) async {
        await _wheel(tester, 100);
        await _ms(tester, 200);
        expect(shell.calm.value.calm, isFalse, reason: reason);
        expect(_fade(tester, _place), 1, reason: reason);
        await _ms(tester, 700);
      }

      shell.hideControls = false;
      await expectStill('Hide controls off');
      shell
        ..hideControls = true
        ..railEnter('bookmarks');
      await _ms(tester, 90);
      await expectStill('an open preview');
      shell.closePreview();

      useShellWindow(tester, const Size(1000, 900));
      await tester.pumpAndSettle();
      shell.activate('undo');
      await tester.pumpAndSettle();
      expect(shell.flyoutOpen, isTrue);
      await expectStill('the flyout');
      shell.unpin();
      useShellWindow(tester);
      await tester.pumpAndSettle();

      final CalmHold menu = shell.openSurface();
      await expectStill('an open menu');
      menu.release();

      shell.activate('bookmarks');
      await tester.pumpAndSettle();
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(_edge('panel-edge')),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(10, 0));
      await tester.pump();
      // The drag's window-wide cursor region swallows a wheel, so the scrolling comes the way Epic 10's pans do.
      expect(shell.edgeDragging, isTrue);
      expect(calm.held, isTrue);
      ShellScope.of(tester.element(find.byKey(_graph))).reportUserScroll(100);
      await _ms(tester, 200);
      final bool calmDuringEdgeDrag = calm.value.calm;
      expect(calmDuringEdgeDrag, isFalse, reason: 'an edge drag');
      expect(_fade(tester, _place), 1, reason: 'an edge drag');
      await drag.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(shell.edgeDragging, isFalse);
      expect(calm.held, isFalse);

      final CalmHold item = shell.startItemDrag();
      await tester.pump();
      for (final ZsResizeEdge edge in tester.widgetList<ZsResizeEdge>(find.byType(ZsResizeEdge))) {
        expect(edge.inert, isTrue, reason: '${edge.identifier} is inert');
      }
      await expectStill('an item drag');
      item.release();
      await tester.pump();
      for (final ZsResizeEdge edge in tester.widgetList<ZsResizeEdge>(find.byType(ZsResizeEdge))) {
        expect(edge.inert, isFalse);
      }

      await _wheel(tester, 31);
      await tester.pump();
      final bool calmAfterRelease = calm.value.calm;
      expect(calmAfterRelease, isTrue, reason: 'with every hold released calm starts again');
      await _ms(tester, 1100);
    },
  );

  testWidgets('under reduce motion the groups fade out and back with no translation', (tester) async {
    final rig = _Rig();
    await _pump(tester, rig, appearance: const ZsAppearance(reduceMotion: true));
    await tester.pumpAndSettle();
    final Finder place = find.byKey(_place);
    final Offset rest = tester.getTopLeft(place);
    await _wheel(tester, 40);
    await _ms(tester, 90);
    expect(_fade(tester, _place), allOf(greaterThan(0), lessThan(1)));
    final Offset placeMidFade = tester.getTopLeft(place);
    expect(placeMidFade, rest);
    await _ms(tester, 90);
    expect(_fade(tester, _place), 0);
    final Offset placeFaded = tester.getTopLeft(place);
    expect(placeFaded, rest);
    expect(rig.controller.calm.value.calm, isTrue);
    await _ms(tester, 1100);
  });

  for (final reduce in <bool>[false, true]) {
    testWidgets(
      'the minimap returns during calm with a fade${reduce ? ' only under reduce motion' : ' and a slide'}; '
      'hidden, it is out of the semantics tree (Story 10.16)',
      (tester) async {
        final rig = _Rig();
        await _pump(tester, rig, appearance: ZsAppearance(reduceMotion: reduce));
        await tester.pumpAndSettle();
        bool excluded() => tester
            .widgetList<ExcludeSemantics>(
              find.ancestor(
                of: find.byKey(_minimap, skipOffstage: false),
                matching: find.byType(ExcludeSemantics, skipOffstage: false),
              ),
            )
            .any((widget) => widget.excluding);
        final bool excludedBehindInspector = excluded();
        expect(excludedBehindInspector, isTrue, reason: 'hidden behind the inspector');

        await _wheel(tester, 40);
        await _ms(tester, 60);
        expect(_fade(tester, _minimap), allOf(greaterThan(0), lessThan(1)));
        final bool excludedWhileReturning = excluded();
        expect(excludedWhileReturning, isFalse);
        final Finder minimapBox = find.byKey(_minimap);
        final Offset movingTopLeft = tester.getTopLeft(minimapBox);
        final double moving = movingTopLeft.dx;
        await _ms(tester, 400);
        expect(_fade(tester, _minimap), 1);
        final Offset restTopLeft = tester.getTopLeft(minimapBox);
        final double rest = restTopLeft.dx;
        expect(moving, reduce ? rest : greaterThan(rest));
        await _ms(tester, 1100);
      },
    );
  }

  testWidgets('the minimap behind the inspector is offstage; it is onstage while it shows and offstage again after', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig);
    await tester.pumpAndSettle();
    final Finder minimap = find.byKey(_minimap);
    expect(minimap, findsNothing, reason: 'hidden behind the inspector, it is offstage');

    await _wheel(tester, 40);
    await tester.pump();
    await _ms(tester, 16);
    expect(minimap, findsOneWidget, reason: 'it comes forward during calm');

    // Calm ends on a timer, which settling alone does not advance.
    await _ms(tester, 1100);
    await tester.pumpAndSettle();
    expect(minimap, findsNothing, reason: 'after calm it slides out behind the inspector again');
  });

  testWidgets('a text field focused in the inspector at the phase start keeps it for the whole phase', (tester) async {
    final field = TextEditingController();
    final focus = FocusNode();
    addTearDown(field.dispose);
    addTearDown(focus.dispose);
    final rig = _Rig()
      ..inspectorContent = EditableText(
        controller: field,
        focusNode: focus,
        style: ZsType.body,
        cursorColor: const Color(0xFF000000),
        backgroundCursorColor: const Color(0xFF000000),
      );
    await _pump(tester, rig);
    await _ms(tester, 250);
    focus.requestFocus();
    // The caret blinks while the field has focus, so the test steps the clock instead of settling.
    await tester.pump();
    final Finder inspector = find.byKey(_inspector);
    final Offset rest = tester.getTopLeft(inspector);
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(rig.controller.calm.value, const CalmPhase(calm: true, inspectorPinned: true));
    expect(_fade(tester, _inspector), 1);
    expect(tester.getTopLeft(inspector), rest);
    expect(_fade(tester, _minimap), 0, reason: 'the pinned inspector keeps the minimap behind it');
    focus.unfocus();
    await tester.pump();
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(_fade(tester, _inspector), 1, reason: 'focus leaving mid-phase changes nothing');
    await _ms(tester, 1100);
  });

  testWidgets('VIEW stays while focus is inside it', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final rig = _Rig()
      ..viewContent = Focus(
        focusNode: focus,
        child: const SizedBox(key: _view, width: 300, height: 20),
      );
    await _pump(tester, rig);
    focus.requestFocus();
    await tester.pumpAndSettle();
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(_fade(tester, _place), 0);
    expect(_fade(tester, _view), 1);
    focus.unfocus();
    await tester.pump();
    await _ms(tester, 200);
    expect(_fade(tester, _view), 0, reason: 'once focus leaves, VIEW steps aside too');
    await _ms(tester, 1100);
  });

  testWidgets('a text field focused outside the inspector at the phase start pins nothing', (tester) async {
    final field = TextEditingController();
    final focus = FocusNode();
    addTearDown(field.dispose);
    addTearDown(focus.dispose);
    final rig = _Rig()
      ..viewContent = SizedBox(
        key: _view,
        width: 300,
        height: 20,
        child: EditableText(
          controller: field,
          focusNode: focus,
          style: ZsType.body,
          cursorColor: const Color(0xFF000000),
          backgroundCursorColor: const Color(0xFF000000),
        ),
      );
    await _pump(tester, rig);
    await _ms(tester, 250);
    focus.requestFocus();
    await tester.pump();
    final Finder inspector = find.byKey(_inspector);
    final Offset rest = tester.getTopLeft(inspector);
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(rig.controller.calm.value, const CalmPhase(calm: true));
    expect(_fade(tester, _inspector), 0);
    expect(tester.getTopLeft(inspector), rest + const Offset(16, 0));
    await _ms(tester, 100);
    expect(_fade(tester, _minimap), 1, reason: 'the minimap comes forward where the inspector was');
    await _ms(tester, 1100);
  });

  testWidgets('the inspector coming and going keeps the rail and the pinned panel as they are', (tester) async {
    final rig = _Rig(minimap: false);
    await _pump(tester, rig);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final Finder shellPanels = find.byType(ShellPanels);
    final Finder pinnedPanel = find.byType(PinnedPanel);
    final Element panels = tester.element(shellPanels);
    final State<StatefulWidget> panel = tester.state(pinnedPanel);
    final Matcher samePanel = same(panel);
    rig.inspector = false;
    final Widget withoutInspector = rig.shell();
    await tester.pumpWidget(withoutInspector);
    expect(tester.element(shellPanels), same(panels));
    final State<StatefulWidget> panelWithoutInspector = tester.state(pinnedPanel);
    expect(panelWithoutInspector, samePanel, reason: 'no remount, so no replayed entrance');
    expect(ZsFade.of(tester.element(pinnedPanel)), 1);
    rig.inspector = true;
    final Widget withInspector = rig.shell();
    await tester.pumpWidget(withInspector);
    final State<StatefulWidget> panelWithInspector = tester.state(pinnedPanel);
    expect(panelWithInspector, samePanel);
    await tester.pumpAndSettle();
  });

  testWidgets('a keyboard-focused panel edge fades with its group while the chrome steps aside', (tester) async {
    final rig = _Rig();
    await _pump(tester, rig);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final Element inner = tester.element(
      find.descendant(of: _edge('panel-edge'), matching: find.byType(MouseRegion)).last,
    );
    Focus.of(inner).requestFocus();
    await tester.pump();
    double edgeOpacity() =>
        tester.widget<Opacity>(find.ancestor(of: _edge('panel-edge'), matching: find.byType(Opacity)).first).opacity;
    final double edgeOpacityAtRest = edgeOpacity();
    expect(edgeOpacityAtRest, 1);
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(rig.controller.calm.value.calm, isTrue);
    final double edgeOpacityDuringCalm = edgeOpacity();
    expect(edgeOpacityDuringCalm, 0, reason: 'its line and focus ring leave with the panel');
    // Calm ends at 650; the frame that sees it starts the return, which takes 60 + 340.
    await _ms(tester, 700);
    await _ms(tester, 500);
    final double edgeOpacityAfterReturn = edgeOpacity();
    expect(edgeOpacityAfterReturn, 1);
  });

  testWidgets('the stale notice fades in over 200 ms with no movement at top 68, centred, and out over 180', (
    tester,
  ) async {
    final rig = _Rig(stale: true);
    await _pump(tester, rig);
    await tester.pump();
    final Finder staleNotice = find.byKey(_stale);
    final Matcher midFade = allOf(greaterThan(0), lessThan(1));
    final Rect rect = tester.getRect(staleNotice);
    final Rect island = tester.getRect(find.ancestor(of: staleNotice, matching: find.byType(ZsIsland)));
    expect(island.top, 68);
    expect(island.center.dx, 720);
    await _ms(tester, 100);
    expect(_fade(tester, _stale), midFade);
    final Rect rectFadingIn = tester.getRect(staleNotice);
    expect(rectFadingIn, rect);
    await _ms(tester, 100);
    expect(_fade(tester, _stale), 1);
    rig.stale = false;
    await tester.pumpWidget(rig.shell());
    await _ms(tester, 90);
    expect(_fade(tester, _stale), midFade);
    final Rect rectFadingOut = tester.getRect(staleNotice);
    expect(rectFadingOut, rect);
    await _ms(tester, 91);
    expect(staleNotice, findsNothing);
  });

  testWidgets('without a canvas the shell fills the window with a plain --canvas-base box', (tester) async {
    useShellWindow(tester);
    final controller = ShellController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(shellHost(FloatingShell(controller: controller)));

    final Finder fill = find.descendant(
      of: find.byType(FloatingShell),
      matching: find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == ZsColors.night.canvasBase,
      ),
    );
    expect(fill, findsOneWidget);
    expect(tester.getRect(fill), Offset.zero & shellWindow);
    expect(ZsColors.of(tester.element(fill)).canvasBase, ZsColors.night.canvasBase);
  });

  testWidgets('below the bar row a press between islands reaches the graph; on an island it does not', (tester) async {
    final rig = _Rig();
    await _pump(tester, rig);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(600, 400), const Offset(40, -40));
    expect(rig.presses, 1);
    expect(rig.scroll.offset, greaterThan(0), reason: 'the graph pans');
    await tester.dragFrom(tester.getCenter(find.byKey(_inspector)), const Offset(40, 40));
    await tester.dragFrom(tester.getCenter(find.byKey(_place)), const Offset(0, 40));
    expect(rig.presses, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('insets: top 68 (also in full screen), left 76 or with the panel, right by inspector or minimap', (
    tester,
  ) async {
    final rig = _Rig(minimap: false);
    await _pump(tester, rig);
    expect(
      rig.insets.last,
      const GraphInsets(top: 68, left: 76, right: 484, bottom: 12, inspectorWidth: 460, minimapWidth: 0),
    );
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    expect(rig.insets.last.left, 388);
    rig
      ..inspector = false
      ..minimap = true;
    final Widget minimapOnly = rig.shell();
    await tester.pumpWidget(minimapOnly);
    final GraphInsets insetsMinimapOnly = rig.insets.last;
    expect(insetsMinimapOnly.right, 158);
    expect(insetsMinimapOnly.minimapWidth, 134);
    rig.minimap = false;
    final Widget bare = rig.shell();
    await tester.pumpWidget(bare);
    final GraphInsets insetsBare = rig.insets.last;
    expect(insetsBare.right, 12);
    await tester.pumpWidget(rig.shell(appearance: const ZsAppearance(fullScreen: true)));
    expect(rig.insets.last.top, 68);
    await tester.pumpAndSettle();
  });

  for (final reduce in <bool>[false, true]) {
    testWidgets(
      'the minimap card takes the graph\'s width, the right inset follows, the card animates over 200 ms'
      '${reduce ? ' (at once under reduce motion)' : ''} (Story 10.31)',
      (tester) async {
        final rig = _Rig()..inspector = false;
        await _pump(tester, rig, appearance: ZsAppearance(reduceMotion: reduce));
        expect(_cardWidth(tester), 134);
        final GraphInsets insetsBefore = rig.insets.last;
        expect(insetsBefore.right, 158);
        rig.minimapWidth.value = 234;
        await tester.pump();
        final GraphInsets insetsAfter = rig.insets.last;
        expect(insetsAfter.right, 258, reason: 'the graph keeps its right inset beside the new column');
        expect(insetsAfter.minimapWidth, 234);
        await tester.pump(const Duration(milliseconds: 100));
        final double midway = _cardWidth(tester);
        if (reduce) {
          expect(midway, 234);
        } else {
          expect(midway, allOf(greaterThan(134), lessThan(234)));
        }
        await tester.pump(const Duration(milliseconds: 101));
        expect(_cardWidth(tester), 234);
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('the @ pill and the toast centre on the visible rect 20 above the bottom; a toast hides the pill', (
    tester,
  ) async {
    final rig = _Rig(minimap: false);
    await _pump(tester, rig);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final GraphInsets insets = rig.insets.last;
    final Rect visible = insets.visibleRect(shellWindow);
    final double visibleCentre = visible.center.dx;
    final Finder island = find.byType(ZsIsland);
    final Rect pill = tester.getRect(find.ancestor(of: find.byKey(_pill), matching: island));
    expect(pill.center.dx, visibleCentre);
    expect(pill.bottom, 900 - 20);
    rig.toast = true;
    await tester.pumpWidget(rig.shell());
    expect(find.byKey(_pill), findsNothing);
    final Rect toast = tester.getRect(find.ancestor(of: find.byKey(_toast), matching: island));
    expect(toast.center.dx, visibleCentre);
    expect(toast.bottom, 900 - 20);
  });

  testWidgets(
    'no Opacity or FadeTransition sits above a BackdropFilter during calm, the panel entrance or the flyout',
    (tester) async {
      void expectNoFadedFilter(String when) {
        for (final Element filter in find.byType(BackdropFilter).evaluate()) {
          final Finder self = find.byElementPredicate((element) => element == filter);
          expect(
            find.ancestor(of: self, matching: find.byType(Opacity)),
            findsNothing,
            reason: when,
          );
          expect(
            find.ancestor(of: self, matching: find.byType(FadeTransition)),
            findsNothing,
            reason: when,
          );
        }
      }

      final rig = _Rig();
      await _pump(tester, rig);
      await tester.pumpAndSettle();
      rig.controller.activate('bookmarks');
      await _ms(tester, 100);
      expectNoFadedFilter('the panel entrance');
      await tester.pumpAndSettle();
      await _wheel(tester, 40);
      await _ms(tester, 90);
      expectNoFadedFilter('calm');
      await _ms(tester, 1100);
      useShellWindow(tester, const Size(1000, 900));
      await tester.pumpAndSettle();
      rig.controller
        ..unpin()
        ..activate('undo');
      await _ms(tester, 100);
      expect(rig.controller.flyoutOpen, isTrue);
      expectNoFadedFilter('the flyout');
      await tester.pumpAndSettle();
    },
  );

  testWidgets('with a pinned panel, the flyout, a preview and glass in every slot the nesting check stays quiet', (
    tester,
  ) async {
    final rig = _Rig(toast: true, stale: true);
    await _pump(tester, rig);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    rig.controller.railEnter('undo');
    await _ms(tester, 90);
    await tester.pumpAndSettle();
    expect(find.byType(RailPreview), findsOneWidget);
    expect(tester.takeException(), isNull);
    useShellWindow(tester, const Size(1000, 900));
    rig.controller.closePreview();
    await tester.pumpAndSettle();
    rig.controller.activate('undo');
    await tester.pumpAndSettle();
    expect(rig.controller.flyoutOpen, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a rail preview stays while the owner stays; a new owner closes it, its calm hold and a pending open', (
    tester,
  ) async {
    final rig = _Rig()..inspectorOwner = Object();
    await _pump(tester, rig);
    final Finder preview = find.byType(RailPreview);
    rig.controller.railEnter('bookmarks');
    await tester.pump(ZsMotion.full.delayCallout);
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);

    await tester.pumpWidget(rig.shell());
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget, reason: 'the same owner: a rebuild keeps the preview');
    expect(rig.controller.previewId, 'bookmarks');

    rig.inspectorOwner = Object();
    await tester.pumpWidget(rig.shell());
    await tester.pumpAndSettle();
    expect(preview, findsNothing, reason: 'another owner: the preview closes');
    expect(rig.controller.previewId, isNull);
    expect(rig.controller.calm.held, isFalse);

    rig.controller.railEnter('bookmarks');
    await tester.pump(ZsMotion.full.delayCallout ~/ 2);
    rig.inspectorOwner = Object();
    await tester.pumpWidget(rig.shell());
    await tester.pump(ZsMotion.full.delayCallout);
    await tester.pumpAndSettle();
    expect(preview, findsNothing, reason: 'another owner: a pending open is cancelled');
  });

  for (final leaving in <bool>[false, true]) {
    testWidgets(
      'a new owner takes ${leaving ? 'a flyout that plays its exit' : 'an open flyout'} away at once, with its '
      'calm hold; the pin and the width stay, and only a click brings it back',
      (tester) async {
        final rig = _Rig()..inspectorOwner = Object();
        await _pump(tester, rig);
        useShellWindow(tester, const Size(1000, 900));
        await tester.pumpAndSettle();
        final ShellController controller = rig.controller..panelWidth = 280;
        final Finder flyout = find.byType(PinnedPanel);
        await tester.tap(_button('undo'));
        await tester.pumpAndSettle();
        expect(flyout, findsOneWidget);

        await tester.pumpWidget(rig.shell());
        await tester.pumpAndSettle();
        expect(flyout, findsOneWidget, reason: 'the same owner: a rebuild keeps the flyout');
        expect(controller.calm.held, isTrue);

        if (leaving) {
          controller.closeFlyout();
          await _ms(tester, 50);
          expect(flyout, findsOneWidget, reason: 'its exit plays');
        }
        rig.inspectorOwner = Object();
        await tester.pumpWidget(rig.shell());
        expect(flyout, findsNothing, reason: "another owner: the old one's models are gone, so no exit");
        expect(controller.flyoutOpen, isFalse);
        expect(controller.calm.held, isFalse);
        expect((controller.pinnedId, controller.panelWidth), ('undo', 280));
        await tester.pumpAndSettle();
        expect(flyout, findsNothing);

        await tester.tap(_button('undo'));
        await tester.pumpAndSettle();
        expect(flyout, findsOneWidget);
      },
    );
  }

  testWidgets(
    'the @ pill goes while the flyout is open: faded, no click, no Tab stop, not in the semantics; it is back '
    'after the flyout closed',
    (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      var presses = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final rig = _Rig()..pillContent = ZsButton(label: 'Working copy', focusNode: focus, onPressed: () => presses++);
      await _pump(tester, rig);
      useShellWindow(tester, const Size(1000, 900));
      await tester.pumpAndSettle();
      final Offset pill = tester.getCenter(find.byKey(_pill));
      // The tree VoiceOver reads: a widget's own node outlives its exclusion.
      final SemanticsFinder spoken = find.semantics.byLabel('Working copy');

      /// Whether Tab reaches the pill in one round from the rail's first button.
      Future<bool> tabReachesPill() async {
        final Finder button = find.descendant(of: _button('bookmarks'), matching: find.byType(MouseRegion)).last;
        final FocusNode start = Focus.of(tester.element(button))..requestFocus();
        await tester.pump();
        expect(start.hasPrimaryFocus, isTrue);
        for (var presses = 0; presses < 50; presses++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          if (focus.hasFocus || start.hasPrimaryFocus) {
            return focus.hasFocus;
          }
        }
        fail('50 Tabs reached neither the pill nor the first rail button again');
      }

      Future<void> expectPill({required bool there}) async {
        expect(_fade(tester, _pill), there ? 1 : 0);
        expect(spoken, there ? findsOne : findsNothing);
        expect(await tabReachesPill(), there);
        presses = 0;
        await tester.tapAt(pill);
        await tester.pumpAndSettle();
        expect(presses, there ? 1 : 0);
      }

      await expectPill(there: true);
      rig.controller.activate('undo');
      await tester.pump();
      expect(_fade(tester, _pill), 1);
      expect(spoken, findsNothing, reason: 'VoiceOver loses it at once, not once it has faded');
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(PinnedPanel)).contains(pill), isTrue, reason: 'the flyout covers its place');
      await expectPill(there: false);
      expect(rig.controller.flyoutOpen, isTrue);

      rig.controller.closeFlyout();
      await tester.pumpAndSettle();
      await expectPill(there: true);
      semantics.dispose();
    },
  );

  testWidgets('during calm scrolling the faded @ pill keeps its focus and stays in the semantics', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    // The app's own pill: its semantics lie outside its glass, which drops those of its content at opacity 0.
    final rig = _Rig()..pill = AtPill(key: _pill, direction: GraphDirection.down, onPressed: () {});
    await _pump(tester, rig);
    await tester.pumpAndSettle();
    final FocusNode focus = Focus.of(
      tester.element(find.descendant(of: find.byKey(_pill), matching: find.byType(ZsSurface))),
    )..requestFocus();
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    await _wheel(tester, 40);
    await _ms(tester, 200);
    expect(rig.controller.calm.value.calm, isTrue);
    expect(_fade(tester, _pill), 0);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.semantics.byLabel('Working copy, below'), findsOne);
    await _ms(tester, 1100);
    semantics.dispose();
  });

  testWidgets(
    'a flyout that opens while the @ pill has focus closes on Esc, also when focus was in the inspector before',
    (tester) async {
      final inspector = FocusNode();
      final pill = FocusNode();
      addTearDown(inspector.dispose);
      addTearDown(pill.dispose);
      var inspectorEscapes = 0;
      // As the app's inspector: it takes Esc for itself.
      KeyEventResult onInspectorKey(FocusNode _, KeyEvent event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
          inspectorEscapes++;
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      }

      final rig = _Rig()
        ..pillContent = ZsButton(label: 'Working copy', focusNode: pill, onPressed: () {})
        ..inspectorContent = Focus(
          focusNode: inspector,
          onKeyEvent: onInspectorKey,
          child: const SizedBox.expand(),
        );
      await _pump(tester, rig);
      useShellWindow(tester, const Size(1000, 900));
      await tester.pumpAndSettle();
      inspector.requestFocus();
      await tester.pump();
      pill.requestFocus();
      await tester.pump();
      expect(pill.hasPrimaryFocus, isTrue);

      rig.controller.activate('undo');
      await tester.pumpAndSettle();
      expect(rig.controller.flyoutOpen, isTrue);
      expect(pill.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect((rig.controller.flyoutOpen, inspectorEscapes), (false, 0));
    },
  );

  testWidgets("Tab goes through the inspector's controls to its edge, then to the @ pill; also after other content and "
      'after it was closed and opened', (tester) async {
    Widget content(String name) => Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        for (var i = 0; i < 3; i++) ZsButton(label: '$name $i', identifier: '$name-$i', onPressed: () {}),
      ],
    );
    final rig = _Rig()
      ..pillContent = ZsButton(label: 'Working copy', identifier: 'pill', onPressed: () {})
      ..inspectorContent = content('first');
    await _pump(tester, rig);
    await tester.pumpAndSettle();
    await expectTabWalk(tester, 'first-0', <String>['first-1', 'first-2', 'inspector-edge', 'pill']);

    rig.inspectorContent = KeyedSubtree(key: UniqueKey(), child: content('second'));
    await tester.pumpWidget(rig.shell());
    await tester.pumpAndSettle();
    await expectTabWalk(tester, 'second-0', <String>['second-1', 'second-2', 'inspector-edge', 'pill']);

    rig.inspector = false;
    await tester.pumpWidget(rig.shell());
    await tester.pumpAndSettle();
    rig.inspector = true;
    await tester.pumpWidget(rig.shell());
    await tester.pumpAndSettle();
    await expectTabWalk(tester, 'second-0', <String>['second-1', 'second-2', 'inspector-edge', 'pill']);
  });

  testWidgets('↓ and ↑ in the inspector return to the control they came from, also after the shell rebuilt', (
    tester,
  ) async {
    Widget button(String name) => ZsButton(label: name, identifier: name, onPressed: () {});
    final rig = _Rig()
      ..inspectorContent = Column(
        children: <Widget>[
          Row(children: <Widget>[button('left'), button('right')]),
          SizedBox(width: double.infinity, child: button('below')),
        ],
      );
    await _pump(tester, rig);
    // `right` is nearer to the middle of `below`: without the history, ↑ would go there.
    await tabTo(tester, 'left');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focusedIdentifier(), 'below');
    await tester.pumpWidget(rig.shell());
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focusedIdentifier(), 'left');
  });

  testWidgets('Tab goes from island to island: the panel, the View island, the rail, the inspector, the @ pill, and '
      'around', (tester) async {
    Widget button(String name) => ZsButton(label: name, identifier: name, onPressed: () {});
    final rig = _Rig()
      ..pillContent = button('pill')
      ..viewContent = SizedBox(key: _view, width: 300, child: button('view'))
      ..inspectorContent = Align(alignment: Alignment.topCenter, child: button('inspector'));
    await _pump(tester, rig);
    rig.controller.activate('bookmarks');
    await tester.pumpAndSettle();
    await expectTabWalk(tester, 'panel-close', <String>[
      'panel-edge',
      'view',
      'rail-bookmarks',
      'rail-undo',
      'inspector',
      'inspector-edge',
      'pill',
      'panel-close',
    ]);
  });

  testWidgets('a toast shows above the open flyout, and its button works', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    var undone = 0;
    final rig = _Rig(toast: true)..toastContent = ZsButton(label: 'Undo it', onPressed: () => undone++);
    await _pump(tester, rig);
    useShellWindow(tester, const Size(1000, 900));
    await tester.pumpAndSettle();
    rig.controller.activate('undo');
    await tester.pumpAndSettle();
    final Offset toast = tester.getCenter(find.text('Undo it'));
    expect(tester.getRect(find.byType(PinnedPanel)).contains(toast), isTrue);
    expect(_fade(tester, _toast), 1);
    expect(find.semantics.byLabel('Undo it'), findsOne);
    await tester.tapAt(toast);
    await tester.pumpAndSettle();
    expect(undone, 1);
    semantics.dispose();
  });

  group('the inspector (Story 10.8)', () {
    Rect island(WidgetTester tester) =>
        tester.getRect(find.ancestor(of: find.byKey(_inspector), matching: find.byType(ZsIsland)));

    testWidgets('sits at top 68, right 12, 12 above the bottom, with its edge on its left side', (tester) async {
      final rig = _Rig(minimap: false);
      await _pump(tester, rig);
      await tester.pumpAndSettle();
      expect(island(tester), const Rect.fromLTRB(1440 - 12 - 460, 68, 1440 - 12, 900 - 12));
      final Finder inspectorEdge = _edge('inspector-edge');
      final Rect edge = tester.getRect(inspectorEdge);
      expect(edge.left, 1440 - 12 - 460 - 7, reason: '7 in the gap, 3 over the island');
      expect(edge.width, 10);
      expect(tester.widget<ZsResizeEdge>(inspectorEdge).side, ZsResizeSide.left);
    });

    testWidgets('a drag on its edge sets the width from 380 to where 320 of graph remain (no 720 maximum), commits on '
        'release; double-click is 460', (
      tester,
    ) async {
      final rig = _Rig(minimap: false);
      await _pump(tester, rig);
      final commits = <double>[];
      final ShellController controller = rig.controller..onInspectorWidthCommitted = commits.add;
      final Finder inspectorEdge = _edge('inspector-edge');
      await tester.pumpAndSettle();
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(inspectorEdge),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-60, 0));
      await tester.pump();
      expect(controller.inspectorWidth, 520, reason: 'dragging left widens it');
      expect(island(tester).width, 520);
      await drag.moveBy(const Offset(-900, 0));
      await tester.pump();
      expect(controller.inspectorWidth, 1440 - 76 - 24 - 320);
      await drag.moveBy(const Offset(2000, 0));
      await tester.pump();
      expect(controller.inspectorWidth, 380);
      expect(commits, isEmpty);
      await drag.up();
      await tester.pump();
      expect(commits, <double>[380]);
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(inspectorEdge, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(inspectorEdge, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(controller.inspectorWidth, 460);
      expect(commits.last, 460);
    });

    testWidgets('a narrow window stops the drag where 320 px of graph stay', (tester) async {
      final rig = _Rig(minimap: false);
      await _pump(tester, rig);
      useShellWindow(tester, const Size(1000, 900));
      await tester.pumpAndSettle();
      final Finder inspectorEdge = _edge('inspector-edge');
      expect(tester.widget<ZsResizeEdge>(inspectorEdge).max, 1000 - 76 - 24 - 320);
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(inspectorEdge),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-400, 0));
      await tester.pump();
      expect(rig.controller.inspectorWidth, 580);
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('keys on the edge: ← 10 wider, ⇧← 50, Home 380, End the graph limit, ↩ 460', (tester) async {
      final rig = _Rig(minimap: false);
      await _pump(tester, rig);
      final ShellController controller = rig.controller;
      await tester.pumpAndSettle();
      final Element inner = tester.element(
        find.descendant(of: _edge('inspector-edge'), matching: find.byType(MouseRegion)).last,
      );
      Focus.of(inner).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(controller.inspectorWidth, 470);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(controller.inspectorWidth, 520);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(controller.inspectorWidth, 380);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(controller.inspectorWidth, 1440 - 76 - 24 - 320);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller.inspectorWidth, 460);
    });

    testWidgets('closing during an edge drag ends the drag: no edge dragging, calm released (I3)', (tester) async {
      final rig = _Rig(minimap: false);
      await _pump(tester, rig);
      final ShellController controller = rig.controller;
      final CalmController calm = controller.calm;
      await tester.pumpAndSettle();
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(_edge('inspector-edge')),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-20, 0));
      await tester.pump();
      expect(controller.edgeDragging, isTrue);
      expect(calm.held, isTrue);
      rig.inspector = false;
      await tester.pumpWidget(rig.shell());
      await tester.pump();
      expect(_edge('inspector-edge'), findsNothing, reason: 'the edge goes as the exit starts');
      expect(controller.edgeDragging, isFalse);
      expect(calm.held, isFalse);
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('enters with a fade and a 12 px slide over 200 ms; the exit keeps it until the fade is done', (
      tester,
    ) async {
      final rig = _Rig(minimap: false)..inspector = false;
      await _pump(tester, rig);
      rig.inspector = true;
      final Widget withInspector = rig.shell();
      await tester.pumpWidget(withInspector);
      const double rest = 1440 - 12 - 460;
      final Matcher midFade = allOf(greaterThan(0), lessThan(1));
      expect(_fade(tester, _inspector), 0);
      final Rect islandEntering = island(tester);
      expect(islandEntering.left, rest + 12);
      await _ms(tester, 100);
      expect(_fade(tester, _inspector), midFade);
      await _ms(tester, 110);
      expect(_fade(tester, _inspector), 1);
      final Rect islandEntered = island(tester);
      expect(islandEntered.left, rest);

      rig.inspector = false;
      final Widget withoutInspector = rig.shell();
      await tester.pumpWidget(withoutInspector);
      await _ms(tester, 90);
      final Finder inspector = find.byKey(_inspector);
      expect(inspector, findsOneWidget, reason: 'kept for the exit');
      expect(_fade(tester, _inspector), midFade);
      expect(_ignored(tester, _inspector), isTrue);
      await _ms(tester, 100);
      await tester.pump();
      expect(inspector, findsNothing);
    });

    testWidgets("the exit plays while the inspector's owner stays; under a new owner it goes at once", (tester) async {
      final rig = _Rig(minimap: false)..inspectorOwner = Object();
      await _pump(tester, rig);
      final Finder inspector = find.byKey(_inspector);
      expect(inspector, findsOneWidget);

      rig.inspector = false;
      await tester.pumpWidget(rig.shell());
      await _ms(tester, 90);
      expect(inspector, findsOneWidget, reason: 'the same owner: kept for the exit');
      await _ms(tester, 100);
      await tester.pump();
      expect(inspector, findsNothing);

      rig.inspector = true;
      await tester.pumpWidget(rig.shell());
      await _ms(tester, 250);
      expect(inspector, findsOneWidget);
      rig
        ..inspector = false
        ..inspectorOwner = Object();
      await tester.pumpWidget(rig.shell());
      expect(inspector, findsNothing, reason: "another owner: the old one's models are gone, so no exit");
    });

    testWidgets('under reduce motion it fades in and out without a slide', (tester) async {
      final rig = _Rig(minimap: false)..inspector = false;
      const appearance = ZsAppearance(reduceMotion: true);
      await _pump(tester, rig, appearance: appearance);
      rig.inspector = true;
      final Widget withInspector = rig.shell(appearance: appearance);
      await tester.pumpWidget(withInspector);
      const double rest = 1440 - 12 - 460;
      await _ms(tester, 100);
      expect(_fade(tester, _inspector), allOf(greaterThan(0), lessThan(1)));
      final Rect islandEntering = island(tester);
      expect(islandEntering.left, rest);
      await tester.pumpAndSettle();
      rig.inspector = false;
      final Widget withoutInspector = rig.shell(appearance: appearance);
      await tester.pumpWidget(withoutInspector);
      await _ms(tester, 90);
      final Rect islandLeaving = island(tester);
      expect(islandLeaving.left, rest);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('ShellScope.maybeOf finds the controller in a slot and nothing outside a shell', (tester) async {
    final rig = _Rig();
    await _pump(tester, rig);
    final Finder place = find.byKey(_place);
    final Element placeInShell = tester.element(place);
    expect(ShellScope.maybeOf(placeInShell), same(rig.controller));

    await tester.pumpWidget(const SizedBox(key: _place));
    final Element placeOutsideShell = tester.element(place);
    expect(ShellScope.maybeOf(placeOutsideShell), isNull);
  });
}

Future<void> _ms(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

Finder _button(String id) =>
    find.byWidgetPredicate((widget) => widget is ZsIconButton && widget.identifier == 'rail-$id');

/// The shell's test rig: every slot a demo, the graph a scrollable that records the insets it reads.
class _Rig {
  _Rig({this.minimap = true, this.toast = false, this.stale = false}) {
    controller = ShellController(onPanelWidthCommitted: commits.add);
  }

  late final ShellController controller;
  final scroll = ScrollController();
  final minimapWidth = ValueNotifier<double>(134);
  final commits = <double>[];
  final insets = <GraphInsets>[];
  var presses = 0;

  var inspector = true;
  bool minimap;
  var atPill = true;
  bool toast;
  bool stale;

  /// Put into the inspector slot when set (a focused text field there pins the inspector).
  Widget? inspectorContent;

  /// Passed as the inspector's owner.
  Object? inspectorOwner;

  /// Put into the View slot when set.
  Widget? viewContent;

  /// Stands in for the demo @ pill when set.
  Widget? pill;

  /// Put into the @ pill and the toast when set.
  Widget? pillContent;
  Widget? toastContent;

  void dispose() {
    controller.dispose();
    scroll.dispose();
    minimapWidth.dispose();
  }

  Widget shell({ZsAppearance appearance = const ZsAppearance()}) => shellHost(
    FloatingShell(
      controller: controller,
      railItems: demoRailItems,
      graph: Builder(
        builder: (context) {
          insets.add(ShellScope.insetsOf(context));
          return Listener(
            key: _graph,
            onPointerDown: (_) => presses++,
            child: ListView.builder(
              controller: scroll,
              itemCount: 200,
              itemExtent: 40,
              itemBuilder: (context, i) => Text('row $i'),
            ),
          );
        },
      ),
      projectCapsule: _island(_place, 160),
      view: viewContent ?? const SizedBox(key: _view, width: 300, height: 20),
      syncGroup: _island(_sync, 80),
      newChange: _island(_newChange, 80),
      inspector: inspector
          ? ZsIsland(
              shape: ZsIslandShape.panel,
              child: SizedBox.expand(key: _inspector, child: inspectorContent),
            )
          : null,
      inspectorOwner: inspectorOwner,
      minimap: minimap
          ? const ZsGlass(
              radius: 14,
              fill: ZsGlassFill.strong,
              blur: ZsGlassBlur.strong,
              child: SizedBox.expand(key: _minimap),
            )
          : null,
      minimapWidth: minimapWidth,
      atPill: atPill ? pill ?? _island(_pill, pillContent == null ? 60 : 200, child: pillContent) : null,
      toast: toast ? _island(_toast, 200, child: toastContent) : null,
      staleNotice: stale ? _island(_stale, 240) : null,
    ),
    appearance: appearance,
  );
}

/// A glass bar island of [width] around [child], keyed [key].
Widget _island(Key key, double width, {Widget? child}) => ZsIsland(
  child: SizedBox(key: key, width: width, height: 20, child: child),
);

Future<_Rig> _pump(WidgetTester tester, _Rig rig, {ZsAppearance appearance = const ZsAppearance()}) async {
  useShellWindow(tester);
  addTearDown(rig.dispose);
  await tester.pumpWidget(rig.shell(appearance: appearance));
  return rig;
}

/// A mouse wheel over the graph's empty middle, then the frame that reacts to it (an animation it starts begins
/// there).
Future<void> _wheel(WidgetTester tester, double dy, {Offset at = const Offset(700, 500)}) async {
  // A device of its own, so a wheel never collides with a test's drag gesture.
  final pointer = TestPointer(9, PointerDeviceKind.mouse, 9);
  await tester.sendEventToBinding(pointer.addPointer(location: at));
  await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
  await tester.sendEventToBinding(pointer.removePointer());
  await tester.pump();
}

Finder _edge(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsResizeEdge && widget.identifier == identifier);

/// The minimap card's width: the glass around the demo minimap.
double _cardWidth(WidgetTester tester) =>
    tester.getSize(find.ancestor(of: find.byKey(_minimap), matching: find.byType(ZsGlass))).width;

double _fade(WidgetTester tester, Key key) => ZsFade.of(tester.element(find.byKey(key, skipOffstage: false)));

/// Every slot that steps aside, with the drift it takes.
const _aside = <(Key, Offset)>[
  (_place, Offset(0, -6)),
  (_view, Offset(0, -6)),
  (_sync, Offset(0, -6)),
  (_newChange, Offset(0, -6)),
  (_inspector, Offset(16, 0)),
];

bool _ignored(WidgetTester tester, Key key) => tester
    .widgetList<IgnorePointer>(find.ancestor(of: find.byKey(key), matching: find.byType(IgnorePointer)))
    .any((widget) => widget.ignoring);
