// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/settings/settings_height_follower.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show DialogMove;

/// A follower over a recorded window: every size and constraints it asks for.
class _Window {
  _Window({this.zoom = 1});

  final double zoom;
  final sizes = <Size>[];
  final constraints = <BoxConstraints>[];
  late final follower = SettingsHeightFollower(setSize: sizes.add, setConstraints: constraints.add, zoom: zoom);
}

/// A follower over a window on a display with room for [limit] only. It answers as the runner and the engine do, inside
/// the call: first with the asked size, then with the limited one.
class _LowWindow {
  _LowWindow({required this.limit, this.run});

  /// Runs the window calls; null: at once.
  final ValueSetter<VoidCallback>? run;

  late final follower = SettingsHeightFollower(
    setSize: _take,
    setConstraints: (constraints) {
      final Size least = constraints.constrain(size);
      if (least != size) {
        _take(least);
      }
    },
    run: run,
  );
  double limit;
  Size size = Size.zero;

  /// The first frame is up at [first].
  void open(Size first) {
    size = first;
    follower.windowSized(first);
  }

  /// The runner moves the window to another display, with room for [limit]: a higher window takes that height before the
  /// answer.
  void moveTo({required double limit}) {
    this.limit = limit;
    follower.windowMove(DialogMove.started);
    if (size.height > limit) {
      size = Size(size.width, limit);
      follower.windowSized(size);
    }
    follower.windowMove(DialogMove.moved);
  }

  void _take(Size asked) {
    size = asked;
    follower.windowSized(size);
    if (asked.height > limit) {
      size = Size(asked.width, limit);
      follower.windowSized(size);
    }
  }
}

void main() {
  group('SettingsHeightFollower', () {
    test('nothing happens before the first frame; then the minimum is set and the height follows the content', () {
      final window = _Window();
      addTearDown(window.follower.dispose);

      window.follower.contentHeight(530);
      expect(window.sizes, isEmpty, reason: 'no window size yet');
      expect(window.follower.ready, isFalse);

      window.follower.windowSized(const Size(620, 520));
      expect(window.constraints, <BoxConstraints>[const BoxConstraints(minWidth: 620, minHeight: 420)]);
      expect(window.sizes, <Size>[const Size(620, 530)], reason: 'the content measured meanwhile');

      window.follower.windowSized(const Size(620, 530));
      window.follower.contentHeight(900);
      window.follower.windowSized(const Size(620, 740));
      window.follower.contentHeight(300);
      window.follower.windowSized(const Size(620, 420));
      window.follower.contentHeight(300.4);
      expect(window.sizes, <Size>[const Size(620, 530), const Size(620, 740), const Size(620, 420)]);
      expect(window.follower.following, isTrue);
    });

    test('a first frame below the minimum is lifted to it without reading as a resize', () {
      final window = _Window();
      addTearDown(window.follower.dispose);

      window.follower.windowSized(const Size(620, 380));
      expect(window.sizes, <Size>[const Size(620, 420)]);
      window.follower.windowSized(const Size(620, 420));
      expect(window.follower.following, isTrue);
    });

    test('a first frame below the minimum gets its size before the minimum, so the minimum resizes nothing', () {
      final calls = <Object>[];
      final follower = SettingsHeightFollower(setSize: calls.add, setConstraints: calls.add);
      addTearDown(follower.dispose);

      follower.windowSized(const Size(620, 380));
      expect(calls, <Object>[const Size(620, 420), const BoxConstraints(minWidth: 620, minHeight: 420)]);
    });

    test('a size it did not ask for is the user: it stops following for good and notifies once', () {
      final window = _Window();
      addTearDown(window.follower.dispose);
      var notified = 0;
      window.follower.addListener(() => notified++);
      window.follower
        ..windowSized(const Size(620, 600))
        ..windowSized(const Size(700, 640));

      expect(window.follower.following, isFalse);
      expect(notified, 1);

      window.follower
        ..contentHeight(500)
        ..windowSized(const Size(800, 700));
      expect(window.sizes, isEmpty, reason: 'the size is kept');
      expect(notified, 1);
    });

    test('a display too low for the asked height limits the window; it goes on following', () {
      final window = _LowWindow(limit: 500)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      var notified = 0;
      window.follower.addListener(() => notified++);

      window.follower.contentHeight(700);
      expect(window.size, const Size(620, 500));
      expect((window.follower.following, window.follower.limited), (true, true));
      expect(notified, 1, reason: 'the content learns that it is limited');

      // The window notifies again without a change (it becomes key).
      window.follower.windowSized(window.size);
      expect((window.follower.following, window.follower.limited), (true, true));

      window.follower.contentHeight(460);
      expect(window.size, const Size(620, 460), reason: 'shrinks to the content');
      expect((window.follower.following, window.follower.limited), (true, false));

      window.follower.contentHeight(740);
      expect(window.size, const Size(620, 500), reason: 'grows to the limit again');
      expect((window.follower.following, window.follower.limited), (true, true));
    });

    test('the limited size is no resize by the user when the calls run later, nor at a zoom change', () {
      final later = <VoidCallback>[];
      final window = _LowWindow(limit: 500, run: later.add)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      void runLater() {
        for (final call in List<VoidCallback>.of(later)) {
          later.remove(call);
          call();
        }
      }

      runLater();
      window.follower.contentHeight(700);
      // The window becomes key before the call runs.
      window.follower.windowSized(window.size);
      runLater();
      expect(window.size, const Size(620, 500));
      expect((window.follower.following, window.follower.limited), (true, true));

      window.follower.zoom = 1.25;
      runLater();
      expect(window.size, const Size(775, 500));
      expect((window.follower.following, window.follower.limited), (true, true));
    });

    test("a height the content reports while a call runs leaves the rest of that call the window's answer", () {
      late final SettingsHeightFollower follower;
      follower = SettingsHeightFollower(
        setSize: (size) {
          follower.windowSized(size);
          if (size.height == 700) {
            // The resize runs a frame, whose content is higher; the limited size comes after it.
            follower
              ..contentHeight(720)
              ..windowSized(const Size(620, 500));
          }
        },
        setConstraints: (_) {},
      );
      addTearDown(follower.dispose);
      follower
        ..windowSized(const Size(620, 450))
        ..contentHeight(700);
      expect((follower.following, follower.limited), (true, true));
    });

    test('a slow resize by the user in steps below a pixel ends the following', () {
      final window = _Window();
      addTearDown(window.follower.dispose);
      window.follower
        ..windowSized(const Size(620, 600))
        ..windowSized(const Size(620, 600.5))
        ..windowSized(const Size(620, 601))
        ..windowSized(const Size(620, 601.5));
      expect(window.follower.following, isFalse);
    });

    test('the user resizing a limited window ends the following and the limit', () {
      final window = _LowWindow(limit: 500)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      window.follower
        ..contentHeight(700)
        ..windowSized(const Size(620, 470));
      expect((window.follower.following, window.follower.limited), (false, false));
    });

    test('moved to a display too low for it the window is limited and goes on following; moved back it is as high as '
        'the content asks for', () {
      final window = _LowWindow(limit: 1000)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      window.follower.contentHeight(700);
      expect((window.size, window.follower.limited), (const Size(620, 700), false));
      var notified = 0;
      window.follower.addListener(() => notified++);

      window.moveTo(limit: 500);
      expect(window.size, const Size(620, 500));
      expect((window.follower.following, window.follower.limited), (true, true));
      expect(notified, 1, reason: 'the content learns that it is limited');

      window.follower.contentHeight(460);
      expect(window.size, const Size(620, 460), reason: 'shrinks to the content');
      window.follower.contentHeight(700);
      expect(window.size, const Size(620, 500), reason: 'grows to the limit again');

      window.moveTo(limit: 1000);
      expect(window.size, const Size(620, 700));
      expect((window.follower.following, window.follower.limited), (true, false));
    });

    test('a resize after the move answered is the user: it stops following', () {
      final window = _LowWindow(limit: 1000)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      window.follower.contentHeight(700);
      window
        ..moveTo(limit: 500)
        ..follower.windowSized(const Size(620, 470));
      expect((window.follower.following, window.follower.limited), (false, false));
    });

    test('a resize after a call that moved nothing is the user too', () {
      final window = _LowWindow(limit: 1000)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      window.follower
        ..contentHeight(700)
        ..windowMove(DialogMove.started)
        ..windowMove(DialogMove.stayed)
        ..windowSized(const Size(620, 470));
      expect((window.follower.following, window.follower.limited), (false, false));
    });

    test('a limited window called again on the display it is on asks for no size', () {
      var asked = 0;
      late final SettingsHeightFollower follower;
      follower = SettingsHeightFollower(
        setSize: (size) {
          asked++;
          follower
            ..windowSized(size)
            ..windowSized(Size(size.width, 500));
        },
        setConstraints: (_) {},
      );
      addTearDown(follower.dispose);
      follower
        ..windowSized(const Size(620, 450))
        ..contentHeight(700);
      expect((follower.limited, asked), (true, 1));

      follower
        ..windowMove(DialogMove.started)
        ..windowMove(DialogMove.stayed);
      expect(asked, 1, reason: 'asking would move a window the user dragged down');
    });

    test('a window the user resized keeps the lower height when it is called back to a higher display', () {
      final window = _LowWindow(limit: 1000)..open(const Size(620, 450));
      addTearDown(window.follower.dispose);
      window
        ..follower.contentHeight(700)
        .._take(const Size(620, 600))
        ..moveTo(limit: 500)
        ..moveTo(limit: 1000);
      expect(window.size, const Size(620, 500));
      expect((window.follower.following, window.follower.limited), (false, false));
    });

    test('a first frame that comes during a move still sets the minimum', () {
      final window = _Window();
      addTearDown(window.follower.dispose);
      window.follower
        ..windowMove(DialogMove.started)
        ..windowSized(const Size(620, 600))
        ..windowMove(DialogMove.moved);
      expect(window.follower.ready, isTrue);
      expect(window.constraints, hasLength(1));
    });

    test('at zoom 125 the minimum is 775 × 525, the cap 925 and the content height × 1.25 (Story 11.20)', () {
      final window = _Window(zoom: 1.25);
      addTearDown(window.follower.dispose);

      window.follower.windowSized(const Size(775, 600));
      expect(window.constraints, <BoxConstraints>[const BoxConstraints(minWidth: 775, minHeight: 525)]);
      window.follower.contentHeight(500);
      expect(window.sizes, <Size>[const Size(775, 625)]);
      window.follower
        ..windowSized(const Size(775, 625))
        ..contentHeight(900);
      expect(window.sizes.last, const Size(775, 925), reason: 'capped at 740 × 1.25');
      expect(window.follower.following, isTrue);
    });

    test('a zoom change while following scales the width and the height; the size it causes is not a resize', () {
      final window = _Window();
      addTearDown(window.follower.dispose);
      window.follower
        ..windowSized(const Size(620, 500))
        ..contentHeight(500)
        ..windowSized(const Size(620, 500));
      expect(window.sizes, isEmpty);

      window.follower.zoom = 1.25;
      expect(window.constraints.last, const BoxConstraints(minWidth: 775, minHeight: 525));
      expect(window.sizes.last, const Size(775, 625));
      window.follower.windowSized(const Size(775, 625));
      expect(window.follower.following, isTrue);

      window.follower.zoom = .9;
      final BoxConstraints shrunkConstraints = window.constraints.last;
      expect(shrunkConstraints, const BoxConstraints(minWidth: 558, minHeight: 378));
      final Size shrunkSize = window.sizes.last;
      expect(shrunkSize, const Size(558, 450));
      window.follower.windowSized(const Size(558, 450));
      final bool followingAfterShrink = window.follower.following;
      expect(followingAfterShrink, isTrue);
    });

    test('a zoom change after a resize keeps the frame, growing it only to a larger minimum', () {
      final window = _Window();
      addTearDown(window.follower.dispose);
      window.follower
        ..windowSized(const Size(620, 500))
        ..windowSized(const Size(700, 450));
      expect(window.follower.following, isFalse);

      window.follower.zoom = 1.25;
      expect(window.constraints.last, const BoxConstraints(minWidth: 775, minHeight: 525));
      expect(window.sizes.last, const Size(775, 525), reason: 'grown to the zoomed minimum');
      window.follower.windowSized(const Size(775, 525));
      final int asked = window.sizes.length;
      window.follower.zoom = 1;
      expect(window.sizes, hasLength(asked), reason: 'a larger frame is kept');
    });
  });

  group('NaturalHeight', () {
    testWidgets("reports the child's natural height under the width, capped, and lays it out to the constraints", (
      tester,
    ) async {
      final heights = <double>[];
      var content = 300.0;
      late StateSetter setContent;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 620,
              height: 500,
              child: NaturalHeight(
                onHeight: heights.add,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    setContent = setState;
                    return SizedBox(height: content);
                  },
                ),
              ),
            ),
          ),
        ),
      );

      expect(heights, <double>[300]);
      expect(tester.getSize(find.byType(NaturalHeight)), const Size(620, 500), reason: 'laid out to the constraints');

      setContent(() => content = 1000);
      await tester.pump();
      expect(heights, <double>[300, 740], reason: 'capped at the maximum');

      setContent(() => content = 1200);
      await tester.pump();
      expect(heights, <double>[300, 740], reason: 'reported only when it changed');
    });

    testWidgets('limited, it reports the natural height and lays a higher child out within the window', (tester) async {
      final heights = <double>[];
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      var content = 600.0;
      late StateSetter setContent;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 620,
              height: 400,
              child: NaturalHeight(
                limited: true,
                onHeight: heights.add,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(
                      child: SingleChildScrollView(
                        controller: scroll,
                        child: StatefulBuilder(
                          builder: (context, setState) {
                            setContent = setState;
                            return SizedBox(height: content);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(key: ValueKey<String>('footer'), height: 50),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final Rect window = tester.getRect(find.byType(NaturalHeight));
      double footer() => tester.getRect(find.byKey(const ValueKey<String>('footer'))).bottom;
      expect(heights, <double>[650]);
      expect(footer(), window.bottom, reason: 'the footer shows');
      expect(scroll.position.maxScrollExtent, 250, reason: 'the body scrolls');

      scroll.jumpTo(250);
      setContent(() => content = 610);
      await tester.pump();
      expect(heights, <double>[650, 660], reason: 'a change of the content still reaches the measure');
      expect(scroll.offset, 250, reason: 'measuring at the natural height moves no scroll position');

      setContent(() => content = 100);
      await tester.pump();
      expect(heights, <double>[650, 660, 150]);
      expect(footer(), window.top + 150);
      expect(scroll.offset, 0);
    });

    testWidgets('without measuring it reports nothing', (tester) async {
      final heights = <double>[];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: NaturalHeight(onHeight: heights.add, measuring: false, child: const SizedBox(height: 10)),
        ),
      );

      expect(heights, isEmpty);
    });
  });
}
