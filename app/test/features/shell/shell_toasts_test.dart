// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

const _pill = Key('pill');
const _graphButton = Key('graph-button');

void main() {
  setUpIconRegistry();

  late ShellToasts toasts;
  late ShellController controller;
  setUp(() {
    toasts = ShellToasts();
    controller = ShellController();
  });
  tearDown(() {
    toasts.dispose();
    controller.dispose();
  });

  /// The project window's wiring: the shell with an @ pill, its toast slot the view while [ShellToasts.occupied].
  Future<void> pumpShell(WidgetTester tester, {bool reduceMotion = false}) async {
    useShellWindow(tester);
    await tester.pumpWidget(
      shellHost(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
            child: ListenableBuilder(
              listenable: toasts,
              builder: (context, _) => FloatingShell(
                controller: controller,
                graph: const Center(
                  child: Focus(key: _graphButton, autofocus: true, child: SizedBox.square(dimension: 40)),
                ),
                atPill: const SizedBox(key: _pill, width: 80, height: 36),
                toast: toasts.occupied ? ShellToastView(toasts: toasts) : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> ms(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

  testWidgets('a success hides after 6.5 s, then its exit plays and the @ pill returns', (tester) async {
    await pumpShell(tester);
    final Finder pill = find.byKey(_pill);
    expect(pill, findsOneWidget);
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    final Finder toastText = find.text('Abandoned a');
    expect(toastText, findsOneWidget);
    expect(pill, findsNothing, reason: 'the pill yields the slot');

    await ms(tester, 6400);
    expect(toasts.current, isNotNull);
    await ms(tester, 200);
    expect(toasts.current, isNull);
    expect(toasts.occupied, isTrue, reason: 'the exit still plays');
    expect(toastText, findsOneWidget);

    await ms(tester, 200);
    expect(toasts.occupied, isFalse);
    expect(toastText, findsNothing);
    expect(pill, findsOneWidget);
  });

  testWidgets('hovering pauses the hold; leaving resumes it', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 300);
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(find.text('Abandoned a')));
    await tester.pump();

    await ms(tester, 10000);
    expect(toasts.current, isNotNull);

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await ms(tester, 6300);
    expect(toasts.current, isNull);
  });

  testWidgets('a toast with jj warnings stays past the hold until ×; a newer success shows below it and leaves', (
    tester,
  ) async {
    await pumpShell(tester);
    toasts.show(_entry('Pushed main · Skipped signing 1 immutable commits', tone: ZsToastTone.warn, stays: true));
    await tester.pump();
    await ms(tester, 20000);
    expect(toasts.current, isNotNull, reason: 'the warning is not missed');

    await tester.tap(find.bySemanticsLabel('Dismiss'));
    await tester.pump();
    expect(toasts.current, isNull);
    await ms(tester, 400);

    toasts.show(_entry('Pushed main', tone: ZsToastTone.warn, stays: true));
    await tester.pump();
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 400);
    expect(find.text('Pushed main'), findsOneWidget, reason: 'a newer toast never pushes one that stays away');
    expect(find.text('Abandoned a'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Abandoned a')).dy,
      greaterThan(tester.getCenter(find.text('Pushed main')).dy),
      reason: 'the slot sits below the stack',
    );
    await ms(tester, 6200);
    expect(toasts.slot, isNull, reason: 'the success keeps its hold');
    await ms(tester, 400);
    expect(find.text('Abandoned a'), findsNothing);
    expect(find.text('Pushed main'), findsOneWidget, reason: 'the stayer stays until ×');
    expect(toasts.slot, isNull);
    expect(toasts.stack, hasLength(1));
  });

  testWidgets('staying toasts stack 8 apart, the newest lowest; no header below two', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Fetch failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    expect(find.byType(ZsToastStackHeader), findsNothing);
    toasts.show(_entry('Push failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    final Rect older = tester.getRect(find.ancestor(of: find.text('Fetch failed'), matching: find.byType(ZsToast)));
    final Rect newer = tester.getRect(find.ancestor(of: find.text('Push failed'), matching: find.byType(ZsToast)));
    expect(newer.top - older.bottom, 8);
    expect(find.text('Dismiss all'), findsOneWidget, reason: 'from two on');
    expect(find.textContaining('more'), findsNothing);
    expect(
      tester.getRect(find.text('Dismiss all')).bottom,
      lessThan(older.top),
      reason: 'the header sits above the stack',
    );
  });

  testWidgets('four stayers show the newest three under "1 more"; "1 more" shows all four', (tester) async {
    await pumpShell(tester);
    for (final name in <String>['one', 'two', 'three', 'four']) {
      toasts.show(_entry('Failed $name', tone: ZsToastTone.error));
      await tester.pump();
    }
    await ms(tester, 400);
    expect(find.text('Failed one'), findsNothing);
    expect(find.text('Failed four'), findsOneWidget);
    expect(find.text('1 more'), findsOneWidget);
    expect(find.text('Dismiss all'), findsOneWidget);

    await tester.tap(find.text('1 more'));
    await tester.pump();
    await ms(tester, 400);
    expect(find.text('Failed one'), findsOneWidget);
    expect(find.textContaining('more'), findsNothing);
    expect(
      tester.getCenter(find.text('Failed one')).dy,
      lessThan(tester.getCenter(find.text('Failed two')).dy),
      reason: 'the oldest on top',
    );
  });

  testWidgets('dismissing a shown stayer of four brings the hidden one in on top; the dismissed one exits in place', (
    tester,
  ) async {
    await pumpShell(tester);
    final entries = <ShellToastEntry>[
      for (final name in <String>['one', 'two', 'three', 'four']) _entry('Failed $name', tone: ZsToastTone.error),
    ]..forEach(toasts.show);
    await tester.pump();
    await ms(tester, 400);
    final double threeY = tester.getCenter(find.text('Failed three')).dy;

    toasts.dismiss(entries[2]);
    await tester.pump();
    await ms(tester, 60);
    expect(find.text('1 more'), findsNothing);
    expect(find.text('Failed one'), findsOneWidget);
    expect(find.text('Failed three'), findsOneWidget, reason: 'its exit still plays');
    expect(tester.getCenter(find.text('Failed three')).dy, greaterThan(threeY), reason: 'dropping where it was');
    expect(
      tester.getCenter(find.text('Failed one')).dy,
      lessThan(tester.getCenter(find.text('Failed two')).dy),
      reason: 'the oldest on top',
    );
    await ms(tester, 400);
    expect(find.text('Failed three'), findsNothing);
    expect(find.text('Failed one'), findsOneWidget);
  });

  testWidgets('a slot toast shown in the frame the last exit ends still shows and holds', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 400);
    toasts.dismiss();
    // The first frame starts the exit's ticker; the exit is 180 ms.
    await tester.pump();
    await ms(tester, 170);
    expect(find.text('Abandoned a'), findsOneWidget);
    toasts.show(_entry('Abandoned b'));
    // The exit ends in this frame's tick, before the column rebuilds with the new toast.
    await ms(tester, 20);
    await ms(tester, 400);
    expect(find.text('Abandoned b'), findsOneWidget);
    await ms(tester, 6400);
    expect(toasts.current, isNull, reason: 'it holds');
    await ms(tester, 400);
    expect(toasts.occupied, isFalse);
  });

  testWidgets('Dismiss all plays every stacked exit and leaves the slot', (tester) async {
    await pumpShell(tester);
    toasts
      ..show(_entry('Fetch failed', tone: ZsToastTone.error))
      ..show(_entry('Push failed', tone: ZsToastTone.error))
      ..show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 400);
    await tester.tap(find.text('Dismiss all'));
    await tester.pump();
    await ms(tester, 60);
    expect(toasts.stack, isEmpty);
    expect(find.text('Fetch failed'), findsOneWidget, reason: 'its exit still plays');
    await ms(tester, 400);
    expect(find.text('Fetch failed'), findsNothing);
    expect(find.text('Push failed'), findsNothing);
    expect(find.text('Abandoned a'), findsOneWidget);
    expect(toasts.occupied, isTrue);
  });

  testWidgets('a fourth staying toast sends the oldest behind "1 more" at once, without its exit', (tester) async {
    await pumpShell(tester);
    for (final name in <String>['one', 'two', 'three']) {
      toasts.show(_entry('Failed $name', tone: ZsToastTone.error));
    }
    await tester.pump();
    await ms(tester, 400);
    expect(find.text('Failed one'), findsOneWidget);

    toasts.show(_entry('Failed four', tone: ZsToastTone.error));
    await tester.pump();
    expect(find.text('Failed one'), findsNothing, reason: 'it is still stacked, so it plays no dismiss exit');
    expect(find.text('1 more'), findsOneWidget);
    await ms(tester, 400);
    expect(find.text('Failed four'), findsOneWidget);
  });

  testWidgets('an expanded stack takes at most half the window and scrolls, the newest in view', (tester) async {
    await pumpShell(tester);
    for (var i = 1; i <= 14; i++) {
      toasts.show(_entry('Failed $i', tone: ZsToastTone.error));
    }
    await tester.pump();
    await ms(tester, 400);
    await tester.tap(find.text('11 more'));
    await tester.pump();
    await ms(tester, 400);
    final Finder scroll = find.byKey(const ValueKey<String>('toast-stack-scroll'));
    final double window = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.getSize(scroll).height, lessThanOrEqualTo(window / 2));
    final Rect view = tester.getRect(scroll);
    expect(view.contains(tester.getCenter(find.text('Failed 14'))), isTrue, reason: 'the newest lowest, in view');
    expect(view.contains(tester.getCenter(find.text('Failed 1'))), isFalse, reason: 'the oldest scrolled away');
  });

  testWidgets('a repeat of the same kind replaces its earlier toast in place', (tester) async {
    await pumpShell(tester);
    toasts
      ..show(_entry('Fetch failed: first', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed))
      ..show(_entry('Push failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    final double first = tester.getCenter(find.text('Fetch failed: first')).dy;

    toasts.show(_entry('Fetch failed: second', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed));
    await tester.pump();
    await ms(tester, 60);
    expect(find.text('Fetch failed: first'), findsOneWidget, reason: 'fading in place');
    expect(toasts.stack, hasLength(2));
    await ms(tester, 400);
    expect(find.text('Fetch failed: first'), findsNothing);
    expect(tester.getCenter(find.text('Fetch failed: second')).dy, first, reason: 'in its place, above the push');
  });

  testWidgets('a repeat of a kind hidden behind "N more" shows at the newest end', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Fetch failed: first', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed));
    for (final name in <String>['one', 'two', 'three']) {
      toasts.show(_entry('Failed $name', tone: ZsToastTone.error));
    }
    await tester.pump();
    await ms(tester, 400);
    expect(find.text('Fetch failed: first'), findsNothing, reason: 'it waits behind "1 more"');

    toasts.show(_entry('Fetch failed: second', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed));
    await tester.pump();
    await ms(tester, 400);
    expect(find.text('Fetch failed: second'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Fetch failed: second')).dy,
      greaterThan(tester.getCenter(find.text('Failed three')).dy),
      reason: 'the newest lowest',
    );
    expect(find.text('1 more'), findsOneWidget, reason: 'the count is unchanged');
  });

  testWidgets('× on a stacked toast under a newer slot toast closes that toast only', (tester) async {
    await pumpShell(tester);
    toasts
      ..show(_entry('Fetch failed', tone: ZsToastTone.error))
      ..show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 400);
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: find.text('Fetch failed'), matching: find.byType(ZsToast)),
        matching: _control('toast-dismiss'),
      ),
    );
    await tester.pump();
    await ms(tester, 400);
    expect(find.text('Fetch failed'), findsNothing);
    expect(find.text('Abandoned a'), findsOneWidget);
    expect(toasts.current?.tone, ZsToastTone.success);
  });

  testWidgets('dismissing a middle stacked toast keeps its neighbours in their places', (tester) async {
    await pumpShell(tester);
    final ShellToastEntry middle = _entry('Push failed', tone: ZsToastTone.error);
    toasts
      ..show(_entry('Fetch failed', tone: ZsToastTone.error))
      ..show(middle)
      ..show(_entry('Track failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    Element toastOf(String text) => tester.element(find.ancestor(of: find.text(text), matching: find.byType(ZsToast)));
    final Element oldest = toastOf('Fetch failed');
    final Element newest = toastOf('Track failed');
    final double oldestY = tester.getCenter(find.text('Fetch failed')).dy;
    final double newestY = tester.getCenter(find.text('Track failed')).dy;

    toasts.dismiss(middle);
    await tester.pump();
    await ms(tester, 60);
    expect(tester.getCenter(find.text('Fetch failed')).dy, oldestY, reason: 'the exit keeps its place');
    expect(tester.getCenter(find.text('Track failed')).dy, newestY);
    await ms(tester, 400);
    expect(find.text('Push failed'), findsNothing);
    expect(toastOf('Fetch failed'), oldest);
    expect(toastOf('Track failed'), newest);
    expect(tester.getCenter(find.text('Track failed')).dy, newestY, reason: 'the newest stays lowest');
    expect(tester.getCenter(find.text('Fetch failed')).dy, lessThan(newestY));
  });

  testWidgets('a warn toast without warnings hides after the hold', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Pushed main', tone: ZsToastTone.warn));
    await tester.pump();
    await ms(tester, 6600);
    expect(toasts.current, isNull);
  });

  testWidgets('an error stays until ×; × hides at once', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Updating failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 20000);
    expect(toasts.current, isNotNull);

    await tester.tap(find.bySemanticsLabel('Dismiss'));
    await tester.pump();
    expect(toasts.current, isNull);
    await ms(tester, 200);
    expect(toasts.occupied, isFalse);
  });

  testWidgets('a second toast replaces the first: the old fades in place, the new enters, the hold restarts', (
    tester,
  ) async {
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 4000);
    toasts.show(_entry('Abandoned b'));
    await tester.pump();
    await ms(tester, 60);
    expect(find.text('Abandoned a'), findsOneWidget, reason: 'fading in place');
    expect(find.text('Abandoned b'), findsOneWidget);
    expect(tester.getCenter(find.text('Abandoned a')).dy, isNot(tester.getCenter(find.text('Abandoned b')).dy));

    await ms(tester, 100);
    expect(find.text('Abandoned a'), findsNothing);
    await ms(tester, 6000);
    expect(toasts.current, isNotNull, reason: 'the hold restarted with the new toast');
  });

  testWidgets('a one-line toast that replaces a two-line one sits at its final place from the start', (tester) async {
    await pumpShell(tester, reduceMotion: true);
    toasts.show(_entry('Skipping 1\nAbandoned a', maxLines: 2));
    await tester.pump();
    await ms(tester, 400);
    toasts.show(_entry('Abandoned b'));
    await tester.pump();
    await ms(tester, 60);
    expect(find.byType(ZsToast), findsNWidgets(2), reason: 'the old one still fades');
    final Finder shown = find.ancestor(of: find.text('Abandoned b'), matching: find.byType(ZsToast));
    final double during = tester.getRect(shown).bottom;

    await ms(tester, 400);
    expect(find.byType(ZsToast), findsOneWidget);
    expect(during, tester.getRect(shown).bottom);
  });

  testWidgets('it enters with a 10 px rise; under reduce motion it only fades', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    final double settled = await () async {
      await ms(tester, 1000);
      return tester.getCenter(find.text('Abandoned a')).dy;
    }();
    toasts.dismiss();
    // The first frame starts the exit's ticker.
    await tester.pump();
    await ms(tester, 400);
    expect(toasts.occupied, isFalse);

    toasts.show(_entry('Abandoned b'));
    await tester.pump();
    await ms(tester, 20);
    expect(tester.getCenter(find.text('Abandoned b')).dy, greaterThan(settled + 5));

    await pumpShell(tester, reduceMotion: true);
    toasts.dismiss();
    await tester.pump();
    await ms(tester, 400);
    expect(toasts.occupied, isFalse);
    toasts.show(_entry('Abandoned c'));
    await tester.pump();
    await ms(tester, 20);
    expect(tester.getCenter(find.text('Abandoned c')).dy, settled);
    expect(ZsFade.of(tester.element(_toastGlass)), lessThan(1), reason: 'it still fades');
  });

  testWidgets('the glass fades through ZsFade, never an Opacity above it', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a'));
    await tester.pump();
    await ms(tester, 20);
    expect(find.ancestor(of: _toastGlass, matching: find.byType(ZsFade)), findsWidgets);
    expect(find.ancestor(of: _toastGlass, matching: find.byType(Opacity)), findsNothing);
    expect(find.ancestor(of: _toastGlass, matching: find.byType(FadeTransition)), findsNothing);
  });

  testWidgets('its buttons are no Tab stops; F6 moves focus to Undo, then Tab reaches ×', (tester) async {
    final undos = <String>[];
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a', undos: undos));
    await tester.pump();
    await ms(tester, 300);
    final FocusNode graph = Focus.of(
      tester.element(find.descendant(of: find.byKey(_graphButton), matching: find.byType(SizedBox))),
    )..requestFocus();
    await tester.pump();
    expect(graph.hasPrimaryFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final bool undoFocusedAfterTab = _focused('undo');
    expect(undoFocusedAfterTab, isFalse);
    final bool dismissFocusedAfterTab = _focused('toast-dismiss');
    expect(dismissFocusedAfterTab, isFalse);

    graph.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await tester.pump();
    final bool undoFocusedAfterF6 = _focused('undo');
    expect(undoFocusedAfterF6, isTrue);

    await ms(tester, 10000);
    expect(toasts.current, isNotNull, reason: 'focus inside holds it');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final bool dismissFocusedAfterSecondTab = _focused('toast-dismiss');
    expect(dismissFocusedAfterSecondTab, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(toasts.current, isNull);
    expect(undos, isEmpty);
    await ms(tester, 200);
    await ms(tester, 200);
    expect(toasts.occupied, isFalse);
    expect(graph.hasPrimaryFocus, isTrue, reason: 'focus returns to where F6 took it from');
  });

  testWidgets('F6 then Tab reaches every stacked button and the header pill; the last one gone returns focus', (
    tester,
  ) async {
    await pumpShell(tester);
    toasts
      ..show(_entry('Fetch failed', tone: ZsToastTone.error))
      ..show(_entry('Push failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    final FocusNode graph = Focus.of(
      tester.element(find.descendant(of: find.byKey(_graphButton), matching: find.byType(SizedBox))),
    )..requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await tester.pump();
    final Finder column = find.byType(ShellToastView);
    final reached = <FocusNode>{};
    for (var i = 0; i < 5; i++) {
      final FocusNode node = FocusManager.instance.primaryFocus!;
      final bool inside = find
          .ancestor(of: find.byElementPredicate((element) => element == node.context), matching: column)
          .evaluate()
          .isNotEmpty;
      expect(inside, isTrue, reason: 'Tab $i stays among the toasts');
      reached.add(node);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(reached, hasLength(5), reason: 'Dismiss all, then Undo and × of both toasts');

    toasts
      ..dismiss()
      ..dismiss();
    await tester.pump();
    await ms(tester, 400);
    await ms(tester, 100);
    expect(toasts.occupied, isFalse);
    expect(graph.hasPrimaryFocus, isTrue, reason: 'focus returns to where F6 took it from');
  });

  testWidgets('a toast added to the stack keeps the others\' elements, so each is announced once', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Fetch failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    final Element before = tester.element(find.ancestor(of: find.text('Fetch failed'), matching: find.byType(ZsToast)));
    toasts.show(_entry('Push failed', tone: ZsToastTone.error));
    await tester.pump();
    await ms(tester, 400);
    expect(tester.element(find.ancestor(of: find.text('Fetch failed'), matching: find.byType(ZsToast))), before);
  });

  testWidgets('a toast replaced under the pointer does not leave the new one paused', (tester) async {
    await pumpShell(tester);
    toasts.show(_entry('Abandoned a long list of changes, one after another'));
    await tester.pump();
    await ms(tester, 300);
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    // Over the long toast's text near its start, where the short one does not reach.
    final Offset pointer = tester.getTopLeft(find.textContaining('Abandoned a long')) + const Offset(4, 6);
    await mouse.addPointer(location: pointer);
    await tester.pump();

    toasts.show(_entry('Moved b'));
    await tester.pump();
    await ms(tester, 300);
    expect(tester.getRect(find.byType(ZsToast).last).contains(pointer), isFalse, reason: 'the pointer is off B');
    await ms(tester, 6400);
    expect(toasts.current, isNull);
  });

  group('the model', () {
    test('a stayer joins the stack, any other the slot; current is the newest still showing', () {
      final ShellToastEntry error = _entry('e', tone: ZsToastTone.error);
      final ShellToastEntry warned = _entry('w', tone: ZsToastTone.warn, stays: true);
      final ShellToastEntry a = _entry('a');
      final ShellToastEntry b = _entry('b', tone: ZsToastTone.warn);
      toasts
        ..show(error)
        ..show(a)
        ..show(warned);
      expect(toasts.stack, <ShellToastEntry>[error, warned]);
      expect(toasts.slot, a);
      expect(toasts.current, warned);
      toasts.show(b);
      expect(toasts.slot, b, reason: 'a refusal replaces the slot');
      expect(toasts.current, b);
      toasts.dismiss(b);
      expect(toasts.current, warned);
      expect(toasts.shows(a), isFalse);
    });

    test('an equal kind replaces the stacked toast at its index; a null kind never matches', () {
      final ShellToastEntry first = _entry('1', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      final ShellToastEntry other = _entry('o', tone: ZsToastTone.error);
      final ShellToastEntry again = _entry('2', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      final ShellToastEntry plain = _entry('p', tone: ZsToastTone.error);
      toasts
        ..show(first)
        ..show(other)
        ..show(again)
        ..show(plain);
      expect(toasts.stack, <ShellToastEntry>[again, other, plain]);
      expect(toasts.shows(first), isFalse);
      expect(toasts.current, plain);
    });

    test('a repeat of a hidden kind moves to the newest end; a shown one keeps its index', () {
      final ShellToastEntry first = _entry('1', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      final others = <ShellToastEntry>[for (var i = 0; i < 3; i++) _entry('o$i', tone: ZsToastTone.error)];
      final ShellToastEntry again = _entry('2', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      toasts.show(first);
      others.forEach(toasts.show);
      toasts.show(again);
      expect(toasts.stack, <ShellToastEntry>[...others, again]);
      expect(toasts.shownStack, contains(again));

      final ShellToastEntry third = _entry('3', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      toasts.show(third);
      expect(toasts.stack.last, third, reason: 'shown, so in place');
      expect(toasts.stack, hasLength(4));
    });

    test('dismissing a stacked toast that is not the newest keeps the rest', () {
      final ShellToastEntry older = _entry('e1', tone: ZsToastTone.error);
      final ShellToastEntry newer = _entry('e2', tone: ZsToastTone.error);
      final ShellToastEntry a = _entry('a');
      toasts
        ..show(older)
        ..show(newer)
        ..show(a)
        ..dismiss(older);
      expect(toasts.stack, <ShellToastEntry>[newer]);
      expect(toasts.slot, a);
      expect(toasts.current, a);
      toasts.dismiss(a);
      expect(toasts.current, newer);
    });

    test('shownStack is the newest three until expand; the expansion resets at three or fewer', () {
      final entries = <ShellToastEntry>[for (var i = 0; i < 4; i++) _entry('$i', tone: ZsToastTone.error)]
        ..forEach(toasts.show);
      expect(toasts.shownStack, entries.sublist(1));
      toasts.expand();
      expect(toasts.expanded, isTrue, reason: 'one waits');
      expect(toasts.shownStack, entries);
      toasts.dismiss(entries.last);
      expect(toasts.expanded, isFalse);
      toasts.expand();
      expect(toasts.expanded, isFalse, reason: 'nothing waits');
    });

    test('dismissAll clears the stack, keeps the slot, and occupied lasts until exited', () {
      final ShellToastEntry a = _entry('a');
      toasts
        ..show(_entry('e', tone: ZsToastTone.error))
        ..show(a)
        ..dismissAll();
      expect(toasts.stack, isEmpty);
      expect(toasts.slot, a);
      toasts.exited();
      expect(toasts.occupied, isTrue, reason: 'the slot still shows');
      toasts.dismiss(a);
      expect(toasts.current, isNull);
      expect(toasts.occupied, isTrue);
      toasts.exited();
      expect(toasts.occupied, isFalse);
    });
  });

  test('dismiss of an entry that is no longer current does nothing; exited ends the slot', () {
    final ShellToastEntry a = _entry('a');
    final ShellToastEntry b = _entry('b');
    toasts
      ..show(a)
      ..show(b)
      ..dismiss(a);
    expect(toasts.current, b);
    toasts.dismiss(b);
    expect(toasts.occupied, isTrue);
    toasts.exited();
    expect(toasts.occupied, isFalse);
  });
}

final Finder _toastGlass = find.descendant(of: find.byType(ZsToast), matching: find.byType(ZsGlass));

/// A toast entry saying [text], with an Undo button counting its presses in [undos].
ShellToastEntry _entry(
  String text, {
  ZsToastTone tone = ZsToastTone.success,
  List<String>? undos,
  bool stays = false,
  ShellToastKind? kind,
  int maxLines = 1,
}) => ShellToastEntry(
  tone: tone,
  stays: stays,
  kind: kind,
  build: (context, dismiss) => ZsToast(
    tone: tone,
    maxLines: maxLines,
    message: TextSpan(text: text),
    actions: <ZsToastAction>[
      ZsToastAction(
        label: 'Undo',
        tooltip: 'Takes back the last operation.',
        cmd: 'jj undo',
        identifier: 'undo',
        onPressed: () => undos?.add(text),
      ),
    ],
    onDismiss: dismiss,
  ),
);

Finder _control(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsControlCore && widget.identifier == identifier);

/// Whether the primary focus lies inside the control [identifier].
bool _focused(String identifier) {
  final BuildContext? context = FocusManager.instance.primaryFocus?.context;
  return context != null &&
      find
          .ancestor(of: find.byElementPredicate((element) => element == context), matching: _control(identifier))
          .evaluate()
          .isNotEmpty;
}
