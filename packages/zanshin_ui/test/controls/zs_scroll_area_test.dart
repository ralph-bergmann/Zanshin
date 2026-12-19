// SPDX-License-Identifier: MIT

import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerScrollEvent, PointerScrollInertiaCancelEvent, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_shell/zanshin_shell.dart' show ScrollerStyle, ShellTheme;
import 'package:zanshin_ui/src/controls/zs_scroll_area.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/design/zs_shell_scope.dart';

import '../helpers/controls.dart';
import '../helpers/zs_host.dart';

const ZsColors _c = ZsColors.night;

void main() {
  useMacFocus();

  group('Tab stop', () {
    testWidgets('the viewport is one while it scrolls and holds nothing focusable, with the ring inside', (
      tester,
    ) async {
      final ScrollController controller = _controller();
      final FocusNode before = _node();
      await tester.pumpWidget(_area(controller, before: before));
      await tester.pump();
      before.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(Focus.of(tester.element(find.byType(SingleChildScrollView))).hasPrimaryFocus, isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(ZsScrollArea), paints..something(ringOf(color: _c.focusRing)));
    });

    testWidgets('not while the content fits', (tester) async {
      final ScrollController controller = _controller();
      final FocusNode before = _node();
      await tester.pumpWidget(_area(controller, before: before, content: 100));
      await tester.pump();
      before.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(Focus.of(tester.element(find.byType(SingleChildScrollView))).hasPrimaryFocus, isFalse);
    });

    testWidgets('not while it holds something focusable', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller, focusableContent: true));
      await tester.pump();
      final Focus area = tester.widget<Focus>(
        find.descendant(of: find.byType(ZsScrollArea), matching: find.byType(Focus)).first,
      );
      expect(area.canRequestFocus, isFalse);
    });
  });

  testWidgets('keys: ↓ 40, Page Down and Space a page less 40, ⇧Space back, End and Home the ends', (tester) async {
    final ScrollController controller = _controller();
    final FocusNode before = _node();
    await tester.pumpWidget(_area(controller, before: before));
    await tester.pump();
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(controller.offset, 40);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(controller.offset, 200);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(controller.offset, 360);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(controller.offset, 200);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    expect(controller.offset, 800);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(controller.offset, 760);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    expect(controller.offset, 0);
  });

  testWidgets('with an unattached vertical controller ↓ goes to the focus around it; → scrolls sideways', (
    tester,
  ) async {
    final ScrollController vertical = _controller();
    final ScrollController horizontal = _controller();
    final FocusNode before = _node();
    final outer = <LogicalKeyboardKey>[];
    KeyEventResult recordOuter(FocusNode node, KeyEvent event) {
      if (event is KeyDownEvent) {
        outer.add(event.logicalKey);
      }
      return KeyEventResult.ignored;
    }

    await tester.pumpWidget(
      zsHost(
        Focus(
          onKeyEvent: recordOuter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Focus(focusNode: before, child: const SizedBox(width: 10, height: 10)),
              SizedBox(
                width: 300,
                height: 100,
                child: ZsScrollArea(
                  controller: vertical,
                  horizontalController: horizontal,
                  child: SingleChildScrollView(
                    controller: horizontal,
                    scrollDirection: Axis.horizontal,
                    child: const SizedBox(width: 1000, height: 100),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(Focus.of(tester.element(find.byType(SingleChildScrollView))).hasPrimaryFocus, isTrue);
    outer.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(outer, <LogicalKeyboardKey>[LogicalKeyboardKey.arrowDown]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(horizontal.offset, 40);
    expect(outer, <LogicalKeyboardKey>[LogicalKeyboardKey.arrowDown]);
  });

  testWidgets('an area that only scrolls sideways is the Tab stop inside a vertical one: → scrolls it, and the keys it '
      'leaves scroll the area around it', (tester) async {
    final ScrollController vertical = _controller();
    final ScrollController horizontal = _controller();
    final FocusNode before = _node();
    final FocusNode other = _node();
    await tester.pumpWidget(
      zsHost(
        ZsShellScope(
          shellTheme: _shell(style: ScrollerStyle.legacy),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Focus(focusNode: before, child: const SizedBox(width: 10, height: 10)),
              SizedBox(
                width: 300,
                height: 200,
                child: ZsScrollArea(
                  controller: vertical,
                  child: SingleChildScrollView(
                    controller: vertical,
                    child: Column(
                      children: <Widget>[
                        ZsScrollArea(
                          horizontalController: horizontal,
                          identifier: 'inner',
                          child: SingleChildScrollView(
                            controller: horizontal,
                            scrollDirection: Axis.horizontal,
                            child: const SizedBox(width: 1000, height: 100),
                          ),
                        ),
                        Focus(focusNode: other, child: const SizedBox(width: 10, height: 900)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(Focus.of(tester.element(find.byType(SingleChildScrollView).last)).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect((horizontal.offset, vertical.offset), (40, 0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect((horizontal.offset, vertical.offset), (40, 200));
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    expect((horizontal.offset, vertical.offset), (40, 0));

    // Its one bar lies along the bottom.
    await tester.pump();
    final Finder inner = find.byType(ZsScrollArea).last;
    expect(inner, paints..something((m, a) => m == #drawRRect && (a.first as RRect).height == 6));
    expect(inner, isNot(_thumbOfWidth(6)));

    // Space presses a focused button inside: it never scrolls the area.
    other.requestFocus();
    await tester.pump();
    vertical.jumpTo(0);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(vertical.offset, 0);
  });

  group('the bar', () {
    testWidgets('hidden at rest; in --scroll-thumb while scrolling; gone again --delay-scroll-hide later', (
      tester,
    ) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller));
      await tester.pump();
      final Finder area = find.byType(ZsScrollArea);
      final PaintPattern thumb = _thumb(_c.scrollThumb);
      final Matcher noThumb = isNot(thumb);
      expect(area, noThumb);
      controller.jumpTo(100);
      await tester.pump();
      await tester.pump(ZsMotion.full.durHover + const Duration(milliseconds: 1));
      expect(area, thumb);
      await tester.pump(ZsMotion.full.delayScrollHide);
      await tester.pump();
      await tester.pump(ZsMotion.full.durExitLg + const Duration(milliseconds: 1));
      expect(area, noThumb);
    });

    testWidgets('a swapped controller is followed: scrolling the new one shows the bar', (tester) async {
      await tester.pumpWidget(_area(_controller()));
      await tester.pump();
      final ScrollController second = _controller();
      await tester.pumpWidget(_area(second));
      await tester.pump();
      final Finder area = find.byType(ZsScrollArea);
      expect(area, isNot(_thumb(_c.scrollThumb)));
      second.jumpTo(100);
      await tester.pump();
      await tester.pump(ZsMotion.full.durHover + const Duration(milliseconds: 1));
      expect(area, _thumb(_c.scrollThumb));
      await tester.pump(ZsMotion.full.delayScrollHide);
    });

    testWidgets('the legacy scroller style ("Show scroll bars: Always") shows it at rest', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller, shell: _shell(style: ScrollerStyle.legacy)));
      await tester.pump();
      await tester.pump();
      expect(find.byType(ZsScrollArea), _thumb(_c.scrollThumb));
    });

    testWidgets('shown at rest, it appears once the content grows past the area, with no scroll and no rebuild of '
        'the area', (tester) async {
      final ScrollController controller = _controller();
      final height = ValueNotifier<double>(100);
      addTearDown(height.dispose);
      final GlobalKey shot = GlobalKey();
      await tester.pumpWidget(
        zsHost(
          ZsShellScope(
            shellTheme: _shell(style: ScrollerStyle.legacy),
            child: RepaintBoundary(
              key: shot,
              child: SizedBox(
                width: 300,
                height: 200,
                child: ZsScrollArea(
                  controller: controller,
                  child: SingleChildScrollView(
                    controller: controller,
                    // Something focusable inside keeps the viewport off the Tab order either way.
                    child: ValueListenableBuilder<double>(
                      valueListenable: height,
                      builder: (context, value, _) => SizedBox(
                        height: value,
                        child: const Focus(child: SizedBox.expand()),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // The alpha the screen shows where the vertical thumb's top lies (290 to 296 across), not a fresh paint.
      Future<int> thumbAlpha() async {
        final ui.Image image = (await tester.runAsync(() => captureImage(tester.element(find.byKey(shot)))))!;
        final ByteData bytes = (await tester.runAsync<ByteData?>(image.toByteData))!;
        final int alpha = bytes.getUint8((15 * image.width + 293) * 4 + 3);
        image.dispose();
        return alpha;
      }

      expect(await thumbAlpha(), 0, reason: 'no bar while the content fits');
      height.value = 1000;
      await tester.pump();
      // The metrics notification comes in a microtask after the frame that laid out the content: the bar shows a frame
      // later.
      await tester.pump();
      expect(await thumbAlpha(), greaterThan(0), reason: 'the bar once the content scrolls');
    });

    testWidgets('with a trailing horizontal controller the bottom bar splits at the middle: each half drags its own '
        'controller; the gutter widens both', (tester) async {
      final ScrollController vertical = _controller();
      final ScrollController horizontal = _controller();
      final ScrollController trailing = _controller();
      Widget half(ScrollController controller) => Expanded(
        child: SingleChildScrollView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          child: const SizedBox(width: 600, height: 100),
        ),
      );
      await tester.pumpWidget(
        zsHost(
          ZsShellScope(
            shellTheme: _shell(style: ScrollerStyle.legacy),
            child: SizedBox(
              width: 300,
              height: 100,
              child: ZsScrollArea(
                controller: vertical,
                horizontalController: horizontal,
                trailingHorizontalController: trailing,
                child: Row(children: <Widget>[half(horizontal), half(trailing)]),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final Rect area = tester.getRect(find.byType(ZsScrollArea));
      Future<void> dragThumb(double x) async {
        final TestGesture gesture = await tester.startGesture(Offset(x, area.bottom - 7));
        await tester.pump();
        await gesture.moveBy(const Offset(30, 0));
        await tester.pump();
        await gesture.up();
        await tester.pump();
      }

      // Each half's track is 148 long over 600 of content in a 150 viewport: a thumb of 37 at the half's start.
      await dragThumb(area.left + 2 + 10);
      expect(horizontal.offset, closeTo(30 * 450 / 111, .01), reason: 'the left half');
      expect(trailing.offset, 0);
      horizontal.jumpTo(0);
      await dragThumb(area.center.dx + 10);
      expect(trailing.offset, closeTo(30 * 450 / 111, .01), reason: 'the right half');
      expect(horizontal.offset, 0);

      trailing.jumpTo(0);
      await tester.pump();
      final Finder bars = find.byType(ZsScrollArea);
      // A pill 10 high (the thumb at --scroll-w-hover) on each half.
      bool wide(Symbol method, List<dynamic> arguments) =>
          method == #drawRRect && (arguments.first as RRect).height == 10;
      expect(bars, isNot(paints..something(wide)));
      await hover(tester, bars, at: Offset(area.left + 60, area.bottom - 7));
      await tester.pump(const Duration(seconds: 1));
      expect(
        bars,
        paints
          ..something(wide)
          ..something(wide),
      );
    });

    group('split', () {
      /// An area of 300 × 100 split in two halves of 150; the left content is [leftWidth] wide, the right one 600.
      Widget split(
        ScrollController horizontal,
        ScrollController trailing, {
        ShellTheme? shell,
        double leftWidth = 600,
        FocusNode? before,
      }) {
        Widget half(ScrollController controller, double width) => Expanded(
          child: SingleChildScrollView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: width, height: 100),
          ),
        );
        return zsHost(
          ZsShellScope(
            shellTheme: shell ?? _shell(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Focus(focusNode: before, child: const SizedBox(width: 10, height: 10)),
                SizedBox(
                  width: 300,
                  height: 100,
                  child: ZsScrollArea(
                    controller: _controller(),
                    horizontalController: horizontal,
                    trailingHorizontalController: trailing,
                    child: Row(children: <Widget>[half(horizontal, leftWidth), half(trailing, 600)]),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      testWidgets('→ moves both halves 40, ← brings both back', (tester) async {
        final ScrollController horizontal = _controller();
        final ScrollController trailing = _controller();
        final FocusNode before = _node();
        await tester.pumpWidget(split(horizontal, trailing, before: before));
        await tester.pump();
        before.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        expect((horizontal.offset, trailing.offset), (40, 40));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        expect((horizontal.offset, trailing.offset), (0, 0));
      });

      testWidgets('with only the trailing half scrolling, the viewport is a Tab stop and → moves that half', (
        tester,
      ) async {
        final ScrollController horizontal = _controller();
        final ScrollController trailing = _controller();
        final FocusNode before = _node();
        await tester.pumpWidget(split(horizontal, trailing, before: before, leftWidth: 100));
        await tester.pump();
        before.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        expect((horizontal.offset, trailing.offset), (0, 40));
      });

      testWidgets('scrolling only the trailing controller shows the bar; so does a swapped trailing controller', (
        tester,
      ) async {
        final ScrollController horizontal = _controller();
        final Finder area = find.byType(ZsScrollArea);
        // The bottom bar's thumb: a pill 6 high.
        final PaintPattern thumb = paints
          ..something(
            (method, arguments) =>
                method == #drawRRect &&
                (arguments.first as RRect).height == 6 &&
                sameColor((arguments[1] as Paint).color, _c.scrollThumb),
          );
        for (final trailing in <ScrollController>[_controller(), _controller()]) {
          await tester.pumpWidget(split(horizontal, trailing));
          await tester.pump();
          // The previous controller's bar fades out.
          await tester.pump(ZsMotion.full.delayScrollHide);
          await tester.pump();
          await tester.pump(ZsMotion.full.durExitLg + const Duration(milliseconds: 1));
          expect(area, isNot(thumb));
          // A swapped controller's position takes over the old one's offset: move on from there.
          trailing.jumpTo(trailing.offset + 50);
          await tester.pump();
          await tester.pump(ZsMotion.full.durHover + const Duration(milliseconds: 1));
          expect(area, thumb);
        }
        await tester.pump(ZsMotion.full.delayScrollHide);
      });

      testWidgets('the wheel over a half\'s gutter scrolls that half', (tester) async {
        final ScrollController horizontal = _controller();
        final ScrollController trailing = _controller();
        await tester.pumpWidget(split(horizontal, trailing));
        await tester.pump();
        final Rect area = tester.getRect(find.byType(ZsScrollArea));
        await _scrollAt(tester, Offset(area.right - 40, area.bottom - 7), const Offset(60, 0), 'wheel');
        expect((horizontal.offset, trailing.offset), (0, 60));
        await _scrollAt(tester, Offset(area.left + 40, area.bottom - 7), const Offset(30, 0), 'wheel');
        expect((horizontal.offset, trailing.offset), (30, 60));
      });

      testWidgets('with only the trailing half scrolling, the gutter over it widens its thumb', (tester) async {
        await tester.pumpWidget(
          split(_controller(), _controller(), shell: _shell(style: ScrollerStyle.legacy), leftWidth: 100),
        );
        await tester.pump();
        final Finder area = find.byType(ZsScrollArea);
        final Rect rect = tester.getRect(area);
        bool wide(Symbol method, List<dynamic> arguments) =>
            method == #drawRRect && (arguments.first as RRect).height == 10;
        expect(area, isNot(paints..something(wide)));
        await hover(tester, area, at: Offset(rect.right - 40, rect.bottom - 7));
        await tester.pump(const Duration(seconds: 1));
        expect(area, paints..something(wide));
      });
    });

    testWidgets('under reduce motion the gutter widens the thumb to --scroll-w-hover on the next frame', (
      tester,
    ) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(
        _area(
          controller,
          shell: _shell(style: ScrollerStyle.legacy),
          appearance: const ZsAppearance(reduceMotion: true),
        ),
      );
      await tester.pump();
      expect(find.byType(ZsScrollArea), _thumbOfWidth(6));
      final Rect area = tester.getRect(find.byType(ZsScrollArea));
      await hover(tester, find.byType(ZsScrollArea), at: Offset(area.right - 7, area.center.dy));
      expect(find.byType(ZsScrollArea), _thumbOfWidth(10));
    });
  });

  group('a track press', () {
    testWidgets('pages toward the press (the viewport less 40); ⌥ jumps to the spot instead', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller));
      await tester.pump();
      await _pressTrack(tester, 150);
      expect(controller.offset, 160);
      controller.jumpTo(0);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await _pressTrack(tester, 98);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      // Track 196 long, thumb 39.2: centred on 96 from the track's top, the travel 156.8.
      expect(controller.offset, closeTo((96 - 19.6) / 156.8 * 800, .01));
    });

    testWidgets('with "Jump to the spot that\'s clicked" it centres the thumb on the press', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller, jumpToClickedSpot: true));
      await tester.pump();
      await _pressTrack(tester, 98);
      expect(controller.offset, closeTo((96 - 19.6) / 156.8 * 800, .01));
    });

    testWidgets('I2: a paging preference that changes after the build applies to the next press', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller, shell: _shell()));
      await tester.pump();
      await _pressTrack(tester, 150);
      expect(controller.offset, 160, reason: 'paging');
      controller.jumpTo(0);
      await tester.pumpWidget(_area(controller, shell: _shell(jump: true)));
      await _pressTrack(tester, 98);
      expect(controller.offset, closeTo((96 - 19.6) / 156.8 * 800, .01), reason: 'jumping');
    });

    testWidgets('continues as a thumb drag', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller, jumpToClickedSpot: true));
      await tester.pump();
      final Rect area = tester.getRect(find.byType(ZsScrollArea));
      final TestGesture gesture = await tester.startGesture(Offset(area.right - 7, area.top + 2 + 19.6));
      await tester.pump();
      expect(controller.offset, 0);
      await gesture.moveBy(const Offset(0, 78.4));
      await tester.pump();
      expect(controller.offset, closeTo(400, .01));
      await gesture.up();
    });

    testWidgets('while the content fits there is no bar: the gutter\'s clicks reach the content', (tester) async {
      final ScrollController controller = _controller();
      var taps = 0;
      await tester.pumpWidget(
        zsHost(
          SizedBox(
            width: 300,
            height: 200,
            child: ZsScrollArea(
              controller: controller,
              child: SingleChildScrollView(
                controller: controller,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox(width: 300, height: 100),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final Rect area = tester.getRect(find.byType(ZsScrollArea));
      await tester.tapAt(Offset(area.right - 5, area.top + 50));
      expect(taps, 1);
    });
  });

  group('over a bar\'s gutter, also while the bar is hidden,', () {
    /// Both axes over 1000 × 1000 of content in 300 × 200, inside [outer]'s own area of 300 × 300.
    Widget nested(
      ScrollController outer,
      ScrollController vertical,
      ScrollController horizontal, {
      VoidCallback? onTap,
      PointerHoverEventListener? onHover,
    }) => zsHost(
      SizedBox(
        width: 300,
        height: 300,
        child: ZsScrollArea(
          controller: outer,
          child: SingleChildScrollView(
            controller: outer,
            child: Column(
              children: <Widget>[
                SizedBox(
                  width: 300,
                  height: 200,
                  child: ZsScrollArea(
                    controller: vertical,
                    horizontalController: horizontal,
                    identifier: 'inner',
                    child: SingleChildScrollView(
                      controller: vertical,
                      child: SingleChildScrollView(
                        controller: horizontal,
                        scrollDirection: Axis.horizontal,
                        child: MouseRegion(
                          onHover: onHover,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onTap,
                            child: const SizedBox(width: 1000, height: 1000),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      ),
    );

    /// In the inner area's bottom gutter.
    Offset bottomGutter(WidgetTester tester) {
      final Rect inner = tester.getRect(find.byType(ZsScrollArea).last);
      return Offset(inner.center.dx, inner.bottom - 7);
    }

    /// In the right gutter of the area alone, or of both nested areas, where the outer bar is on top.
    Offset rightGutter(WidgetTester tester) {
      final Rect area = tester.getRect(find.byType(ZsScrollArea).first);
      return Offset(area.right - 7, area.top + 100);
    }

    for (final how in <String>['wheel', 'trackpad']) {
      testWidgets('the $how scrolls the area along the gutter', (tester) async {
        final ScrollController controller = _controller();
        await tester.pumpWidget(_area(controller));
        await tester.pump();
        await _scrollAt(tester, rightGutter(tester), const Offset(0, 60), how);
        expect(controller.offset, 60);
      });

      testWidgets('the $how scrolls either axis, as over the content', (tester) async {
        final ScrollController outer = _controller();
        final ScrollController vertical = _controller();
        final ScrollController horizontal = _controller();
        await tester.pumpWidget(nested(outer, vertical, horizontal));
        await tester.pump();
        Future<(double, double, double)> offsetsAfter(Offset at, Offset delta) async {
          for (final controller in <ScrollController>[outer, vertical, horizontal]) {
            controller.jumpTo(0);
          }
          await _scrollAt(tester, at, delta, how);
          return (horizontal.offset, vertical.offset, outer.offset);
        }

        final Offset content = tester.getCenter(find.byType(ZsScrollArea).last);
        for (final delta in <Offset>[const Offset(60, 0), const Offset(0, 60)]) {
          final (double, double, double) expected = await offsetsAfter(content, delta);
          final (double x, double y, double around) = expected;
          expect((x > 0, y > 0, around), (delta.dx > 0, delta.dy > 0, 0), reason: 'the content, $delta');
          expect(await offsetsAfter(bottomGutter(tester), delta), expected, reason: 'the bottom gutter, $delta');
          expect(await offsetsAfter(rightGutter(tester), delta), expected, reason: 'the right gutter, $delta');
        }
      });
    }

    testWidgets('a flick on the trackpad rolls on, until fingers rest on it', (tester) async {
      final ScrollController controller = _controller();
      await tester.pumpWidget(_area(controller));
      await tester.pump();
      final Offset at = rightGutter(tester);
      await tester.trackpadFlingFrom(at, const Offset(0, -60), 1000);
      final double lifted = controller.offset;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final double rolled = controller.offset;
      expect(rolled, greaterThan(lifted));
      await tester.sendEventToBinding(PointerScrollInertiaCancelEvent(position: at));
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.offset, rolled);
      await tester.pumpAndSettle();
    });

    testWidgets('a press and the hover stay the bar\'s', (tester) async {
      final ScrollController horizontal = _controller();
      var taps = 0;
      var hovers = 0;
      await tester.pumpWidget(
        nested(_controller(), _controller(), horizontal, onTap: () => taps++, onHover: (_) => hovers++),
      );
      await tester.pump();
      await hover(tester, find.byType(ZsScrollArea).last, at: bottomGutter(tester));
      await tester.tapAt(bottomGutter(tester));
      await tester.pump();
      expect((taps, hovers), (0, 0));
      expect(horizontal.offset, greaterThan(0), reason: 'the track press paged');
    });

    testWidgets(
      'a click, a right-click and a drag stay the bar\'s: a gesture around the area gets them on the content only, and on '
      'the gutter while the content fits',
      (tester) async {
        for (final (double content, bool scrolls) in const [(1000, true), (100, false)]) {
          final ScrollController controller = _controller();
          final around = <String>[];
          await tester.pumpWidget(
            GestureDetector(
              onTap: () => around.add('click'),
              onSecondaryTap: () => around.add('right-click'),
              onPanStart: (_) => around.add('drag'),
              child: _area(controller, content: content),
            ),
          );
          await tester.pump();
          final Rect area = tester.getRect(find.byType(ZsScrollArea));
          Future<List<String>> pressesAt(Offset at) async {
            around.clear();
            await tester.tapAt(at, kind: ui.PointerDeviceKind.mouse);
            await tester.tapAt(at, kind: ui.PointerDeviceKind.mouse, buttons: kSecondaryButton);
            await tester.dragFrom(at, const Offset(0, 50), kind: ui.PointerDeviceKind.mouse);
            await tester.pumpAndSettle();
            return around.toList();
          }

          const all = <String>['click', 'right-click', 'drag'];
          final Offset gutter = area.topRight + const Offset(-7, 50);
          expect(await pressesAt(gutter), scrolls ? isEmpty : all, reason: 'the gutter, content $content');
          expect(controller.offset, scrolls ? greaterThan(0) : 0, reason: 'content $content');
          expect(await pressesAt(area.topLeft + const Offset(50, 50)), all, reason: 'the content, $content');
        }
      },
    );
  });

  testWidgets(
    'the only bar is its own: the platform\'s scrollbar is off for the content',
    (tester) async {
      await tester.pumpWidget(_area(_controller()));
      expect(find.byType(RawScrollbar), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('sizes like its scrollable: hugs short content under a loose max, fills a tight box', (tester) async {
    final ScrollController controller = _controller();
    await tester.pumpWidget(
      zsHost(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300, maxHeight: 200),
          child: ZsScrollArea(
            controller: controller,
            child: SingleChildScrollView(
              controller: controller,
              child: const SizedBox(width: 300, height: 50),
            ),
          ),
        ),
      ),
    );
    final Finder area = find.byType(ZsScrollArea);
    final Size short = tester.getSize(area);
    expect(short.height, 50);
    final ScrollController long = _controller();
    await tester.pumpWidget(
      zsHost(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300, maxHeight: 200),
          child: ZsScrollArea(
            controller: long,
            child: SingleChildScrollView(
              controller: long,
              child: const SizedBox(width: 300, height: 500),
            ),
          ),
        ),
      ),
    );
    final Size atMax = tester.getSize(area);
    expect(atMax.height, 200, reason: 'longer content stops at the max');
    expect(long.position.maxScrollExtent, 300, reason: 'and scrolls');
    await tester.pumpWidget(_area(_controller(), content: 50));
    final Size tight = tester.getSize(area);
    expect(tight, const Size(300, 200));
  });

  testWidgets('VoiceOver: a region named by its label', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_area(_controller()));
    expect(tester.getSemantics(find.bySemanticsIdentifier('area')), isSemantics(label: 'Files'));
    handle.dispose();
  });
}

/// The area: 300 × 200 over 1000 px of content (or [content]), after a focusable neighbour, under [shell], in
/// [appearance].
Widget _area(
  ScrollController controller, {
  FocusNode? before,
  double content = 1000,
  bool focusableContent = false,
  bool? jumpToClickedSpot,
  ShellTheme? shell,
  ZsAppearance appearance = const ZsAppearance(),
}) => zsHost(
  appearance: appearance,
  ZsShellScope(
    shellTheme: shell,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Focus(focusNode: before, child: const SizedBox(width: 10, height: 10)),
        SizedBox(
          width: 300,
          height: 200,
          child: ZsScrollArea(
            controller: controller,
            label: 'Files',
            jumpToClickedSpot: jumpToClickedSpot,
            identifier: 'area',
            child: SingleChildScrollView(
              controller: controller,
              child: SizedBox(
                height: content,
                child: focusableContent ? const Focus(child: SizedBox.expand()) : null,
              ),
            ),
          ),
        ),
      ],
    ),
  ),
);

ShellTheme _shell({ScrollerStyle style = ScrollerStyle.overlay, bool jump = false}) => ShellTheme(
  brightness: Brightness.dark,
  accentColor: const Color(0xFF0A84FF),
  scrollerStyle: style,
  jumpToClickedSpot: jump,
);

/// Whether the vertical thumb shows in [color] (a pill 6 wide).
PaintPattern _thumb(Color color) => paints
  ..something(
    (method, arguments) =>
        method == #drawRRect &&
        (arguments.first as RRect).width == 6 &&
        sameColor((arguments[1] as Paint).color, color),
  );

/// Whether a pill [width] wide is painted (the thumb; the track is the 14 px gutter).
PaintPattern _thumbOfWidth(double width) =>
    paints..something((method, arguments) => method == #drawRRect && (arguments.first as RRect).width == width);

ScrollController _controller() {
  final controller = ScrollController();
  addTearDown(controller.dispose);
  return controller;
}

FocusNode _node() {
  final node = FocusNode();
  addTearDown(node.dispose);
  return node;
}

/// Scrolls by [delta] at [at] with [how]: one turn of the wheel, or two fingers on the trackpad, which rest at the end
/// so nothing rolls on.
Future<void> _scrollAt(WidgetTester tester, Offset at, Offset delta, String how) async {
  if (how == 'wheel') {
    await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: delta));
  } else {
    final pointer = TestPointer(9, ui.PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pointer.panZoomStart(at));
    for (var i = 1; i <= 4; i++) {
      await tester.sendEventToBinding(
        pointer.panZoomUpdate(
          at,
          pan: -delta * (i / 4),
          timeStamp: Duration(milliseconds: 100 * i),
        ),
      );
    }
    await tester.sendEventToBinding(pointer.panZoomEnd(timeStamp: const Duration(seconds: 2)));
  }
  await tester.pumpAndSettle();
}

/// A press in the vertical track at [y] (from the area's top), 7 px in from the right edge.
Future<void> _pressTrack(WidgetTester tester, double y) async {
  final Rect area = tester.getRect(find.byType(ZsScrollArea));
  final TestGesture gesture = await tester.startGesture(Offset(area.right - 7, area.top + y));
  await tester.pump();
  await gesture.up();
  await tester.pump();
}
