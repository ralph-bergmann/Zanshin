// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/immutable_reasons.dart';
import 'package:zanshin_core/zanshin_core.dart' show RevsetCount, RevsetCounts, ZanshinWarning;
import 'package:zanshin_ui/zanshin_ui.dart' show ZanshinIcon;

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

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
      final Text commit = tester.widget<Text>(find.byKey(const ValueKey<String>('peek-commit')));
      expect(commit.data, '01234567', reason: 'max(prefix, 8) hex');
      expect(find.byKey(const ValueKey<String>('peek-skeleton')), findsNothing);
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
          ],
        ),
      );
      final Finder row = find.byKey(const ValueKey<String>('peek-tags'));
      expect(find.descendant(of: row, matching: find.text('v1.5.0')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('v1@origin')), findsOneWidget);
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
      expect(find.byKey(const ValueKey<String>('peek-commit')), findsNothing);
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
    const card = Rect.fromLTWH(250, 210, 240, 62);

    test('centred 8 px above the card and the affordance', () {
      // A bookmark circle straddling the card's top edge.
      const target = Rect.fromLTWH(300, 200, 20, 20);
      expect(graphTooltipPosition(target, card, tip, area), const Offset(250, 200 - 8 - 24));
    });

    test('Story 10.51: a target on the bottom edge (the tag circle) gets its tooltip above the card', () {
      const target = Rect.fromLTWH(460, 262, 20, 20);
      expect(graphTooltipPosition(target, card, tip, area), Offset(410, card.top - 8 - 24));
    });

    test('below the card and the affordance when above would leave the area at its top', () {
      const high = Rect.fromLTWH(250, 70, 240, 62);
      const target = Rect.fromLTWH(460, 122, 20, 20);
      expect(graphTooltipPosition(target, high, tip, area)?.dy, target.bottom + 8);
    });

    test('Story 10.51: null when neither above nor below fits', () {
      const short = Rect.fromLTRB(76, 60, 800, 150);
      const tall = Rect.fromLTWH(250, 70, 240, 62);
      expect(graphTooltipPosition(const Rect.fromLTWH(460, 122, 20, 20), tall, tip, short), isNull);
    });

    test('Story 10.51: a card in the obscured band takes no tooltip under the chrome', () {
      // Above the area: "above" ends over its top; "below" starts over it too.
      const hidden = Rect.fromLTWH(250, 0, 240, 20);
      expect(graphTooltipPosition(const Rect.fromLTWH(460, 10, 20, 20), hidden, tip, area), isNull);
      // Below the area: "above" would start under its bottom.
      const low = Rect.fromLTWH(250, 640, 240, 62);
      expect(graphTooltipPosition(const Rect.fromLTWH(460, 692, 20, 20), low, tip, area), isNull);
    });

    test('clamped horizontally inside the area', () {
      expect(graphTooltipPosition(const Rect.fromLTWH(80, 200, 20, 20), card, tip, area)?.dx, area.left);
      expect(
        graphTooltipPosition(const Rect.fromLTWH(790, 200, 20, 20), card, tip, area)?.dx,
        area.right - tip.width,
      );
    });
  });
}
