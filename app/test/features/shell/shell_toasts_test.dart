// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport, SemanticsRole;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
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

  test('toastListText joins a plain list as toastList does: a, a and b, a, b and c', () {
    final strings = AppLocalizationsEn();
    expect(
      <String>[
        for (final int n in <int>[0, 1, 2, 3]) toastListText(strings, <String>['a', 'b', 'c'].take(n).toList()),
      ],
      <String>['', 'a', 'a and b', 'a, b and c'],
    );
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

  /// Shows [entry] and lets it enter for [enter] ms, from which its hold counts.
  Future<void> show(WidgetTester tester, ShellToastEntry entry, {int enter = 0}) async {
    toasts.show(entry);
    await tester.pump();
    await ms(tester, enter);
  }

  group('the hold', () {
    testWidgets('a success goes after 6.5 s, then its exit plays and the @ pill returns', (tester) async {
      await pumpShell(tester);
      final Finder pill = find.byKey(_pill);
      expect(pill, findsOneWidget);
      await show(tester, _entry('Abandoned a'));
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

    for (final (String what, ZsToastTone tone, bool warned) in <(String, ZsToastTone, bool)>[
      ('a refusal', ZsToastTone.warn, false),
      ('a toast with a jj warning', ZsToastTone.warn, true),
      ('a failure', ZsToastTone.error, false),
    ]) {
      testWidgets('$what goes after 6.5 s too', (tester) async {
        await pumpShell(tester);
        await show(tester, _entry('Pushed main', tone: tone, warned: warned));
        await ms(tester, 6400);
        expect(toasts.current, isNotNull);
        await ms(tester, 200);
        expect(toasts.current, isNull);
      });
    }

    testWidgets('a toast of three lines, one of them wrapped, goes after 9.5 s', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('${List<String>.filled(21, 'line').join(' ')}\nshort', maxLines: 12));
      expect(
        tester.getSize(find.textContaining('short')).height,
        closeTo(3 * ZsType.control.fontSize! * 1.35, 2),
        reason: 'the case: three lines',
      );
      await ms(tester, 9400);
      expect(toasts.current, isNotNull);
      await ms(tester, 200);
      expect(toasts.current, isNull);
    });

    testWidgets('a toast of twelve lines goes after 15 s', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry(List<String>.filled(20, 'line').join('\n'), maxLines: 12));
      await ms(tester, 14900);
      expect(toasts.current, isNotNull);
      await ms(tester, 200);
      expect(toasts.current, isNull);
    });

    testWidgets('a toast that wraps when the window gets narrower keeps the time it had and gets the line on top', (
      tester,
    ) async {
      await pumpShell(tester);
      await show(tester, _entry(List<String>.filled(16, 'line').join(' '), maxLines: 12));
      final double oneLine = tester.getSize(find.textContaining('line')).height;
      await ms(tester, 4000);
      tester.view.physicalSize = Size(800, tester.view.physicalSize.height);
      await tester.pump();
      expect(
        tester.getSize(find.textContaining('line')).height,
        closeTo(2 * oneLine, 2),
        reason: 'the case: two lines',
      );
      // The lines are known after the frame; the next one goes on counting.
      await tester.pump();
      await ms(tester, 3900);
      expect(toasts.current, isNotNull);
      await ms(tester, 200);
      expect(toasts.current, isNull);
    });

    testWidgets('the pointer over a toast stops its time only; the rest runs once it leaves', (tester) async {
      await pumpShell(tester);
      toasts
        ..show(_entry('Abandoned a'))
        ..show(_entry('Abandoned b'));
      await tester.pump();
      await ms(tester, 3000);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(find.text('Abandoned a')));
      await tester.pump();

      await ms(tester, 3600);
      await ms(tester, 400);
      expect(find.text('Abandoned b'), findsNothing, reason: 'its own time ran on');
      await ms(tester, 10000);
      expect(find.text('Abandoned a'), findsOneWidget);

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      await ms(tester, 3400);
      expect(toasts.current, isNotNull, reason: '3 of its 6.5 s were over');
      await ms(tester, 200);
      expect(toasts.current, isNull);
    });

    testWidgets('a toast replaced under the pointer does not leave the new one paused', (tester) async {
      await pumpShell(tester);
      await show(
        tester,
        _entry('Abandoned a long list of changes, one after another', kind: ShellToastKind.syncFetchFailed),
        enter: 300,
      );
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      // Over the long toast's text near its start, where the short one does not reach.
      final Offset pointer = tester.getTopLeft(find.textContaining('Abandoned a long')) + const Offset(4, 6);
      await mouse.addPointer(location: pointer);
      await tester.pump();

      await show(tester, _entry('Moved b', kind: ShellToastKind.syncFetchFailed), enter: 300);
      expect(tester.getRect(find.byType(ZsToast).last).contains(pointer), isFalse, reason: 'the pointer is off B');
      await ms(tester, 6400);
      expect(toasts.current, isNull);
    });
  });

  group('the column', () {
    testWidgets('toasts of any tone stack 8 apart, the newest lowest, and nothing but toasts shows', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Fetch failed', tone: ZsToastTone.error), enter: 400);
      await show(tester, _entry('Abandoned a'), enter: 400);
      await show(tester, _entry('Abandoned b'), enter: 400);
      final rects = <Rect>[
        for (final text in <String>['Fetch failed', 'Abandoned a', 'Abandoned b'])
          tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(ZsToast))),
      ];
      expect(rects[1].top - rects[0].bottom, 8);
      expect(rects[2].top - rects[1].bottom, 8);
      final int buttons = find
          .descendant(of: find.byType(ShellToastView), matching: find.byType(ZsControlCore))
          .evaluate()
          .length;
      expect(buttons, 6, reason: "each toast's Undo and ×");
    });

    testWidgets('a fourth toast sends the one shown longest ago away with its exit; the others keep their time', (
      tester,
    ) async {
      await pumpShell(tester);
      for (final name in <String>['one', 'two', 'three']) {
        await show(tester, _entry('Failed $name', tone: ZsToastTone.error), enter: 1000);
      }
      await show(tester, _entry('Failed four', tone: ZsToastTone.error));
      await ms(tester, 60);
      expect(find.text('Failed one'), findsOneWidget, reason: 'its exit plays');
      expect(ZsFade.of(tester.element(find.text('Failed one'))), lessThan(1));
      await ms(tester, 340);
      expect(find.text('Failed one'), findsNothing);
      for (final name in <String>['two', 'three', 'four']) {
        expect(find.text('Failed $name'), findsOneWidget);
      }

      // "two" came 2 s before "four": 2.4 s of its 6.5 s are over.
      await ms(tester, 4000);
      expect(toasts.shown, hasLength(3));
      await ms(tester, 200);
      expect(toasts.shown, hasLength(2), reason: '"two" went on its own time');
      await ms(tester, 1000);
      expect(toasts.shown, hasLength(1));
      await ms(tester, 800);
      expect(toasts.shown, hasLength(1), reason: '"four" has its own 6.5 s');
    });

    testWidgets('a repeat of a kind that shows replaces it in place and holds anew', (tester) async {
      await pumpShell(tester);
      toasts
        ..show(_entry('Fetch failed: first', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed))
        ..show(_entry('Push failed', tone: ZsToastTone.error));
      await tester.pump();
      await ms(tester, 5000);
      final double first = tester.getCenter(find.text('Fetch failed: first')).dy;

      await show(
        tester,
        _entry('Fetch failed: second', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed),
      );
      await ms(tester, 60);
      expect(find.text('Fetch failed: first'), findsOneWidget, reason: 'fading in place');
      expect(toasts.shown, hasLength(2));
      await ms(tester, 400);
      expect(find.text('Fetch failed: first'), findsNothing);
      expect(tester.getCenter(find.text('Fetch failed: second')).dy, first, reason: 'in its place, above the push');
      await ms(tester, 5900);
      expect(toasts.shown, hasLength(1), reason: 'the push went, the repeat holds anew');
      await ms(tester, 300);
      expect(toasts.shown, isEmpty);
    });

    testWidgets('three tall toasts scroll inside half the window, the newest in view, and every × can be clicked', (
      tester,
    ) async {
      await pumpShell(tester);
      for (var i = 1; i <= 3; i++) {
        toasts.show(_entry('Failed $i${'\nline' * 11}', tone: ZsToastTone.error, maxLines: 12));
      }
      await tester.pump();
      await ms(tester, 400);
      final Finder scroll = find.byKey(const ValueKey<String>('toast-stack-scroll'));
      final double window = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(tester.getSize(scroll).height, window / 2);
      final Rect? clip = _columnClip(tester);
      expect(clip, Offset.zero & tester.getSize(scroll));
      Finder toast(int i) => find.ancestor(of: find.textContaining('Failed $i'), matching: find.byType(ZsToast));
      expect(tester.getRect(toast(3)).bottom, tester.getRect(scroll).bottom, reason: 'the newest in view');
      expect(tester.getRect(toast(1)).top, lessThan(tester.getRect(scroll).top), reason: 'the oldest scrolled away');

      for (final i in <int>[1, 2, 3]) {
        final Finder close = find.descendant(of: toast(i), matching: _control('toast-dismiss'));
        // The wheel, as a user reaches it.
        final bool above = tester.getCenter(close).dy < tester.getRect(scroll).top;
        if (above) {
          final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(tester.getCenter(scroll));
          await tester.sendEventToBinding(mouse.scroll(const Offset(0, -1000)));
          await tester.pump();
        }
        expect(tester.getRect(scroll).contains(tester.getCenter(close)), isTrue);
        await tester.tapAt(tester.getCenter(close));
        await tester.pump();
        await ms(tester, 200);
        await ms(tester, 200);
        expect(toast(i), findsNothing);
      }
      expect(toasts.shown, isEmpty);
    });

    testWidgets('a column that fits is not clipped, so shadows and the rise stay whole', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Abandoned a'), enter: 20);
      final Rect? clip = _columnClip(tester);
      expect(clip, isNull);
    });

    testWidgets('a toast shown in the frame the last exit ends still shows and holds', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Abandoned a'), enter: 400);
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

    testWidgets('× closes its own toast at once, not the newest', (tester) async {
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

    testWidgets('dismissing a middle toast keeps its neighbours in their places', (tester) async {
      await pumpShell(tester);
      final ShellToastEntry middle = _entry('Push failed', tone: ZsToastTone.error);
      toasts
        ..show(_entry('Fetch failed', tone: ZsToastTone.error))
        ..show(middle)
        ..show(_entry('Track failed', tone: ZsToastTone.error));
      await tester.pump();
      await ms(tester, 400);
      Element toastOf(String text) =>
          tester.element(find.ancestor(of: find.text(text), matching: find.byType(ZsToast)));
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

    testWidgets('a one-line toast that replaces a two-line one sits at its final place from the start', (tester) async {
      await pumpShell(tester, reduceMotion: true);
      await show(
        tester,
        _entry('Skipping 1\nAbandoned a', maxLines: 2, kind: ShellToastKind.syncFetchFailed),
        enter: 400,
      );
      await show(tester, _entry('Abandoned b', kind: ShellToastKind.syncFetchFailed), enter: 60);
      expect(find.byType(ZsToast), findsNWidgets(2), reason: 'the old one still fades');
      final Finder shown = find.ancestor(of: find.text('Abandoned b'), matching: find.byType(ZsToast));
      final double during = tester.getRect(shown).bottom;

      await ms(tester, 400);
      expect(find.byType(ZsToast), findsOneWidget);
      expect(during, tester.getRect(shown).bottom);
    });

    testWidgets('it enters with a 10 px rise; under reduce motion it only fades', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Abandoned a'), enter: 1000);
      final double settled = tester.getCenter(find.text('Abandoned a')).dy;
      toasts.dismiss();
      // The first frame starts the exit's ticker.
      await tester.pump();
      await ms(tester, 400);
      expect(toasts.occupied, isFalse);

      await show(tester, _entry('Abandoned b'), enter: 20);
      expect(tester.getCenter(find.text('Abandoned b')).dy, greaterThan(settled + 5));

      await pumpShell(tester, reduceMotion: true);
      toasts.dismiss();
      await tester.pump();
      await ms(tester, 400);
      expect(toasts.occupied, isFalse);
      await show(tester, _entry('Abandoned c'), enter: 20);
      expect(tester.getCenter(find.text('Abandoned c')).dy, settled);
      expect(ZsFade.of(tester.element(_toastGlass)), lessThan(1), reason: 'it still fades');
    });

    testWidgets('the glass fades through ZsFade, never an Opacity above it', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Abandoned a'), enter: 20);
      expect(find.ancestor(of: _toastGlass, matching: find.byType(ZsFade)), findsWidgets);
      expect(find.ancestor(of: _toastGlass, matching: find.byType(Opacity)), findsNothing);
      expect(find.ancestor(of: _toastGlass, matching: find.byType(FadeTransition)), findsNothing);
    });
  });

  group('a toast whose model changes', () {
    late ValueNotifier<String> model;
    late int undos;
    setUp(() {
      model = ValueNotifier<String>('at first');
      undos = 0;
    });
    tearDown(() => model.dispose());

    /// A toast that says [name] and the model's text, with an Undo while that is "at first".
    ShellToastEntry following(String name, {ShellToastKind? kind}) => ShellToastEntry(
      tone: ZsToastTone.success,
      kind: kind,
      listenable: model,
      build: (context, dismiss) => ZsToast(
        message: TextSpan(text: '$name ${model.value}'),
        actions: <ZsToastAction>[
          if (model.value == 'at first')
            ZsToastAction(label: 'Undo', tooltip: 'Takes it back.', onPressed: () => undos++),
        ],
        onDismiss: dismiss,
      ),
    );

    /// What the toast of [name] says, whether it has its Undo, and its width.
    (String?, bool, double) look(WidgetTester tester, String name) {
      final Finder text = find.textContaining(name);
      final Finder toast = find.ancestor(of: text, matching: find.byType(ZsToast));
      return (
        tester.widget<Text>(text).textSpan?.toPlainText(),
        find.descendant(of: toast, matching: find.text('Undo')).evaluate().isNotEmpty,
        tester.getSize(toast).width,
      );
    }

    testWidgets('leaving it keeps its look until it is gone, whether the change comes before the next frame or later', (
      tester,
    ) async {
      await pumpShell(tester);
      await show(tester, following('Moved'), enter: 400);
      final (String?, bool, double) last = look(tester, 'Moved');
      expect((last.$1, last.$2), ('Moved at first', true));
      final Element element = tester.element(find.byType(ZsToast));

      toasts.dismiss();
      model.value = 'before the frame';
      await tester.pump();
      expect(look(tester, 'Moved'), last);
      expect(tester.element(find.byType(ZsToast)), element, reason: 'it goes on, so VoiceOver hears no new toast');
      await tester.tapAt(tester.getCenter(find.text('Undo')));
      expect(undos, 0, reason: 'the button it keeps is only a look');
      await ms(tester, 60);
      model.value = 'during the exit';
      await tester.pump();
      expect(look(tester, 'Moved'), last);
      await ms(tester, 100);
      expect(look(tester, 'Moved'), last);
      await ms(tester, 60);
      expect(find.byType(ZsToast), findsNothing);
    });

    testWidgets('replaced by one of its kind it keeps its look while it fades; the new one follows the model', (
      tester,
    ) async {
      await pumpShell(tester);
      await show(tester, following('Old', kind: ShellToastKind.syncFetchFailed), enter: 400);
      model.value = 'standing';
      await tester.pump();
      final (String?, bool, double) last = look(tester, 'Old');
      expect((last.$1, last.$2), ('Old standing', false), reason: 'a standing toast follows');

      toasts.show(following('New', kind: ShellToastKind.syncFetchFailed));
      model.value = 'at first';
      await tester.pump();
      expect(look(tester, 'Old'), last);
      expect(look(tester, 'New').$1, 'New at first');
      await ms(tester, 40);
      model.value = 'later';
      await tester.pump();
      expect(look(tester, 'Old'), last);
      expect((look(tester, 'New').$1, look(tester, 'New').$2), ('New later', false));
      await ms(tester, 400);
      expect(find.textContaining('Old'), findsNothing);
    });

    testWidgets('shown again during its exit it shows the current state and follows the model again', (tester) async {
      await pumpShell(tester);
      final ShellToastEntry entry = following('Moved');
      await show(tester, entry, enter: 400);
      toasts.dismiss();
      model.value = 'meanwhile';
      await tester.pump();
      await ms(tester, 60);
      expect(look(tester, 'Moved').$1, 'Moved at first');

      toasts.show(entry);
      await tester.pump();
      expect((look(tester, 'Moved').$1, look(tester, 'Moved').$2), ('Moved meanwhile', false));
      model.value = 'after that';
      await tester.pump();
      expect(look(tester, 'Moved').$1, 'Moved after that');
    });
  });

  group('keys and VoiceOver', () {
    testWidgets('its buttons are no Tab stops; F6 moves focus to Undo, then Tab reaches ×', (tester) async {
      final undos = <String>[];
      await pumpShell(tester);
      await show(tester, _entry('Abandoned a', undos: undos), enter: 300);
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

    testWidgets('F6 then Tab reaches every button; focus inside stops the time of every toast', (tester) async {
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
      for (var i = 0; i < 4; i++) {
        final FocusNode node = FocusManager.instance.primaryFocus!;
        final bool inside = find
            .ancestor(of: find.byElementPredicate((element) => element == node.context), matching: column)
            .evaluate()
            .isNotEmpty;
        expect(inside, isTrue, reason: 'Tab $i stays among the toasts');
        reached.add(node);
        if (i < 3) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
      }
      expect(reached, hasLength(4), reason: 'Undo and × of both toasts');
      await ms(tester, 20000);
      expect(toasts.shown, hasLength(2));

      graph.requestFocus();
      await tester.pump();
      // The toasts hear it after the frame; the next one goes on counting.
      await tester.pump();
      await ms(tester, 6000);
      expect(toasts.shown, hasLength(2), reason: 'the rest of their time runs, and no more');
      await ms(tester, 600);
      expect(toasts.shown, isEmpty);
    });

    testWidgets('toasts that go while focus is inside give it back to where F6 took it from', (tester) async {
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
      expect(graph.hasPrimaryFocus, isFalse);
      toasts
        ..dismiss()
        ..dismiss();
      await tester.pump();
      await ms(tester, 400);
      await ms(tester, 100);
      expect(toasts.occupied, isFalse);
      expect(graph.hasPrimaryFocus, isTrue, reason: 'focus returns to where F6 took it from');
    });

    testWidgets('a toast is a live region when it comes, a failure an alert', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpShell(tester);
      await show(tester, _entry('Abandoned a'), enter: 400);
      await show(tester, _entry('Fetch failed', tone: ZsToastTone.error), enter: 400);
      expect(tester.getSemantics(find.bySemanticsLabel('Abandoned a')).flagsCollection.isLiveRegion, isTrue);
      expect(tester.getSemantics(find.bySemanticsLabel('Fetch failed')).role, SemanticsRole.alert);
      handle.dispose();
    });

    testWidgets("a toast with jj's diagram shows it and says its words, once; one without says its text", (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpShell(tester);
      final text = 'Fetch failed: $wideJjError';
      await show(tester, _entry(text, tone: ZsToastTone.error, maxLines: 12), enter: 400);
      final Finder toast = find.byType(ZsToast);
      expect(spokenIn(tester, toast), <String>['Fetch failed: $wideJjErrorSpoken', 'Undo', 'Dismiss']);
      expect(find.descendant(of: toast, matching: find.text(text, findRichText: true)), findsOneWidget);

      toasts.dismiss();
      await tester.pumpAndSettle();
      await show(tester, _entry('Several lines\nCaused by: one', maxLines: 12), enter: 400);
      expect(spokenIn(tester, toast).first, 'Several lines\nCaused by: one');
      handle.dispose();
    });

    testWidgets("a new toast keeps the others' elements, so each is announced once", (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Fetch failed', tone: ZsToastTone.error), enter: 400);
      final Finder toast = find.ancestor(of: find.text('Fetch failed'), matching: find.byType(ZsToast));
      final Element before = tester.element(toast);
      await show(tester, _entry('Push failed', tone: ZsToastTone.error), enter: 400);
      expect(tester.element(toast), before);
    });
  });

  group('what the badge counts', () {
    testWidgets('a failure whose hold ended, and one a fourth toast pushed out', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Fetch failed', tone: ZsToastTone.error));
      await ms(tester, 6400);
      expect(toasts.badge, 0, reason: 'the toast still shows it');
      await ms(tester, 200);
      expect(toasts.badge, 1);

      toasts
        ..show(_entry('Push failed', tone: ZsToastTone.error))
        ..show(_entry('a'))
        ..show(_entry('b'));
      expect(toasts.badge, 1);
      toasts.show(_entry('c'));
      expect(toasts.badge, 2);
    });

    testWidgets('not a failure closed with ×', (tester) async {
      await pumpShell(tester);
      await show(tester, _entry('Fetch failed', tone: ZsToastTone.error), enter: 400);
      await tester.tap(find.bySemanticsLabel('Dismiss'));
      await tester.pump();
      expect(toasts.current, isNull);
      expect(toasts.badge, 0);
      expect(toasts.messages.single.isNew, isFalse);
      await ms(tester, 400);
      expect(toasts.badge, 0);
    });
  });

  group('the model', () {
    late DateTime now;
    setUp(() {
      now = DateTime(2026, 12, 7, 9);
      toasts.dispose();
      toasts = ShellToasts(now: () => now);
    });

    ShellToastEntry failure(String text, {ShellToastKind? kind}) => _entry(text, tone: ZsToastTone.error, kind: kind);
    ShellToastEntry fetchFailed(String text) => failure(text, kind: ShellToastKind.syncFetchFailed);

    test('the newest three show, whatever their tone; current is the newest', () {
      final entries = <ShellToastEntry>[_entry('a'), failure('e'), _entry('w', warned: true), _entry('b')]
        ..forEach(toasts.show);
      expect(toasts.shown, entries.sublist(1));
      expect(toasts.current, entries.last);
      toasts.dismiss(entries.last);
      expect(toasts.current, entries[2]);
    });

    test('a repeat keeps its place but counts as new: the fourth toast sends another one away', () {
      final ShellToastEntry first = fetchFailed('1');
      final ShellToastEntry a = _entry('a');
      final ShellToastEntry b = _entry('b');
      final ShellToastEntry again = fetchFailed('2');
      final ShellToastEntry c = _entry('c');
      toasts
        ..show(first)
        ..show(a)
        ..show(b)
        ..show(again);
      expect(toasts.shown, <ShellToastEntry>[again, a, b]);
      toasts.show(c);
      expect(toasts.shown, <ShellToastEntry>[again, b, c]);
    });

    test('a null kind never matches', () {
      toasts
        ..show(failure('1'))
        ..show(failure('2'));
      expect(toasts.shown, hasLength(2));
      expect(toasts.messages, hasLength(2));
    });

    test('dismiss of an entry that no longer shows hides no other; exited ends the last exit', () {
      final ShellToastEntry a = _entry('a');
      final ShellToastEntry b = _entry('b');
      toasts
        ..show(a)
        ..show(b)
        ..dismiss(a)
        ..dismiss(a);
      expect(toasts.shown, <ShellToastEntry>[b]);
      toasts.exited();
      expect(toasts.occupied, isTrue, reason: 'b still shows');
      toasts.dismiss(b);
      expect(toasts.occupied, isTrue);
      toasts.exited();
      expect(toasts.occupied, isFalse);
    });

    test('every message is kept, newest first, with its time', () {
      final ShellToastEntry a = _entry('a');
      final ShellToastEntry b = failure('b');
      toasts.show(a);
      now = now.add(const Duration(minutes: 3));
      toasts
        ..show(b)
        ..dismiss(b)
        ..hide(a);
      expect(toasts.messages.map((m) => m.entry), <ShellToastEntry>[b, a]);
      expect(toasts.messages.map((m) => m.at), <DateTime>[now, now.subtract(const Duration(minutes: 3))]);
      expect(toasts.messages.map((m) => m.isNew), <bool>[false, true], reason: 'b was closed, a went by itself');
    });

    test('the badge counts unseen jj warnings and failures, in the error tone with a failure among them', () {
      final ShellToastEntry refusal = _entry('r', tone: ZsToastTone.warn);
      final ShellToastEntry warning = _entry('w', warned: true);
      final ShellToastEntry failed = failure('e');
      for (final (ShellToastEntry entry, int badge) in <(ShellToastEntry, int)>[
        (_entry('a'), 0),
        (refusal, 0),
        (warning, 1),
      ]) {
        toasts
          ..show(entry)
          ..hide(entry);
        expect(toasts.badge, badge);
      }
      expect(toasts.badgeTone, ZsBadgeTone.warn);
      toasts
        ..show(failed)
        ..hide(failed);
      expect(toasts.badge, 2);
      expect(toasts.badgeTone, ZsBadgeTone.error);
      // Its Retry in the list: seen.
      toasts.dismiss(failed);
      expect(toasts.badge, 1);
      expect(toasts.badgeTone, ZsBadgeTone.warn);
    });

    test('opening the list clears the badge and keeps the unseen ones new until it closes', () {
      final ShellToastEntry seen = failure('seen');
      final ShellToastEntry unseen = failure('unseen');
      toasts
        ..show(seen)
        ..dismiss(seen)
        ..show(unseen)
        ..hide(unseen)
        ..listOpened();
      expect(toasts.badge, 0);
      expect(toasts.messages.map((m) => m.isNew), <bool>[true, false]);

      final ShellToastEntry meanwhile = failure('meanwhile');
      toasts
        ..show(meanwhile)
        ..hide(meanwhile);
      expect(toasts.badge, 0, reason: 'a message while the list is open counts as seen');
      expect(toasts.messages.map((m) => m.isNew), <bool>[false, true, false]);

      toasts.listClosed();
      expect(toasts.badge, 0);
      expect(toasts.messages.map((m) => m.isNew), everyElement(isFalse));
    });

    test('the list stays open while its panel gives way to its flyout', () {
      toasts
        ..listOpened()
        ..listOpened()
        ..listClosed()
        ..show(failure('e'))
        ..hide(toasts.messages.first.entry);
      expect(toasts.badge, 0);
      final ShellToastEntry later = failure('later');
      toasts
        ..listClosed()
        ..show(later)
        ..hide(later);
      expect(toasts.badge, 1);
    });

    test('a repeat takes the earlier entry out: on top, unseen, with its new time and count', () {
      final ShellToastEntry first = fetchFailed('1');
      final ShellToastEntry other = failure('o');
      toasts
        ..show(first)
        ..dismiss(first)
        ..show(other)
        ..dismiss(other);
      expect(toasts.messages.last.times, 1);
      now = now.add(const Duration(minutes: 5));
      final ShellToastEntry again = fetchFailed('2');
      toasts
        ..show(again)
        ..hide(again);
      expect(toasts.messages.map((m) => m.entry), <ShellToastEntry>[again, other]);
      final ShellMessage top = toasts.messages.first;
      expect((top.times, top.at, top.isNew), (2, now, true));
      expect(toasts.badge, 1);

      toasts
        ..clear()
        ..show(fetchFailed('3'));
      expect(toasts.messages.single.times, 1, reason: 'counted since the last Clear');
    });

    test('Clear leaves a showing toast alone, and nothing is counted when it goes', () {
      final ShellToastEntry entry = failure('e');
      toasts
        ..show(entry)
        ..clear();
      expect(toasts.messages, isEmpty);
      expect(toasts.shown, <ShellToastEntry>[entry]);
      toasts.hide(entry);
      expect(toasts.badge, 0);
      expect(toasts.messages, isEmpty);
    });

    test('leaving takes the toasts at once, keeps seen and unseen, and ends every message', () {
      final ShellToastEntry seen = failure('seen');
      final ShellToastEntry unseen = failure('unseen');
      toasts
        ..show(seen)
        ..dismiss(seen)
        ..show(unseen);
      expect(toasts.messages.map((m) => m.live), everyElement(isTrue));
      toasts.leave();
      expect(toasts.shown, isEmpty);
      expect(toasts.occupied, isFalse, reason: 'no exit plays');
      expect(toasts.messages.map((m) => m.isNew), <bool>[true, false]);
      expect(toasts.messages.map((m) => m.live), everyElement(isFalse));
      expect(toasts.badge, 1);

      toasts.enter();
      expect(toasts.shown, isEmpty);
      expect(toasts.messages.map((m) => m.live), everyElement(isFalse), reason: 'their project objects are gone');
      final ShellToastEntry next = _entry('next');
      toasts.show(next);
      expect(toasts.shown, <ShellToastEntry>[next]);
      expect(toasts.messages.first.live, isTrue);
    });

    test('leaving with the list open closes it: what it showed is seen, what comes later is not', () {
      final ShellToastEntry entry = failure('e');
      toasts
        ..show(entry)
        ..hide(entry)
        ..listOpened()
        ..leave();
      expect(toasts.messages.single.isNew, isFalse);
      toasts.show(failure('late'));
      expect(toasts.badge, 1);
      expect(toasts.messages.first.isNew, isTrue);
      // The panel of the project that was left goes after the project.
      toasts.listClosed();
      expect(toasts.badge, 1);
    });

    test('a list still on screen when its project comes back is open again', () {
      toasts
        ..listOpened()
        ..leave()
        ..show(failure('late'))
        ..enter();
      expect(toasts.badge, 0);
      expect(toasts.messages.single.isNew, isTrue);
    });

    test('a message after the project was left only joins the list, without its actions', () {
      toasts
        ..leave()
        ..show(failure('late'));
      expect(toasts.shown, isEmpty);
      expect(toasts.occupied, isFalse);
      expect(toasts.messages.single.live, isFalse);
      expect(toasts.badge, 1);
    });
  });
}

final Finder _toastGlass = find.descendant(of: find.byType(ZsToast), matching: find.byType(ZsGlass));

/// What the toast column's scroll view clips its content to; null while the content fits.
Rect? _columnClip(WidgetTester tester) {
  final RenderObject viewport = RenderAbstractViewport.of(tester.renderObject(find.byType(ZsToast).first));
  late final RenderObject content;
  viewport.visitChildren((child) => content = child);
  return viewport.describeApproximatePaintClip(content);
}

/// A toast entry saying [text], with an Undo button counting its presses in [undos].
ShellToastEntry _entry(
  String text, {
  ZsToastTone tone = ZsToastTone.success,
  List<String>? undos,
  bool warned = false,
  ShellToastKind? kind,
  int maxLines = 1,
}) => ShellToastEntry(
  tone: tone,
  warned: warned,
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
