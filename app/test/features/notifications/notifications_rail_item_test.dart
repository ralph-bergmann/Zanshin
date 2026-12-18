// SPDX-License-Identifier: MIT

import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, RendererBinding;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/bookmarks/ref_links.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart' show jjRefSymbol;
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLayoutReply;
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/home/open_report_toast.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/projects/project_session.dart' show ProjectOpenReport;
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_ref.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin_core/zanshin_core.dart' show Bookmark, ZanshinFfiException, ZanshinWarning;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/notification_rows.dart';
import '../../helpers/scripted_graph_source.dart' show staleError;
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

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

    testWidgets('a row with names is the list\'s: the message and the first name, and "Show more" opens the rest', (
      tester,
    ) async {
      const message = 'Fetched from origin · 2 bookmarks changed';
      final Finder callout = find.byType(RailPreview);
      final _Rig rig = await _pump(tester);
      rig.report(
        message,
        listText: (context) => (
          message: const TextSpan(text: message),
          names: const <InlineSpan>[
            TextSpan(text: 'bookmark: feat@origin [new] untracked'),
            TextSpan(text: 'bookmark: main@origin [updated] tracked'),
          ],
          after: null,
        ),
      );
      await rig.toastsGone(tester);
      await rig.hoverBell(tester);
      expect(_texts(tester, of: callout), <String>['$message\nbookmark: feat@origin [new] untracked']);
      await tester.tap(find.descendant(of: callout, matching: find.text('Show more')));
      await tester.pumpAndSettle();
      expect(_texts(tester, of: callout), <String>[
        '$message\nbookmark: feat@origin [new] untracked\nbookmark: main@origin [updated] tracked',
      ]);
      final Finder block = _blocks(callout);
      await _wheel(tester, tester.getCenter(block), const Offset(40, 0));
      expect(_scrollIn(tester, block).pixels, 40);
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

    testWidgets('"Show more" is there exactly when the text needs a third line at the width it is drawn in', (
      tester,
    ) async {
      final _Rig rig = await _pump(tester);
      final double narrowest = rig.shell.panelWidth = ZsMetrics.of(tester.element(_bell)).panelWMin;
      rig.report('x');
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      final double glyph = tester.renderObject<RenderParagraph>(_richIn(_in(_panel, 'x'))).getMaxIntrinsicWidth(400);
      final int perLine = tester.getSize(_in(_panel, 'x')).width ~/ glyph;
      // Two lines once a line holds one glyph more, which a panel wider by one glyph brings.
      final String text = 'x' * (2 * (perLine + 1));
      rig.report(text);
      await rig.toastsGone(tester);

      final seen = <bool>{};
      for (var wider = 0; wider <= glyph.ceil(); wider++) {
        rig.shell.panelWidth = narrowest + wider;
        await tester.pumpAndSettle();
        final painter = TextPainter(
          text: tester.widget<RichText>(_richIn(_in(_panel, text))).text,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: tester.getSize(_in(_panel, text)).width);
        final bool exceeds = painter.computeLineMetrics().length > 2;
        painter.dispose();
        expect(_in(_panel, 'Show more').evaluate().isNotEmpty, exceeds, reason: '$wider wider');
        seen.add(exceeds);
      }
      expect(seen, <bool>{true, false});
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

    testWidgets(
      'after a message came and one moved to the top, Tab goes through the buttons in list order, then to the '
      'edge',
      (tester) async {
        const long = 'First line\nSecond line\nThird line';
        final _Rig rig = await _pump(tester);
        void fail() => rig.report(long, tone: ZsToastTone.error, kind: ShellToastKind.syncFetchFailed, retry: () {});
        fail();
        rig.report('Older\n$long');
        await rig.toastsGone(tester);
        await rig.toggleBell(tester);
        rig.report('Newer\n$long');
        fail();
        await rig.toastsGone(tester);
        expect(_texts(tester, of: _panel), <String>[long, 'Newer\n$long', 'Older\n$long']);
        await expectTabWalk(tester, 'notifications-clear', <String>[
          'panel-close',
          'notification-fold-0',
          'notification-0-retry',
          'notification-fold-1',
          'notification-fold-2',
          'panel-edge',
        ]);
      },
    );

    /// Opens a list of [count] messages, the first and the one at [last] with "Show more", and moves the focus to the
    /// panel's edge; the list stays at its top.
    Future<void> openLongList(WidgetTester tester, {required int count, required int last}) async {
      final _Rig rig = await _pump(tester);
      for (int i = count - 1; i >= 0; i--) {
        rig.report(i == 0 || i == last ? 'Message $i\nSecond line\nThird line' : 'Message $i');
      }
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      await tabTo(tester, 'panel-edge', back: true);
      expect(tester.state<ScrollableState>(_scrollableIn(_panel)).position.pixels, 0);
    }

    for (final (String where, int count, int last) in <(String, int, int)>[
      ('in the middle, neither built at the top nor at the end', 81, 40),
      ('at the top', 81, 0),
      ('built, but below the visible part', 18, 17),
    ]) {
      testWidgets('⇧Tab from the edge into a long list whose last button is $where reaches that button, in view', (
        tester,
      ) async {
        await openLongList(tester, count: count, last: last);
        await pressTab(tester, back: true);
        await tester.pumpAndSettle();
        expect(focusedIdentifier(), 'notification-fold-$last');
        final Rect view = tester.getRect(find.byType(ListView));
        final Rect focused = FocusManager.instance.primaryFocus!.rect;
        expect(view.expandToInclude(focused), view);
      });
    }

    testWidgets('⇧Tab pressed again while the list looks for its last button does not pass over the list', (
      tester,
    ) async {
      await openLongList(tester, count: 81, last: 0);
      await pressTab(tester, back: true);
      await tester.pump();
      expect(focusedIdentifier(), 'panel-edge');
      await pressTab(tester, back: true);
      await tester.pumpAndSettle();
      expect(focusedIdentifier(), 'notification-fold-0');
    });

    testWidgets('a control that takes the focus while the list looks for its last button keeps it', (tester) async {
      await openLongList(tester, count: 81, last: 0);
      await pressTab(tester, back: true);
      await tester.pump();
      expect(focusedIdentifier(), 'panel-edge');
      await pressTab(tester);
      await tester.pump();
      final String? taken = focusedIdentifier();
      expect(taken, isNot('panel-edge'));
      await tester.pumpAndSettle();
      expect(focusedIdentifier(), taken);
    });

    testWidgets('a failure reported again is one entry on top: "2×", unseen, also after ×', (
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
      expect(_in(_panel, 'now · 2×'), findsOneWidget);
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
          'No messages yet. Short messages that pop up while you work are kept here until you quit Zanshin.',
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
      expect(find.textContaining('×'), findsNothing);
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

  testWidgets("VoiceOver gets a message's time in words; the row shows the short time", (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final _Rig rig = await _pump(tester);
    rig.report('Fetched from origin');
    await rig.toastsGone(tester);
    await rig.toggleBell(tester);
    rig.advance(const Duration(minutes: 3));
    await tester.pump();
    expect(_in(_panel, '3m ago'), findsOneWidget);
    expect(spokenIn(tester, find.bySemanticsIdentifier('notification-0')), <String>[
      'Fetched from origin',
      '3 minutes ago',
    ]);
    handle.dispose();
  });

  group("a message with a diagram of jj's", () {
    final String before = 'author(substring:"lena") & ' * 4;
    final diagram =
        'Failed to parse revset: Syntax error\nCaused by:  --> 1:109\n  |\n1 | ${before}nope(x) & all()\n'
        '  | ${' ' * before.length}^-----^\n  |\n  = Function `nope` is unknown';

    testWidgets(
      'VoiceOver says the reason in words, folded and unfolded; unfolded, the marker stands under the part it marks '
      'and is in view',
      (tester) async {
        const spoken = 'Failed to parse revset: Syntax error. Function `nope` is unknown.';
        final Finder row = find.bySemanticsIdentifier('notification-0');
        final SemanticsHandle handle = tester.ensureSemantics();
        final _Rig rig = await _pump(tester);
        rig.report(diagram, tone: ZsToastTone.error, tooltip: diagram, tooltipMono: true);
        await rig.toastsGone(tester);
        await rig.toggleBell(tester);
        expect(_in(_panel, diagram), findsOneWidget, reason: 'folded it is one text, as every message');
        expect(spokenIn(tester, row), <String>[spoken, 'now', 'Show more']);
        await tester.tap(_in(_panel, 'Show more'));
        await tester.pump();

        expectMarkerUnder(tester, box: _panel, marker: '^-----^', faulty: 'nope(x)');
        await tester.pump();
        expect(spokenIn(tester, row), <String>[spoken, 'Diagram', 'now', 'Show less']);
        final Finder drawn = find.descendant(
          of: _panel,
          matching: find.byWidgetPredicate((w) => w is ZsScrollArea && w.controller == null),
        );
        Focus.of(
          tester.element(find.descendant(of: drawn, matching: find.byType(SingleChildScrollView))),
        ).requestFocus();
        await tester.pump();
        expect(tester.getSemantics(drawn), isSemantics(label: 'Diagram', isFocusable: true, isFocused: true));
        await tester.tap(_in(_panel, 'Show less'));
        await tester.pump();
        expect(_in(_panel, diagram), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets(
      'after another text and in colour: each part keeps its style, and the diagram is in mono though its span '
      'names no font',
      (tester) async {
        const warn = Color(0xFFAA5500);
        final _Rig rig = await _pump(tester);
        rig.report(
          '',
          warned: true,
          span: TextSpan(
            children: <InlineSpan>[
              const TextSpan(text: 'Fetched · '),
              TextSpan(
                text: diagram,
                style: const TextStyle(color: warn),
              ),
            ],
          ),
        );
        await rig.toastsGone(tester);
        await rig.toggleBell(tester);
        await tester.tap(_in(_panel, 'Show more'));
        await tester.pump();

        expectMarkerUnder(tester, box: _panel, marker: '^-----^', faulty: 'nope(x)');
        final leaves = <(String, Color?, String?)>[];
        void read(InlineSpan span, TextStyle? outer) {
          final TextStyle? style = outer?.merge(span.style) ?? span.style;
          if (span case TextSpan(:final String text) when text.isNotEmpty) {
            leaves.add((text, style?.color, style?.fontFamily));
          }
          for (final InlineSpan child
              in span is TextSpan ? span.children ?? const <InlineSpan>[] : const <InlineSpan>[]) {
            read(child, style);
          }
        }

        for (final RichText part in tester.widgetList<RichText>(
          _richIn(find.descendant(of: _panel, matching: find.byKey(const ValueKey<String>('notification-text')))),
        )) {
          read(part.text, null);
        }
        final Color text = ZsColors.of(tester.element(_panel)).text;
        expect(leaves, <(String, Color?, String?)>[
          ('Fetched · ', text, ZsType.sansFamily),
          ('Failed to parse revset: Syntax error\nCaused by:  --> 1:109', warn, ZsType.sansFamily),
          (
            '  |\n1 | ${before}nope(x) & all()\n  | ${' ' * before.length}^-----^\n  |',
            warn,
            ZsType.monoFamily,
          ),
          ('  = Function `nope` is unknown', warn, ZsType.sansFamily),
        ]);
      },
    );
  });

  group('a row with names', () {
    const message = 'Fetched';
    const wide = <String>[
      'bookmark: feat/onboarding-and-more@origin [new] untracked',
      'bookmark: main@origin [updated] tracked',
      'tag: v1@origin [new] untracked',
    ];
    const warning = TextSpan(text: 'Failed to import some Git refs');

    /// Opens the list, 320 wide, with a row of [said], [names] and [after] on top, above [older] other messages.
    Future<_Rig> open(
      WidgetTester tester,
      List<String> names, {
      String said = message,
      InlineSpan? after,
      int older = 0,
    }) async {
      final _Rig rig = await _pump(tester);
      rig.shell.panelWidth = 320;
      for (var i = 0; i < older; i++) {
        rig.report('Message $i');
      }
      rig.report(
        said,
        listText: (context) => (
          message: TextSpan(text: said),
          names: <InlineSpan>[for (final String name in names) TextSpan(text: name)],
          after: after,
        ),
      );
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      await tester.pumpAndSettle();
      expect(tester.getSize(_panel).width, 320);
      return rig;
    }

    Future<void> unfold(WidgetTester tester) async {
      await tester.tap(_in(_panel, 'Show more'));
      await tester.pumpAndSettle();
    }

    testWidgets('unfolded, each name stands whole on one line; they scroll sideways together, with the bar below the '
        'last one', (tester) async {
      await open(tester, wide, after: warning);
      await unfold(tester);
      expect(_lines(tester, _panel, wide.join('\n')), 3);
      final RenderParagraph names = _drawn(tester, _panel, wide.join('\n'));
      final Finder block = _blocks(_panel);
      final Rect box = tester.getRect(block);
      expect(names.size.width, greaterThan(box.width));
      final double gutter = ZsMetrics.of(tester.element(_panel)).scrollGutter;
      expect(box.bottom - names.localToGlobal(names.size.bottomLeft(Offset.zero)).dy, gutter);
      expect(tester.getRect(_in(_panel, 'Failed to import some Git refs')).top, greaterThanOrEqualTo(box.bottom));

      final ScrollPosition sideways = _scrollIn(tester, block);
      expect(sideways.pixels, 0, reason: 'opens at the start');
      sideways.jumpTo(sideways.maxScrollExtent);
      await tester.pump();
      expect(names.localToGlobal(names.size.bottomRight(Offset.zero)).dx, moreOrLessEquals(box.right, epsilon: .01));
    });

    testWidgets('folded, it is the message and the first name on one cut line, which does not scroll and is no Tab '
        'stop', (tester) async {
      await open(tester, wide);
      expect(_texts(tester, of: _panel), <String>['$message\n${wide.first}']);
      expect(_lines(tester, _panel, wide.first), 1);
      final RenderParagraph first = _drawn(tester, _panel, wide.first);
      expect(first.getMaxIntrinsicWidth(double.infinity), greaterThan(first.size.width));
      expect(first.overflow, TextOverflow.clip);
      expect(first.text.style?.fontFamily, ZsType.id.fontFamily);
      expect(_weight(tester, message), FontWeight.w600, reason: 'the row is new');
      expect(_weight(tester, wide.first), FontWeight.w400);
      expect(_blocks(_panel), findsNothing);
      await expectTabWalk(tester, 'notifications-clear', <String>['panel-close', 'notification-fold-0', 'panel-edge']);
    });

    testWidgets('the message above the names and the warning after them wrap', (tester) async {
      const said = 'Fetched from origin · 2 bookmarks changed';
      await open(tester, wide, said: said, after: warning);
      expect(_lines(tester, _panel, said), greaterThan(1));
      await unfold(tester);
      expect(_lines(tester, _panel, said), greaterThan(1));
      expect(_lines(tester, _panel, 'Failed to import some Git refs'), greaterThan(1));
    });

    testWidgets('one wide name with nothing after it: nothing to unfold, and it scrolls', (tester) async {
      await open(tester, wide.take(1).toList());
      expect(_in(_panel, 'Show more'), findsNothing);
      expect(_lines(tester, _panel, wide.first), 1);
      final Finder block = _blocks(_panel);
      await _wheel(tester, tester.getCenter(block), const Offset(40, 0));
      expect(_scrollIn(tester, block).pixels, 40);
    });

    testWidgets('only names that scroll are a Tab stop, which VoiceOver calls "Changed bookmarks and tags"', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      const fitting = 'tag: v1@o [new]';
      final _Rig rig = await open(tester, const <String>[fitting]);
      final Finder row = find.bySemanticsIdentifier('notification-0');
      await expectTabWalk(tester, 'notifications-clear', <String>['panel-close', 'panel-edge']);
      expect(spokenIn(tester, row), <String>[message, fitting, 'now']);
      expect(tester.getSize(_blocks(_panel)).height, _drawn(tester, _panel, fitting).size.height, reason: 'no gutter');

      rig.toasts.clear();
      rig.report(
        message,
        listText: (context) => (
          message: const TextSpan(text: message),
          names: <InlineSpan>[for (final String name in wide) TextSpan(text: name)],
          after: null,
        ),
      );
      await rig.toastsGone(tester);
      await unfold(tester);
      await expectTabWalk(tester, 'notifications-clear', <String>[
        'panel-close',
        'notification-0',
        'notification-fold-0',
        'panel-edge',
      ]);
      await tabTo(tester, 'notification-0');
      expect(
        tester.getSemantics(_blocks(_panel)),
        isSemantics(label: 'Changed bookmarks and tags', isFocusable: true, isFocused: true),
      );
      handle.dispose();
    });

    for (final (String how, Future<void> Function(WidgetTester, Offset, Offset) scroll)
        in <(String, Future<void> Function(WidgetTester, Offset, Offset))>[
          ('two fingers on the trackpad', (tester, at, by) => _swipe(tester, at, -by)),
          ('the wheel', _wheel),
        ]) {
      testWidgets('$how: sideways over the names moves only them, up and down only the list', (tester) async {
        await open(tester, wide, older: 40);
        await unfold(tester);
        final Finder block = _blocks(_panel);
        final ScrollPosition names = _scrollIn(tester, block);
        final ScrollPosition list = _scrollIn(tester, _panel);

        await scroll(tester, tester.getCenter(block), const Offset(80, 0));
        final double moved = names.pixels;
        expect(moved, greaterThan(0));
        expect(list.pixels, 0);

        await scroll(tester, tester.getCenter(block), const Offset(0, 60));
        expect(list.pixels, greaterThan(0));
        expect(names.pixels, moved);

        // The strip below the names, where their hidden scroll bar lies.
        list.jumpTo(0);
        await tester.pump();
        final Offset strip = tester.getRect(block).bottomCenter - const Offset(0, 7);
        await scroll(tester, strip, const Offset(80, 0));
        expect(names.pixels, greaterThan(moved), reason: 'sideways over the strip');
        expect(list.pixels, 0);
      });
    }

    testWidgets('VoiceOver reads every name whole: folded, unfolded and scrolled out of view', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await open(tester, wide, after: warning);
      final Finder row = find.bySemanticsIdentifier('notification-0');
      final String names = wide.join('\n');
      const after = 'Failed to import some Git refs';
      expect(spokenIn(tester, row), <String>['$message\n$names\n$after', 'now', 'Show more']);
      await unfold(tester);
      final spoken = <String>[message, names, 'Changed bookmarks and tags', after, 'now', 'Show less'];
      expect(spokenIn(tester, row), spoken);
      final ScrollPosition sideways = _scrollIn(tester, _blocks(_panel));
      sideways.jumpTo(sideways.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(spokenIn(tester, row), spoken);
      handle.dispose();
    });

    testWidgets('25 names: 20 lines, one each, then "… and 5 more"', (tester) async {
      final names = <String>[for (var i = 10; i < 35; i++) 'bookmark: feat/onboarding-$i@origin [new] untracked'];
      final SemanticsHandle handle = tester.ensureSemantics();
      await open(tester, names);
      final Finder row = find.bySemanticsIdentifier('notification-0');
      final String shown = names.take(20).join('\n');
      expect(spokenIn(tester, row).first, '$message\n$shown\n… and 5 more');
      await unfold(tester);
      expect(_texts(tester, of: _panel), <String>['$message\n$shown\n… and 5 more']);
      expect(_lines(tester, _panel, shown), 20);
      // Below the names, not in their block: it stays in view while they scroll.
      expect(
        tester.getRect(_in(_panel, '… and 5 more')).top,
        greaterThanOrEqualTo(tester.getRect(_blocks(_panel)).bottom),
      );
      handle.dispose();
    });

    testWidgets("a diagram of jj's in the warning after the names scrolls by itself and is read once, in words", (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await open(
        tester,
        wide,
        after: TextSpan(children: <InlineSpan>[TextSpan(text: wideJjError)]),
      );
      final Finder row = find.bySemanticsIdentifier('notification-0');
      final String names = wide.join('\n');
      expect(spokenIn(tester, row), <String>['$message\n$names\n$wideJjErrorSpoken', 'now', 'Show more']);
      await unfold(tester);
      expectWideJjError(tester, _panel);
      expect(spokenIn(tester, row), <String>[
        message,
        names,
        'Changed bookmarks and tags',
        wideJjErrorSpoken,
        'Diagram',
        'now',
        'Show less',
      ]);
      final ScrollPosition diagram = _scrollIn(tester, _blocks(_panel).last);
      final double opened = diagram.pixels;
      await _wheel(tester, tester.getCenter(_blocks(_panel).first), const Offset(40, 0));
      expect(_scrollIn(tester, _blocks(_panel).first).pixels, 40);
      expect(diagram.pixels, opened);
      handle.dispose();
    });
  });

  group('the names of bookmarks and tags are links:', () {
    /// `bookmark: main@origin [updated]`, jj's line for a ref on origin.
    InlineSpan line(String name, {RefKind kind = RefKind.bookmark}) => TextSpan(
      children: <InlineSpan>[
        TextSpan(text: '${kind.name}: '),
        ShellRefSpan(ShellRef(kind, name, remote: 'origin'), text: '$name@origin'),
        const TextSpan(text: ' [updated]'),
      ],
    );

    /// The project's refs: each on its own commit, `hidden` on one beyond the view, `gone` without a commit.
    BookmarkRig project() {
      final refs = BookmarkRig(
        FakeBookmarkListSource(<Bookmark>[
          localRow('gone', null),
          localRow('hidden', 'hid'),
          localRow('main', 'k1'),
          remoteRow('main', 'origin', 'k2'),
          localRow('topic', 'k2'),
          remoteRow('topic', 'origin', 'k0'),
          localRow('v1', 'k0'),
        ]),
        tags: FakeBookmarkListSource(<Bookmark>[
          localRow('v1', 'k2'),
          remoteRow('v1', 'origin', 'k1'),
        ]),
      );
      addTearDown(refs.dispose);
      return refs;
    }

    /// The window over [refs], with the list open.
    Future<_Rig> open(WidgetTester tester, BookmarkRig refs, {double width = 320}) async {
      final _Rig rig = await _pump(tester, refs: refs);
      rig.shell.panelWidth = width;
      await tester.pumpAndSettle();
      await rig.toggleBell(tester);
      return rig;
    }

    /// Runs [action], as its menu or button does, and lets its toast go: the list keeps the message.
    Future<void> run(WidgetTester tester, _Rig rig, BookmarkRig refs, GraphAction action) async {
      await refs.graph.run(action);
      await rig.toastsGone(tester);
    }

    Future<void> unfold(WidgetTester tester) async {
      await tester.tap(_in(_panel, 'Show more'));
      await tester.pumpAndSettle();
    }

    /// The graph loads anew with [respond].
    Future<void> reload(WidgetTester tester, BookmarkRig refs, GraphLayoutReply respond) async {
      refs.graphSource.respond = respond;
      refs.graph.reload();
      await tester.pumpAndSettle();
    }

    for (final (GraphAction action, String text, Map<String, String> commits)
        in <(GraphAction, String, Map<String, String>)>[
          (
            const GraphBookmarkCreate(<String>['main', 'topic']),
            'Created main and topic on @',
            <String, String>{'main': 'k1', 'topic': 'k2'},
          ),
          (const GraphBookmarkDelete(<String>['main']), 'Deleted main', <String, String>{'main': 'k1'}),
          (const GraphBookmarkMove(<String>['main'], to: 'k1'), 'Moved main to k1', <String, String>{'main': 'k1'}),
          (
            const GraphBookmarkRename('main', 'topic'),
            'Renamed main to topic',
            <String, String>{'main': 'k1', 'topic': 'k2'},
          ),
          (
            const GraphBookmarkTrack('main', 'origin'),
            'Started tracking main@origin',
            <String, String>{'main@origin': 'k2'},
          ),
          (
            const GraphBookmarkUntrack('main', 'origin'),
            'Stopped tracking main@origin',
            <String, String>{'main@origin': 'k2'},
          ),
          (const GraphBookmarkForget('main'), 'Forgot main', <String, String>{'main': 'k1'}),
          (const GraphTagSet(<String>['v1']), 'Created tag v1 on @', <String, String>{'v1': 'k2'}),
          (const GraphTagDelete(<String>['v1']), 'Deleted tag v1', <String, String>{'v1': 'k2'}),
          (
            const GraphTagTrack('v1', 'origin'),
            'Started tracking tag v1@origin',
            <String, String>{'v1@origin': 'k1'},
          ),
          (
            const GraphTagUntrack('v1', 'origin'),
            'Stopped tracking tag v1@origin',
            <String, String>{'v1@origin': 'k1'},
          ),
        ]) {
      testWidgets('"$text": each name leads to its own commit', (tester) async {
        final BookmarkRig refs = project();
        final _Rig rig = await open(tester, refs);
        await run(tester, rig, refs, action);
        expect(_texts(tester, of: _panel), <String>[text]);
        expect(_links(_panel), commits.keys);
        for (final MapEntry<String, String>(key: name, value: commit) in commits.entries) {
          await _clickName(tester, _panel, name);
          expect(refs.graph.selected, commit, reason: name);
        }
      });
    }

    testWidgets("a click on a moved bookmark's name selects its commit; its toast has no link", (tester) async {
      final BookmarkRig refs = project();
      await open(tester, refs);
      await refs.graph.run(const GraphBookmarkMove(<String>['main'], to: 'k1'));
      await _moved(tester);
      expect(find.byType(ZsToast), findsOneWidget);
      expect(_links(find.byType(ZsToast)), isEmpty);
      expect(refs.graph.selected, isNot('k1'));
      await _clickName(tester, _panel, 'main');
      expect(refs.graph.selected, 'k1');
    });

    testWidgets('a typed revset and the command of an undo are no links, also when they name a bookmark', (
      tester,
    ) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkMove(<String>['main'], to: 'topic'));
      expect(_texts(tester, of: _panel), <String>['Moved main to topic']);
      expect(_links(_panel), <String>['main']);

      rig.toasts.clear();
      await run(tester, rig, refs, const GraphUndo(GraphBookmarkDelete(<String>['main'])));
      expect(_texts(tester, of: _panel), <String>['Undid jj bookmark delete main']);
      expect(_links(_panel), isEmpty);
    });

    testWidgets('a bookmark and a tag of one name: each link goes to its own commit', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      rig.report(
        'Fetched',
        listText: (context) => (
          message: const TextSpan(text: 'Fetched'),
          names: <InlineSpan>[
            const ShellRefSpan(ShellRef(RefKind.bookmark, 'v1'), text: 'v1'),
            const ShellRefSpan(ShellRef(RefKind.tag, 'v1'), text: 'v1'),
          ],
          after: null,
        ),
      );
      await rig.toastsGone(tester);
      await unfold(tester);
      await tester.tap(_link.first);
      expect(refs.graph.selected, 'k0');
      await tester.tap(_link.last);
      expect(refs.graph.selected, 'k2');
    });

    testWidgets('a commit beyond the view: the graph shows all() and selects it', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkForget('hidden'));
      await _clickName(tester, _panel, 'hidden');
      await tester.pumpAndSettle();
      expect(refs.graphSource.requests.last.revset, 'all()');
      expect(refs.graph.selected, 'hid');
    });

    testWidgets('a bookmark that moved after its message: the click goes to the new commit', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkMove(<String>['main'], to: 'k1'));
      refs.source.list = <Bookmark>[localRow('main', 'k2')];
      await reload(tester, refs, (request) => bookmarkLayout(request, op: 'op2'));
      await _clickName(tester, _panel, 'main');
      expect(refs.graph.selected, 'k2');
    });

    testWidgets('a name without a commit is plain text, and a link as soon as its row has one', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkDelete(<String>['gone', 'nowhere']));
      expect(_texts(tester, of: _panel), <String>['Deleted gone and nowhere']);
      expect(_links(_panel), isEmpty);
      expect(_decoration(tester, _panel, 'gone'), isNull);
      refs.source.list = <Bookmark>[localRow('gone', 'k2')];
      await reload(tester, refs, (request) => bookmarkLayout(request, op: 'op2'));
      expect(_links(_panel), <String>['gone']);
    });

    testWidgets("plain text while the panel's row is disabled: every name after a failed load, one beyond the view on "
        'a stale working copy', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkDelete(<String>['main', 'hidden']));
      expect(_links(_panel), <String>['main', 'hidden']);
      await reload(tester, refs, (_) => throw staleError('stale'));
      expect(_links(_panel), <String>['main']);
      await reload(tester, refs, (_) => throw const ZanshinFfiException('jj.io_error', 'disk'));
      expect(_links(_panel), isEmpty);
      await reload(tester, refs, bookmarkLayout);
      expect(_links(_panel), <String>['main', 'hidden']);
    });

    testWidgets('plain text once the project was left', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkForget('main'));
      expect(_links(_panel), <String>['main']);
      rig.toasts.leave();
      await tester.pump();
      expect(_texts(tester, of: _panel), <String>['Forgot main']);
      expect(_links(_panel), isEmpty);
    });

    for (final (String? title, String name, List<String> links) in <(String?, String, List<String>)>[
      (null, 'main', <String>['main@origin']),
      (null, 'a b', <String>['a b@origin']),
      ('Cloned two', 'main', <String>[]),
    ]) {
      testWidgets('the untracked bookmark "$name" of a project that ${title == null ? 'opened' : 'was only listed'}: '
          '${links.length}', (tester) async {
        final BookmarkRig refs = project();
        refs.source.list = <Bookmark>[remoteRow(name, 'origin', 'k2')];
        final _Rig rig = await open(tester, refs);
        rig.toasts.show(
          ShellToastEntry(
            tone: ZsToastTone.warn,
            build: (context, dismiss) => openReportToast(
              context,
              ProjectOpenReport(
                name: 'two',
                title: title,
                warnings: const <ZanshinWarning>[],
                trackableRemoteBookmarks: <String>['${jjRefSymbol(name)}@origin'],
              ),
              onTrack: () {},
              onDismiss: dismiss,
            ),
          ),
        );
        await rig.toastsGone(tester);
        expect(_links(_panel), links);
        if (links.isNotEmpty) {
          await _clickName(tester, _panel, links.single);
          expect(refs.graph.selected, 'k2');
        }
      });
    }

    testWidgets('hovered or focused, the underline turns from dotted and faint to solid and accent; nothing else '
        'changes', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkForget('main'));
      final ZsColors colors = ZsColors.of(tester.element(_panel));
      final (TextDecorationStyle, Color) rest = (
        TextDecorationStyle.dotted,
        colors.textFaint.withValues(alpha: colors.textFaint.a * .7),
      );
      final (TextDecorationStyle, Color) lit = (TextDecorationStyle.solid, colors.accent);
      final Rect place = _nameRects(tester, _panel, 'main').single;
      final TextStyle? style = _styleOf(tester, _panel, 'main');
      expect(_decoration(tester, _panel, 'main'), rest);
      expect(style?.decorationThickness, 2, reason: "dots of the font's own thickness cannot be seen on macOS");

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: place.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(_decoration(tester, _panel, 'main'), lit);
      expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1), SystemMouseCursors.click);
      expect(_nameRects(tester, _panel, 'main').single, place);
      final TextStyle? hovered = _styleOf(tester, _panel, 'main');
      expect(
        (hovered?.color, hovered?.fontSize, hovered?.fontWeight, hovered?.fontFamily),
        (style?.color, style?.fontSize, style?.fontWeight, style?.fontFamily),
      );
      expect(hovered?.decorationThickness, isNull, reason: 'only the dots are thicker');
      await mouse.moveTo(const Offset(700, 400));
      await tester.pump();
      expect(_decoration(tester, _panel, 'main'), rest);

      await tabTo(tester, 'notification-0-link-0');
      expect(_decoration(tester, _panel, 'main'), lit);
    });

    testWidgets('a link under the pointer rests when the window is no longer in front, and after it was plain text', (
      tester,
    ) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      await run(tester, rig, refs, const GraphBookmarkForget('main'));
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _nameRects(tester, _panel, 'main').single.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(_decoration(tester, _panel, 'main')?.$1, TextDecorationStyle.solid);
      await tester.pumpWidget(rig.window(appearance: const ZsAppearance(inactive: true)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(_decoration(tester, _panel, 'main')?.$1, TextDecorationStyle.dotted);

      await tester.pumpWidget(rig.window());
      await tester.pump();
      expect(_decoration(tester, _panel, 'main')?.$1, TextDecorationStyle.solid);
      await reload(tester, refs, (_) => throw const ZanshinFfiException('jj.io_error', 'disk'));
      expect(_decoration(tester, _panel, 'main'), isNull);
      await mouse.moveTo(const Offset(700, 400));
      await reload(tester, refs, bookmarkLayout);
      expect(_decoration(tester, _panel, 'main')?.$1, TextDecorationStyle.dotted);
    });

    testWidgets('Tab stops at each name shown, in the order of the text, and Space and ↩ go there', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      rig.report(
        'Fetched',
        listText: (context) => (
          message: const TextSpan(text: 'Fetched'),
          names: <InlineSpan>[
            line('main'),
            line('nowhere'),
            line('v1', kind: RefKind.tag),
          ],
          after: null,
        ),
      );
      await rig.toastsGone(tester);
      await expectTabWalk(tester, 'notifications-clear', <String>[
        'panel-close',
        'notification-0-link-0',
        'notification-fold-0',
        'panel-edge',
      ]);
      await unfold(tester);
      await expectTabWalk(tester, 'notifications-clear', <String>[
        'panel-close',
        'notification-0-link-0',
        'notification-0-link-2',
        'notification-fold-0',
        'panel-edge',
      ]);
      await tabTo(tester, 'notification-0-link-0');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(refs.graph.selected, 'k2');
      await tabTo(tester, 'notification-0-link-2');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(refs.graph.selected, 'k1');
    });

    testWidgets(
      'names that scroll sideways: the box is no Tab stop of its own, and the focus brings a name into view',
      (
        tester,
      ) async {
        final BookmarkRig refs = project();
        final _Rig rig = await open(tester, refs);
        const wide = 'a-remote-branch-with-a-name-wider-than-the-list ';
        rig.report(
          'Fetched',
          listText: (context) => (
            message: const TextSpan(text: 'Fetched'),
            names: <InlineSpan>[
              TextSpan(
                children: <InlineSpan>[
                  const TextSpan(text: wide),
                  line('main'),
                ],
              ),
            ],
            after: null,
          ),
        );
        await rig.toastsGone(tester);
        expect(_scrollIn(tester, _blocks(_panel)).pixels, 0);
        await expectTabWalk(tester, 'notifications-clear', <String>[
          'panel-close',
          'notification-0-link-0',
          'panel-edge',
        ]);
        await tabTo(tester, 'notification-0-link-0');
        await tester.pumpAndSettle();
        final Rect box = tester.getRect(_blocks(_panel));
        final Rect name = _nameRects(tester, _panel, 'main@origin').single;
        expect(box.contains(name.center), isTrue);
        final Rect ring = tester.getRect(find.bySemanticsIdentifier('notification-0-link-0'));
        expect((name.left - ring.left, ring.right - name.right), (2, 2), reason: 'the ring lies beside the letters');
        expect(_lines(tester, _panel, '${wide}bookmark: main@origin [updated]'), 1);

        // The box is no Tab stop, so its keys work from the link: else what follows the name would stay cut.
        final ScrollPosition sideways = _scrollIn(tester, _blocks(_panel))..jumpTo(0);
        for (var i = 0; i < 40; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        }
        await tester.pump();
        expect(sideways.pixels, sideways.maxScrollExtent);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        expect(sideways.pixels, lessThan(sideways.maxScrollExtent));
      },
    );

    testWidgets('in the callout a click goes there and closes it; no name is a Tab stop', (tester) async {
      final BookmarkRig refs = project();
      final _Rig rig = await _pump(tester, refs: refs);
      await run(tester, rig, refs, const GraphBookmarkForget('main'));
      await rig.hoverBell(tester);
      final Finder callout = find.byType(RailPreview);
      expect(_links(callout), <String>['main']);
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<RailPreview>(), isNull);
      }
      await _clickName(tester, callout, 'main');
      await tester.pumpAndSettle();
      expect(refs.graph.selected, 'k1');
      expect(rig.shell.previewId, isNull);
      expect(callout, findsNothing);
    });

    for (final (bool unfolded, String name, String commit) in <(bool, String, String)>[
      (false, 'main@origin', 'k2'),
      (true, 'topic@origin', 'k0'),
    ]) {
      testWidgets('in the callout a click on a name a Fetch changed closes it too, '
          '${unfolded ? 'unfolded' : 'folded'}', (tester) async {
        final BookmarkRig refs = project();
        final _Rig rig = await _pump(tester, refs: refs);
        rig.report(
          'Fetched',
          listText: (context) => (
            message: const TextSpan(text: 'Fetched'),
            names: <InlineSpan>[line('main'), line('topic')],
            after: null,
          ),
        );
        await rig.toastsGone(tester);
        await rig.hoverBell(tester);
        final Finder callout = find.byType(RailPreview);
        if (unfolded) {
          await tester.tap(_in(callout, 'Show more'));
          await tester.pumpAndSettle();
        }
        await _clickName(tester, callout, name);
        await tester.pumpAndSettle();
        expect(refs.graph.selected, commit);
        expect(rig.shell.previewId, isNull);
      });
    }

    /// Reports "Pushed ‹[before]›‹[name]› to origin" in a list [width] wide, where [name] is main's.
    Future<(_Rig, BookmarkRig)> pushed(
      WidgetTester tester, {
      required String name,
      String before = '',
      String after = ' to origin',
      double width = 320,
    }) async {
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs, width: width);
      rig.report(
        '',
        span: TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'Pushed $before'),
            ShellRefSpan(const ShellRef(RefKind.bookmark, 'main'), text: name),
            TextSpan(text: after),
          ],
        ),
      );
      await rig.toastsGone(tester);
      return (rig, refs);
    }

    testWidgets('a name over two lines takes the pointer on its letters only', (tester) async {
      final (_Rig _, BookmarkRig refs) = await pushed(tester, name: 'feat/${'x' * 6} ${'y' * 12}');
      final List<Rect> rects = _nameRects(tester, _panel, 'feat/${'x' * 6} ${'y' * 12}');
      expect(rects.map((rect) => rect.top).toSet(), hasLength(2));
      expect(_links(_panel), hasLength(1));
      final Rect first = rects.first;
      final Rect second = rects.last;
      // Inside the name's outline, but over "Pushed" before it.
      await tester.tapAt(Offset(second.left + 2, first.center.dy));
      expect(refs.graph.selected, isNot('k1'));
      await tester.tapAt(second.center);
      expect(refs.graph.selected, 'k1');
    });

    testWidgets('a name behind the ellipsis is a link only once it shows; one cut by it where its letters show', (
      tester,
    ) async {
      await pushed(tester, before: '${'word ' * 30}then ', name: 'main');
      expect(_in(_panel, 'Show more'), findsOneWidget);
      expect(_links(_panel), isEmpty);
      await unfold(tester);
      expect(_links(_panel), <String>['main']);

      final (_Rig _, BookmarkRig refs) = await pushed(tester, name: 'feat/${'x' * 90}');
      expect(_in(_panel, 'Show more'), findsOneWidget);
      expect(_links(_panel), hasLength(1));
      final Rect text = tester.getRect(_richIn(find.byKey(const ValueKey<String>('notification-text'))));
      final Rect link = tester.getRect(_link);
      expect(text.expandToInclude(link), text);
      await tester.tapAt(text.bottomLeft + const Offset(4, -4));
      expect(refs.graph.selected, 'k1');
    });

    testWidgets('folded, a name behind the right edge is no link and one cut by it ends there', (tester) async {
      for (final (int before, int links) in <(int, int)>[(60, 0), (5, 1)]) {
        final BookmarkRig refs = project();
        final _Rig rig = await open(tester, refs);
        rig.report(
          'Fetched',
          listText: (context) => (
            message: const TextSpan(text: 'Fetched'),
            names: <InlineSpan>[
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(text: 'x' * before),
                  line('main'),
                ],
              ),
              line('main'),
            ],
            after: null,
          ),
        );
        await rig.toastsGone(tester);
        expect(_links(_panel), hasLength(links), reason: '$before letters before it');
        if (links > 0) {
          expect(
            tester.getRect(_link).right,
            lessThanOrEqualTo(tester.getRect(_richIn(_row(0)).last).right),
          );
        }
      }
    });

    for (final (double width, String? box) in <(double, String?)>[(320, 'Changed bookmarks and tags'), (480, null)]) {
      testWidgets('VoiceOver reads every line whole, then each shown name as a button, folded and unfolded, where the '
          'names ${box == null ? 'fit' : 'scroll'}', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final BookmarkRig refs = project();
        final _Rig rig = await open(tester, refs, width: width);
        rig.report(
          'Fetched',
          listText: (context) => (
            message: const TextSpan(text: 'Fetched'),
            names: <InlineSpan>[
              line('main'),
              line('v1', kind: RefKind.tag),
            ],
            after: const TextSpan(text: 'Refused'),
          ),
        );
        await rig.toastsGone(tester);
        const names = 'bookmark: main@origin [updated]\ntag: v1@origin [updated]';
        final Finder row = find.bySemanticsIdentifier('notification-0');
        expect(spokenIn(tester, row), <String>['Fetched\n$names\nRefused', 'main@origin', 'now', 'Show more']);
        expect(
          tester.getSemantics(find.bySemanticsIdentifier('notification-0-link-0')),
          isSemantics(label: 'main@origin', isButton: true, hasTapAction: true),
        );
        await unfold(tester);
        expect(spokenIn(tester, row), <String>[
          'Fetched',
          ?box,
          names,
          'main@origin',
          'v1@origin',
          'Refused',
          'now',
          'Show less',
        ]);

        await run(tester, rig, refs, const GraphBookmarkRename('main', 'topic'));
        expect(spokenIn(tester, row), <String>['Renamed main to topic', 'main', 'topic', 'now', 'Undo']);
        handle.dispose();
      });
    }

    testWidgets('VoiceOver finds the link of a folded row also when the name gets its commit after the message', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final BookmarkRig refs = project();
      final _Rig rig = await open(tester, refs);
      rig.report(
        'Fetched',
        listText: (context) => (
          message: const TextSpan(text: 'Fetched'),
          names: <InlineSpan>[line('feat'), line('main')],
          after: null,
        ),
      );
      await rig.toastsGone(tester);
      const all = 'Fetched\nbookmark: feat@origin [updated]\nbookmark: main@origin [updated]';
      final Finder row = find.bySemanticsIdentifier('notification-0');
      expect(spokenIn(tester, row), <String>[all, 'now', 'Show more']);
      refs.source.list = <Bookmark>[remoteRow('feat', 'origin', 'k2')];
      await reload(tester, refs, (request) => bookmarkLayout(request, op: 'op2'));
      expect(spokenIn(tester, row), <String>[all, 'feat@origin', 'now', 'Show more']);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('notification-0-link-0')),
        isSemantics(label: 'feat@origin', isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets("the name stays a link before a diagram of jj's, also for VoiceOver", (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final (_Rig _, BookmarkRig refs) = await pushed(tester, name: 'main', after: ' to origin · $wideJjError');
      await unfold(tester);
      expectWideJjError(tester, _panel);
      expect(_links(_panel), <String>['main']);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('notification-0-link-0')),
        isSemantics(label: 'main', isButton: true, hasTapAction: true),
      );
      expect(spokenIn(tester, find.bySemanticsIdentifier('notification-0')), <String>[
        'Pushed main to origin · $wideJjErrorSpoken',
        'main',
        'Diagram',
        'now',
        'Show less',
      ]);
      await _clickName(tester, _panel, 'main');
      expect(refs.graph.selected, 'k1');
      handle.dispose();
    });
  });

  // Last in the file: the fonts stay loaded, and the tests above lay out in the test font.
  testWidgets(
    'in the real fonts, at the narrowest panel, time and count stand whole on one line beside "Show more" and '
    'the action; a longer text ends in an ellipsis',
    (tester) async {
      await loadAppFonts(tester);
      final SemanticsHandle handle = tester.ensureSemantics();
      final _Rig rig = await _pump(tester);
      final double narrowest = ZsMetrics.of(tester.element(_bell)).panelWMin;
      rig.shell.panelWidth = narrowest;
      void fail() => rig.report(
        'Fetch failed: first line\nSecond line\nThird line',
        tone: ZsToastTone.error,
        kind: ShellToastKind.syncFetchFailed,
        retry: () {},
      );
      for (var i = 0; i < 3; i++) {
        fail();
      }
      rig.advance(const Duration(minutes: 4));
      await rig.toastsGone(tester);
      await rig.toggleBell(tester);
      await tester.pumpAndSettle();
      expect(tester.getSize(_panel).width, narrowest);

      final double line = tester.getSize(_in(_panel, 'Retry')).height;
      final Finder footer = find.descendant(of: _panel, matching: find.textContaining('4m ago'));
      final Finder showMore = _in(_panel, 'Show more');
      RenderParagraph paragraph(Finder text) => tester.renderObject(_richIn(text));
      expect(tester.getSize(footer).height, lessThan(line * 2), reason: 'one line');
      expect(tester.widget<Text>(footer).data, '4m ago · 3×');
      expect(paragraph(footer).didExceedMaxLines, isFalse, reason: 'whole');
      expect(paragraph(footer).getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(tester.getSize(footer).width));
      expect(tester.getCenter(footer).dy, moreOrLessEquals(tester.getCenter(showMore).dy, epsilon: 1));
      expect(tester.getSemantics(footer), isSemantics(label: '4 minutes ago · Happened 3 times'));

      rig.advance(const Duration(minutes: 44));
      await tester.pump();
      expect(paragraph(_in(_panel, '48m ago · 3×')).didExceedMaxLines, isFalse, reason: 'two digits fit too');

      for (var i = 0; i < 1200; i++) {
        fail();
      }
      rig.advance(const Duration(minutes: 44));
      await rig.toastsGone(tester);
      final Finder long = _in(_panel, '44m ago · 1203×');
      expect(tester.getSize(long).height, lessThan(line * 2), reason: 'still one line');
      expect(paragraph(long).didExceedMaxLines, isTrue, reason: 'an ellipsis');
      expect(tester.widget<RichText>(_richIn(long)).overflow, TextOverflow.ellipsis);
      handle.dispose();
    },
  );
}

/// The bell in a shell over [toasts], with a clock the test moves.
class _Rig {
  final shell = ShellController();
  late final ticks = ValueNotifier<int>(now.millisecondsSinceEpoch);
  var now = DateTime(2026, 12, 7, 12);
  late var toasts = ShellToasts(now: () => now);

  /// Where the names in the messages lead; null without a project's lists.
  RefLinks? links;

  Widget window({ZsAppearance appearance = const ZsAppearance()}) => shellHost(
    appearance: appearance,
    ListenableBuilder(
      listenable: toasts,
      builder: (context, _) => FloatingShell(
        controller: shell,
        railItems: demoRailItems,
        cornerItem: NotificationsRailItem(AppLocalizationsEn(), toasts, now: ticks, links: links),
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
    InlineSpan? span,
    ShellListTextBuilder? listText,
    ShellToasts? on,
  }) => (on ?? toasts).show(
    ShellToastEntry(
      tone: tone,
      warned: warned,
      kind: kind,
      listenable: undoWhile,
      listText: listText,
      build: (context, dismiss) => ZsToast(
        tone: tone,
        message: span ?? TextSpan(text: text),
        tooltip: tooltip,
        tooltipMono: tooltipMono,
        onDismiss: dismiss,
        actions: <ZsToastAction>[
          if (retry != null)
            ZsToastAction(
              label: 'Retry',
              tooltip: 'Fetches again.',
              cmd: 'jj git fetch',
              identifier: 'retry',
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

/// Pumps the bell; with [refs] over that project's lists, whose graph reports in the same toasts.
Future<_Rig> _pump(WidgetTester tester, {BookmarkRig? refs}) async {
  useShellWindow(tester);
  final rig = _Rig();
  if (refs != null) {
    rig.links = RefLinks(bookmarks: refs.model, tags: refs.tagModel!);
    final outcomes = GraphToasts(refs.graph, rig.toasts);
    addTearDown(outcomes.dispose);
  }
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
List<String> _texts(WidgetTester tester, {required Finder of}) =>
    notificationTexts(tester, of: of).map(drawnText).toList();

/// The boxes in [of] that only scroll sideways, such as a row's names.
Finder _blocks(Finder of) => find.descendant(
  of: of,
  matching: find.byWidgetPredicate((widget) => widget is ZsScrollArea && widget.controller == null),
);

ScrollPosition _scrollIn(WidgetTester tester, Finder area) =>
    tester.state<ScrollableState>(_scrollableIn(area)).position;

/// The one drawn text in [of] that holds [text].
RenderParagraph _drawn(WidgetTester tester, Finder of, String text) => tester.renderObject(
  find.descendant(
    of: of,
    matching: find.byWidgetPredicate((widget) => widget is RichText && widget.text.toPlainText().contains(text)),
  ),
);

/// How many lines [text] takes in [of].
int _lines(WidgetTester tester, Finder of, String text) {
  final RenderParagraph paragraph = _drawn(tester, of, text);
  final int start = paragraph.text.toPlainText().indexOf(text);
  return paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + text.length),
        boxHeightStyle: BoxHeightStyle.max,
      )
      .map((box) => box.top.round())
      .toSet()
      .length;
}

final _linkId = RegExp(r'^notification-\d+-link-\d+$');

/// The links over the names in a message, in the order of the text.
final Finder _link = find.byWidgetPredicate(
  (widget) => widget is ZsControlCore && _linkId.hasMatch(widget.identifier ?? ''),
);

/// The names in [of] that are links, as VoiceOver says them.
List<String?> _links(Finder of) => <String?>[
  for (final Element link in find.descendant(of: of, matching: _link).evaluate())
    (link.widget as ZsControlCore).semantics.label,
];

/// The text of the row [index] in the list.
Finder _row(int index) =>
    find.descendant(of: _panel, matching: find.byKey(const ValueKey<String>('notification-text'))).at(index);

/// Where the letters of the first [name] in [of] are drawn, one box per line.
List<Rect> _nameRects(WidgetTester tester, Finder of, String name) {
  final RenderParagraph paragraph = _drawn(tester, of, name);
  final int start = paragraph.text.toPlainText().indexOf(name);
  return <Rect>[
    for (final TextBox box in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + name.length),
      boxHeightStyle: BoxHeightStyle.max,
    ))
      box.toRect().shift(paragraph.localToGlobal(Offset.zero)),
  ];
}

/// Clicks on the first letter of the first [name] in [of].
Future<void> _clickName(WidgetTester tester, Finder of, String name) async {
  await tester.tapAt(_nameRects(tester, of, name).first.centerLeft + const Offset(2, 0));
  await tester.pump();
}

/// The style the piece [name] is drawn with in [of].
TextStyle? _styleOf(WidgetTester tester, Finder of, String name) {
  final RenderParagraph paragraph = _drawn(tester, of, name);
  TextStyle? found;
  void read(InlineSpan span, TextStyle? outer) {
    final TextStyle? style = outer?.merge(span.style) ?? span.style;
    if (span is TextSpan) {
      if (span.text == name) {
        found ??= style;
      }
      span.children?.forEach((child) => read(child, style));
    }
  }

  read(paragraph.text, null);
  return found;
}

/// The underline of the piece [name] in [of]; null without one.
(TextDecorationStyle?, Color?)? _decoration(WidgetTester tester, Finder of, String name) {
  final TextStyle? style = _styleOf(tester, of, name);
  return style?.decoration == TextDecoration.underline ? (style?.decorationStyle, style?.decorationColor) : null;
}

/// Moves two fingers on the trackpad over [at] by [pan].
Future<void> _swipe(WidgetTester tester, Offset at, Offset pan) async {
  final trackpad = TestPointer(7, PointerDeviceKind.trackpad);
  await tester.sendEventToBinding(trackpad.panZoomStart(at));
  for (var i = 1; i <= 4; i++) {
    await tester.sendEventToBinding(trackpad.panZoomUpdate(at, pan: pan * (i / 4)));
  }
  await tester.sendEventToBinding(trackpad.panZoomEnd());
  await tester.pumpAndSettle();
}

/// Turns the wheel over [at] by [delta].
Future<void> _wheel(WidgetTester tester, Offset at, Offset delta) async {
  await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: delta));
  await tester.pumpAndSettle();
}

/// The weight [text] is drawn with in the list. The variable font follows its axis, so both must say the same.
FontWeight? _weight(WidgetTester tester, String text) {
  final TextStyle? style = tester.widget<RichText>(_richIn(_in(_panel, text))).text.style;
  expect(style?.fontVariations, <FontVariation>[FontVariation.weight(style!.fontWeight!.value.toDouble())]);
  return style.fontWeight;
}
