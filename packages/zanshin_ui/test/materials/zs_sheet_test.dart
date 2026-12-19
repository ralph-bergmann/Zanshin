// SPDX-License-Identifier: MIT

import 'dart:ui' show Scene, SemanticsUpdate;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_shell/zanshin_shell.dart' show WindowDragArea;
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_elevation.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/design/zs_root.dart';
import 'package:zanshin_ui/src/materials/zs_island.dart';
import 'package:zanshin_ui/src/materials/zs_sheet.dart';
import 'package:zanshin_ui/src/materials/zs_sheet_window_scope.dart';
import 'package:zanshin_ui/src/materials/zs_surface.dart';
import 'package:zanshin_ui/src/materials/zs_surface_transition.dart';

import '../helpers/material_paints.dart';
import '../helpers/zs_host.dart';

void main() {
  testWidgets('the scrim fades in over 160 ms and out over 180 ms, and the sheet takes 220 and 180', (tester) async {
    var closed = 0;
    Widget sheet({bool closing = false}) => _window(
      ZsSheet(
        semanticLabel: 'Sheet',
        onCancel: () {},
        closing: closing,
        onClosed: () => closed++,
        child: const SizedBox(width: 300, height: 200),
      ),
    );
    await tester.pumpWidget(sheet());
    expect(_scrimOpacity(tester), 0);
    await _pumpMs(tester, 80);
    expect(_scrimOpacity(tester), closeTo(ZsMotion.full.easeState.transform(.5), 1e-6), reason: 'the state curve');
    await _pumpMs(tester, 79);
    expect(_scrimOpacity(tester), lessThan(1));
    await _pumpMs(tester, 1);
    expect(_scrimOpacity(tester), 1);
    final ZsSurfaceTransition transition = tester.widget<ZsSurfaceTransition>(find.byType(ZsSurfaceTransition));
    expect(transition.motion, ZsSurfaceMotion.sheet, reason: 'the sheet enters as the sheet motion (220 ms)');
    await _pumpMs(tester, 60);

    await tester.pumpWidget(sheet(closing: true));
    expect(_scrimOpacity(tester), 1);
    await _pumpMs(tester, 90);
    expect(_scrimOpacity(tester), closeTo(1 - ZsMotion.full.easeExit.transform(.5), 1e-6), reason: 'the exit curve');
    await _pumpMs(tester, 89);
    expect(_scrimOpacity(tester), greaterThan(0));
    expect(closed, 0);
    await _pumpMs(tester, 1);
    expect(_scrimOpacity(tester), 0);
    expect(closed, 1);
  });

  testWidgets('under reduce motion the scrim still fades over 160 and 180 ms', (tester) async {
    Widget sheet({bool closing = false}) => _window(
      ZsSheet(
        semanticLabel: 'Sheet',
        onCancel: () {},
        closing: closing,
        child: const SizedBox(width: 300, height: 200),
      ),
      appearance: const ZsAppearance(reduceMotion: true),
    );
    await tester.pumpWidget(sheet());
    await _pumpMs(tester, 80);
    final Matcher midway = allOf(greaterThan(0), lessThan(1));
    expect(_scrimOpacity(tester), midway);
    await _pumpMs(tester, 80);
    expect(_scrimOpacity(tester), 1);
    await tester.pumpWidget(sheet(closing: true));
    await _pumpMs(tester, 90);
    expect(_scrimOpacity(tester), midway);
    await _pumpMs(tester, 90);
    expect(_scrimOpacity(tester), 0);
  });

  for (final ZsTheme theme in ZsTheme.values) {
    testWidgets('on ${theme.name} the scrim dims and does not blur, the islands beneath keep theirs', (tester) async {
      await tester.pumpWidget(
        _window(
          ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: const SizedBox(width: 300, height: 200)),
          beneath: const <Widget>[ZsIsland(child: SizedBox(width: 100, height: 20))],
          appearance: ZsAppearance(theme: theme),
        ),
      );
      await tester.pumpAndSettle();
      final Finder backdrop = find.byType(BackdropFilter);
      expect(find.descendant(of: find.byType(ZsSheet), matching: backdrop), findsNothing);
      expect(find.descendant(of: find.byType(ZsIsland), matching: backdrop), findsOneWidget);
      expect(_scrimOpacity(tester), 1);
    });
  }

  testWidgets('a tap on the scrim does nothing and reaches nothing beneath', (tester) async {
    var taps = 0;
    var cancels = 0;
    await tester.pumpWidget(
      _window(
        ZsSheet(semanticLabel: 'Sheet', onCancel: () => cancels++, child: const SizedBox(width: 300, height: 200)),
        beneath: <Widget>[
          Positioned.fill(
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(cancels, 0);
    expect(find.byType(ZsSheet), findsOneWidget);
  });

  for (final (String state, bool busy, bool closing, int expected) in <(String, bool, bool, int)>[
    ('open', false, false, 1),
    ('busy', true, false, 0),
    ('closing', false, true, 0),
  ]) {
    testWidgets('Esc on a $state sheet cancels $expected times', (tester) async {
      final [FocusNode a] = _nodes(1);
      var cancels = 0;
      Widget sheet({required bool closing}) => _window(
        ZsSheet(
          semanticLabel: 'Sheet',
          onCancel: () => cancels++,
          busy: busy,
          closing: closing,
          child: _controls(<FocusNode>[a]),
        ),
      );
      await tester.pumpWidget(sheet(closing: false));
      await tester.pumpAndSettle();
      expect(a.hasPrimaryFocus, isTrue);
      if (closing) {
        await tester.pumpWidget(sheet(closing: true));
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(cancels, expected);
    });
  }

  testWidgets('openViews holds the view while a sheet is mounted, through its exit, and drops it on dispose', (
    tester,
  ) async {
    final int view = tester.view.viewId;
    Widget sheet({bool closing = false}) =>
        _window(ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, child: const SizedBox()));
    final Set<int> viewsBefore = ZsSheet.openViews.value;
    expect(viewsBefore, isNot(contains(view)));
    await tester.pumpWidget(sheet());
    final Set<int> viewsOpen = ZsSheet.openViews.value;
    expect(viewsOpen, <int>{view});
    await tester.pumpWidget(sheet(closing: true));
    final Set<int> viewsClosing = ZsSheet.openViews.value;
    expect(viewsClosing, <int>{view});
    final Widget noSheet = _window(null);
    await tester.pumpWidget(noSheet);
    final Set<int> viewsDisposed = ZsSheet.openViews.value;
    expect(viewsDisposed, isEmpty);
    // Two sheets in one view: the first to go leaves the view counted.
    await tester.pumpWidget(
      _window(
        Stack(
          children: <Widget>[
            ZsSheet(semanticLabel: 'A', onCancel: () {}, child: const SizedBox()),
            ZsSheet(key: const ValueKey<String>('b'), semanticLabel: 'B', onCancel: () {}, child: const SizedBox()),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      _window(ZsSheet(key: const ValueKey<String>('b'), semanticLabel: 'B', onCancel: () {}, child: const SizedBox())),
    );
    final Set<int> viewsOneLeft = ZsSheet.openViews.value;
    expect(viewsOneLeft, <int>{view});
    await tester.pumpWidget(noSheet);
    final Set<int> viewsBothGone = ZsSheet.openViews.value;
    expect(viewsBothGone, isEmpty);
  });

  testWidgets('focus starts on the initial focus after the first frame', (tester) async {
    final [FocusNode a, FocusNode b, FocusNode c] = _nodes(3);
    await tester.pumpWidget(
      _window(
        ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, initialFocus: b, child: _controls(<FocusNode>[a, b, c])),
      ),
    );
    await tester.pump();
    expect(b.hasPrimaryFocus, isTrue);
  });

  testWidgets('without an initial focus, focus starts on the first control, and Tab loops inside', (tester) async {
    final [FocusNode a, FocusNode b, FocusNode c] = _nodes(3);
    final [FocusNode outside] = _nodes(1);
    await tester.pumpWidget(
      _window(
        ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: _controls(<FocusNode>[a, b, c])),
        beneath: <Widget>[_control(outside)],
      ),
    );
    await tester.pump();
    expect(a.hasPrimaryFocus, isTrue);
    c.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(a.hasPrimaryFocus, isTrue, reason: 'Tab from the last control reaches the first');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pump();
    expect(c.hasPrimaryFocus, isTrue, reason: 'Shift+Tab from the first control reaches the last');
    expect(outside.hasFocus, isFalse);
  });

  testWidgets('a sheet without a control holds focus itself, and Shift+Tab from there lands inside', (tester) async {
    final [FocusNode a, FocusNode b] = _nodes(2);
    Widget sheet(List<FocusNode> nodes) =>
        _window(ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: _controls(nodes)));
    await tester.pumpWidget(sheet(const <FocusNode>[]));
    await tester.pump();
    final FocusNode? scope = FocusManager.instance.primaryFocus;
    expect(scope, isA<FocusScopeNode>());
    expect(find.descendant(of: find.byType(ZsSheet), matching: find.byWidget(scope!.context!.widget)), findsOne);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final FocusNode? focusAfterTab = FocusManager.instance.primaryFocus;
    expect(focusAfterTab, scope, reason: 'Tab stays on the sheet');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pump();
    final FocusNode? focusAfterShiftTab = FocusManager.instance.primaryFocus;
    expect(focusAfterShiftTab, scope, reason: 'Shift+Tab stays on the sheet');

    await tester.pumpWidget(sheet(<FocusNode>[a, b]));
    final FocusNode? focusWithControls = FocusManager.instance.primaryFocus;
    expect(focusWithControls, scope);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pump();
    expect(a.hasPrimaryFocus || b.hasPrimaryFocus, isTrue);
  });

  /// The opener in one focus scope, the sheet in another that last focused [other]: there, Flutter's own fallback
  /// would focus [other], so only the sheet's own return reaches the opener (11.3 mounts sheets in its own layer).
  Widget scopes({required FocusNode opener, required FocusNode other, Widget? sheet}) => zsHost(
    SizedBox.expand(
      child: Row(
        children: <Widget>[
          FocusScope(child: _control(opener)),
          Expanded(
            child: FocusScope(
              child: Stack(children: <Widget>[_control(other), ?sheet]),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> focusOtherThenOpener(WidgetTester tester, FocusNode other, FocusNode opener) async {
    await tester.pumpWidget(scopes(opener: opener, other: other));
    other.requestFocus();
    await tester.pump();
    opener.requestFocus();
    await tester.pump();
  }

  testWidgets('focus returns to the opener when the sheet starts closing', (tester) async {
    final [FocusNode opener, FocusNode other, FocusNode a] = _nodes(3);
    Widget sheet({bool closing = false}) =>
        ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, child: _control(a));
    await focusOtherThenOpener(tester, other, opener);
    await tester.pumpWidget(scopes(opener: opener, other: other, sheet: sheet()));
    await tester.pump();
    expect(a.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(scopes(opener: opener, other: other, sheet: sheet(closing: true)));
    await tester.pump();
    expect(opener.hasPrimaryFocus, isTrue);
  });

  testWidgets('a sheet removed without closing returns focus at dispose', (tester) async {
    final [FocusNode opener, FocusNode other, FocusNode a] = _nodes(3);
    await focusOtherThenOpener(tester, other, opener);
    await tester.pumpWidget(
      scopes(
        opener: opener,
        other: other,
        sheet: ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: _control(a)),
      ),
    );
    await tester.pump();
    expect(a.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(scopes(opener: opener, other: other));
    await tester.pump();
    expect(opener.hasPrimaryFocus, isTrue);
  });

  testWidgets('an opener that is gone gets no focus back, and nothing throws', (tester) async {
    final [FocusNode opener, FocusNode a] = _nodes(2);
    Widget window({required bool withOpener, bool open = true, bool closing = false}) => _window(
      open ? ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, child: _control(a)) : null,
      beneath: <Widget>[if (withOpener) _control(opener)],
    );
    await tester.pumpWidget(window(withOpener: true, open: false));
    opener.requestFocus();
    await tester.pump();
    await tester.pumpWidget(window(withOpener: true));
    await tester.pump();
    await tester.pumpWidget(window(withOpener: false));
    await tester.pump();
    await tester.pumpWidget(window(withOpener: false, closing: true));
    await tester.pump();
    await tester.pumpWidget(window(withOpener: false, open: false));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(opener.hasFocus, isFalse);
  });

  testWidgets('VoiceOver reads the sheet as a named route and nothing beneath the scrim', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _window(
        ZsSheet(
          semanticLabel: 'Discard changes?',
          onCancel: () {},
          child: Semantics(label: 'Inside', container: true, child: const SizedBox(width: 300, height: 200)),
        ),
        beneath: <Widget>[
          Semantics(label: 'Beneath', container: true, child: const SizedBox(width: 100, height: 100)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Discard changes?')),
      isSemantics(label: 'Discard changes?', scopesRoute: true, namesRoute: true),
    );
    final labels = <String>[
      for (final SemanticsNode node in tester.semantics.simulatedAccessibilityTraversal()) node.label,
    ];
    expect(labels, contains('Inside'));
    expect(labels, isNot(contains('Beneath')));
    semantics.dispose();
  });

  testWidgets('the sheet paints the DS sheet, centred and clamped to its parent less 48', (tester) async {
    await tester.pumpWidget(
      _window(
        ZsSheet(
          semanticLabel: 'Sheet',
          onCancel: () {},
          width: 900,
          height: 300,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final Finder surface = find.descendant(of: find.byType(ZsSheet), matching: find.byType(ZsSurface));
    expect(tester.getRect(surface), const Rect.fromLTWH(24, 150, 752, 300));
    expectWithShadows(
      surface,
      surfacePaints(
        outer: outerShape(const Size(752, 300), 18),
        fill: ZsColors.night.flBgSolid,
        border: ZsColors.night.flBorder,
        drops: ZsElevation.night.shadowDialog.parts,
      ),
    );
    expect(
      surface,
      paints
        ..drrect()
        ..clipRRect(rrect: outerShape(const Size(752, 300), 18).deflate(1)),
    );
  });

  testWidgets('a closing sheet takes no focus, and a tap on the fading scrim reaches what lies beneath', (
    tester,
  ) async {
    final [FocusNode a] = _nodes(1);
    var taps = 0;
    Widget window({bool closing = false}) => _window(
      ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, child: _control(a)),
      beneath: <Widget>[
        Positioned.fill(
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
        ),
      ],
    );
    await tester.pumpWidget(window());
    await tester.pumpAndSettle();
    expect(a.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(window(closing: true));
    await _pumpMs(tester, 30);
    expect(a.hasFocus, isFalse);
    a.requestFocus();
    await tester.pump();
    expect(a.hasFocus, isFalse, reason: 'the leaving sheet takes no focus');
    await tester.tapAt(const Offset(10, 10));
    expect(taps, 1);
  });

  testWidgets('Esc cancels through the sheet own binding, without a host that maps Esc', (tester) async {
    final [FocusNode a] = _nodes(1);
    var cancels = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ZsRoot(
          appearance: const ZsAppearance(),
          child: ZsSheet(semanticLabel: 'Sheet', onCancel: () => cancels++, child: _control(a)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(a.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(cancels, 1);
  });

  testWidgets('reopening a sheet during its exit moves focus back inside and reports no close', (tester) async {
    final [FocusNode opener, FocusNode a] = _nodes(2);
    var closed = 0;
    Widget window({bool closing = false}) => _window(
      ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, onClosed: () => closed++, child: _control(a)),
      beneath: <Widget>[_control(opener)],
    );
    final Widget open = window();
    await tester.pumpWidget(open);
    await tester.pumpAndSettle();
    await tester.pumpWidget(window(closing: true));
    await _pumpMs(tester, 60);
    expect(a.hasFocus, isFalse);
    await tester.pumpWidget(open);
    await tester.pump();
    expect(a.hasPrimaryFocus, isTrue);
    await tester.pumpAndSettle();
    expect(_scrimOpacity(tester), 1);
    expect(closed, 0);
  });

  testWidgets('a sheet removed during its exit never reports closed', (tester) async {
    var closed = 0;
    Widget window({required bool closing}) => _window(
      ZsSheet(
        semanticLabel: 'Sheet',
        onCancel: () {},
        closing: closing,
        onClosed: () => closed++,
        child: const SizedBox(width: 300, height: 200),
      ),
    );
    await tester.pumpWidget(window(closing: false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(window(closing: true));
    await _pumpMs(tester, 60);
    await tester.pumpWidget(_window(null));
    await _pumpMs(tester, 500);
    expect(closed, 0);
  });

  testWidgets('a sheet reports closed once per exit, over two close and reopen cycles', (tester) async {
    var closed = 0;
    Widget window({required bool closing}) => _window(
      ZsSheet(
        semanticLabel: 'Sheet',
        onCancel: () {},
        closing: closing,
        onClosed: () => closed++,
        child: const SizedBox(width: 300, height: 200),
      ),
    );
    final Widget open = window(closing: false);
    await tester.pumpWidget(open);
    await tester.pumpAndSettle();
    for (var cycle = 1; cycle <= 2; cycle++) {
      await tester.pumpWidget(window(closing: true));
      await _pumpMs(tester, 180);
      expect(closed, cycle);
      await _pumpMs(tester, 500);
      expect(closed, cycle, reason: 'once per exit');
      await tester.pumpWidget(open);
      await tester.pumpAndSettle();
      expect(closed, cycle, reason: 'reopening reports nothing');
    }
  });

  testWidgets('once the sheet starts closing, VoiceOver reaches what lies beneath again', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    Widget window({bool closing = false}) => _window(
      ZsSheet(
        semanticLabel: 'Discard changes?',
        onCancel: () {},
        closing: closing,
        child: Semantics(label: 'Inside', container: true, child: const SizedBox(width: 300, height: 200)),
      ),
      beneath: <Widget>[
        Semantics(label: 'Opener', container: true, child: const SizedBox(width: 100, height: 100)),
      ],
    );
    List<String> labels() => <String>[
      for (final SemanticsNode node in tester.semantics.simulatedAccessibilityTraversal()) node.label,
    ];
    await tester.pumpWidget(window());
    await tester.pumpAndSettle();
    final List<String> labelsOpen = labels();
    expect(labelsOpen, isNot(contains('Opener')));
    await tester.pumpWidget(window(closing: true));
    await tester.pump();
    final List<String> labelsClosing = labels();
    expect(labelsClosing, contains('Opener'));
    expect(labelsClosing, isNot(contains('Inside')));
    expect(labelsClosing, isNot(contains('Discard changes?')));
    semantics.dispose();
  });

  testWidgets('the scrim and the sheet show the arrow cursor over a grab region', (tester) async {
    await tester.pumpWidget(
      zsHost(
        MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: SizedBox.expand(
            child: ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: const SizedBox(width: 300, height: 200)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final TestGesture gesture = await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
    await gesture.addPointer(location: const Offset(10, 10));
    addTearDown(gesture.removePointer);
    await tester.pump();
    final MouseTracker tracker = RendererBinding.instance.mouseTracker;
    final MouseCursor? overScrim = tracker.debugDeviceActiveCursor(1);
    expect(overScrim, SystemMouseCursors.basic);
    await gesture.moveTo(tester.getCenter(find.byType(ZsSurface)));
    final MouseCursor? overSheet = tracker.debugDeviceActiveCursor(1);
    expect(overSheet, SystemMouseCursors.basic);
  });

  group('under a sheet window scope', () {
    testWidgets('the panel shows in a window of its own, opened once, and nothing draws in place', (tester) async {
      final windows = _Windows();
      Widget host(String text) => _windowedHost(
        ZsSheet(semanticLabel: 'Discard changes?', onCancel: () {}, child: Text(text)),
        windows,
      );
      await tester.pumpWidget(host('first'));
      await tester.pump();
      expect(windows.opened, hasLength(1));
      final _Window window = windows.opened.single;
      expect((window.ownerView, window.title), (tester.view.viewId, 'Discard changes?'));
      expect(find.descendant(of: find.byType(ZsSheet), matching: find.byType(ZsSurface)), findsNothing);
      expect(find.descendant(of: find.byType(ZsSheet), matching: find.byType(FadeTransition)), findsNothing);
      expect(find.descendant(of: _windowArea, matching: find.text('first')), findsOneWidget);
      expect(find.descendant(of: _windowArea, matching: find.byType(ZsSurface)), findsOneWidget);

      await tester.pumpWidget(host('second'));
      await tester.pump();
      expect(
        find.descendant(of: _windowArea, matching: find.text('second')),
        findsOneWidget,
        reason: 'content follows',
      );
      expect(windows.opened, hasLength(1), reason: 'one window throughout');
    });

    testWidgets("the panel's empty space moves its window; a button keeps its press", (tester) async {
      final windows = _Windows();
      await tester.pumpWidget(
        _windowedHost(
          ZsSheet(
            semanticLabel: 'Sheet',
            onCancel: () {},
            child: SizedBox(
              width: 300,
              height: 200,
              child: Align(
                alignment: Alignment.bottomRight,
                child: GestureDetector(
                  key: const ValueKey<String>('button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: const SizedBox(width: 60, height: 30),
                ),
              ),
            ),
          ),
          windows,
        ),
      );
      await tester.pump();
      final Iterable<RenderObject> dragAreas = find
          .descendant(of: find.byType(WindowDragArea), matching: find.byType(GestureDetector))
          .evaluate()
          .map((element) => element.renderObject!);
      bool drags(Offset at) =>
          tester.hitTestOnBinding(at).path.any((entry) => dragAreas.any((area) => identical(entry.target, area)));
      final Rect panel = tester.getRect(find.descendant(of: _windowArea, matching: find.byType(ZsSurface)));
      expect(drags(panel.topLeft + const Offset(20, 20)), isTrue, reason: 'empty panel space');
      expect(drags(tester.getCenter(find.byKey(const ValueKey<String>('button')))), isFalse);
    });

    testWidgets("the panel has the sheet's size and is the dialog route VoiceOver reads", (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final windows = _Windows();
      await tester.pumpWidget(
        _windowedHost(
          ZsSheet(semanticLabel: 'Discard changes?', width: 320, height: 180, onCancel: () {}, child: const SizedBox()),
          windows,
        ),
      );
      await tester.pump();
      expect(
        tester.getSize(find.descendant(of: _windowArea, matching: find.byType(ZsSurface))),
        const Size(320, 180),
        reason: "the window takes its size from the panel's",
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Discard changes?')),
        isSemantics(label: 'Discard changes?', scopesRoute: true, namesRoute: true),
      );
      semantics.dispose();
    });

    testWidgets('the panel is the surface without border, shadow or radius', (tester) async {
      final windows = _Windows();
      await tester.pumpWidget(
        _windowedHost(ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: const SizedBox(width: 300)), windows),
      );
      await tester.pump();
      final ZsSurface surface = tester.widget<ZsSurface>(
        find.descendant(of: _windowArea, matching: find.byType(ZsSurface)),
      );
      final ZsColors colors = ZsColors.of(tester.element(_windowArea));
      expect(
        (surface.fill, surface.sheen, surface.border, surface.radius),
        (colors.flBgSolid, colors.flSheen, null, 0),
      );
      expect(surface.shadow.parts, isEmpty);
    });

    testWidgets('focus moves to the initial node once the panel is mounted; Esc there cancels', (tester) async {
      final [FocusNode a, FocusNode b] = _nodes(2);
      final windows = _Windows();
      var cancels = 0;
      await tester.pumpWidget(
        _windowedHost(
          ZsSheet(
            semanticLabel: 'Sheet',
            onCancel: () => cancels++,
            initialFocus: b,
            child: _controls(<FocusNode>[a, b]),
          ),
          windows,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.descendant(of: _windowArea, matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode == b)),
        findsOneWidget,
      );
      expect(b.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(cancels, 1);
    });

    for (final own in <bool>[true, false]) {
      testWidgets('closing ${own ? 'gives' : 'does not give'} the focus back to an opener in '
          "${own ? "the sheet's own" : 'another'} window", (tester) async {
        final [FocusNode opener, FocusNode inside] = _nodes(2);
        final windows = _Windows();
        final second = _SecondView(tester.view);
        Widget host({bool? closing}) => ViewCollection(
          views: <Widget>[
            View(
              view: tester.view,
              child: _windowedHost(
                Stack(
                  children: <Widget>[
                    if (own) _control(opener),
                    if (closing != null)
                      ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, closing: closing, child: _control(inside)),
                  ],
                ),
                windows,
              ),
            ),
            View(view: second, child: zsHost(own ? const SizedBox() : _control(opener))),
          ],
        );
        await tester.pumpWidget(host(), wrapWithView: false);
        opener.requestFocus();
        await tester.pump();
        expect(opener.hasPrimaryFocus, isTrue);
        await tester.pumpWidget(host(closing: false), wrapWithView: false);
        await tester.pump();
        expect(inside.hasPrimaryFocus, isTrue);

        await tester.pumpWidget(host(closing: true), wrapWithView: false);
        await tester.pump();
        expect(opener.hasPrimaryFocus, own);
      });
    }

    testWidgets('closing closes the window and reports closed once', (tester) async {
      final windows = _Windows();
      var closed = 0;
      Widget host({required bool closing}) => _windowedHost(
        ZsSheet(
          semanticLabel: 'Sheet',
          onCancel: () {},
          closing: closing,
          onClosed: () => closed++,
          child: const SizedBox(width: 300, height: 200),
        ),
        windows,
      );
      await tester.pumpWidget(host(closing: false));
      await tester.pump();
      await tester.pumpWidget(host(closing: true));
      expect((windows.opened.single.closed, closed), (true, 1));
      await tester.pumpWidget(host(closing: true));
      await tester.pump();
      expect(closed, 1, reason: 'once per exit');
    });

    for (final (String state, bool busy, bool closing, int expected) in <(String, bool, bool, int)>[
      ('open', false, false, 1),
      ('busy', true, false, 0),
      ('closing', false, true, 0),
    ]) {
      testWidgets('a close request on the window of a $state sheet cancels $expected times', (tester) async {
        final windows = _Windows();
        var cancels = 0;
        Widget host({required bool closing}) => _windowedHost(
          ZsSheet(
            semanticLabel: 'Sheet',
            onCancel: () => cancels++,
            busy: busy,
            closing: closing,
            child: const SizedBox(width: 300, height: 200),
          ),
          windows,
        );
        await tester.pumpWidget(host(closing: false));
        await tester.pump();
        await tester.pumpWidget(host(closing: closing));
        windows.opened.single.onCloseRequested();
        expect(cancels, expected);
      });
    }

    testWidgets('a sheet that goes closes its window after the frame and never reports closed', (tester) async {
      final windows = _Windows();
      var closed = 0;
      await tester.pumpWidget(
        _windowedHost(
          ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, onClosed: () => closed++, child: const SizedBox()),
          windows,
        ),
      );
      await tester.pump();
      await tester.pumpWidget(_windowedHost(null, windows));
      await tester.pump();
      expect((windows.opened.single.closed, closed), (true, 0));
    });

    testWidgets('the owner view counts in openViews while the sheet is mounted', (tester) async {
      final windows = _Windows();
      await tester.pumpWidget(
        _windowedHost(ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: const SizedBox()), windows),
      );
      expect(ZsSheet.openViews.value, contains(tester.view.viewId));
      await tester.pumpWidget(_windowedHost(null, windows));
      expect(ZsSheet.openViews.value, isNot(contains(tester.view.viewId)));
    });
  });
}

/// A second window's view: renders nothing to the engine, which only knows the test view.
class _SecondView extends TestFlutterView {
  _SecondView(FlutterView view)
    : super(
        view: view,
        platformDispatcher: view.platformDispatcher as TestPlatformDispatcher,
        display: view.display as TestDisplay,
      );

  @override
  int get viewId => 100;

  @override
  void render(Scene scene, {Size? size}) {}

  @override
  void updateSemantics(SemanticsUpdate update) {}
}

/// A sheet window that records what the sheet does with it.
class _Window implements ZsSheetWindow {
  _Window(this._windows, {required this.ownerView, required this.title, required this.onCloseRequested});

  final _Windows _windows;
  final int ownerView;
  final String title;
  final VoidCallback onCloseRequested;
  var closed = false;

  @override
  void show(Widget panel) {
    expect(closed, isFalse, reason: 'a closed window shows nothing');
    _windows.panel.value = panel;
  }

  @override
  void close() {
    closed = true;
    _windows.panel.value = null;
  }
}

/// The scope's windows: each opened one recorded, the last shown panel in [panel].
class _Windows implements ZsSheetWindows {
  final opened = <_Window>[];
  final panel = ValueNotifier<Widget?>(null);

  @override
  ZsSheetWindow open({required int ownerView, required String title, required VoidCallback onCloseRequested}) {
    final window = _Window(this, ownerView: ownerView, title: title, onCloseRequested: onCloseRequested);
    opened.add(window);
    return window;
  }
}

final Finder _windowArea = find.byKey(const ValueKey<String>('sheet-window'));

/// [sheet] (or nothing) under a [ZsSheetWindowScope] of [windows], and beside it the area that shows their panel.
Widget _windowedHost(Widget? sheet, _Windows windows) => zsHost(
  SizedBox(
    width: 1600,
    height: 600,
    child: Row(
      children: <Widget>[
        Expanded(
          child: ZsSheetWindowScope(
            windows: windows,
            child: SizedBox.expand(child: Stack(children: <Widget>[?sheet])),
          ),
        ),
        Expanded(
          child: KeyedSubtree(
            key: const ValueKey<String>('sheet-window'),
            child: ValueListenableBuilder<Widget?>(
              valueListenable: windows.panel,
              builder: (context, panel, _) => Center(child: panel),
            ),
          ),
        ),
      ],
    ),
  ),
);

/// A sheet over [beneath] (or nothing), filling the test surface.
Widget _window(
  Widget? sheet, {
  List<Widget> beneath = const <Widget>[],
  ZsAppearance appearance = const ZsAppearance(),
}) => zsHost(
  SizedBox.expand(
    child: Stack(children: <Widget>[...beneath, ?sheet]),
  ),
  appearance: appearance,
);

/// A focusable control, 40 × 20.
Widget _control(FocusNode node) => Focus(focusNode: node, child: const SizedBox(width: 40, height: 20));

Widget _controls(List<FocusNode> nodes) =>
    Row(mainAxisSize: MainAxisSize.min, children: <Widget>[for (final FocusNode node in nodes) _control(node)]);

/// The scrim's fade: the outermost `FadeTransition` of the sheet.
double _scrimOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(find.descendant(of: find.byType(ZsSheet), matching: find.byType(FadeTransition)).first)
    .opacity
    .value;

Future<void> _pumpMs(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

List<FocusNode> _nodes(int count) {
  final nodes = <FocusNode>[for (var i = 0; i < count; i++) FocusNode(debugLabel: 'control $i')];
  addTearDown(() {
    for (final node in nodes) {
      node.dispose();
    }
  });
  return nodes;
}
