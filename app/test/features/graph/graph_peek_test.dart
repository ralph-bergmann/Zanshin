// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_content.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/immutable_reasons.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin_core/zanshin_core.dart' show RevsetCount, RevsetCounts, ZanshinWarning;
import 'package:zanshin_ui/zanshin_ui.dart' show ZanshinIcon, ZsColors, ZsMenuMaterial, ZsType;

import '../../helpers/bold_marks.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/peek_ids.dart';
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

void main() {
  setUpIconRegistry();

  group('GraphPeek (Story 10.12)', () {
    const content = GraphCommitContent(
      subject: 'Fix the cache',
      description: 'Fix the cache\n\nIt evicted too early.\nNow it does not.\n',
      authorName: 'Lena König',
    );
    GraphCardData data({GraphCommitContent? content, bool root = false}) => GraphCardData(
      key: 'kmnvxoqprstu',
      changeId: 'kmnvxoqprstu',
      prefixLength: 2,
      commitId: '0123456789abcdef0123',
      commitPrefixLength: 3,
      isRoot: root,
      content: content,
    );

    Future<void> pumpPeek(WidgetTester tester, GraphCardData d) =>
        tester.pumpWidget(shellHost(Center(child: GraphPeek(data: d, nowMs: 0))));

    testWidgets('the description body below the subject, the commit id in the meta row after the change id', (
      tester,
    ) async {
      await pumpPeek(tester, data(content: content));
      expect(find.text('Fix the cache'), findsOneWidget);
      final Finder description = find.byKey(const ValueKey<String>('peek-description'));
      final Text body = tester.widget<Text>(description);
      expect(body.data, 'It evicted too early.\nNow it does not.');
      expect(
        tester.getTopLeft(description).dy,
        greaterThan(tester.getTopLeft(find.text('Fix the cache')).dy),
      );
      expect(tester.getTopLeft(peekIds['git']!).dx, greaterThan(tester.getTopRight(peekIds['jj']!).dx));
      expect(find.byKey(const ValueKey<String>('peek-skeleton')), findsNothing);
    });

    for (final (int prefix, List<(String, bool)> change, List<(String, bool)>? commit)
        in const <(int, List<(String, bool)>, List<(String, bool)>?)>[
          (3, <(String, bool)>[('kmn', true), ('vxoqp', false)], <(String, bool)>[('012', true), ('34567', false)]),
          (9, <(String, bool)>[('kmnvxoqpr', true)], <(String, bool)>[('012345678', true)]),
          (0, <(String, bool)>[('kmnvxoqp', false)], null),
        ]) {
      testWidgets('a unique prefix of $prefix: both ids bold and in the text colour up to it, the rest faint', (
        tester,
      ) async {
        await pumpPeek(
          tester,
          GraphCardData(
            key: 'kmnvxoqprstu',
            changeId: 'kmnvxoqprstu',
            prefixLength: prefix,
            commitId: '0123456789abcdef0123',
            commitPrefixLength: prefix,
            content: content,
          ),
        );
        final ZsColors colors = ZsColors.of(tester.element(find.byType(GraphPeek)));
        for (final (String tool, List<(String, bool)>? runs) in <(String, List<(String, bool)>?)>[
          ('jj', change),
          ('git', commit),
        ]) {
          expect(
            peekIds[tool],
            runs == null ? findsNothing : findsOneWidget,
            reason: 'a layout without commit prefixes shows no commit id',
          );
          if (runs != null) {
            expect(paintedLooks(tester, peekIds[tool]!), <(String, FontWeight?, Color?, double?)>[
              for (final (String text, bool bold) in runs)
                (
                  text,
                  bold ? FontWeight.w700 : ZsType.id.fontWeight,
                  bold ? colors.text : colors.textFaint,
                  ZsType.fsId,
                ),
              (tool, ZsType.id.fontWeight, colors.textFaint, ZsType.fs2xs),
            ]);
            // On the id's baseline the smaller word's box would end above the id's.
            final Rect id = tester.getRect(
              find.descendant(of: peekIds[tool]!, matching: find.byType(RichText)).first,
            );
            expect(tester.getRect(find.text(tool)).bottom, greaterThan(id.bottom), reason: '$tool is lowered');
          }
        }
      });
    }

    testWidgets("a refused copy's popover stays inside the window near its edges; a click outside closes it", (
      tester,
    ) async {
      refuseClipboard(tester);
      const window = Size(800, 600);
      useShellWindow(tester, window);
      // The last one's footer is past the window's edge, so that there is no room under its ids.
      for (final (Alignment corner, double down) in const <(Alignment, double)>[
        (Alignment.topLeft, 0),
        (Alignment.bottomRight, 0),
        (Alignment.bottomRight, 40),
      ]) {
        await tester.pumpWidget(
          shellHost(
            // Something to click on beside the peek, as the app's window has everywhere.
            ColoredBox(
              color: const Color(0xFF000000),
              child: Align(
                alignment: corner,
                child: Transform.translate(
                  offset: Offset(0, down),
                  child: GraphPeek(data: data(content: content), nowMs: 0),
                ),
              ),
            ),
          ),
        );
        final Rect id = tester.getRect(peekIds['git']!);
        await tester.tap(peekIds['git']!);
        await tester.pump();
        await tester.pump();
        final Rect popover = tester.getRect(
          find.ancestor(of: refusedCommitId(), matching: find.byType(ZsMenuMaterial)),
        );
        expect((Offset.zero & window).deflate(8).expandToInclude(popover), (Offset.zero & window).deflate(8));
        expect(
          down == 0 ? popover.top - id.bottom : id.top - popover.bottom,
          closeTo(8, 1),
          reason: '$corner, $down down',
        );
        await tester.tapAt(const Offset(400, 300));
        await tester.pump();
        expect(refusedCommitId(), findsNothing);
      }
    });

    testWidgets('Story 11.7: an immutable change\'s eyebrow names the first term that holds it', (tester) async {
      final asked = <List<String>>[];
      final reasons = ImmutableReasons(
        readAlias: () async => null,
        counts: (operation, expressions, {required cap}) async {
          asked.add(expressions);
          return RevsetCounts(<RevsetCount>[
            for (final String expression in expressions)
              RevsetCount(n: expression.contains('::(trunk())') ? 1 : 0, capped: false, error: null),
          ], const <ZanshinWarning>[]);
        },
      );
      const d = GraphCardData(
        key: 'kmnvxoqprstu',
        changeId: 'kmnvxoqprstu',
        prefixLength: 2,
        commitId: 'c0ffee',
        commitPrefixLength: 3,
        immutable: true,
        content: content,
      );
      Widget peek(ImmutableReasons? scope) => shellHost(
        ImmutableReasonScope(
          reasons: scope,
          child: const Center(
            child: GraphPeek(data: d, nowMs: 0, operationId: 'op1'),
          ),
        ),
      );

      await tester.pumpWidget(peek(null));
      expect(find.text('IMMUTABLE'), findsOneWidget, reason: 'no scope: the plain eyebrow');

      await tester.pumpWidget(peek(reasons));
      await tester.pump();
      expect(find.text('IMMUTABLE · trunk()'), findsOneWidget);
      expect(asked.single, <String>[
        'c0ffee & ::(trunk())',
        'c0ffee & ::(tags())',
        'c0ffee & ::(untracked_remote_bookmarks())',
        'c0ffee & ::(untracked_remote_tags())',
      ], reason: 'builtin_immutable_heads() expanded as the CLI defines it');

      await tester.pumpWidget(peek(reasons));
      await tester.pump();
      expect(asked, hasLength(1), reason: 'cached per operation and commit');
    });

    testWidgets('Story 10.45: the tags row above the meta line, only with tags', (tester) async {
      await pumpPeek(tester, data(content: content));
      expect(find.byKey(const ValueKey<String>('peek-tags')), findsNothing);
      await pumpPeek(
        tester,
        const GraphCardData(
          key: 'kmnvxoqprstu',
          changeId: 'kmnvxoqprstu',
          prefixLength: 2,
          content: content,
          tags: <GraphRef>[
            GraphRef('v1.5.0'),
            GraphRef('v1', remote: 'origin'),
            GraphRef('fix/#123', remote: 'origin'),
            GraphRef('foo--bar', remote: 'origin'),
          ],
        ),
      );
      final Finder row = find.byKey(const ValueKey<String>('peek-tags'));
      for (final name in <String>['v1.5.0', 'v1@origin', 'fix/#123@origin', 'foo--bar@origin']) {
        expect(
          find.descendant(of: row, matching: find.text(name)),
          findsOneWidget,
          reason: name,
        );
      }
      expect(find.descendant(of: row, matching: find.byType(ZanshinIcon)), findsOneWidget);
      expect(tester.getTopLeft(row).dy, lessThan(tester.getTopLeft(find.text('Lena König')).dy));
    });

    testWidgets('a one-line description shows no body', (tester) async {
      await pumpPeek(
        tester,
        data(
          content: const GraphCommitContent(subject: 'One', description: 'One\n'),
        ),
      );
      expect(find.byKey(const ValueKey<String>('peek-description')), findsNothing);
    });

    testWidgets('while the content loads: a skeleton bar in the subject place', (tester) async {
      await pumpPeek(tester, data());
      expect(find.byKey(const ValueKey<String>('peek-skeleton')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('peek-description')), findsNothing);
    });

    testWidgets('the root keeps root() and never shows the loading look or a commit id', (tester) async {
      await pumpPeek(tester, data(root: true));
      expect(find.text('root()'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('peek-skeleton')), findsNothing);
      expect(peekIds['git'], findsNothing);
    });
  });

  group('GraphPeek parent extras (Story 10.54)', () {
    const content = GraphCommitContent(
      subject: 'Swipe gestures',
      description: 'Swipe gestures\n\nOne.\nTwo.\nThree.\nFour.\n',
    );
    const d = GraphCardData(
      key: 'ptvqkmrsxzwl',
      changeId: 'ptvqkmrsxzwl',
      prefixLength: 2,
      content: content,
    );

    testWidgets('descLines cuts the body; the distance line follows the meta row; an action at the right end replaces '
        'the hint', (tester) async {
      await tester.pumpWidget(
        shellHost(
          const Center(
            child: GraphPeek(
              data: d,
              nowMs: 0,
              descLines: 2,
              distance: '3 days earlier · right below',
              action: Text('action', key: ValueKey<String>('a')),
            ),
          ),
        ),
      );
      final Text body = tester.widget<Text>(find.byKey(const ValueKey<String>('peek-description')));
      expect(body.maxLines, 2);
      expect(body.overflow, TextOverflow.ellipsis);
      final Finder distance = find.byKey(const ValueKey<String>('peek-distance'));
      expect(find.descendant(of: distance, matching: find.text('3 days earlier · right below')), findsOneWidget);
      expect(find.descendant(of: distance, matching: find.byType(ZanshinIcon)), findsOneWidget);
      expect(find.text('Click: details · Double-click: jj edit'), findsNothing, reason: 'the action takes its place');
      final Rect action = tester.getRect(find.byKey(const ValueKey<String>('a')));
      final Rect peek = tester.getRect(find.byType(GraphPeek));
      expect(action.right, closeTo(peek.right - 14, 1));
      expect(action.width, lessThan(peek.width / 2), reason: 'as wide as it needs');
      expect(action.top, greaterThan(tester.getRect(distance).bottom));
    });

    testWidgets('without the extras the peek is the canvas peek: the whole body and the hint', (tester) async {
      await tester.pumpWidget(shellHost(const Center(child: GraphPeek(data: d, nowMs: 0))));
      expect(tester.widget<Text>(find.byKey(const ValueKey<String>('peek-description'))).maxLines, isNull);
      expect(find.byKey(const ValueKey<String>('peek-distance')), findsNothing);
      expect(find.text('Click: details · Double-click: jj edit'), findsOneWidget);
    });
  });

  group('graphParentDistance (Story 10.54)', () {
    final en = AppLocalizationsEn();
    const t = 1790000000000;
    const minute = 60000;
    const int hour = 60 * minute;
    // A chain c0 (newest, top) … c<n−1>: child 0, parent [parent], timestamps per node.
    RecordedGraphLayout chain(int n, List<int?> timestamps, {int utcOffsetMinutes = 0}) => handLayout(
      <(String, int, int)>[for (var i = 0; i < n; i++) ('c$i', n - 1 - i, 0)],
      edges: <(int, int)>[for (var i = 0; i + 1 < n; i++) (i, i + 1)],
      timestamps: timestamps,
      utcOffsetMinutes: utcOffsetMinutes,
    );

    test('the direct neighbour is right below; the time in minutes under an hour', () {
      final RecordedGraphLayout l = chain(2, <int?>[t, t - 25 * minute]);
      expect(graphParentDistance(en, l, 0, 1), '25 minutes earlier · right below');
      expect(graphParentDistance(en, chain(2, <int?>[t, t - 30000]), 0, 1), 'less than a minute earlier · right below');
    });

    test('hours on the same local day, else calendar days; the cards between are counted', () {
      // t is 2026-09-21 14:13:20 UTC.
      final ts = <int?>[t, for (var i = 1; i < 19; i++) t - i * minute, t - 3 * 24 * hour];
      final RecordedGraphLayout far = chain(20, ts);
      expect(graphParentDistance(en, far, 0, 19), '3 days earlier · 18 changes between them in the graph');
      expect(graphParentDistance(en, chain(2, <int?>[t, t - 5 * hour]), 0, 1), '5 hours earlier · right below');
      // Three hours back crosses midnight at +11:00 (01:13 local): one calendar day.
      expect(
        graphParentDistance(en, chain(2, <int?>[t, t - 3 * hour], utcOffsetMinutes: 11 * 60), 0, 1),
        '1 day earlier · right below',
      );
    });

    test('30 minutes across local midnight is a day, as the relative dates count it', () {
      // At +10:00, t is 00:13:20 local; half an hour earlier is the evening before.
      expect(
        graphParentDistance(en, chain(2, <int?>[t, t - 30 * minute], utcOffsetMinutes: 600), 0, 1),
        '1 day earlier · right below',
      );
    });

    test("without layout timestamps the content's timestamps give the time part", () {
      final content = GraphContent((_, _) async => const <String, GraphCommitContent>{});
      addTearDown(content.dispose);
      final RecordedGraphLayout l = handLayout(
        const <(String, int, int)>[('c0', 1, 0), ('c1', 0, 0)],
        edges: const <(int, int)>[(0, 1)],
        timestamps: const <int?>[null, null],
        contents: const <GraphCommitContent?>[
          GraphCommitContent(subject: 'child', timestampMs: t),
          GraphCommitContent(subject: 'parent', timestampMs: t - 2 * hour),
        ],
      );
      expect(graphParentDistance(en, l, 0, 1), 'right below', reason: 'no content given: no time part');
      expect(graphParentDistance(en, l, 0, 1, content: content), '2 hours earlier · right below');
    });

    test('no time part without both timestamps or when the parent is newer', () {
      expect(graphParentDistance(en, chain(3, <int?>[t, null, null]), 0, 2), '1 change between them in the graph');
      expect(graphParentDistance(en, chain(2, <int?>[t, t + minute]), 0, 1), 'right below');
    });

    test('a folded parent counts from its stack card; folded members are no cards', () {
      final RecordedGraphLayout l = hugeStackLayout(5);
      final int head = l.indexOfKey('head')!;
      expect(graphCardsBetween(l, head, l.indexOfKey('m2')!), 0);
      expect(graphCardsBetween(l, head, l.indexOfKey('base')!), 1, reason: 'the stack card, not its five members');
    });
  });

  const area = Rect.fromLTRB(76, 60, 800, 600);
  const peek = Size(340, 160);

  group('graphPeekPosition', () {
    test('8 px right of the card, its top at the card top', () {
      const card = Rect.fromLTWH(100, 100, 240, 62);
      expect(graphPeekPosition(card, peek, area), const Offset(348, 100));
    });

    test('to the left when it would cross the right edge', () {
      const card = Rect.fromLTWH(500, 100, 240, 62);
      expect(graphPeekPosition(card, peek, area), Offset(card.left - 8 - peek.width, 100));
    });

    test('beside the card, its top shifted up to stay above the bottom edge', () {
      const card = Rect.fromLTWH(100, 520, 240, 62);
      expect(graphPeekPosition(card, peek, area), Offset(348, area.bottom - peek.height));
    });

    test('Story 10.51: above the card when neither side fits (the inspector open), its bottom 8 px over the card', () {
      // The area of a canvas narrowed by the inspector: no room right or left of the card.
      const narrow = Rect.fromLTRB(76, 60, 560, 600);
      const card = Rect.fromLTWH(200, 300, 240, 62);
      expect(graphPeekPosition(card, peek, narrow), Offset(card.left, card.top - 8 - peek.height));
    });

    test('Story 10.51: below the card when only below fits', () {
      const narrow = Rect.fromLTRB(76, 60, 560, 600);
      const card = Rect.fromLTWH(200, 100, 240, 62);
      expect(graphPeekPosition(card, peek, narrow), Offset(card.left, card.bottom + 8));
    });

    test('Story 10.51: null when no side fits', () {
      const small = Rect.fromLTRB(76, 60, 560, 340);
      const card = Rect.fromLTWH(200, 140, 240, 62);
      expect(graphPeekPosition(card, peek, small), isNull);
    });

    test('Story 10.51: wherever it lands, the peek never overlaps its card', () {
      const areas = <Rect>[
        Rect.fromLTRB(76, 60, 800, 600),
        Rect.fromLTRB(76, 60, 560, 600),
        Rect.fromLTRB(0, 0, 400, 300),
      ];
      for (final a in areas) {
        for (double left = -100; left <= 800; left += 37) {
          for (double top = -50; top <= 600; top += 41) {
            final card = Rect.fromLTWH(left, top, 240, 62);
            final Offset? p = graphPeekPosition(card, peek, a);
            if (p == null) {
              continue;
            }
            final Rect placed = p & peek;
            expect(placed.overlaps(card), isFalse, reason: 'card $card in $a');
            expect(a.inflate(.001).contains(placed.topLeft) && a.inflate(.001).contains(placed.bottomRight), isTrue);
          }
        }
      }
    });
  });

  group('graphTooltipPosition', () {
    const tip = Size(120, 24);

    test('centred 8 px above the affordance', () {
      // A bookmark circle straddling the card's top edge.
      const target = Rect.fromLTWH(300, 200, 20, 20);
      expect(graphTooltipPosition(target, tip, area), const Offset(250, 200 - 8 - 24));
    });

    test('a target on the bottom edge (the tag circle) gets its tooltip 8 px above it, over the card', () {
      const target = Rect.fromLTWH(460, 262, 20, 20);
      expect(graphTooltipPosition(target, tip, area), const Offset(410, 262 - 8 - 24));
    });

    test('below the affordance when above would leave the area at its top', () {
      const target = Rect.fromLTWH(460, 62, 20, 20);
      expect(graphTooltipPosition(target, tip, area)?.dy, target.bottom + 8);
    });

    test('Story 10.51: null when neither above nor below fits', () {
      const short = Rect.fromLTRB(76, 60, 800, 100);
      expect(graphTooltipPosition(const Rect.fromLTWH(460, 70, 20, 20), tip, short), isNull);
    });

    test('Story 10.51: an affordance in the obscured band takes no tooltip under the chrome', () {
      // Above the area: "above" ends over its top; "below" starts over it too.
      expect(graphTooltipPosition(const Rect.fromLTWH(460, 10, 20, 20), tip, area), isNull);
      // Below the area: "above" would start under its bottom.
      expect(graphTooltipPosition(const Rect.fromLTWH(460, 692, 20, 20), tip, area), isNull);
    });

    test('clamped horizontally inside the area', () {
      expect(graphTooltipPosition(const Rect.fromLTWH(80, 200, 20, 20), tip, area)?.dx, area.left);
      expect(graphTooltipPosition(const Rect.fromLTWH(790, 200, 20, 20), tip, area)?.dx, area.right - tip.width);
    });
  });
}
