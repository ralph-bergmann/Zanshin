// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show Int32List;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_content.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_stack_card.dart';
import 'package:zanshin/src/features/graph/graph_stack_popover.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart';
import 'package:zanshin/src/features/graph/project_stack_store.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinFfiException;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../../widgetbook/graph/fake_content.dart';
import '../../../widgetbook/graph/graph_recordings.g.dart';
import '../../../widgetbook/graph/stack_recordings.dart';
import '../../helpers/bold_marks.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/peek_ids.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';
import 'graph_harness.dart';

/// The design sample's "now" (its input's `now_ms`).
final _now = (jsonDecode(graphRecordings['design-default free']!.$1) as Map<String, Object?>)['now_ms']! as int;

void main() {
  setUpIconRegistry();

  group('the stack card (item 1)', () {
    testWidgets('design-default free default: count, range, newest subject, authors, dates and ⚠ from the members', (
      tester,
    ) async {
      useShellWindow(tester, _window);
      final RecordedGraphLayout layout = stackRecording('design-default free default');
      final cards = GraphCardController(now: _now);
      addTearDown(cards.dispose);
      // The widest card: the test font's glyphs are as wide as they are tall.
      await tester.pumpWidget(
        shellHost(GraphCanvas(layout: layout, cards: cards, options: const GraphViewOptions(cardWidth: 400))),
      );
      await tester.pump();
      expect(find.byType(GraphStackCard), findsNWidgets(layout.runCount));
      for (final GraphCard card in tester.widgetList<GraphCard>(find.byType(GraphCard, skipOffstage: false))) {
        expect(layout.isFolded(card.node), isFalse, reason: 'no folded member is built');
        expect(layout.isStackNode(card.node), isFalse);
      }
      final AppLocalizations strings = platformStrings();
      for (var run = 0; run < layout.runCount; run++) {
        final int stack = layout.stackNodeOf(run)!;
        final List<int> members = layout.runMembersOf(run);
        final RenderGraphStackCard render = _stackRender(tester, layout.keyOf(stack))!;
        final slots = <GraphStackSlot, String?>{
          for (final slot in render.debugSlots) slot.kind: slot.text,
        };
        String id(int node) {
          final String full = layout.changeIdOf(node);
          return full.substring(0, math.min(full.length, math.max(layout.changeIdPrefixLengthOf(node), 5)));
        }

        final GraphCommitContent newest = fakeContent(members.last, layout.keyOf(members.last));
        String? first(int node) {
          final GraphCommitContent c = fakeContent(node, layout.keyOf(node));
          final String name = c.authorName.trim().split(RegExp(r'\s+')).first;
          return name.isNotEmpty ? name : c.authorEmail.split('@').first;
        }

        String date(int node) =>
            graphRelativeDate(strings, layout.timestampOf(node)!, nowMs: _now, utcOffsetMinutes: 0);
        final String from = date(members.first);
        final String to = date(members.last);
        expect(slots[GraphStackSlot.badge], '${members.length}');
        // Oldest‥newest, the way the dates run (Ralph, 2026-11-07).
        expect(slots[GraphStackSlot.range], '${id(members.first)}‥${id(members.last)}');
        expect(slots[GraphStackSlot.subject], newest.subject.isEmpty ? '(no description set)' : newest.subject);
        expect(
          slots[GraphStackSlot.authors],
          <String>{for (final int m in members.reversed) ?first(m)}.join(', '),
        );
        expect(slots[GraphStackSlot.dates], from == to ? to : '$from – $to');
        expect(
          slots.containsKey(GraphStackSlot.conflict),
          members.any((m) => fakeContent(m, layout.keyOf(m)).conflict),
          reason: layout.keyOf(stack),
        );
      }
    });

    test('graphShortDateRange: months, then days, then one day, always with the year; oldest first, at the layout '
        'offset (2026-11-07)', () {
      String range(DateTime a, DateTime b, {int offset = 0}) => graphShortDateRange(
        AppLocalizationsEn(),
        a.millisecondsSinceEpoch,
        b.millisecondsSinceEpoch,
        utcOffsetMinutes: offset,
      );
      expect(range(DateTime.utc(2019, 9, 2), DateTime.utc(2025, 5, 20)), 'Sep 2019 – May 2025');
      expect(range(DateTime.utc(2025, 4, 10), DateTime.utc(2025, 12, 2)), 'Apr – Dec 2025');
      expect(range(DateTime.utc(2025, 6, 3), DateTime.utc(2025, 6, 24)), 'Jun 3 – 24, 2025');
      expect(range(DateTime.utc(2025, 6, 3, 9), DateTime.utc(2025, 6, 3, 10)), 'Jun 3, 2025');
      expect(range(DateTime.utc(2025, 5, 20), DateTime.utc(2019, 9, 2)), 'Sep 2019 – May 2025', reason: 'reversed');
      // 23:30 UTC on Dec 31 is Jan 1 at +01:00.
      expect(range(DateTime.utc(2024, 12, 31, 23, 30), DateTime.utc(2025, 1, 30), offset: 60), 'Jan 1 – 30, 2025');
    });

    test("shortDates: a missing time takes the other member's; none at all, null", () {
      GraphCardData member(int? t) => GraphCardData(key: 'k', changeId: 'kkkkkkkk', prefixLength: 1, timestampMs: t);
      final int jun3 = DateTime.utc(2025, 6, 3, 9).millisecondsSinceEpoch;
      GraphStackData stack(int? newest, int? oldest) =>
          GraphStackData(key: 's', count: 2, newest: member(newest), oldest: member(oldest));
      expect(stack(null, jun3).shortDates(AppLocalizationsEn()), 'Jun 3, 2025');
      expect(stack(jun3, null).shortDates(AppLocalizationsEn()), 'Jun 3, 2025');
      expect(stack(null, null).shortDates(AppLocalizationsEn()), isNull);
    });

    testWidgets('narrowing a card: the authors go, then the dates take the narrower form and end in "…"; below one '
        'character, no dates (2026-11-07)', (tester) async {
      useShellWindow(tester, _window);
      final RecordedGraphLayout layout = stackRecording('design-default free default');
      final AppLocalizations strings = AppLocalizationsEn();
      double width(String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: ZsType.meta),
          textDirection: TextDirection.ltr,
        )..layout();
        addTearDown(painter.dispose);
        return painter.width;
      }

      var shortened = 0;
      var cut = 0;
      var fullCut = 0;
      var none = 0;
      var sliver = 0;
      // The sample's own now (relative dates, often narrower than the short form), then a year on (every date with its
      // year, so the full form is the long one).
      for (final now in <int>[_now, _now + 400 * 86400000]) {
        // A fresh canvas per pass: a card keeps the controller it was built with.
        await tester.pumpWidget(const SizedBox());
        // Just above the minimum, line 2 leaves a sliver beside the range.
        for (final cardWidth in <double>[400, 340, 280, 240, 200, 172, 168, 164, 160]) {
          final cards = GraphCardController(now: now);
          addTearDown(cards.dispose);
          await tester.pumpWidget(
            shellHost(
              GraphCanvas(
                layout: layout,
                cards: cards,
                options: GraphViewOptions(cardWidth: cardWidth),
              ),
            ),
          );
          await tester.pump();
          for (var run = 0; run < layout.runCount; run++) {
            final List<int> members = layout.runMembersOf(run);
            final RenderGraphStackCard render = _stackRender(tester, layout.keyOf(layout.stackNodeOf(run)!))!;
            final slots = <GraphStackSlot, ({GraphStackSlot kind, Rect rect, String? text})>{
              for (final slot in render.debugSlots) slot.kind: slot,
            };
            String date(int node) =>
                graphRelativeDate(strings, layout.timestampOf(node)!, nowMs: now, utcOffsetMinutes: 0);
            final String from = date(members.first);
            final String to = date(members.last);
            final full = from == to ? to : '$from – $to';
            final String short = graphShortDateRange(
              strings,
              layout.timestampOf(members.first)!,
              layout.timestampOf(members.last)!,
              utcOffsetMinutes: 0,
            );
            // Line 2 ends at the padding, or before the ⚠ and its 8 px gap (graph_stack_card.dart `_metaGap`).
            final double? icon = slots[GraphStackSlot.conflict]?.rect.width;
            final double limit = render.cardRect.right - ZsMetrics.standard.cardPadX - (icon == null ? 0 : 8 + icon);
            final double room = limit - slots[GraphStackSlot.range]!.rect.right - 8;
            final ({GraphStackSlot kind, Rect rect, String? text})? dates = slots[GraphStackSlot.dates];
            final reason = '${layout.keyOf(layout.stackNodeOf(run)!)} at $cardWidth, now $now';
            final expected = width(full) <= room
                ? full
                : width(short) < width(full)
                ? short
                : full;
            if (room < width(expected.characters.first)) {
              expect(dates, isNull, reason: reason);
              expect(slots.containsKey(GraphStackSlot.authors), isFalse, reason: reason);
              none++;
              if (room > 0) {
                sliver++;
              }
              continue;
            }
            expect(dates?.text, expected, reason: reason);
            expect(dates!.rect.width, closeTo(math.min(width(expected), room), .01), reason: reason);
            if (slots.containsKey(GraphStackSlot.authors)) {
              expect(dates.text, full, reason: '$reason: the authors only beside the full dates');
            }
            expect(slots.values.map((slot) => slot.rect.width), everyElement(greaterThanOrEqualTo(0)), reason: reason);
            if (expected != full) {
              shortened++;
            }
            if (width(expected) > room) {
              cut++;
              if (expected == full) {
                fullCut++;
              }
            }
          }
        }
      }
      expect(shortened, isPositive, reason: 'some card shows the short form');
      expect(cut, isPositive, reason: 'some card cuts its dates with "…"');
      expect(fullCut, isPositive, reason: 'some card keeps a full form narrower than its short form, cut');
      expect(none, isPositive, reason: 'some card has no room for dates');
      expect(sliver, isPositive, reason: 'some card has room, but less than one character');
    });

    testWidgets('compact: badge, range, subject and ⚠ on one line', (tester) async {
      useShellWindow(tester, _window);
      final RecordedGraphLayout layout = stackRecording('design-default free default');
      final cards = GraphCardController(now: _now);
      addTearDown(cards.dispose);
      await tester.pumpWidget(
        shellHost(
          GraphCanvas(
            layout: layout,
            cards: cards,
            options: const GraphViewOptions(detailedCards: false),
          ),
        ),
      );
      final RenderGraphStackCard render = _stackRender(tester, layout.keyOf(layout.stackNodeOf(0)!))!;
      final List<({GraphStackSlot kind, Rect rect, String? text})> slots = render.debugSlots;
      expect(slots.map((s) => s.kind).take(3), <GraphStackSlot>[
        GraphStackSlot.badge,
        GraphStackSlot.range,
        GraphStackSlot.subject,
      ]);
      expect(slots.map((s) => s.rect.center.dy).toSet().length, 1, reason: 'one line');
      expect(slots.map((s) => s.kind), isNot(contains(GraphStackSlot.authors)));
    });

    testWidgets('a member content page that lands after the first build reaches the stack card', (tester) async {
      useShellWindow(tester, _window);
      final RecordedGraphLayout layout = stackRecording('design-default free default', inlineContent: false);
      final cards = GraphCardController(now: _now);
      addTearDown(cards.dispose);
      final page = Completer<Map<String, GraphCommitContent>>();
      final asked = <String>[];
      final content = GraphContent((_, ids) {
        asked.addAll(ids);
        return page.future;
      });
      addTearDown(content.dispose);
      await tester.pumpWidget(shellHost(GraphCanvas(layout: layout, cards: cards, content: content)));
      await tester.pump(graphContentSettle * 2);
      final int stack = layout.stackNodeOf(0)!;
      final String newest = layout.commitIdOf(layout.runMembersOf(0).last);
      expect(asked, contains(newest));
      String? subjectOf(RenderGraphStackCard render) => <GraphStackSlot, String?>{
        for (final slot in render.debugSlots) slot.kind: slot.text,
      }[GraphStackSlot.subject];
      final RenderGraphStackCard render = _stackRender(tester, layout.keyOf(stack))!;
      final String? before = subjectOf(render);
      expect(before, isNot('about $newest'));
      page.complete(<String, GraphCommitContent>{for (final id in asked) id: GraphCommitContent(subject: 'about $id')});
      await tester.pump();
      await tester.pump();
      final String? after = subjectOf(render);
      expect(after, 'about $newest', reason: 'the card follows its content cache');
    });

    testWidgets('a pending folded member dims its stack card to disabledOpacity; other cards stay at 1', (
      tester,
    ) async {
      useShellWindow(tester, _window);
      final RecordedGraphLayout layout = stackRecording('design-default free default');
      final cards = GraphCardController(now: _now);
      addTearDown(cards.dispose);
      final int stack = layout.stackNodeOf(0)!;
      final String folded = layout.keyOf(layout.runMembersOf(0).last);
      expect(layout.isFolded(layout.indexOfKey(folded)!), isTrue);
      await tester.pumpWidget(
        shellHost(GraphCanvas(layout: layout, cards: cards, pendingKeys: <String>{folded})),
      );
      await tester.pump();
      final RenderGraphViewport viewport = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      final double disabled = ZsMetrics.of(tester.element(find.byType(GraphCanvas))).disabledOpacity;
      expect(viewport.opacityOf!(stack), disabled);
      final int other = List<int>.generate(layout.nodeCount, (i) => i).firstWhere(
        (i) => !layout.isFolded(i) && layout.runOf(i) != 0,
      );
      expect(viewport.opacityOf!(other), 1);
    });

    testWidgets('semantics: one button, "N changes, subject, range", tap and expand expand', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      useShellWindow(tester, _window);
      final RecordedGraphLayout layout = stackRecording('design-default free default');
      final cards = GraphCardController(now: _now);
      addTearDown(cards.dispose);
      final expanded = <String>[];
      await tester.pumpWidget(shellHost(GraphCanvas(layout: layout, cards: cards, onExpandStack: expanded.add)));
      final int stack = layout.stackNodeOf(0)!;
      final List<int> members = layout.runMembersOf(0);
      final String stackKey = layout.keyOf(stack);
      final RenderGraphStackCard render = _stackRender(tester, stackKey)!;
      final SemanticsNode node = render.debugSemantics!;
      final SemanticsData data = node.getSemanticsData();
      final GraphCommitContent newest = fakeContent(members.last, layout.keyOf(members.last));
      expect(
        data.label,
        '${members.length} changes, ${newest.subject.isEmpty ? 'no description' : newest.subject}, '
        '${render.data.range}',
      );
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.identifier, 'graph-stack-$stackKey');
      node.owner!.performAction(node.id, SemanticsAction.tap);
      node.owner!.performAction(node.id, SemanticsAction.expand);
      expect(expanded, <String>[stackKey, stackKey]);
      semantics.dispose();
    });

    testWidgets('paint: the two layers behind, fill, hatch when immutable, border, the badge pill; the focus ring only '
        'under traditional highlighting', (tester) async {
      final cards = GraphCardController(now: _now);
      addTearDown(cards.dispose);
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      const member = GraphCardData(key: 'm', changeId: 'mmmmmmmm', prefixLength: 1);
      GraphStackData stack({required bool immutable}) =>
          GraphStackData(key: 's', count: 3, newest: member, oldest: member, immutable: immutable);
      Future<RenderGraphStackCard> pump(GraphStackData data) async {
        await tester.pumpWidget(
          Center(
            child: SizedBox(
              width: 300,
              height: ZsMetrics.standard.cardHDetailed + 2 * graphCardOverhang,
              child: _StackLeaf(data, cards),
            ),
          ),
        );
        return tester.renderObject<RenderGraphStackCard>(find.byType(_StackLeaf));
      }

      final GraphTheme t = GraphTheme.night;
      const ZsMetrics m = ZsMetrics.standard;
      // One render object throughout: a rebuild with new facts updates it.
      final RenderGraphStackCard render = await pump(stack(immutable: true));
      final Rect card = render.cardRect;
      RRect layer(double dy, double spread) => RRect.fromRectAndRadius(
        card.shift(Offset(0, dy)).inflate(spread),
        Radius.circular(math.max<double>(0, m.radiusCard + spread)),
      );
      final cardRRect = RRect.fromRectAndRadius(card, Radius.circular(m.radiusCard));
      // The pill's radius is half the 18 px badge height (graph_stack_card.dart `_badgeH / 2`).
      final pill = RRect.fromRectAndRadius(
        render.debugSlots.firstWhere((s) => s.kind == GraphStackSlot.badge).rect,
        const Radius.circular(9),
      );
      final (Symbol, int) hatch = (#hatch, t.hatch.toARGB32());
      List<(Object, int)> expected({required bool hatched, bool hover = false}) {
        final int fill = (hover ? t.cardFillHover : t.cardFill).toARGB32();
        final int border = (hover ? t.cardBorderHover : t.cardBorder).toARGB32();
        return <(Object, int)>[
          // The (dy, spread) table of `_paintLayers`.
          for (final (double dy, double spread) in const <(double, double)>[(14, -6), (7, -3)]) ...<(Object, int)>[
            (layer(dy, spread), border),
            (layer(dy, spread - 1), fill),
            if (hatched) hatch,
          ],
          (cardRRect, fill),
          if (hatched) hatch,
          (cardRRect.deflate(.5), border),
          (pill, ZsColors.night.bgCard2.toARGB32()),
          (pill.deflate(.5), border),
        ];
      }

      expect(_stackPaint(render), expected(hatched: true));
      expect(await pump(stack(immutable: false)), same(render));
      expect(_stackPaint(render), expected(hatched: false));
      cards.focused.value = 's';
      await tester.pump();
      final RRect ring = cardRRect.inflate(m.focusOffsetCard + m.focusW / 2);
      expect(_stackPaint(render), <(Object, int)>[...expected(hatched: false), (ring, t.focusRing.toARGB32())]);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      await tester.pump();
      expect(_stackPaint(render), expected(hatched: false));
      cards.hovered.value = 's';
      await tester.pump();
      expect(_stackPaint(render), expected(hatched: false, hover: true));
    });
  });

  group('the view model (items 4–6)', () {
    late ScriptedGraphSource source;
    late GraphViewModel model;

    setUp(() => source = ScriptedGraphSource(respond: _respond));

    Future<void> create(WidgetTester tester, {GraphMode mode = GraphMode.free, GraphStackStore? store}) async {
      model = GraphViewModel()
        ..init(
          source,
          clock: () => DateTime.fromMillisecondsSinceEpoch(_now),
          mode: mode,
          stacks: true,
          stackStore: store,
        );
      await tester.pump();
    }

    testWidgets('expand: one request with the oldest key expanded, the anchor hinted, the members but it entering', (
      tester,
    ) async {
      await create(tester);
      final GraphLayout before = model.layout!;
      final List<int> members = before.runMembersOf(0);
      final String oldest = before.keyOf(members.first);
      final int requests = source.requests.length;
      model.expandStack(graphStackKey(oldest));
      expect(model.anchorHint, before.keyOf(members.last), reason: 'free anchors on the newest member');
      await tester.pump();
      expect(source.requests.length, requests + 1);
      final GraphRequest request = source.requests.last;
      expect(request.expandedKeys, contains(oldest));
      expect(request.collapsedKeys, isNot(contains(oldest)));
      expect(model.entering, <String>{for (final int m in members.take(members.length - 1)) before.keyOf(m)});
      final GraphLayout after = model.layout!;
      expect(after.isFolded(after.indexOfKey(oldest)!), isFalse);
      model.dispose();
    });

    testWidgets('collapse clears a selection inside the run; one request with the oldest key collapsed', (
      tester,
    ) async {
      await create(tester, mode: GraphMode.compact);
      final List<int> folded = model.layout!.runMembersOf(0);
      final String oldest = model.layout!.keyOf(folded.first);
      model.expandStack(oldest);
      await tester.pump();
      final String member = model.layout!.keyOf(model.layout!.runMembersOf(0).last);
      model.select(member);
      final int requests = source.requests.length;
      model.collapseStack(member);
      expect(model.selected, isNull);
      expect(model.anchorHint, oldest, reason: 'compact anchors on the oldest member');
      await tester.pump();
      expect(source.requests.length, requests + 1);
      final GraphRequest request = source.requests.last;
      expect(request.collapsedKeys, contains(oldest));
      expect(request.expandedKeys, isNot(contains(oldest)));
      expect(request.keepOpenKeys, isNot(contains(member)));
      expect(model.layout!.isFolded(model.layout!.indexOfKey(member)!), isTrue);
      expect(model.entering, isNull, reason: 'a collapse is instant');
      model.dispose();
    });

    testWidgets('a selection inside a run keeps it open when Group stacks turns on, and on a reload', (tester) async {
      model = GraphViewModel()..init(source, clock: () => DateTime.fromMillisecondsSinceEpoch(_now));
      await tester.pump();
      final GraphLayout grouped = stackRecording('design-default free default');
      final String member = grouped.keyOf(grouped.runMembersOf(1).last);
      model
        ..select(member)
        ..setStacks(true);
      await tester.pump();
      expect(source.requests.last.keepOpenKeys, contains(member));
      final GraphLayout afterToggle = model.layout!;
      expect(afterToggle.isFolded(afterToggle.indexOfKey(member)!), isFalse);
      model.reload();
      await tester.pump();
      expect(model.layout!.isFolded(model.layout!.indexOfKey(member)!), isFalse);
      expect(model.selected, member);
      model.dispose();
    });

    testWidgets('go-to a folded member: a request keeping it open; on landing it is selected, revealed, pulsed', (
      tester,
    ) async {
      await create(tester);
      final String member = model.layout!.keyOf(model.layout!.runMembersOf(2).first);
      final int requests = source.requests.length;
      model.goTo(member);
      expect(model.pulse.value, isNull, reason: 'the pulse waits for the stack to open');
      await tester.pump();
      expect(source.requests.length, requests + 1);
      expect(source.requests.last.keepOpenKeys, contains(member));
      expect(model.selected, member);
      expect(model.reveal?.key, member);
      expect(model.pulse.value?.key, member);
      expect(model.layout!.isFolded(model.layout!.indexOfKey(member)!), isFalse);
      model.dispose();
    });

    testWidgets('go-to a folded member while a request is in flight queues one that keeps it open', (tester) async {
      await create(tester);
      final String member = model.layout!.keyOf(model.layout!.runMembersOf(2).first);
      source.hold = true;
      model.reload();
      await tester.pump();
      final int requests = source.requests.length;
      model.goTo(member);
      final GraphRequest reload = source.requests.last;
      source.held.single.complete(GraphLoad(_respond(reload)));
      await tester.pump();
      expect(source.requests.length, requests + 1);
      expect(source.requests.last.keepOpenKeys, contains(member));
      source.held.last.complete(GraphLoad(_respond(source.requests.last)));
      await tester.pump();
      expect(model.layout!.isFolded(model.layout!.indexOfKey(member)!), isFalse);
      expect(model.reveal?.key, member);
      expect(model.pulse.value?.key, member);
      model.dispose();
    });

    testWidgets('a collapse while a request is in flight notifies at once: the inspector closes', (tester) async {
      await create(tester, mode: GraphMode.compact);
      final List<int> folded = model.layout!.runMembersOf(0);
      final String oldest = model.layout!.keyOf(folded.first);
      model.expandStack(oldest);
      await tester.pump();
      final String member = model.layout!.keyOf(model.layout!.runMembersOf(0).last);
      model.select(member);
      source.hold = true;
      model.reload();
      await tester.pump();
      var notified = 0;
      model
        ..addListener(() => notified++)
        ..collapseStack(member);
      expect(model.selected, isNull);
      expect(notified, greaterThan(0), reason: 'before the held request lands');
      final GraphRequest reload = source.requests.last;
      source.held.single.complete(GraphLoad(_respond(reload)));
      await tester.pump();
      source.held.last.complete(GraphLoad(_respond(source.requests.last)));
      await tester.pump();
      model.dispose();
    });

    testWidgets('a failed expand leaves no fade for a later layout', (tester) async {
      await create(tester);
      final String oldest = model.layout!.keyOf(model.layout!.runMembersOf(0).first);
      source.hold = true;
      model.expandStack(oldest);
      await tester.pump();
      source.held.single.completeError(const ZanshinFfiException('jj.io_error'));
      await tester.pump();
      source.hold = false;
      model.reload();
      await tester.pump();
      expect(model.entering, isNull);
      model.dispose();
    });

    testWidgets('the counter counts collapsed members as shown', (tester) async {
      await create(tester);
      final GraphLayout ungrouped = recording('design-default free');
      expect(model.layout!.runCount, greaterThan(0));
      expect(model.shown, ungrouped.nodeCount);
      model.dispose();
    });

    testWidgets('Group stacks off: no stack nodes', (tester) async {
      model = GraphViewModel()..init(source, clock: () => DateTime.fromMillisecondsSinceEpoch(_now));
      await tester.pump();
      expect(source.requests.last.stacks, isFalse);
      expect(model.layout!.runCount, 0);
      model.dispose();
    });

    group('persistence (item 5)', () {
      late Directory dir;
      late SettingsStore store;

      late File file;
      late File stateFile;

      setUp(() async {
        dir = Directory.systemTemp.createTempSync('zanshin_stacks');
        file = File('${dir.path}/settings.json')
          ..writeAsStringSync(
            jsonEncode(
              const AppSettings(
                projects: ProjectsSettings(
                  projects: <ProjectEntry>[ProjectEntry(path: '/r/a', name: 'a', stateId: 'a1')],
                ),
              ).toJson(),
            ),
          );
        stateFile = File('${dir.path}/projects/a1.json')
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode(
              const ProjectState(expandedStacks: <String>['tqwmlnxz'], collapsedStacks: <String>['gone0000']).toJson(),
            ),
          );
        store = await SettingsStore.load(file);
      });

      tearDown(() => dir.deleteSync(recursive: true));

      ProjectState stored() => ProjectState.fromJson(jsonDecode(stateFile.readAsStringSync()) as Map<String, Object?>);

      testWidgets("a model for A sends A's toggles first; one for B none; a toggle writes A's state file only", (
        tester,
      ) async {
        addTearDown(() => settleSettingsWrites(tester, store));
        final String settingsBefore = file.readAsStringSync();
        await create(tester, store: ProjectStackStore(store, '/r/a'));
        final GraphRequest first = source.requests.first;
        expect(first.expandedKeys, <String>{'tqwmlnxz'});
        expect(first.collapsedKeys, <String>{'gone0000'});
        final String oldest = model.layout!.keyOf(model.layout!.runMembersOf(1).first);
        model.expandStack(oldest);
        await tester.pump();
        await settleSettingsWrites(tester, store);
        expect(stored().expandedStacks, <String>['tqwmlnxz', oldest], reason: 'oldest first, not sorted');
        expect(file.readAsStringSync(), settingsBefore, reason: 'a toggle never writes settings.json');

        final other = ScriptedGraphSource(respond: _respond);
        final b = GraphViewModel()..init(other, stacks: true, stackStore: ProjectStackStore(store, '/r/b'));
        await tester.pump();
        final GraphRequest otherFirst = other.requests.first;
        expect(otherFirst.expandedKeys, isEmpty);
        expect(otherFirst.collapsedKeys, isEmpty);
        b.dispose();
        model.dispose();
      });

      testWidgets('Story 10.37: a repeated toggle moves to the newest place', (tester) async {
        addTearDown(() => settleSettingsWrites(tester, store));
        await create(tester, store: ProjectStackStore(store, '/r/a'));
        final String oldest = model.layout!.keyOf(model.layout!.runMembersOf(1).first);
        final ProjectStateStore state = store.projectStates.of('/r/a')!;
        unawaited(state.update((s) => s.copyWith(expandedStacks: <String>[oldest, 'tqwmlnxz'])));
        await tester.pump();
        model.expandStack(oldest);
        await tester.pump();
        expect(state.value.expandedStacks, <String>['tqwmlnxz', oldest]);
        model.dispose();
      });

      testWidgets('Story 10.37: another writer of the toggles reaches the graph at once (a reset)', (tester) async {
        addTearDown(() => settleSettingsWrites(tester, store));
        await create(tester, store: ProjectStackStore(store, '/r/a'));
        final int requests = source.requests.length;
        final ProjectStateStore? state = store.projectStates.of('/r/a');
        unawaited(state!.update((_) => const ProjectState()));
        await tester.pump();
        final int afterReset = source.requests.length;
        expect(afterReset, requests + 1);
        final GraphRequest reset = source.requests.last;
        expect(reset.expandedKeys, isEmpty);
        expect(reset.collapsedKeys, isEmpty);
        final GraphLayout defaults = stackRecording('design-default free default');
        for (var run = 0; run < model.layout!.runCount; run++) {
          expect(model.layout!.stackNodeOf(run) == null, defaults.stackNodeOf(run) == null);
        }
        model.dispose();
        final int after = source.requests.length;
        unawaited(store.projectStates.of('/r/a')!.update((s) => s.copyWith(expandedStacks: <String>['x'])));
        await tester.pump();
        expect(source.requests.length, after, reason: 'a disposed model stopped listening');
      });

      test('Story 10.37: each list keeps the newest 500', () {
        addTearDown(() => store.settled);
        final stacks = ProjectStackStore(store, '/r/a')
          ..save(
            GraphStackToggles(
              expanded: <String>{for (var i = 0; i < 503; i++) 'e$i'},
              collapsed: <String>{for (var i = 0; i < 501; i++) 'c$i'},
            ),
          );
        final GraphStackToggles kept = stacks.load();
        final Matcher newest500 = hasLength(500);
        expect(kept.expanded, newest500);
        expect(kept.expanded.first, 'e3');
        expect(kept.expanded.last, 'e502');
        expect(kept.collapsed, newest500);
        expect(kept.collapsed.first, 'c1');
      });

      test('a path outside the registry keeps its toggles in memory', () {
        final memory = ProjectStackStore(store, '/r/none');
        const toggles = GraphStackToggles(expanded: <String>{'x'});
        final AppSettings before = store.value;
        memory.save(toggles);
        expect(memory.load(), toggles);
        expect(store.value, before);
        expect(ProjectStackStore(store, '/r/none').load(), const GraphStackToggles());
      });

      test('a failed write keeps the toggles in memory and throws nothing', () async {
        final blocker = File('${dir.path}/blocker')..writeAsStringSync('');
        // The settings file's folder is a regular file: every write fails.
        final SettingsStore blocked = await SettingsStore.load(File('${blocker.path}/settings.json'));
        addTearDown(() => blocked.settled);
        await blocked
            .update(
              (s) => s.copyWith(
                projects: const ProjectsSettings(
                  projects: <ProjectEntry>[ProjectEntry(path: '/r/a', name: 'a')],
                ),
              ),
            )
            .onError<FileSystemException>((_, _) {});
        final stacks = ProjectStackStore(blocked, '/r/a');
        const toggles = GraphStackToggles(expanded: <String>{'x'}, collapsed: <String>{'y'});
        stacks.save(toggles);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(stacks.load(), toggles);
      });

      testWidgets('a stored key that is no oldest member changes nothing: the run shows its default', (tester) async {
        await create(tester, store: ProjectStackStore(store, '/r/a'));
        final GraphLayout layout = model.layout!;
        final GraphLayout defaults = stackRecording('design-default free default');
        for (var run = 0; run < layout.runCount; run++) {
          final named = layout.keyOf(layout.runMembersOf(run).first) == 'tqwmlnxz';
          expect(layout.stackNodeOf(run) == null, named || defaults.stackNodeOf(run) == null);
        }
        model.dispose();
      });
    });

    test('the fakes pick the recording whose run states the engine would compute (item 8)', () {
      GraphRequest request({
        bool stacks = true,
        Set<String> expanded = const <String>{},
        Set<String> collapsed = const <String>{},
        Set<String> keepOpen = const <String>{},
      }) => GraphRequest(
        revset: 'L',
        prioritize: 'P',
        shortPrefixes: 'S',
        anchors: const <String>[],
        utcOffsetMin: 0,
        stacks: stacks,
        expandedKeys: expanded,
        collapsedKeys: collapsed,
        keepOpenKeys: keepOpen,
      );
      final GraphLayout defaults = stackRecording('design-default free default', inlineContent: false);
      final oldest = <String>[
        for (var r = 0; r < defaults.runCount; r++) defaults.keyOf(defaults.runMembersOf(r).first),
      ];
      final GraphRequest defaultRequest = request();
      expect(stackRecordingFor('design-default', defaultRequest), 'design-default free default');
      expect(stackRecordingFor('design-default', request(stacks: false)), isNull);
      expect(stackRecordingFor('medium-narrow', defaultRequest), isNull);
      expect(
        stackRecordingFor('design-default', request(expanded: <String>{oldest[1]})),
        'design-default free flip ${oldest[1]}',
      );
      expect(
        stackRecordingFor('design-default', request(keepOpen: <String>{defaults.keyOf(defaults.runMembersOf(2).last)})),
        'design-default free flip ${oldest[2]}',
      );
      expect(
        stackRecordingFor(
          'design-default',
          request(expanded: <String>{oldest.first}, collapsed: <String>{oldest.first}),
        ),
        'design-default free flip ${oldest.first}',
        reason: 'expanded wins over collapsed',
      );
      expect(stackRecordingFor('design-default', request(expanded: oldest.toSet())), 'design-default free expanded');
    });

    test('content: a stack node loads its members', () async {
      final RecordedGraphLayout layout = stackRecording('design-default free default', inlineContent: false);
      final asked = <String>[];
      final content = GraphContent((_, ids) async {
        asked.addAll(ids);
        return <String, GraphCommitContent>{};
      });
      addTearDown(content.dispose);
      final int stack = layout.stackNodeOf(0)!;
      content.load(layout, <int>[stack]);
      await Future<void>.delayed(Duration.zero);
      expect(asked, <String>[for (final int m in layout.runMembersOf(0)) layout.commitIdOf(m)]);
    });
  });

  group('the view (items 2–4)', () {
    late ScriptedGraphSource source;
    late GraphViewModel model;

    Future<void> pumpView(
      WidgetTester tester, {
      GraphMode mode = GraphMode.free,
      ZsAppearance appearance = const ZsAppearance(),
      Size window = const Size(1600, 1200),
    }) async {
      source = ScriptedGraphSource(respond: _respond);
      model = GraphViewModel()
        ..init(source, clock: () => DateTime.fromMillisecondsSinceEpoch(_now), mode: mode, stacks: true);
      useShellWindow(tester, window);
      await tester.pumpWidget(shellHost(GraphView(model: model), appearance: appearance));
      await tester.pump();
      await tester.pump();
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    }

    ScrollPosition verticalOf(WidgetTester tester) =>
        tester.allRenderObjects.whereType<RenderGraphViewport>().single.verticalOffset as ScrollPosition;

    /// A stack card fully inside the window, preferring one near the centre.
    RenderGraphStackCard visibleStack(WidgetTester tester, Size window) {
      final Rect inside = (Offset.zero & window).deflate(80);
      final shown = <RenderGraphStackCard>[
        for (final RenderGraphStackCard r in tester.allRenderObjects.whereType<RenderGraphStackCard>())
          if (_globalCard(r, r.cardRect) case final Rect card
              when inside.contains(card.topLeft) && inside.contains(card.bottomRight))
            r,
      ];
      expect(shown, isNotEmpty);
      final Offset centre = window.center(Offset.zero);
      shown.sort(
        (a, b) => (_globalCard(a, a.cardRect).center - centre).distance.compareTo(
          (_globalCard(b, b.cardRect).center - centre).distance,
        ),
      );
      return shown.first;
    }

    for (final GraphMode mode in GraphMode.values) {
      testWidgets('${mode.name}: a click expands with one request; the anchor member takes the stack card\'s rect; '
          'no visible node changes column', (tester) async {
        // A window lower than the plane, scrolled to the top: the anchor's correction has room.
        const window = Size(1600, 600);
        await pumpView(tester, mode: mode, window: window);
        verticalOf(tester).jumpTo(0);
        await tester.pump();
        final GraphLayout before = model.layout!;
        final RenderGraphStackCard stack = visibleStack(tester, window);
        final Rect was = _globalCard(stack, stack.cardRect);
        final int run = before.runOf(before.indexOfKey(stack.data.key)!)!;
        final String anchor = graphStackAnchorKey(before, run);
        final int requests = source.requests.length;
        await tester.tapAt(was.center);
        await tester.pump();
        await tester.pump();
        expect(source.requests.length, requests + 1);
        final GraphLayout after = model.layout!;
        expect(after.stackNodeOf(run), isNull);
        expect(_cardRect(tester, anchor), was);
        for (var i = 0; i < before.nodeCount; i++) {
          if (before.isFolded(i) || before.isStackNode(i)) {
            continue;
          }
          expect(after.colOf(after.indexOfKey(before.keyOf(i))!), before.colOf(i), reason: before.keyOf(i));
        }
        await tester.pumpAndSettle();
        await finish(tester);
      });
    }

    void focusGraph(WidgetTester tester) => tester
        .widget<Focus>(find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'graph'))
        .focusNode!
        .requestFocus();

    for (final pressed in <LogicalKeyboardKey>[LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      testWidgets('${pressed.keyLabel} on a focused stack card expands it', (tester) async {
        await pumpView(tester);
        final GraphLayout layout = model.layout!;
        final String key = layout.keyOf(layout.stackNodeOf(0)!);
        focusGraph(tester);
        await tester.pump();
        tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards.focused.value = key;
        final int requests = source.requests.length;
        await tester.sendKeyEvent(pressed);
        await tester.pump();
        expect(source.requests.length, requests + 1);
        expect(source.requests.last.expandedKeys, contains(layout.keyOf(layout.runMembersOf(0).first)));
        expect(model.selected, isNull, reason: 'a stack is never selected');
        await tester.pumpAndSettle();
        await finish(tester);
      });
    }

    testWidgets('→ on a focused stack card expands it; ← on it does nothing', (tester) async {
      await pumpView(tester);
      final GraphLayout layout = model.layout!;
      final String key = layout.keyOf(layout.stackNodeOf(0)!);
      focusGraph(tester);
      await tester.pump();
      tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards.focused.value = key;
      final int requests = source.requests.length;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      final int afterLeft = source.requests.length;
      expect(afterLeft, requests);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(source.requests.length, requests + 1);
      expect(source.requests.last.expandedKeys, contains(layout.keyOf(layout.runMembersOf(0).first)));
      expect(model.selected, isNull);
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('the context-menu key and ⇧F10 on a focused stack card open no menu', (tester) async {
      await pumpView(tester);
      final GraphLayout layout = model.layout!;
      final String key = layout.keyOf(layout.stackNodeOf(0)!);
      focusGraph(tester);
      await tester.pump();
      final GraphCardController cards = tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards..focused.value = key;
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(cards.menuOpen.value, isNull);
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('← on a focused member of an expanded run collapses it and focuses the stack card; → does nothing', (
      tester,
    ) async {
      await pumpView(tester);
      final List<int> folded = model.layout!.runMembersOf(0);
      final String oldest = model.layout!.keyOf(folded.first);
      model.expandStack(oldest);
      await tester.pump();
      await tester.pump();
      focusGraph(tester);
      await tester.pump();
      final GraphCardController cards = tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;
      final String member = model.layout!.keyOf(model.layout!.runMembersOf(0).last);
      cards.focused.value = member;
      final int requests = source.requests.length;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      final int afterRight = source.requests.length;
      expect(afterRight, requests);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.pump();
      expect(source.requests.length, requests + 1);
      expect(source.requests.last.collapsedKeys, contains(oldest));
      expect(model.layout!.stackNodeOf(0), isNotNull);
      expect(cards.focused.value, graphStackKey(oldest));
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets(
      'after a mouse press on a selected member of an expanded run, ← collapses it (macOS)',
      (tester) async {
        await pumpView(tester);
        final List<int> folded = model.layout!.runMembersOf(0);
        final String oldest = model.layout!.keyOf(folded.first);
        model.expandStack(oldest);
        await tester.pump();
        await tester.pump();
        final String member = model.layout!.keyOf(model.layout!.runMembersOf(0).last);
        model.select(member);
        await tester.pumpAndSettle();
        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(_cardOf(member)),
          kind: PointerDeviceKind.mouse,
        );
        await mouse.up();
        await tester.pumpAndSettle();
        final GraphCardController cards = tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;
        expect(cards.focused.value, isNull, reason: 'a press hides the focus card');
        final int requests = source.requests.length;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        await tester.pump();
        expect(source.requests.length, requests + 1);
        expect(source.requests.last.collapsedKeys, contains(oldest));
        await tester.pumpAndSettle();
        await finish(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('← and → on a card outside any run do nothing', (tester) async {
      await pumpView(tester);
      final GraphLayout layout = model.layout!;
      final int plain = List<int>.generate(layout.nodeCount, (i) => i).firstWhere((i) => layout.runOf(i) == null);
      focusGraph(tester);
      await tester.pump();
      tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards.focused.value = layout.keyOf(plain);
      final int requests = source.requests.length;
      for (final pressed in <LogicalKeyboardKey>[
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
      ]) {
        await tester.sendKeyEvent(pressed);
        await tester.pump();
      }
      expect(source.requests.length, requests);
      expect(model.selected, isNull);
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('a collapse moves the keyboard focus from a folded member to its stack card', (tester) async {
      await pumpView(tester);
      final List<int> folded = model.layout!.runMembersOf(0);
      final String oldest = model.layout!.keyOf(folded.first);
      model.expandStack(oldest);
      await tester.pump();
      await tester.pump();
      focusGraph(tester);
      await tester.pump();
      final GraphCardController cards = tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;
      final String member = model.layout!.keyOf(model.layout!.runMembersOf(0).last);
      cards.focused.value = member;
      model.collapseStack(member);
      await tester.pump();
      await tester.pump();
      expect(cards.focused.value, graphStackKey(oldest));
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets("VoiceOver collapses an expanded run from a member's action", (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpView(tester);
      final RenderGraphStackCard stack = visibleStack(tester, const Size(1600, 1200));
      final GraphLayout grouped = model.layout!;
      final int run = grouped.runOf(grouped.indexOfKey(stack.data.key)!)!;
      final List<int> members = grouped.runMembersOf(run);
      final String oldest = grouped.keyOf(members.first);
      model.expandStack(oldest);
      await tester.pump();
      await tester.pump();
      final String anchor = graphStackAnchorKey(model.layout!, run);
      final SemanticsNode node = tester.getSemantics(_cardOf(anchor));
      final String label = platformStrings().stackCollapseTooltip(members.length);
      final int action = node.getSemanticsData().customSemanticsActionIds!.firstWhere(
        (id) => CustomSemanticsAction.getAction(id)!.label == label,
      );
      final int requests = source.requests.length;
      node.owner!.performAction(node.id, SemanticsAction.customAction, action);
      await tester.pump();
      await tester.pump();
      expect(source.requests.length, requests + 1);
      expect(source.requests.last.collapsedKeys, contains(oldest));
      expect(model.layout!.stackNodeOf(run), isNotNull);
      await tester.pumpAndSettle();
      await finish(tester);
      semantics.dispose();
    });

    testWidgets('the entering members fade in over 260 ms with a 6 px rise and .98 scale', (tester) async {
      await pumpView(tester);
      model.expandStack(visibleStack(tester, const Size(1600, 1200)).data.key);
      await tester.pump();
      await tester.pump();
      final String entering = model.entering!.firstWhere((key) => _cardOf(key).evaluate().isNotEmpty);
      Transform transform() =>
          tester.widget<Transform>(find.ancestor(of: _cardOf(entering), matching: find.byType(Transform)).first);
      Opacity opacity() =>
          tester.widget<Opacity>(find.ancestor(of: _cardOf(entering), matching: find.byType(Opacity)).first);
      final Opacity atStart = opacity();
      expect(atStart.opacity, lessThan(.05));
      final Transform startTransform = transform();
      expect(startTransform.transform.getTranslation().y, closeTo(6, .3));
      final Matcher scaledDown = closeTo(.98, .002);
      expect(startTransform.transform.entry(0, 0), scaledDown);
      expect(startTransform.transform.entry(1, 1), scaledDown);
      await tester.pump(const Duration(milliseconds: 130));
      final Opacity midway = opacity();
      expect(midway.opacity, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 131));
      expect(opacity().opacity, 1);
      expect(transform().transform.getTranslation().y, 0);
      await finish(tester);
    });

    testWidgets('under reduce motion the entering members fade with no rise and no scale', (tester) async {
      await pumpView(tester, appearance: const ZsAppearance(reduceMotion: true));
      model.expandStack(visibleStack(tester, const Size(1600, 1200)).data.key);
      await tester.pump();
      await tester.pump();
      final String entering = model.entering!.firstWhere((key) => _cardOf(key).evaluate().isNotEmpty);
      final Finder enteringCard = _cardOf(entering);
      final Transform transform = tester.widget<Transform>(
        find.ancestor(of: enteringCard, matching: find.byType(Transform)).first,
      );
      expect(transform.transform.getTranslation().y, 0);
      expect(transform.transform.entry(0, 0), 1);
      expect(
        tester.widget<Opacity>(find.ancestor(of: enteringCard, matching: find.byType(Opacity)).first).opacity,
        lessThan(.05),
      );
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('a member hovered lights the bracket button; a press there starts no pan; a click collapses with '
        'one request and the stack card takes the anchor\'s rect', (tester) async {
      await pumpView(tester);
      final GraphLayout grouped = model.layout!;
      final RenderGraphStackCard stack = visibleStack(tester, const Size(1600, 1200));
      final int run = grouped.runOf(grouped.indexOfKey(stack.data.key)!)!;
      final String oldest = grouped.keyOf(grouped.runMembersOf(run).first);
      await tester.tapAt(_globalCard(stack, stack.cardRect).center);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      final GraphLayout expanded = model.layout!;
      final String anchor = graphStackAnchorKey(expanded, run);
      final Rect anchorRect = _cardRect(tester, anchor);
      final Finder button = find.byKey(ValueKey<String>('graph-stack-collapse-$oldest'));
      expect(button, findsNothing);

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: anchorRect.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(button, findsOneWidget);
      // To the button: the card's hover intent passes, the bracket's strip keeps it hot.
      final Offset buttonOnHover = tester.getCenter(button);
      await mouse.moveTo(buttonOnHover);
      await tester.pump(graphHoverIntent * 2);
      expect(button, findsOneWidget);
      // The button's own hover look while the pointer is on it, the plain one after it left.
      final GraphTheme theme = GraphTheme.of(tester.element(button));
      BoxDecoration face() =>
          tester.widget<DecoratedBox>(find.descendant(of: button, matching: find.byType(DecoratedBox)).first).decoration
              as BoxDecoration;
      final BoxDecoration onButton = face();
      expect((onButton.color, onButton.border), (theme.cardFillHover, Border.all(color: theme.cardBorderHover)));
      await mouse.moveTo(anchorRect.center);
      await tester.pump();
      final BoxDecoration offButton = face();
      expect((offButton.color, offButton.border), (theme.cardFill, Border.all(color: theme.cardBorder)));
      await mouse.moveTo(buttonOnHover);
      await tester.pump(graphHoverIntent * 2);

      final ScrollPosition vertical = verticalOf(tester);
      final double offset = vertical.pixels;
      final Offset buttonOnPress = tester.getCenter(button);
      final TestGesture drag = await tester.startGesture(buttonOnPress, kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(0, -80));
      await tester.pump();
      await drag.up();
      await tester.pump();
      expect(vertical.pixels, offset, reason: 'a press on the button never pans');

      final int requests = source.requests.length;
      model.select(anchor);
      await tester.tapAt(tester.getCenter(button));
      await tester.pump();
      await tester.pump();
      expect(source.requests.length, requests + 1);
      expect(source.requests.last.collapsedKeys, contains(oldest));
      expect(model.selected, isNull);
      final GraphLayout collapsed = model.layout!;
      final RenderGraphStackCard back = _stackRender(tester, graphStackKey(oldest))!;
      expect(collapsed.stackNodeOf(run), isNotNull);
      expect(_globalCard(back, back.cardRect), anchorRect);
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('a view that opens on an expanded run builds its bracket layer before the first layout', (
      tester,
    ) async {
      source = ScriptedGraphSource(respond: _respond);
      model = GraphViewModel()..init(source, clock: () => DateTime.fromMillisecondsSinceEpoch(_now), stacks: true);
      await tester.pump();
      model.expandStack(model.layout!.keyOf(model.layout!.runMembersOf(0).first));
      await tester.pump();
      await tester.pump();
      expect(model.layout!.stackNodeOf(0), isNull, reason: 'precondition: the run is expanded');
      useShellWindow(tester, const Size(1600, 1200));
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      expect(tester.takeException(), isNull);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('a run taller than the view shows its collapse button on the visible part of the bracket', (
      tester,
    ) async {
      await pumpView(tester, window: _window);
      final GraphLayout grouped = model.layout!;
      var run = 0;
      for (var r = 1; r < grouped.runCount; r++) {
        if (grouped.runMembersOf(r).length > grouped.runMembersOf(run).length) {
          run = r;
        }
      }
      final String oldest = grouped.keyOf(grouped.runMembersOf(run).first);
      model.expandStack(oldest);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      final GraphLayout expanded = model.layout!;
      final members = <String>[for (final int m in expanded.runMembersOf(run)) expanded.keyOf(m)];
      final String top = members.reduce((a, b) => _cardRect(tester, a).top <= _cardRect(tester, b).top ? a : b);
      final String bottom = members.reduce(
        (a, b) => _cardRect(tester, a).bottom >= _cardRect(tester, b).bottom ? a : b,
      );
      final double span = _cardRect(tester, bottom).bottom - _cardRect(tester, top).top;
      // A view cut just below the run's top member: the bracket's centre lies outside it.
      final double height = _cardRect(tester, top).bottom + 4;
      useShellWindow(tester, Size(_window.width, height));
      await tester.pump();
      await tester.pump();
      final Rect first = _cardRect(tester, top);
      expect(first.top + span / 2, greaterThan(height), reason: 'precondition');
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: first.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      final Finder button = find.byKey(ValueKey<String>('graph-stack-collapse-$oldest'));
      expect(button, findsOneWidget);
      expect(tester.getCenter(button).dy, inInclusiveRange(first.top, height));
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('after a far go-to the bracket strip sits by its run: a pointer there lights the collapse button', (
      tester,
    ) async {
      const window = Size(1600, 300);
      await pumpView(tester, window: window);
      final GraphLayout grouped = model.layout!;
      final String oldest = grouped.keyOf(grouped.runMembersOf(0).first);
      model.expandStack(oldest);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      final GraphLayout expanded = model.layout!;
      final String newest = expanded.keyOf(expanded.runMembersOf(0).last);
      // Away from the run by more than three views, then a go-to back to it: the canvas jumps without animating.
      final ScrollPosition vertical = verticalOf(tester);
      final double at = vertical.pixels;
      vertical.jumpTo(at > vertical.maxScrollExtent / 2 ? 0 : vertical.maxScrollExtent);
      await tester.pumpAndSettle();
      final double away = vertical.pixels;
      model.goTo(newest);
      await tester.pump();
      await tester.pump();
      expect((vertical.pixels - away).abs(), greaterThan(3 * vertical.viewportDimension), reason: 'a far jump');
      final Rect card = _cardRect(tester, newest);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset(card.left - 14, card.center.dy));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(find.byKey(ValueKey<String>('graph-stack-collapse-$oldest')), findsOneWidget);
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('after a far sideways go-to the bracket strip sits by its run', (tester) async {
      const window = Size(300, 300);
      await pumpView(tester, window: window);
      final GraphLayout grouped = model.layout!;
      final String oldest = grouped.keyOf(grouped.runMembersOf(0).first);
      model.expandStack(oldest);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      final GraphLayout expanded = model.layout!;
      final String newest = expanded.keyOf(expanded.runMembersOf(0).last);
      model.goTo(newest);
      await tester.pumpAndSettle();
      // Away from the run by more than three views sideways only, then a go-to back to it: only the horizontal offset
      // is corrected.
      final ScrollPosition vertical = verticalOf(tester);
      final horizontal =
          tester.allRenderObjects.whereType<RenderGraphViewport>().single.horizontalOffset as ScrollPosition;
      final double y = vertical.pixels;
      horizontal.jumpTo(horizontal.pixels > horizontal.maxScrollExtent / 2 ? 0 : horizontal.maxScrollExtent);
      await tester.pumpAndSettle();
      final double side = horizontal.pixels;
      model.goTo(newest);
      await tester.pump();
      await tester.pump();
      expect(vertical.pixels, y, reason: 'only the horizontal offset moves');
      expect((horizontal.pixels - side).abs(), greaterThan(3 * horizontal.viewportDimension), reason: 'a far jump');
      final Rect card = _cardRect(tester, newest);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset(card.left - 14, card.center.dy));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(find.byKey(ValueKey<String>('graph-stack-collapse-$oldest')), findsOneWidget);
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('a rest on a stack opens its list after 380 ms below it; a row rest of 180 ms its callout; card → '
        'list → callout keeps them; leaving closes them; the peek never opens on a stack', (tester) async {
      await pumpView(tester);
      final RenderGraphStackCard stack = visibleStack(tester, const Size(1600, 1200));
      final Rect card = _globalCard(stack, stack.cardRect);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: card.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 370));
      final Finder popover = find.byType(GraphStackPopover);
      expect(popover, findsNothing);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 200));
      expect(popover, findsOneWidget);
      final Finder peek = find.byType(GraphPeek);
      expect(peek, findsNothing, reason: 'no peek on a stack');
      final Rect list = tester.getRect(
        find.descendant(of: popover, matching: find.byType(ZsMenuMaterial)).first,
      );
      expect(list.top, card.bottom + 12);
      expect(list.left, card.left);
      expect(list.width, card.width.clamp(280, 380));

      final List<int> members = model.layout!.runMembersOf(
        model.layout!.runOf(model.layout!.indexOfKey(stack.data.key)!)!,
      );
      final String newest = model.layout!.keyOf(members.last);
      final Finder row = find.byKey(ValueKey<String>('graph-stack-row-$newest'));
      await mouse.moveTo(tester.getCenter(row));
      await tester.pump(const Duration(milliseconds: 170));
      expect(peek, findsNothing);
      await tester.pump(const Duration(milliseconds: 20));
      final Finder callout = find.byKey(ValueKey<String>('graph-stack-callout-$newest'));
      expect(callout, findsOneWidget);
      await mouse.moveTo(tester.getCenter(callout));
      await tester.pump(const Duration(milliseconds: 600));
      expect(popover, findsOneWidget);
      expect(callout, findsOneWidget);

      await mouse.moveTo(const Offset(5, 1195));
      await tester.pump(graphHoverIntent);
      await tester.pumpAndSettle();
      expect(popover, findsNothing);
      expect(peek, findsNothing);
      await finish(tester);
    });

    /// The [GraphView] on a stack of four with commit prefixes, and the mouse that opened the peek of its newest
    /// member.
    Future<TestGesture> pumpCallout(WidgetTester tester) async {
      // head, m0–m3, base and the stack.
      final RecordedGraphLayout layout = hugeStackLayout(
        4,
        commitIds: <String>[for (var i = 0; i < 7; i++) '0$i' * 20],
        commitPrefixLengths: Int32List.fromList(List<int>.filled(7, 3)),
      );
      source = ScriptedGraphSource(respond: (_) => layout);
      model = GraphViewModel()
        ..init(source, clock: () => DateTime.fromMillisecondsSinceEpoch(_now), mode: GraphMode.compact, stacks: true);
      useShellWindow(tester, const Size(1200, 900));
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pump();
      await tester.pump();
      tester
          .widget<Focus>(find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'graph'))
          .focusNode!
          .requestFocus();
      final RenderGraphStackCard stack = _stackRender(tester, graphStackKey('m0'))!;
      final TestGesture mouse = await restingMouse(tester, _globalCard(stack, stack.cardRect).center);
      await tester.pump(const Duration(milliseconds: 390));
      await tester.pump(const Duration(milliseconds: 200));
      await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('graph-stack-row-m3'))));
      await tester.pump(graphStackRowRest + const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(GraphPeek), findsOneWidget);
      return mouse;
    }

    testWidgets("in a member's peek a click on an id copies it whole; the ids are no Tab stops and not read out", (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final TestGesture mouse = await pumpCallout(tester);
      expect(paintedMarks(tester, of: peekIds['git']).first, '*040*40404');
      expect(find.bySemanticsIdentifier(RegExp('^peek-')), findsNothing);
      expect(await tabWalk(tester, 6), everyElement(isNot(startsWith('peek-'))));
      await checkPeekIds(tester, mouse, change: 'm3', commit: '04' * 20);
      semantics.dispose();
      await finish(tester);
    });

    testWidgets("a refused copy in a member's peek: the popover with the whole id outlives the peek until Esc", (
      tester,
    ) async {
      final TestGesture mouse = await pumpCallout(tester);
      await checkRefusedPeekCopy(tester, mouse, commit: '04' * 20);
      await finish(tester);
    });
  });

  group('the list (item 2)', () {
    Future<GraphCardController> pumpList(
      WidgetTester tester,
      GraphLayout layout,
      Rect card,
      Rect area, {
      ZsAppearance appearance = const ZsAppearance(),
    }) async {
      final cards = GraphCardController(now: 1790000000000 + 600 * 60000);
      addTearDown(cards.dispose);
      useShellWindow(tester, const Size(1200, 900));
      await tester.pumpWidget(
        shellHost(
          GraphStackPopover(
            layout: layout,
            node: layout.stackNodeOf(0)!,
            card: card,
            area: area,
            controller: cards,
            closing: false,
          ),
          appearance: appearance,
        ),
      );
      await tester.pumpAndSettle();
      return cards;
    }

    Rect listRect(WidgetTester tester) => tester.getRect(find.byType(ZsMenuMaterial).first);

    testWidgets('a 500-member stack: the height is capped at 8 rows, it scrolls, only visible rows are built', (
      tester,
    ) async {
      final RecordedGraphLayout layout = hugeStackLayout(500);
      await pumpList(tester, layout, const Rect.fromLTWH(100, 100, 240, 62), const Rect.fromLTWH(0, 0, 1200, 900));
      final Finder rows = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('graph-stack-row-'),
      );
      final Iterable<Element> builtAtTop = rows.evaluate();
      final Matcher fewRows = lessThan(20);
      expect(builtAtTop.length, fewRows);
      final Finder listView = find.byType(ListView);
      final double height = tester.getSize(listView).height;
      expect(height, graphStackMaxRows * graphStackRowHeight);
      final Finder newestRow = find.byKey(const ValueKey<String>('graph-stack-row-m499'));
      expect(newestRow, findsOneWidget, reason: 'newest first');
      await tester.drag(listView, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(newestRow, findsNothing);
      expect(rows.evaluate().length, fewRows);
      expect(find.text(platformStrings().stackExpandHint(500)), findsOneWidget);
    });

    testWidgets('at comfy density the rows are 34 high and a row\'s callout starts at that row (Story 11.20)', (
      tester,
    ) async {
      final RecordedGraphLayout layout = hugeStackLayout(20);
      await pumpList(
        tester,
        layout,
        const Rect.fromLTWH(100, 100, 240, 62),
        const Rect.fromLTWH(0, 0, 1200, 900),
        appearance: const ZsAppearance(density: ZsDensity.comfy),
      );
      expect(tester.getSize(find.byType(ListView)).height, graphStackMaxRows * 34);
      final Finder row = find.byKey(const ValueKey<String>('graph-stack-row-m15'));
      expect(tester.getSize(row).height, 34);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(row));
      addTearDown(mouse.removePointer);
      await tester.pump();
      await tester.pump(graphStackRowRest + const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      final Finder callout = find.byKey(const ValueKey<String>('graph-stack-callout-m15'));
      expect(callout, findsOneWidget);
      expect(tester.getTopLeft(callout).dy, moreOrLessEquals(tester.getTopLeft(row).dy, epsilon: .5));
    });

    testWidgets('above the card when it does not fit below the area; x and width clamped', (tester) async {
      final RecordedGraphLayout layout = hugeStackLayout(3);
      const area = Rect.fromLTWH(76, 60, 1000, 800);
      await pumpList(tester, layout, const Rect.fromLTWH(900, 760, 400, 62), area);
      final Rect list = listRect(tester);
      expect(list.bottom, 760 - 12);
      expect(list.width, 380);
      expect(list.right, area.right);
      await pumpList(tester, layout, const Rect.fromLTWH(30, 100, 160, 40), area);
      expect(listRect(tester).top, 140 + 12);
      expect(listRect(tester).left, area.left);
      expect(listRect(tester).width, 280);
    });
  });
}

/// A large window, so every card of the design sample is mounted.
const _window = Size(4000, 2800);

/// The fakes' answer: the stack recording matching the request, else the ungrouped one, with fake content inline.
GraphLayout _respond(GraphRequest request) {
  final String? name = stackRecordingFor('design-default', request);
  if (name != null) {
    return stackRecording(name);
  }
  final (String input, String output) = graphRecordings['design-default ${request.mode.name}']!;
  return RecordedGraphLayout.fromSpec(input, output, content: fakeContent);
}

/// The rrects [render] paints with their colours as ARGB (a [Paint] stores its colour in 32 bits), in order; each run
/// of lines (a hatch) once, as `(#hatch, colour)`.
List<(Object, int)> _stackPaint(RenderGraphStackCard render) {
  final calls = <(Object, int)>[];
  expect(
    render,
    paints..everything((method, arguments) {
      if (method == #drawRRect) {
        calls.add((arguments.first as RRect, (arguments[1] as Paint).color.toARGB32()));
      } else if (method == #drawLine) {
        final (Symbol, int) hatch = (#hatch, (arguments[2] as Paint).color.toARGB32());
        if (calls.lastOrNull != hatch) {
          calls.add(hatch);
        }
      }
      return true;
    }),
  );
  return calls;
}

RenderGraphStackCard? _stackRender(WidgetTester tester, String key) =>
    tester.allRenderObjects.whereType<RenderGraphStackCard>().where((r) => r.data.key == key).firstOrNull;

/// [render]'s card rect in global coordinates.
Rect _globalCard(RenderBox render, Rect local) => MatrixUtils.transformRect(render.getTransformTo(null), local);

Finder _cardOf(String key) =>
    find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key, skipOffstage: false);

Rect _cardRect(WidgetTester tester, String key) => tester.getRect(_cardOf(key)).deflate(graphCardOverhang);

/// A stack card's render box over the given facts in the Night theme, outside a viewport.
class _StackLeaf extends LeafRenderObjectWidget {
  const _StackLeaf(this.data, this.controller);

  final GraphStackData data;
  final GraphCardController controller;

  @override
  RenderGraphStackCard createRenderObject(BuildContext context) => RenderGraphStackCard(
    data: data,
    theme: GraphTheme.night,
    badgeFill: ZsColors.night.bgCard2,
    metrics: ZsMetrics.standard,
    inactive: false,
    conflictIcon: null,
    strings: AppLocalizationsEn(),
    controller: controller,
  );

  @override
  void updateRenderObject(BuildContext context, RenderGraphStackCard renderObject) => renderObject.data = data;
}
