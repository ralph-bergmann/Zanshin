// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/shell/calm_controller.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/graph_insets.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_scope.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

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

Future<void> _ms(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

Finder _button(String id) =>
    find.byWidgetPredicate((widget) => widget is ZsIconButton && widget.identifier == 'rail-$id');

/// A glass bar island of [width] around nothing, keyed [key].
Widget _island(Key key, double width) => ZsIsland(
  child: SizedBox(key: key, width: width, height: 20),
);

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

  /// Put into the View slot when set.
  Widget? viewContent;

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
      minimap: minimap
          ? const ZsGlass(
              radius: 14,
              fill: ZsGlassFill.strong,
              blur: ZsGlassBlur.strong,
              child: SizedBox.expand(key: _minimap),
            )
          : null,
      minimapWidth: minimapWidth,
      atPill: atPill ? _island(_pill, 60) : null,
      toast: toast ? _island(_toast, 200) : null,
      staleNotice: stale ? _island(_stale, 240) : null,
    ),
    appearance: appearance,
  );
}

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

bool _ignored(WidgetTester tester, Key key) => tester
    .widgetList<IgnorePointer>(find.ancestor(of: find.byKey(key), matching: find.byType(IgnorePointer)))
    .any((widget) => widget.ignoring);

/// Every slot that steps aside, with the drift it takes.
const _aside = <(Key, Offset)>[
  (_place, Offset(0, -6)),
  (_view, Offset(0, -6)),
  (_sync, Offset(0, -6)),
  (_newChange, Offset(0, -6)),
  (_inspector, Offset(16, 0)),
];

void main() {
  setUpIconRegistry();
  setUp(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional);
  tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

  testWidgets('31 px of wheel: the groups fade and drift within 180 ms, and return 650 ms later over 340 after 60', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, _Rig());
    final CalmController calm = rig.controller.calm;
    rig.controller.activate('bookmarks');
    // ignore: prefer-moving-to-variable, settles again after a state change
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
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
  });

  testWidgets('the toast and the stale notice stay while the chrome steps aside', (tester) async {
    final _Rig rig = await _pump(tester, _Rig(toast: true, stale: true));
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
    final _Rig rig = await _pump(tester, _Rig());
    final CalmController calm = rig.controller.calm;
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    final trackpad = TestPointer(2, PointerDeviceKind.trackpad);
    // ignore: prefer-moving-to-variable, each call starts a new trackpad gesture
    await tester.sendEventToBinding(trackpad.panZoomStart(const Offset(700, 500)));
    await tester.sendEventToBinding(
      trackpad.panZoomUpdate(const Offset(700, 500), pan: const Offset(0, 20), scale: 1.5),
    );
    await tester.sendEventToBinding(trackpad.panZoomUpdate(const Offset(700, 500), pan: const Offset(0, 60), scale: 2));
    // ignore: prefer-moving-to-variable, each call ends the current trackpad gesture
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
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    expect(rig.scroll.offset, 2000);
    final bool calmAfterProgrammaticScroll = calm.value.calm;
    expect(calmAfterProgrammaticScroll, isFalse, reason: 'a programmatic scroll is never counted');

    // ignore: prefer-moving-to-variable, each call starts a new trackpad gesture
    await tester.sendEventToBinding(trackpad.panZoomStart(const Offset(700, 500)));
    await tester.sendEventToBinding(trackpad.panZoomUpdate(const Offset(700, 500), pan: const Offset(0, 31)));
    await tester.pump();
    final bool calmAfterPan = calm.value.calm;
    expect(calmAfterPan, isTrue);
    // ignore: prefer-moving-to-variable, each call ends the current trackpad gesture
    await tester.sendEventToBinding(trackpad.panZoomEnd());
    await _ms(tester, 1100);
  });

  testWidgets(
    'blocking states: Hide controls off, an open preview, the flyout, a surface, an edge drag, an item drag',
    (tester) async {
      final _Rig rig = await _pump(tester, _Rig());
      // ignore: prefer-moving-to-variable, settles again after a state change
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
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      shell.activate('undo');
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      expect(shell.flyoutOpen, isTrue);
      await expectStill('the flyout');
      shell.unpin();
      useShellWindow(tester);
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();

      final CalmHold menu = shell.openSurface();
      await expectStill('an open menu');
      menu.release();

      shell.activate('bookmarks');
      // ignore: prefer-moving-to-variable, settles again after a state change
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
    final _Rig rig = await _pump(tester, _Rig(), appearance: const ZsAppearance(reduceMotion: true));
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
        await _pump(tester, _Rig(), appearance: ZsAppearance(reduceMotion: reduce));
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
    await _pump(tester, _Rig());
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    final Finder minimap = find.byKey(_minimap);
    expect(minimap, findsNothing, reason: 'hidden behind the inspector, it is offstage');

    await _wheel(tester, 40);
    await tester.pump();
    await _ms(tester, 16);
    expect(minimap, findsOneWidget, reason: 'it comes forward during calm');

    // Calm ends on a timer, which settling alone does not advance.
    await _ms(tester, 1100);
    // ignore: prefer-moving-to-variable, settles again after a state change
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
    final _Rig rig = await _pump(tester, _Rig(minimap: false));
    rig.controller.activate('bookmarks');
    // ignore: prefer-moving-to-variable, settles again after a state change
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
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
  });

  testWidgets('a keyboard-focused panel edge fades with its group while the chrome steps aside', (tester) async {
    final _Rig rig = await _pump(tester, _Rig());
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
    final _Rig rig = await _pump(tester, _Rig());
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(600, 400), const Offset(40, -40));
    expect(rig.presses, 1);
    expect(rig.scroll.offset, greaterThan(0), reason: 'the graph pans');
    await tester.dragFrom(tester.getCenter(find.byKey(_inspector)), const Offset(40, 40));
    await tester.dragFrom(tester.getCenter(find.byKey(_place)), const Offset(0, 40));
    expect(rig.presses, 1);
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
  });

  testWidgets('insets: top 68 (also in full screen), left 76 or with the panel, right by inspector or minimap', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, _Rig(minimap: false));
    expect(
      rig.insets.last,
      const GraphInsets(top: 68, left: 76, right: 484, bottom: 12, inspectorWidth: 460, minimapWidth: 0),
    );
    rig.controller.activate('bookmarks');
    // ignore: prefer-moving-to-variable, settles again after a state change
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
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
  });

  for (final reduce in <bool>[false, true]) {
    testWidgets(
      'the minimap card takes the graph\'s width, the right inset follows, the card animates over 200 ms'
      '${reduce ? ' (at once under reduce motion)' : ''} (Story 10.31)',
      (tester) async {
        final _Rig rig = await _pump(tester, _Rig()..inspector = false, appearance: ZsAppearance(reduceMotion: reduce));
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

      final _Rig rig = await _pump(tester, _Rig());
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      rig.controller.activate('bookmarks');
      await _ms(tester, 100);
      expectNoFadedFilter('the panel entrance');
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      await _wheel(tester, 40);
      await _ms(tester, 90);
      expectNoFadedFilter('calm');
      await _ms(tester, 1100);
      useShellWindow(tester, const Size(1000, 900));
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      rig.controller
        ..unpin()
        ..activate('undo');
      await _ms(tester, 100);
      expect(rig.controller.flyoutOpen, isTrue);
      expectNoFadedFilter('the flyout');
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
    },
  );

  testWidgets('with a pinned panel, the flyout, a preview and glass in every slot the nesting check stays quiet', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, _Rig(toast: true, stale: true));
    rig.controller.activate('bookmarks');
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    rig.controller.railEnter('undo');
    await _ms(tester, 90);
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    expect(find.byType(RailPreview), findsOneWidget);
    expect(tester.takeException(), isNull);
    useShellWindow(tester, const Size(1000, 900));
    rig.controller.closePreview();
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    rig.controller.activate('undo');
    // ignore: prefer-moving-to-variable, settles again after a state change
    await tester.pumpAndSettle();
    expect(rig.controller.flyoutOpen, isTrue);
    expect(tester.takeException(), isNull);
  });

  group('the inspector (Story 10.8)', () {
    Rect island(WidgetTester tester) =>
        tester.getRect(find.ancestor(of: find.byKey(_inspector), matching: find.byType(ZsIsland)));

    testWidgets('sits at top 68, right 12, 12 above the bottom, with its edge on its left side', (tester) async {
      await _pump(tester, _Rig(minimap: false));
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
      final _Rig rig = await _pump(tester, _Rig(minimap: false));
      final commits = <double>[];
      final ShellController controller = rig.controller..onInspectorWidthCommitted = commits.add;
      final Finder inspectorEdge = _edge('inspector-edge');
      // ignore: prefer-moving-to-variable, settles again after a state change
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
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      expect(controller.inspectorWidth, 460);
      expect(commits.last, 460);
    });

    testWidgets('a narrow window stops the drag where 320 px of graph stay', (tester) async {
      final _Rig rig = await _pump(tester, _Rig(minimap: false));
      useShellWindow(tester, const Size(1000, 900));
      // ignore: prefer-moving-to-variable, settles again after a state change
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
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
    });

    testWidgets('keys on the edge: ← 10 wider, ⇧← 50, Home 380, End the graph limit, ↩ 460', (tester) async {
      final _Rig rig = await _pump(tester, _Rig(minimap: false));
      final ShellController controller = rig.controller;
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      final Element inner = tester.element(
        find.descendant(of: _edge('inspector-edge'), matching: find.byType(MouseRegion)).last,
      );
      Focus.of(inner).requestFocus();
      await tester.pump();
      // ignore: prefer-moving-to-variable, presses the key again after a state change
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(controller.inspectorWidth, 470);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      // ignore: prefer-moving-to-variable, presses the key again after a state change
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
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      expect(controller.inspectorWidth, 460);
    });

    testWidgets('closing during an edge drag ends the drag: no edge dragging, calm released (I3)', (tester) async {
      final _Rig rig = await _pump(tester, _Rig(minimap: false));
      final ShellController controller = rig.controller;
      final CalmController calm = controller.calm;
      // ignore: prefer-moving-to-variable, settles again after a state change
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
      // ignore: prefer-moving-to-variable, settles again after a state change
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
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
      rig.inspector = false;
      final Widget withoutInspector = rig.shell(appearance: appearance);
      await tester.pumpWidget(withoutInspector);
      await _ms(tester, 90);
      final Rect islandLeaving = island(tester);
      expect(islandLeaving.left, rest);
      // ignore: prefer-moving-to-variable, settles again after a state change
      await tester.pumpAndSettle();
    });
  });

  testWidgets('ShellScope.maybeOf finds the controller in a slot and nothing outside a shell', (tester) async {
    final _Rig rig = await _pump(tester, _Rig());
    final Finder place = find.byKey(_place);
    final Element placeInShell = tester.element(place);
    expect(ShellScope.maybeOf(placeInShell), same(rig.controller));

    await tester.pumpWidget(const SizedBox(key: _place));
    final Element placeOutsideShell = tester.element(place);
    expect(ShellScope.maybeOf(placeOutsideShell), isNull);
  });
}
