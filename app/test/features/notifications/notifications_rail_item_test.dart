// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();

  group('the callout', () {
    testWidgets('shows the newest three with the count and "+1 more", and counts nothing as seen', (tester) async {
      final _Rig rig = await _pump(tester);
      for (final text in <String>['One', 'Two', 'Three', 'Four']) {
        rig.report(text, tone: ZsToastTone.error);
      }
      await rig.toastsGone(tester);
      expect(_badge(tester), 4);
      await rig.hoverBell(tester);
      final Finder callout = find.byType(RailPreview);
      expect(_texts(tester, of: callout), <String>['Four', 'Three', 'Two']);
      expect(find.descendant(of: callout, matching: find.text('Notifications')), findsOneWidget);
      expect(find.descendant(of: callout, matching: find.text('4')), findsOneWidget);
      expect(_badge(tester), 4);
      await tester.tap(find.text('+1 more'));
      await tester.pumpAndSettle();
      expect(rig.shell.pinnedId, 'notifications');
      expect(_badge(tester), 0);
    });

    testWidgets('its buttons work by pointer and are no Tab stops', (tester) async {
      var retries = 0;
      final _Rig rig = await _pump(tester);
      rig.report('Fetch failed', tone: ZsToastTone.error, retry: () => retries++);
      await rig.toastsGone(tester);
      await rig.hoverBell(tester);
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<RailPreview>(),
          isNull,
        );
      }
      expect(_badge(tester), 1);
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
      await tester.pumpAndSettle();
      expect(_badge(tester), 0, reason: 'the action marks the message seen');
    });

    testWidgets('says so without a message; its times follow the minutes', (tester) async {
      final _Rig rig = await _pump(tester);
      await rig.hoverBell(tester);
      final Finder callout = find.byType(RailPreview);
      expect(find.descendant(of: callout, matching: find.textContaining('No messages yet.')), findsOneWidget);
      rig.report('Fetched from origin');
      await tester.pump();
      expect(find.descendant(of: callout, matching: find.textContaining('No messages yet.')), findsNothing);
      expect(_in(callout, 'now'), findsOneWidget);
      rig.advance(const Duration(minutes: 3));
      await tester.pump();
      expect(_in(callout, '3m ago'), findsOneWidget);
      await rig.toastsGone(tester);
    });

    testWidgets('a message of many lines unfolds inside the window and scrolls there', (tester) async {
      final _Rig rig = await _pump(tester);
      rig.report(<String>[for (var i = 0; i < 90; i++) 'Line $i'].join('\n'));
      await rig.toastsGone(tester);
      await rig.hoverBell(tester);
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      final Rect callout = tester.getRect(find.byType(RailPreview));
      expect(callout.top, 12);
      expect(callout.bottom, 900 - 12);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Show less'), 400, scrollable: _scrollableIn(find.byType(RailPreview)));
      expect(tester.getRect(find.text('Show less')).bottom, lessThan(900 - 12));
    });
  });

  group('the list', () {
    testWidgets('shows every message with its time, newest first; those unseen until it opened are semibold until it '
        'closes', (tester) async {
      final _Rig rig = await _pump(tester);
      rig
        ..report('Fetched from origin')
        ..advance(const Duration(minutes: 8))
        ..report('Fetch failed', tone: ZsToastTone.error);
      await tester.pump();
      rig.advance(const Duration(minutes: 4));
      await tester.tap(_close.first);
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      expect(_texts(tester, of: _panel), <String>['Fetch failed', 'Fetched from origin']);
      expect(_in(_panel, '4m ago'), findsOneWidget);
      expect(_in(_panel, '12m ago'), findsOneWidget);
      expect(_weight(tester, 'Fetched from origin'), FontWeight.w400, reason: 'closed with ×: seen');
      expect(_weight(tester, 'Fetch failed'), FontWeight.w600);
      rig.report('Committed');
      await tester.pump();
      expect(_weight(tester, 'Committed'), FontWeight.w400, reason: 'it came while the list was open');
      expect(_weight(tester, 'Fetch failed'), FontWeight.w600, reason: 'still open');
      await rig.toggleBell(tester);
      await rig.toggleBell(tester);
      expect(_weight(tester, 'Fetch failed'), FontWeight.w400);
    });

    testWidgets('its times follow the minutes', (tester) async {
      final _Rig rig = await _pump(tester);
      rig.report('Fetched from origin');
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      expect(_in(_panel, 'now'), findsOneWidget);
      rig.advance(const Duration(minutes: 3));
      await tester.pump();
      expect(_in(_panel, '3m ago'), findsOneWidget);
    });

    testWidgets('each row shows the glyph of its tone', (tester) async {
      final _Rig rig = await _pump(tester);
      rig
        ..report('Done')
        ..report('Refused', tone: ZsToastTone.warn)
        ..report('Failed', tone: ZsToastTone.error);
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      final ZsColors colors = ZsColors.of(tester.element(_panel));
      final Finder icons = find.descendant(
        of: find.descendant(of: _panel, matching: find.byType(ListView)),
        matching: find.byType(ZanshinIcon),
      );
      expect(
        tester.widgetList<ZanshinIcon>(icons).map((icon) => (icon.name, icon.color)),
        <(String, Color)>[(ZI.alert, colors.rem), (ZI.conflict, colors.warn), (ZI.check, colors.textDim)],
      );
    });

    testWidgets('a text of more than two lines folds behind "Show more", wrapped lines included; two lines do not', (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      final String wrapped = List<String>.filled(30, 'immutable').join(' ');
      rig
        ..report('First\nSecond')
        ..report('First line\nSecond line\nThird line')
        ..report(wrapped);
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      expect(_in(_panel, 'Show more'), findsNWidgets(2));
      final Finder three = _in(_panel, 'First line\nSecond line\nThird line');
      final double folded = tester.getSize(three).height;
      expect(folded, tester.getSize(_in(_panel, 'First\nSecond')).height, reason: 'two lines');
      expect(tester.getSize(_in(_panel, wrapped)).height, folded);
      await tester.tap(_in(_panel, 'Show more').last);
      await tester.pump();
      expect(tester.getSize(three).height, closeTo(folded * 1.5, 1));
      expect(tester.widget<RichText>(_richIn(three)).maxLines, isNull, reason: 'all of it');
      await tester.tap(_in(_panel, 'Show less'));
      await tester.pump();
      expect(tester.getSize(three).height, folded);
    });

    testWidgets('an unfolded message stays so while it scrolls away and back', (tester) async {
      final _Rig rig = await _pump(tester);
      rig.report('First line\nSecond line\nThird line');
      for (var i = 0; i < 60; i++) {
        rig.report('Message $i');
      }
      rig.report('Top line\nSecond line\nThird line');
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      await tester.tap(_in(_panel, 'Show more'));
      await tester.pump();
      final ScrollPosition list = tester.state<ScrollableState>(_scrollableIn(_panel)).position;
      list.jumpTo(list.maxScrollExtent);
      await tester.pumpAndSettle();
      list.jumpTo(list.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(_in(_panel, 'Top line\nSecond line\nThird line'), findsNothing, reason: 'the list is lazy');
      expect(_in(_panel, 'Show more'), findsOneWidget, reason: 'the last one is still folded');
      list.jumpTo(0);
      await tester.pumpAndSettle();
      expect(_in(_panel, 'Show less'), findsOneWidget);
    });

    testWidgets('a new message moves the rows down and leaves the keyboard on its button', (tester) async {
      final _Rig rig = await _pump(tester);
      rig.report('First line\nSecond line\nThird line');
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      String? focused() =>
          FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<ZsControlCore>()?.identifier;
      for (var i = 0; i < 20 && focused() != 'notification-fold-0'; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), 'notification-fold-0');
      final FocusNode? node = FocusManager.instance.primaryFocus;
      rig.report('Committed');
      await tester.pump();
      await tester.pump();
      expect(focused(), 'notification-fold-1');
      expect(FocusManager.instance.primaryFocus, same(node));
      await rig.toastsGone(tester);
    });

    testWidgets('a failure reported again is one entry on top: "Happened 2 times", unseen, also after ×', (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      rig.report('Fetch failed', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      await _moved(tester);
      await tester.tap(_close);
      await _moved(tester);
      expect(_badge(tester), 0);
      rig
        ..report('Committed')
        ..advance(const Duration(minutes: 5))
        ..report('Fetch failed', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      await rig.toastsGone(tester);
      expect(_badge(tester), 1);
      await rig.toggleBell(tester);
      expect(_texts(tester, of: _panel), <String>['Fetch failed', 'Committed']);
      expect(_in(_panel, 'now · Happened 2 times'), findsOneWidget);
      expect(_in(_panel, '5m ago'), findsOneWidget);
      expect(_weight(tester, 'Fetch failed'), FontWeight.w600);
    });

    testWidgets('Clear empties it and says so; a showing toast goes on, and a repeat starts without a count', (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      rig.report('Fetch failed', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      await _moved(tester);
      await rig.toggleBell(tester);
      await tester.tap(_in(_panel, 'Clear'));
      await tester.pump();
      expect(_texts(tester, of: _panel), isEmpty);
      expect(
        _in(
          _panel,
          'No messages yet. Everything that shows at the bottom is kept here until you quit Zanshin.',
        ),
        findsOneWidget,
      );
      expect(_in(_panel, 'Clear'), findsNothing);
      expect(find.byType(ZsToast), findsOneWidget);
      await rig.toggleBell(tester);
      await rig.toastsGone(tester);
      expect(_badge(tester), 0);
      rig.report('Fetch failed', tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed);
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      expect(_in(_panel, 'now'), findsOneWidget);
      expect(find.textContaining('Happened'), findsNothing);
    });

    testWidgets("a row offers the toast's actions with their tooltip and command; one marks the message seen", (
      tester,
    ) async {
      var retries = 0;
      final _Rig rig = await _pump(tester);
      rig.report('Fetch failed', tone: ZsToastTone.error, retry: () => retries++);
      await _moved(tester);
      await rig.toggleBell(tester);
      final Finder retry = _in(_panel, 'Retry');
      final ZsTooltip tooltip = tester.widget<ZsTooltip>(find.ancestor(of: retry, matching: find.byType(ZsTooltip)));
      expect((tooltip.message, tooltip.cmd), ('Fetches again.', 'jj git fetch'));
      expect(find.byType(ZsToast), findsOneWidget);
      await tester.tap(retry);
      await _moved(tester);
      expect(retries, 1);
      expect(find.byType(ZsToast), findsNothing, reason: "the action is the toast's: it goes");
    });

    testWidgets('an action shows only while its source offers it, and never once the project was left', (tester) async {
      final _Rig rig = await _pump(tester);
      final current = ValueNotifier<bool>(true);
      addTearDown(current.dispose);
      rig.report('Committed', undoWhile: current);
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      expect(_in(_panel, 'Undo'), findsOneWidget);
      current.value = false;
      await tester.pump();
      expect(_in(_panel, 'Undo'), findsNothing);
      current.value = true;
      await tester.pump();
      expect(_in(_panel, 'Undo'), findsOneWidget);
      rig.toasts.leave();
      await tester.pump();
      expect(_in(_panel, 'Committed'), findsOneWidget);
      expect(_in(_panel, 'Undo'), findsNothing);
      // ignore: invalid_use_of_protected_member -- the point of the test: nothing follows the old project's objects
      expect(current.hasListeners, isFalse);
    });

    testWidgets('what only the tooltip of a toast says is a tooltip in the list too', (tester) async {
      final _Rig rig = await _pump(tester);
      rig
        ..report('3 remote bookmarks are not tracked', tooltip: 'a@origin\nb@origin\nc@origin')
        ..report('Fetch failed\nCaused by: x', tooltip: 'Fetch failed\nCaused by: x');
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      final Finder list = find.descendant(of: _panel, matching: find.byType(ListView));
      final Finder tips = find.descendant(of: list, matching: find.byType(ZsTooltip));
      expect(tester.widgetList<ZsTooltip>(tips).map((tip) => tip.message), <String>['a@origin\nb@origin\nc@origin']);
    });

    testWidgets("jj's own lines stay in mono: in the tooltip, and in the text where the tooltip only repeats it", (
      tester,
    ) async {
      const diagram = 'Invalid revset\nCaused by:\n  |  ^';
      final _Rig rig = await _pump(tester);
      rig
        ..report('3 remote bookmarks are not tracked', tooltip: 'a@origin\nb@origin', tooltipMono: true)
        ..report(diagram, tone: ZsToastTone.error, tooltip: diagram, tooltipMono: true)
        ..report('One line', tooltipMono: true);
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      final Finder list = find.descendant(of: _panel, matching: find.byType(ListView));
      final ZsTooltip tip = tester.widget(find.descendant(of: list, matching: find.byType(ZsTooltip)));
      expect((tip.message, tip.mono), ('a@origin\nb@origin', true));
      String? family(String text) => tester.widget<RichText>(_richIn(_in(_panel, text))).text.style?.fontFamily;
      expect(family(diagram), ZsType.monoFamily);
      expect(_weight(tester, diagram), FontWeight.w600, reason: 'unseen');
      expect(family('One line'), isNot(ZsType.monoFamily));
      expect(family('3 remote bookmarks are not tracked'), isNot(ZsType.monoFamily));
    });
  });

  group('seen and unseen', () {
    testWidgets('pinned without room the list is not open: a message stays unseen until the flyout shows it', (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      await rig.toggleBell(tester);
      useShellWindow(tester, const Size(620, 900));
      await tester.pumpAndSettle();
      expect(rig.shell.collapsed, isTrue);
      expect(rig.shell.pinnedId, 'notifications');
      rig.report('Fetch failed', tone: ZsToastTone.error);
      await rig.toastsGone(tester);
      expect(_badge(tester), 1);
      await rig.toggleBell(tester);
      expect(rig.shell.flyoutOpen, isTrue);
      expect(_badge(tester), 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      rig.report('Push failed', tone: ZsToastTone.error);
      await rig.toastsGone(tester);
      expect(_badge(tester), 1, reason: 'the flyout is closed');
    });

    testWidgets('the badge has the error colour with a failure among the unseen, else the warning colour', (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      rig
        ..report('Done')
        ..report('Refused', tone: ZsToastTone.warn)
        ..report('Pushed · jj warned', tone: ZsToastTone.warn, warned: true);
      await rig.toastsGone(tester);
      expect(_badge(tester), 1);
      expect(_badgeTone(tester), ZsBadgeTone.warn);
      rig.report('Fetch failed', tone: ZsToastTone.error);
      await rig.toastsGone(tester);
      expect(_badge(tester), 2);
      expect(_badgeTone(tester), ZsBadgeTone.error);
    });

    testWidgets("another project's messages take the place of the open list, each list seen on its own", (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      final other = ShellToasts(now: () => rig.now);
      addTearDown(other.dispose);
      rig.report('Of the first', tone: ZsToastTone.error);
      await rig.toastsGone(tester);
      rig.report('Of the other', tone: ZsToastTone.error, on: other);
      await rig.toggleBell(tester);
      final ShellToasts first = rig.toasts;
      rig.toasts = other;
      await tester.pumpWidget(rig.window());
      await rig.toastsGone(tester);
      expect(_texts(tester, of: _panel), <String>['Of the other']);
      expect(other.badge, 0);
      rig.report('Late', tone: ZsToastTone.error, on: first);
      expect(first.messages.first.isNew, isTrue, reason: 'its list is closed');
      expect(_texts(tester, of: _panel), <String>['Of the other']);
    });
  });

  testWidgets('VoiceOver reads "Notifications" with the number on the bell, and the folded text whole in its row', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final _Rig rig = await _pump(tester);
    rig.report('First line\nSecond line\nThird line', tone: ZsToastTone.error);
    await rig.toastsGone(tester);
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('rail-notifications')),
      isSemantics(label: 'Notifications, 1', isButton: true),
    );
    await rig.toggleBell(tester);
    expect(find.bySemanticsLabel('First line\nSecond line\nThird line'), findsOneWidget);
    final Finder fold = find.bySemanticsIdentifier('notification-fold-0');
    expect(
      tester.getSemantics(fold),
      isSemantics(label: 'Show more', isButton: true, hasExpandedState: true, isExpanded: false),
    );
    await tester.tap(fold);
    await tester.pump();
    expect(
      tester.getSemantics(fold),
      isSemantics(label: 'Show less', isButton: true, hasExpandedState: true, isExpanded: true),
    );
    handle.dispose();
  });
}

/// The bell in a shell over [toasts], with a clock the test moves.
class _Rig {
  final shell = ShellController();
  late final ticks = ValueNotifier<int>(now.millisecondsSinceEpoch);
  var now = DateTime(2026, 12, 7, 12);
  late var toasts = ShellToasts(now: () => now);

  Widget window() => shellHost(
    ListenableBuilder(
      listenable: toasts,
      builder: (context, _) => FloatingShell(
        controller: shell,
        railItems: demoRailItems,
        cornerItem: NotificationsRailItem(AppLocalizationsEn(), toasts, now: ticks),
        toast: toasts.occupied ? ShellToastView(toasts: toasts) : null,
      ),
    ),
  );

  void advance(Duration by) {
    now = now.add(by);
    ticks.value = now.millisecondsSinceEpoch;
  }

  void report(
    String text, {
    ZsToastTone tone = ZsToastTone.success,
    bool warned = false,
    ShellToastKind? kind,
    VoidCallback? retry,
    ValueNotifier<bool>? undoWhile,
    String? tooltip,
    bool tooltipMono = false,
    ShellToasts? on,
  }) => (on ?? toasts).show(
    ShellToastEntry(
      tone: tone,
      warned: warned,
      kind: kind,
      listenable: undoWhile,
      build: (context, dismiss) => ZsToast(
        tone: tone,
        message: TextSpan(text: text),
        tooltip: tooltip,
        tooltipMono: tooltipMono,
        onDismiss: dismiss,
        actions: <ZsToastAction>[
          if (retry != null)
            ZsToastAction(
              label: 'Retry',
              tooltip: 'Fetches again.',
              cmd: 'jj git fetch',
              onPressed: () {
                dismiss();
                retry();
              },
            ),
          if (undoWhile?.value ?? false) ZsToastAction(label: 'Undo', tooltip: 'Takes it back.', onPressed: dismiss),
        ],
      ),
    ),
  );

  /// Waits until every toast went by itself.
  Future<void> toastsGone(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 20 && toasts.occupied; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
  }

  Future<void> toggleBell(WidgetTester tester) async {
    await tester.tap(_bell);
    await _moved(tester);
  }

  Future<void> hoverBell(WidgetTester tester) async {
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 400));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(_bell));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(find.byType(RailPreview)));
    await tester.pumpAndSettle();
  }
}

Future<_Rig> _pump(WidgetTester tester) async {
  useShellWindow(tester);
  final rig = _Rig();
  addTearDown(() {
    rig.shell.dispose();
    rig.ticks.dispose();
  });
  await tester.pumpWidget(rig.window());
  return rig;
}

/// Lets every movement end. Not `pumpAndSettle`, which also waits until the toasts went.
Future<void> _moved(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

final Finder _bell = find.byWidgetPredicate(
  (widget) => widget is ZsIconButton && widget.identifier == 'rail-notifications',
);

final Finder _panel = find.byType(PinnedPanel);

/// The × of each toast, the oldest first.
final Finder _close = find.byWidgetPredicate(
  (widget) => widget is ZsControlCore && widget.identifier == 'toast-dismiss',
);

ZsBadge _badgeOf(WidgetTester tester) =>
    tester.widget<ZsBadge>(find.descendant(of: _bell, matching: find.byType(ZsBadge)));

Object? _badge(WidgetTester tester) => _badgeOf(tester).count;

ZsBadgeTone _badgeTone(WidgetTester tester) => _badgeOf(tester).tone;

Finder _in(Finder of, String text) => find.descendant(of: of, matching: find.text(text));

Finder _richIn(Finder text) => find.descendant(of: text, matching: find.byType(RichText));

Finder _scrollableIn(Finder of) => find.descendant(of: of, matching: find.byType(Scrollable)).first;

/// The messages of the rows in [of], top to bottom.
List<String> _texts(WidgetTester tester, {required Finder of}) => <String>[
  for (final Text text in tester.widgetList<Text>(
    find.descendant(of: of, matching: find.byKey(const ValueKey<String>('notification-text'))),
  ))
    text.textSpan!.toPlainText(),
];

/// The weight [text] is drawn with in the list. The variable font follows its axis, so both must say the same.
FontWeight? _weight(WidgetTester tester, String text) {
  final TextStyle? style = tester.widget<RichText>(_richIn(_in(_panel, text))).text.style;
  expect(style?.fontVariations, <FontVariation>[FontVariation.weight(style!.fontWeight!.value.toDouble())]);
  return style.fontWeight;
}
