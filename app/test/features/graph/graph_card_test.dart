// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart' show remoteBookmarkSymbol;
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_metrics.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart';
import 'package:zanshin/src/features/graph/hatch_swatch.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/render_graph_card.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../../widgetbook/graph/graph_recordings.g.dart';
import '../../helpers/icon_registry.dart';
import 'graph_harness.dart';

final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

final _en = AppLocalizationsEn();

// Sep 28 2026, 12:00 UTC.
const _now = 1790596800000;
const _minute = 60000;
const int _hour = 60 * _minute;
const int _day = 24 * _hour;

const _content = GraphCommitContent(subject: 'feat: swipe gestures', authorName: 'Ralph Stein');

const int _imm = RecordedGraphLayout.flagImmutable;

/// A one-node layout with the given card facts.
RecordedGraphLayout one({
  String id = 'kxwsnptmqrvl',
  int prefix = 3,
  int? offset,
  bool workingCopy = false,
  bool root = false,
  int flags = 0,
  List<GraphRef> refs = const <GraphRef>[],
  List<GraphRef> tags = const <GraphRef>[],
  List<String> workspaces = const <String>[],
  String? workspaceName,
  GraphCommitContent? content = _content,
  int? ts = _now - 40 * _minute,
  int parents = 1,
}) => handLayout(
  <(String, int, int)>[(id, 0, 0)],
  workingCopy: workingCopy ? 0 : null,
  root: root ? 0 : null,
  timestamps: <int?>[ts],
  refs: <List<GraphRef>>[refs],
  tags: <List<GraphRef>>[tags],
  contents: <GraphCommitContent?>[content],
  flags: <int>[flags],
  prefixLengths: <int>[prefix],
  offsets: <int?>[offset],
  workspaces: <List<String>>[workspaces],
  workspaceName: workspaceName,
  parentCounts: <int>[parents],
);

/// Records the controller's calls.
class RecordingController extends GraphCardController {
  RecordingController({super.now = _now});

  final calls = <(String, String, Rect)>[];

  @override
  void select(String key) {
    calls.add(('select', key, Rect.zero));
    super.select(key);
  }

  @override
  void openMenu(String key, Rect anchor) {
    calls.add(('menu', key, anchor));
    super.openMenu(key, anchor);
  }

  @override
  void openBookmarks(String key, Rect anchor) => calls.add(('bookmarks', key, anchor));

  @override
  void openTags(String key, Rect anchor) => calls.add(('tags', key, anchor));
}

/// Where a standalone card's box sits on screen.
const _at = Offset(20, 20);

Future<RenderGraphCard> pumpCard(
  WidgetTester tester,
  GraphLayout layout,
  GraphCardController controller, {
  int node = 0,
  double width = 240,
  bool detailed = true,
  ZsAppearance appearance = const ZsAppearance(),
}) async {
  tester.view
    ..physicalSize = surface
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    IconRegistryScope(
      registry: testIconRegistry,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ZsRoot(
          appearance: appearance,
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.only(left: _at.dx, top: _at.dy),
              child: SizedBox(
                width: width + 2 * graphCardOverhang,
                height: (detailed ? 62 : 40) + 2 * graphCardOverhang,
                child: GraphCard(layout: layout, node: node, controller: controller),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return tester.renderObject<RenderGraphCard>(find.byType(GraphCard));
}

List<GraphCardSlot> kinds(RenderGraphCard card) => <GraphCardSlot>[
  for (final slot in card.debugSlots)
    if (slot.kind.index <= GraphCardSlot.merge.index) slot.kind,
];

String? textOf(RenderGraphCard card, GraphCardSlot kind) =>
    card.debugSlots.where((slot) => slot.kind == kind).map((slot) => slot.text).firstOrNull;

List<String?> textsOf(RenderGraphCard card, GraphCardSlot kind) => <String?>[
  for (final slot in card.debugSlots.where((slot) => slot.kind == kind)) slot.text,
];

Rect rectOf(RenderGraphCard card, GraphCardSlot kind) => card.debugSlots.firstWhere((slot) => slot.kind == kind).rect;

/// No content slot reaches past the card's padding box.
void expectNoOverflow(RenderGraphCard card) {
  final Rect box = card.cardRect.deflate(12);
  for (final ({GraphCardSlot kind, Rect rect, TextStyle? style, String? text}) slot in card.debugSlots) {
    if (slot.kind.index <= GraphCardSlot.merge.index) {
      expect(slot.rect.left, greaterThanOrEqualTo(box.left - 1e-6), reason: '${slot.kind}');
      expect(slot.rect.right, lessThanOrEqualTo(box.right + 1e-6), reason: '${slot.kind}');
    }
  }
}

/// Every drawRRect / drawOval / drawLine / scale call the card paints.
List<(Symbol, List<dynamic>)> paintCalls(RenderGraphCard card) {
  final calls = <(Symbol, List<dynamic>)>[];
  expect(
    card,
    paints..everything((method, arguments) {
      calls.add((method, arguments));
      return true;
    }),
  );
  return calls;
}

/// The painted rrects with their colours as ARGB (a [Paint] stores its colour in 32 bits).
List<(RRect, int)> rrects(List<(Symbol, List<dynamic>)> calls) => <(RRect, int)>[
  for (final (Symbol method, List<dynamic> args) in calls)
    if (method == #drawRRect) (args.first as RRect, (args[1] as Paint).color.toARGB32()),
];

List<int> lineColors(List<(Symbol, List<dynamic>)> calls) => <int>[
  for (final (Symbol method, List<dynamic> args) in calls)
    if (method == #drawLine) (args[2] as Paint).color.toARGB32(),
];

/// A viewport of GraphCards over [layout], counting the card builds.
final class Host {
  Host(this.layout, this.controller);

  final GraphLayout layout;
  final GraphCardController controller;
  final v = ScrollController();
  final h = ScrollController();
  var builds = 0;

  Widget card(BuildContext context, int node) {
    builds++;
    return GraphCard(layout: layout, node: node, controller: controller);
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view
      ..physicalSize = surface
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(v.dispose);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      IconRegistryScope(
        registry: testIconRegistry,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ZsRoot(
            appearance: const ZsAppearance(),
            child: GraphViewport(
              layout: layout,
              metrics: GraphMetrics(),
              cardBuilder: card,
              verticalController: v,
              horizontalController: h,
            ),
          ),
        ),
      ),
    );
  }

  RenderGraphCard render(WidgetTester tester, String key) => tester.renderObject(
    find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key, skipOffstage: false),
  );

  /// [node]'s card rect in content coordinates (U = 1, the default metrics).
  Rect rectOf(int node) =>
      Rect.fromLTWH(56 + layout.colOf(node) * 296.0, 56.0 + (layout.rows - 1 - layout.rowOf(node)) * 110, 240, 62);
}

void main() {
  setUpIconRegistry();

  group('pure helpers', () {
    test('graphRelativeDate: now, Nm, Nh, Nd, the day, another year; the future is now', () {
      String rel(int ts) => graphRelativeDate(_en, ts, nowMs: _now, utcOffsetMinutes: 0);
      expect(rel(_now - 30000), 'now');
      expect(rel(_now - 40 * _minute), '40m');
      expect(rel(_now - 11 * _hour), '11h');
      // Before today the days are calendar days, as the day axis counts them: 23:00 yesterday is 1d, not 13h.
      expect(rel(_now - 13 * _hour), '1d');
      expect(rel(_now - 47 * _hour), '2d');
      expect(graphRelativeDate(_en, _now - 13 * _hour, nowMs: _now, utcOffsetMinutes: 120), '13h');
      expect(rel(_now - 3 * _day), '3d');
      expect(rel(_now - 9 * _day), 'Sep 19');
      expect(
        rel(DateTime.utc(2025, 12, 29, 12).millisecondsSinceEpoch),
        'Dec 29, 2025',
        reason: 'a card keeps the year',
      );
      expect(rel(_now + 5 * _hour), 'now');
      // The day form is read at the layout's offset: 23:30 UTC on Sep 18 is Sep 19 at +02:00.
      expect(
        graphRelativeDate(
          _en,
          DateTime.utc(2026, 9, 18, 23, 30).millisecondsSinceEpoch,
          nowMs: _now,
          utcOffsetMinutes: 120,
        ),
        'Sep 19',
      );
    });

    test('graphLegendParts: a ticket leads, else the last segment; remote and sigils', () {
      expect(graphLegendParts(const GraphRef('feature/ZAN-412_onboarding-swipe')), (
        prefix: '',
        main: 'ZAN-412',
        remote: '',
        sigil: '',
        rest: 'onboarding-swipe',
      ));
      expect(graphLegendParts(const GraphRef('release/1.5.x', remote: 'origin')), (
        prefix: 'release/',
        main: '1.5.x',
        remote: '@origin',
        sigil: '',
        rest: '',
      ));
      expect(graphLegendParts(const GraphRef('riverpod')).main, 'riverpod');
      expect(graphLegendParts(const GraphRef('main', conflicted: true)).sigil, '??');
      expect(graphLegendParts(const GraphRef('dev', synced: false)).sigil, '*');
      expect(graphLegendParts(const GraphRef('dev', remote: 'origin', synced: false)).sigil, '', reason: 'local only');
      // A ticket key starts a word: `iOS17-2` is no ticket.
      expect(graphLegendParts(const GraphRef('fix/iOS17-2-crash')), (
        prefix: 'fix/',
        main: 'iOS17-2-crash',
        remote: '',
        sigil: '',
        rest: '',
      ));
      // Names that jj quotes show without the quotes.
      expect(graphLegendParts(const GraphRef('my bm', remote: 'up stream')), (
        prefix: '',
        main: 'my bm',
        remote: '@up stream',
        sigil: '',
        rest: '',
      ));
      expect(graphLegendParts(const GraphRef('fix/#123', synced: false)), (
        prefix: 'fix/',
        main: '#123',
        remote: '',
        sigil: '*',
        rest: '',
      ));
    });

    test("GraphRef.display: the bare name, then jj's marks", () {
      expect(const GraphRef('main', conflicted: true).display, 'main??');
      expect(const GraphRef('dev', synced: false).display, 'dev*');
      expect(const GraphRef('main', conflicted: true, synced: false).display, 'main??');
      expect(const GraphRef('release/1.5.x', remote: 'origin').display, 'release/1.5.x@origin');
      expect(const GraphRef('my bm', remote: 'up stream', synced: false).display, 'my bm@up stream');
      expect(const GraphRef('my bm', synced: false).display, 'my bm*');
    });

    test("shownRefSymbol takes jj's quotes away, whatever the name holds", () {
      for (final (String name, String remote) in const <(String, String)>[
        ('main', 'origin'),
        ('a b', 'origin'),
        ('fix/#123', 'up--stream'),
        (r'a "b" \c', 'origin'),
        ('a@b', 'c@d'),
      ]) {
        expect(shownRefSymbol(jjRemoteRefSymbol(name, remote)), '$name@$remote');
      }
    });

    test('commandRefSymbol spells a symbol of jj as the commands do, whatever the name holds', () {
      for (final (String name, String remote) in const <(String, String)>[
        ('main', 'origin'),
        ('ümlaut', 'origin'),
        ('foo--bar', 'up--stream'),
        ('fix/#123', 'ürsprung'),
        (r'a "b" \c', 'origin'),
        ('a@b', 'c@d'),
      ]) {
        expect(commandRefSymbol(jjRemoteRefSymbol(name, remote)), remoteBookmarkSymbol(name, remote));
      }
    });

    test("jjRefSymbol: ref_name.rs's is_safe_identifier, else format_string", () {
      expect(jjRefSymbol(''), '""');
      expect(jjRefSymbol('foo'), 'foo');
      expect(jjRefSymbol('..'), '".."');
      expect(jjRefSymbol('柔術'), '"柔術"');
      expect(jjRefSymbol('foo.bar-v1+7'), 'foo.bar-v1+7');
      expect(jjRefSymbol('foo_bar/baz'), 'foo_bar/baz');
      expect(jjRefSymbol('foo--bar'), '"foo--bar"');
      expect(jjRefSymbol('-foo'), '"-foo"');
      expect(jjRefSymbol('foo+'), '"foo+"');
      expect(jjRefSymbol('*/foo/**'), '"*/foo/**"');
      expect(jjRefSymbol('0'), '0');
      expect(jjRefSymbol('my ws'), '"my ws"');
    });

    test("jjRemoteRefSymbol: ref_name.rs's own cases", () {
      expect(jjRemoteRefSymbol('foo', 'bar'), 'foo@bar');
      expect(jjRemoteRefSymbol('.', '-'), '"."@"-"');
    });

    test('GraphCardController: openMenu toggles, select closes the menu', () {
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      final ValueNotifier<String?> menuOpen = controller.menuOpen;
      controller.openMenu('k', Rect.zero);
      expect(menuOpen.value, 'k');
      controller.openMenu('k', Rect.zero);
      expect(menuOpen.value, isNull);
      controller
        ..openMenu('k', Rect.zero)
        ..select('k');
      expect(menuOpen.value, isNull);
      expect(controller.selected.value, 'k');
    });

    test('GraphCardController: the menu and the bookmark popover close each other; select closes the popover', () {
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      const anchor = Rect.fromLTWH(10, 20, 30, 16);
      final ValueNotifier<String?> menuOpen = controller.menuOpen;
      final ValueNotifier<String?> bookmarksOpen = controller.bookmarksOpen;
      controller
        ..openMenu('k', Rect.zero)
        ..openBookmarks('k', anchor);
      expect(menuOpen.value, isNull);
      expect(bookmarksOpen.value, 'k');
      expect(controller.bookmarksAnchor, anchor);
      controller.openMenu('j', anchor);
      expect(bookmarksOpen.value, isNull);
      expect(menuOpen.value, 'j');
      expect(controller.menuAnchor, anchor);
      controller
        ..openBookmarks('k', anchor)
        ..select('j');
      expect(bookmarksOpen.value, isNull);
    });

    test("jjRevsetSymbol: identifiers plain, everything else quoted with format_string's escapes", () {
      expect(jjRevsetSymbol('default'), 'default');
      expect(jjRevsetSymbol('feature/x-1.2+b'), 'feature/x-1.2+b');
      expect(jjRevsetSymbol('ünïcode_ws'), 'ünïcode_ws');
      expect(jjRevsetSymbol('my ws'), '"my ws"');
      expect(jjRevsetSymbol('a..b'), '"a..b"');
      expect(jjRevsetSymbol('-lead'), '"-lead"');
      expect(jjRevsetSymbol('q"b\\s\t\r\n\u0000\u0001\u007f'), r'"q\"b\\s\t\r\n\0\x01\x7f"');
    });

    test("the id: jj's shortest(n) — max(prefix, 8) detailed, max(prefix, 5) on @ and compact, then /offset", () {
      GraphCardData data({int prefix = 3, bool wc = false, int? offset}) => GraphCardData(
        key: 'k',
        changeId: 'kxwsnptmqrvlzz',
        prefixLength: prefix,
        isWorkingCopy: wc,
        changeOffset: offset,
      );
      String shown(GraphCardData data, {bool detailed = true}) => data.id.short(data.idLength(detailed: detailed));
      expect(shown(data()), 'kxwsnptm');
      expect(shown(data(prefix: 2, wc: true)), 'kxwsn');
      expect(shown(data(), detailed: false), 'kxwsn');
      expect(shown(data(prefix: 10)), 'kxwsnptmqr');
      expect(shown(data(offset: 1)), 'kxwsnptm/1');
    });

    test('the author: the first word of the name, else the email local part, else nothing', () {
      GraphCardData data(GraphCommitContent? content) =>
          GraphCardData(key: 'k', changeId: 'k', prefixLength: 1, content: content);
      expect(data(const GraphCommitContent(subject: '', authorName: 'Lena König')).author, 'Lena');
      expect(data(const GraphCommitContent(subject: '', authorName: 'König, Lena Marie')).author, 'Lena');
      expect(data(const GraphCommitContent(subject: '', authorName: 'König,')).author, 'König');
      expect(data(const GraphCommitContent(subject: '', authorEmail: 'ci-bot@example.com')).author, 'ci-bot');
      expect(data(const GraphCommitContent(subject: '')).author, isNull);
      expect(data(null).author, isNull);
    });

    test('graphCardLabel: the states, the workspaces and the date with its day label (I1)', () {
      GraphCardData of(RecordedGraphLayout layout) => GraphCardData.of(layout, 0);
      expect(
        graphCardLabel(_en, of(one(flags: _imm)), nowMs: _now),
        'Immutable, feat: swipe gestures, kxwsnptm, Ralph, 40 minutes ago, Today',
      );
      expect(
        graphCardLabel(_en, of(one(root: true, flags: _imm, content: null, ts: null)), nowMs: _now),
        'root(), kxwsnptm',
      );
      expect(
        graphCardLabel(
          _en,
          of(one(workingCopy: true, workspaces: <String>['default', 'ci'], workspaceName: 'default')),
          nowMs: _now,
        ),
        startsWith('Working copy of default, working copy of ci, feat: swipe gestures'),
      );
      expect(graphCardLabel(_en, of(one(workingCopy: true)), nowMs: _now), startsWith('Working copy, feat'));
      expect(graphCardLabel(_en, of(one(ts: _now - 9 * _day)), nowMs: _now), endsWith(', Ralph, Sep 19'));
      expect(
        graphCardLabel(_en, of(one(ts: DateTime.utc(2025, 12, 29, 12).millisecondsSinceEpoch)), nowMs: _now),
        endsWith(', Ralph, Dec 29, 2025'),
        reason: 'a card keeps the year (it has no year label beside it)',
      );
      final Matcher dayAgoYesterday = endsWith(', 1 day ago, Yesterday');
      expect(graphCardLabel(_en, of(one(ts: _now - 20 * _hour)), nowMs: _now), dayAgoYesterday);
      expect(graphCardLabel(_en, of(one(ts: _now - 30000)), nowMs: _now), endsWith(', Ralph, now, Today'));
      expect(graphCardLabel(_en, of(one(ts: _now - _minute)), nowMs: _now), endsWith(', 1 minute ago, Today'));
      expect(graphCardLabel(_en, of(one(ts: _now - _hour)), nowMs: _now), endsWith(', 1 hour ago, Today'));
      expect(graphCardLabel(_en, of(one(ts: _now - _day)), nowMs: _now), dayAgoYesterday);
      expect(graphCardLabel(_en, of(one(ts: _now - 3 * _day)), nowMs: _now), endsWith(', 3 days ago, Sep 25'));
      expect(graphCardLabel(_en, of(one(content: null)), nowMs: _now), 'kxwsnptm, 40 minutes ago, Today');
      expect(
        graphCardLabel(
          _en,
          of(
            one(
              offset: 1,
              flags: RecordedGraphLayout.flagDivergent,
              parents: 2,
              content: const GraphCommitContent(subject: '', empty: true, conflict: true),
            ),
          ),
          nowMs: _now,
        ),
        'no description, kxwsnptm/1, 40 minutes ago, Today, empty, conflict, merge, divergent',
      );
      expect(
        graphCardLabel(
          _en,
          of(one(offset: 2, flags: RecordedGraphLayout.flagDivergent | RecordedGraphLayout.flagHidden)),
          nowMs: _now,
        ),
        endsWith(', hidden'),
      );
    });

    test('RecordedGraphLayout: the default prefix is the shortest unique one among the layout ids', () {
      final RecordedGraphLayout layout = handLayout(const <(String, int, int)>[
        ('kxwab', 2, 0),
        ('kxwcd', 1, 0),
        ('zz', 0, 0),
      ]);
      expect(<int>[for (var i = 0; i < 3; i++) layout.changeIdPrefixLengthOf(i)], <int>[4, 4, 1]);
      expect(layout.changeIdOf(0), 'kxwab');
      expect(layout.refsOf(0), isEmpty);
      expect(layout.contentOf(0), isNull);
      expect(layout.isImmutable(0) || layout.isHidden(0) || layout.isDivergent(0), isFalse);
    });

    test('fromSpec reads immutable into the flags (the root included) and takes content and refs', () {
      final RecordedGraphLayout layout = recording('design-all compact');
      expect(layout.isImmutable(layout.rootIndex!), isTrue);
      expect(<bool>[for (var i = 0; i < layout.nodeCount; i++) layout.isImmutable(i)], contains(isTrue));
      expect(<bool>[for (var i = 0; i < layout.nodeCount; i++) layout.isImmutable(i)], contains(isFalse));
      final (String input, String output) = graphRecordings['design-default compact']!;
      final withContent = RecordedGraphLayout.fromSpec(
        input,
        output,
        content: (node, key) => GraphCommitContent(subject: key),
        refs: (node, key) => <GraphRef>[GraphRef('b$node')],
      );
      expect(withContent.contentOf(2)!.subject, withContent.keyOf(2));
      expect(withContent.refsOf(2), const <GraphRef>[GraphRef('b2')]);
    });
  });

  group('layout', () {
    testWidgets('the id is one paragraph: prefix 3 bold, then the dim rest, no gap', (tester) async {
      final RenderGraphCard card = await pumpCard(tester, one(), _cardController());
      final List<({GraphCardSlot kind, Rect rect, TextStyle? style, String? text})> ids = card.debugSlots
          .where((slot) => slot.kind == GraphCardSlot.id)
          .toList();
      expect(ids, hasLength(1));
      expect(ids.single.text, 'kxwsnptm');
      expect(ids.single.rect.width, 8 * 11.5, reason: 'eight glyphs of the test font, no gap between the spans');
    });

    testWidgets('a short prefix on @ shows five characters; a long prefix is all bold', (tester) async {
      RenderGraphCard card = await pumpCard(tester, one(prefix: 2, workingCopy: true), _cardController());
      expect(textOf(card, GraphCardSlot.id), 'kxwsn');
      card = await pumpCard(tester, one(prefix: 10), _cardController());
      expect(textOf(card, GraphCardSlot.id), 'kxwsnptmqr');
    });

    testWidgets('divergent: the id carries /1', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(offset: 1, flags: RecordedGraphLayout.flagDivergent),
        _cardController(),
      );
      expect(textOf(card, GraphCardSlot.id), 'kxwsnptm/1');
    });

    testWidgets('detailed: subject, then the meta line in order', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          workingCopy: true,
          parents: 2,
          content: const GraphCommitContent(subject: 'x', authorName: 'Bob', empty: true, conflict: true),
        ),
        _cardController(),
        width: 400,
      );
      expect(kinds(card), <GraphCardSlot>[
        GraphCardSlot.subject,
        GraphCardSlot.atBadge,
        GraphCardSlot.id,
        GraphCardSlot.author,
        GraphCardSlot.date,
        GraphCardSlot.empty,
        GraphCardSlot.conflict,
        GraphCardSlot.merge,
      ]);
      expect(textOf(card, GraphCardSlot.atBadge), '@');
      expect(rectOf(card, GraphCardSlot.subject).bottom, lessThan(rectOf(card, GraphCardSlot.id).top));
    });

    testWidgets('an empty description shows the placeholder in italic dim; null content shows id, date and flags', (
      tester,
    ) async {
      RenderGraphCard card = await pumpCard(
        tester,
        one(content: const GraphCommitContent(subject: '')),
        _cardController(),
      );
      final ({GraphCardSlot kind, Rect rect, TextStyle? style, String? text}) subject = card.debugSlots.firstWhere(
        (slot) => slot.kind == GraphCardSlot.subject,
      );
      expect(subject.text, '(no description set)');
      expect(subject.style!.fontStyle, FontStyle.italic);
      expect(subject.style!.color, GraphTheme.night.cardTextDim);

      card = await pumpCard(tester, one(content: null, parents: 2), _cardController());
      expect(tester.takeException(), isNull);
      expect(textOf(card, GraphCardSlot.subject), '');
      expect(kinds(card), isNot(contains(GraphCardSlot.author)));
      expect(kinds(card), containsAll(<GraphCardSlot>[GraphCardSlot.id, GraphCardSlot.date, GraphCardSlot.merge]));
    });

    testWidgets('a merge with a Missing parent shows the merge glyph', (tester) async {
      final layout = RecordedGraphLayout.fromSpec(
        '{"nodes":[{"key":"m","parents":[{"kind":"direct","id":"p"},{"kind":"missing"}],"ts_ms":$_now},'
            '{"key":"p","parents":[]}]}',
        '{"mode":"compact","unit":1,"rows":2,"lanes":1,"nodes":[{"col":0,"row":1},{"col":0,"row":0}],'
            '"edges":[{"from":1,"to":0,"kind":"direct","route":"straight"}],"buckets":[]}',
      );
      expect(layout.elidedOf(0), isTrue);
      final RenderGraphCard card = await pumpCard(tester, layout, _cardController());
      expect(kinds(card), contains(GraphCardSlot.merge));
    });

    testWidgets('a 500-character subject and a long author ellipsize; the size stays 240 × 62', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          content: GraphCommitContent(subject: 'x' * 500, authorName: 'A${'b' * 80} Long'),
        ),
        _cardController(),
      );
      expect(card.cardRect.size, const Size(240, 62));
      expect(card.size, const Size(240 + 22, 62 + 22));
      expectNoOverflow(card);
    });

    testWidgets('workspaces: none, two, five and a quoted name', (tester) async {
      RenderGraphCard card = await pumpCard(tester, one(workingCopy: true), _cardController());
      expect(textOf(card, GraphCardSlot.atBadge), '@');
      expect(kinds(card), isNot(contains(GraphCardSlot.workspaceTag)));

      card = await pumpCard(
        tester,
        one(workingCopy: true, workspaces: <String>['ci', 'default'], workspaceName: 'default'),
        _cardController(),
        width: 400,
      );
      expect(textOf(card, GraphCardSlot.atBadge), 'default@');
      expect(textsOf(card, GraphCardSlot.workspaceTag), <String>['ci@']);

      card = await pumpCard(
        tester,
        one(
          workingCopy: true,
          workspaces: <String>['default', 'zz', 'ci', 'docs', 'release'],
          workspaceName: 'default',
          content: const GraphCommitContent(subject: 'x'),
          ts: null,
        ),
        _cardController(),
        width: 400,
      );
      expect(textOf(card, GraphCardSlot.atBadge), 'default@');
      expect(textsOf(card, GraphCardSlot.workspaceTag), <String>['ci@', 'docs@']);
      expect(textOf(card, GraphCardSlot.moreTag), '+2');

      card = await pumpCard(
        tester,
        one(workspaces: <String>['my ws', 'default'], workspaceName: 'default'),
        _cardController(),
        width: 400,
      );
      expect(textsOf(card, GraphCardSlot.workspaceTag), <String>['default@', '"my ws"@'], reason: 'by name');
    });

    testWidgets('yield at 240: the author goes, the tags fold, the names shorten, the date stays', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          workingCopy: true,
          workspaces: <String>['default', 'ci', 'docs', 'release'],
          workspaceName: 'default',
          content: const GraphCommitContent(subject: 'x', authorName: 'Maximilian-Alexander'),
        ),
        _cardController(),
      );
      expect(kinds(card), <GraphCardSlot>[
        GraphCardSlot.subject,
        GraphCardSlot.atBadge,
        GraphCardSlot.moreTag,
        GraphCardSlot.id,
        GraphCardSlot.date,
      ]);
      expect(textOf(card, GraphCardSlot.moreTag), '+3');
      expect(rectOf(card, GraphCardSlot.atBadge).width, inInclusiveRange(24, 96 - 1));
      expect(rectOf(card, GraphCardSlot.id).width, 5 * 11.5, reason: 'the @ id, whole');
      expectNoOverflow(card);
    });

    testWidgets('yield at 160 compact: the subject goes first; ours and the full id stay', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(workingCopy: true, workspaces: <String>['default', 'ci', 'docs'], workspaceName: 'default'),
        _cardController(),
        width: 160,
        detailed: false,
      );
      expect(kinds(card), <GraphCardSlot>[GraphCardSlot.atBadge, GraphCardSlot.moreTag, GraphCardSlot.id]);
      expect(textOf(card, GraphCardSlot.id), 'kxwsn');
      expect(rectOf(card, GraphCardSlot.id).width, 5 * 11.5);
      expectNoOverflow(card);
    });

    testWidgets('compact at 240: one line — @, id, subject, flags', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(workingCopy: true, parents: 2),
        _cardController(),
        detailed: false,
      );
      expect(kinds(card), <GraphCardSlot>[
        GraphCardSlot.atBadge,
        GraphCardSlot.id,
        GraphCardSlot.subject,
        GraphCardSlot.merge,
      ]);
      expect(card.cardRect.size, const Size(240, 40));
      expectNoOverflow(card);
    });

    testWidgets('the root: root() in mono, no ref controls, no •••', (tester) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          id: 'zzzzzzzzzzzz',
          prefix: 1,
          root: true,
          flags: _imm,
          content: null,
          ts: null,
          tags: const <GraphRef>[GraphRef('v0')],
        ),
        _cardController(),
      );
      final ({GraphCardSlot kind, Rect rect, TextStyle? style, String? text}) subject = card.debugSlots.firstWhere(
        (slot) => slot.kind == GraphCardSlot.subject,
      );
      expect(subject.text, 'root()');
      expect(subject.style!.fontFamily, ZsType.monoFamily);
      expect(subject.style!.fontStyle, isNot(FontStyle.italic));
      expect(subject.style!.color, GraphTheme.night.cardTextMuted);
      final all = <GraphCardSlot>[for (final slot in card.debugSlots) slot.kind];
      expect(all, isNot(contains(GraphCardSlot.legend)));
      expect(all, isNot(contains(GraphCardSlot.addBookmark)));
      expect(all, isNot(contains(GraphCardSlot.tagLegend)));
      expect(all, isNot(contains(GraphCardSlot.addTag)));
    });

    for (final (String name, GraphRef ref, int more, List<String> texts) in <(String, GraphRef, int, List<String>)>[
      ('ticket', const GraphRef('feature/ZAN-412_onboarding-swipe'), 0, <String>['ZAN-412', 'onboarding-swipe']),
      // The test font's 11 px glyphs overflow the 166 px pill at 400, so the prefix yields first (the full order is
      // graphLegendParts' witness).
      ('path + remote', const GraphRef('release/1.5.x', remote: 'origin'), 0, <String>['1.5.x', '@origin']),
      ('more', const GraphRef('riverpod'), 2, <String>['riverpod', '+2']),
      ('sigil', const GraphRef('main', conflicted: true), 0, <String>['main', '??']),
      ('jj quotes', const GraphRef('fix/#123', synced: false), 0, <String>['fix/', '#123', '*']),
      ('jj quotes + remote', const GraphRef('a b', remote: 'c d'), 0, <String>['a b', '@c d']),
    ]) {
      testWidgets('legend $name: the parts in order at 400, and at most W/2 − 34 at 160, 240 and 400', (tester) async {
        final refs = <GraphRef>[ref, for (var i = 0; i < more; i++) GraphRef('x$i')];
        for (final width in <double>[160, 240, 400]) {
          final RenderGraphCard card = await pumpCard(
            tester,
            one(refs: refs),
            _cardController(),
            width: width,
          );
          final Rect legend = rectOf(card, GraphCardSlot.legend);
          expect(legend.width, lessThanOrEqualTo(width / 2 - 34 + 1e-6), reason: '$width');
          expect(legend.right, card.cardRect.right - 10);
          expect(legend.top, card.cardRect.top - 11);
          if (width == 400) {
            expect(card.debugLegendTexts, texts);
          }
          // The pill paints after the card's content.
          final List<(Symbol, List<dynamic>)> calls = paintCalls(card);
          final int pill = calls.indexWhere(
            (call) => call.$1 == #drawRRect && (call.$2.first as RRect).outerRect == legend,
          );
          expect(pill, greaterThan(calls.indexWhere((call) => call.$1 == #drawParagraph)));
        }
      });
    }

    testWidgets('a bookmark and two tags: the bookmark pill top-right, the tag pill bottom-right, right of centre', (
      tester,
    ) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          refs: const <GraphRef>[GraphRef('release/1.5.x')],
          tags: const <GraphRef>[GraphRef('v1.5.0-rc1'), GraphRef('v1.5.0-rc2')],
        ),
        _cardController(),
        width: 400,
      );
      final Rect legend = rectOf(card, GraphCardSlot.legend);
      final Rect tags = rectOf(card, GraphCardSlot.tagLegend);
      expect(legend.top, card.cardRect.top - 11);
      expect(tags.bottom, card.cardRect.bottom + 11);
      expect(tags.height, 20);
      expect(tags.right, card.cardRect.right - 10);
      expect(tags.left, greaterThan(card.cardRect.center.dx));
      expect(card.debugTagLegendTexts, <String>['v1.5.0-rc1', '+1']);
      expect(card.debugSlots.map((slot) => slot.kind), isNot(contains(GraphCardSlot.addBookmark)));
      expect(card.debugSlots.map((slot) => slot.kind), isNot(contains(GraphCardSlot.addTag)), reason: 'it has tags');
    });

    testWidgets('a long tag shrinks its prefix first and stays at most W/2 − 34, right of centre', (tester) async {
      for (final width in <double>[160, 240]) {
        final RenderGraphCard card = await pumpCard(
          tester,
          one(tags: const <GraphRef>[GraphRef('nightly/2026-11-14-very-long')]),
          _cardController(),
          width: width,
        );
        final Rect tags = rectOf(card, GraphCardSlot.tagLegend);
        expect(tags.width, lessThanOrEqualTo(width / 2 - 34 + 1e-6), reason: '$width');
        expect(tags.left, greaterThan(card.cardRect.center.dx), reason: '$width');
        expect(card.debugTagLegendTexts.last, '2026-11-14-very-long', reason: 'the main part stays, the prefix goes');
      }
    });

    testWidgets('the tag pill is calm: dim regular text and a plain border, hovered, selected and on @', (
      tester,
    ) async {
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          workingCopy: true,
          tags: const <GraphRef>[GraphRef('ZAN-12-fix'), GraphRef('v2')],
        ),
        _cardController()
          ..selected.value = 'kxwsnptmqrvl'
          ..hovered.value = 'kxwsnptmqrvl',
      );
      for (final TextStyle style in card.debugTagLegendStyles) {
        expect(style.color, GraphTheme.night.cardTextDim);
        expect(style.fontWeight, FontWeight.w400);
      }
      final pill = RRect.fromRectAndRadius(rectOf(card, GraphCardSlot.tagLegend), const Radius.circular(10));
      final List<(RRect, int)> painted = rrects(paintCalls(card));
      expect(painted, contains((pill, GraphTheme.night.cardFillHover.toARGB32())));
      expect(painted, contains((pill.deflate(.5), GraphTheme.night.cardBorder.toARGB32())));
    });

    testWidgets('compact and immutable cards show the tag pill too', (tester) async {
      for (final (bool detailed, int flags) in <(bool, int)>[(false, 0), (true, _imm), (false, _imm)]) {
        final RenderGraphCard card = await pumpCard(
          tester,
          one(flags: flags, tags: const <GraphRef>[GraphRef('v1.4.2')]),
          _cardController(),
          detailed: detailed,
        );
        expect(rectOf(card, GraphCardSlot.tagLegend).bottom, card.cardRect.bottom + 11);
        expect(card.debugTagLegendTexts, <String>['v1.4.2']);
      }
    });

    testWidgets('a tap on the tag pill opens the tag popover at the pill; ignored while the actions are disabled', (
      tester,
    ) async {
      final controller = RecordingController();
      final RenderGraphCard card = await pumpCard(tester, one(tags: const <GraphRef>[GraphRef('v1')]), controller);
      final Rect pill = rectOf(card, GraphCardSlot.tagLegend);
      await tester.tapAt(_at + pill.center);
      expect(controller.calls.single, ('tags', 'kxwsnptmqrvl', (_at + pill.topLeft) & pill.size));
      controller.actionsEnabled.value = false;
      await tester.pump();
      await tester.tapAt(_at + pill.center);
      expect(controller.calls, hasLength(1));
    });

    testWidgets('Story 10.51: a card without tags reveals a tag circle bottom-right on hover; '
        '"Create or move a tag here"; a click opens the tag popover there', (tester) async {
      final controller = RecordingController();
      final RenderGraphCard card = await pumpCard(tester, one(), controller);
      final Rect circle = rectOf(card, GraphCardSlot.addTag);
      final Rect add = rectOf(card, GraphCardSlot.addBookmark);
      expect(circle.size, const Size(20, 20));
      expect(circle.right, add.right, reason: 'the add circle mirrored');
      expect(circle.bottom, card.cardRect.bottom + 11, reason: 'on the bottom edge, where the tag pill sits');
      await tester.tapAt(_at + circle.center);
      expect(controller.calls, isEmpty, reason: 'hidden until hovered');

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at + card.cardRect.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(_at + circle.center);
      await tester.pump();
      final GraphCardHoverArea? hover = controller.hoverArea.value;
      expect(hover?.part, GraphCardHoverPart.tags);
      expect(hover?.tooltip, 'Create or move a tag here');
      expect(hover?.rect, circle.shift(-card.cardRect.topLeft));
      await mouse.down(_at + circle.center);
      await mouse.up();
      expect(controller.calls.single, ('tags', 'kxwsnptmqrvl', (_at + circle.topLeft) & circle.size));
      await mouse.moveTo(const Offset(700, 500));
      await tester.pump(graphHoverIntent);
    }, variant: macOS);

    test('the controller: openMenu, openBookmarks and openTags close each other; closeMenus closes all', () {
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      final ValueNotifier<String?> menuOpen = controller.menuOpen;
      final ValueNotifier<String?> tagsOpen = controller.tagsOpen;
      controller.openTags('a', Rect.zero);
      expect(tagsOpen.value, 'a');
      controller.openMenu('a', Rect.zero);
      expect((menuOpen.value, tagsOpen.value), ('a', null));
      controller.openTags('a', const Rect.fromLTWH(1, 2, 3, 4));
      expect((menuOpen.value, tagsOpen.value), (null, 'a'));
      expect(controller.tagsAnchor, const Rect.fromLTWH(1, 2, 3, 4));
      controller.openBookmarks('a', Rect.zero);
      expect((controller.bookmarksOpen.value, tagsOpen.value), ('a', null));
      controller
        ..openTags('a', Rect.zero)
        ..openTags('a', Rect.zero);
      expect(tagsOpen.value, isNull, reason: 'a second open closes it');
      controller
        ..openTags('a', Rect.zero)
        ..closeMenus();
      expect(tagsOpen.value, isNull);
    });
  });

  group('paint', () {
    for (final ZsTheme theme in ZsTheme.values) {
      testWidgets('rings and borders of selected and @-selected match the DS in ${theme.name}', (tester) async {
        final appearance = ZsAppearance(theme: theme);
        final elevation = ZsElevation.resolve(appearance);
        final graph = GraphTheme.resolve(appearance);
        for (final (bool wc, ZsShadowStack ring, Color border) in <(bool, ZsShadowStack, Color)>[
          (false, elevation.ringSelect, graph.cardSelectedBorder),
          (true, elevation.ringWcSelect, graph.workingCopyLine),
        ]) {
          final controller = GraphCardController(now: _now)..selected.value = 'kxwsnptmqrvl';
          final RenderGraphCard card = await pumpCard(tester, one(workingCopy: wc), controller, appearance: appearance);
          final rrect = RRect.fromRectAndRadius(card.cardRect, const Radius.circular(10));
          final List<(RRect, int)> painted = rrects(paintCalls(card));
          final expected = <(RRect, int)>[
            for (final BoxShadow shadow in ring.boxShadows.reversed)
              (rrect.shift(shadow.offset).inflate(shadow.spreadRadius), shadow.color.toARGB32()),
          ];
          expect(painted.take(expected.length), expected, reason: 'the rings come first, back to front');
          expect(painted, contains((rrect.deflate(.5), border.toARGB32())));
        }
      });
    }

    testWidgets('an immutable card and the root paint the hatch in every state, and nothing paints a ◆', (
      tester,
    ) async {
      for (final (String what, RecordedGraphLayout layout) in <(String, RecordedGraphLayout)>[
        ('immutable', one(flags: _imm)),
        ('root', one(root: true, flags: _imm, content: null)),
        // A layout that does not flag its root (the synthetic ones did not): the root is immutable all the same.
        ('root without flag', one(root: true, content: null)),
      ]) {
        for (final state in <String>['base', 'hover', 'selected', 'menu']) {
          final controller = GraphCardController(now: _now);
          final String key = layout.keyOf(0);
          switch (state) {
            case 'hover':
              controller.hovered.value = key;
            case 'selected':
              controller.selected.value = key;
            case 'menu':
              controller.menuOpen.value = key;
          }
          final RenderGraphCard card = await pumpCard(tester, layout, controller);
          final List<int> hatch = lineColors(paintCalls(card));
          expect(hatch, isNotEmpty, reason: '$what $state');
          expect(hatch.every((color) => color == GraphTheme.night.hatch.toARGB32()), isTrue, reason: '$what $state');
          expect(card.debugSlots.any((slot) => slot.text?.contains('◆') ?? false), isFalse);
        }
      }
      final RenderGraphCard mutable = await pumpCard(tester, one(), _cardController());
      expect(lineColors(paintCalls(mutable)), isEmpty);
    });

    testWidgets('HatchSwatch paints its lines every 3 px at 12 px', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: HatchSwatch()),
        ),
      );
      expect(tester.getSize(find.byType(HatchSwatch)), const Size.square(12));
      final starts = <double>[];
      expect(
        tester.renderObject(find.byType(CustomPaint)),
        paints..everything((method, arguments) {
          if (method == #drawLine) {
            expect((arguments[2] as Paint).color.toARGB32(), GraphTheme.night.hatchMark.toARGB32());
            starts.add((arguments.first as Offset).dx);
          }
          return true;
        }),
      );
      expect(starts.length, greaterThan(3));
      for (var i = 1; i < starts.length; i++) {
        expect(starts[i] - starts[i - 1], closeTo(3 * math.sqrt2, 1e-9));
      }
      expect(starts.first, closeTo(2.5 * math.sqrt2, 1e-9));
    });

    testWidgets('a labelled HatchSwatch is an image with its label', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: HatchSwatch(label: 'Immutable')),
        ),
      );
      expect(find.bySemanticsLabel('Immutable'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('keyboard focus paints a 2 px focus-ring outline at offset 3 under traditional highlighting', (
      tester,
    ) async {
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      final controller = GraphCardController(now: _now)..focused.value = 'kxwsnptmqrvl';
      final RenderGraphCard card = await pumpCard(tester, one(), controller);
      final RRect ring = RRect.fromRectAndRadius(card.cardRect, const Radius.circular(10)).inflate(4);
      final int color = GraphTheme.night.focusRing.toARGB32();
      final List<(Symbol, List<dynamic>)> traditional = paintCalls(card);
      expect(rrects(traditional), contains((ring, color)));
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      await tester.pump();
      final List<(Symbol, List<dynamic>)> touch = paintCalls(card);
      expect(rrects(touch), isNot(contains((ring, color))));
    });

    testWidgets('an inactive window: no hover look, no affordance; the selected ring is the neutral one', (
      tester,
    ) async {
      const appearance = ZsAppearance(inactive: true);
      final controller = GraphCardController(now: _now)
        ..hovered.value = 'kxwsnptmqrvl'
        ..selected.value = 'kxwsnptmqrvl';
      final RenderGraphCard card = await pumpCard(tester, one(), controller, appearance: appearance);
      await tester.pumpAndSettle();
      final List<(Symbol, List<dynamic>)> calls = paintCalls(card);
      final graph = GraphTheme.resolve(appearance);
      final rrect = RRect.fromRectAndRadius(card.cardRect, const Radius.circular(10));
      expect(rrects(calls), contains((rrect, graph.cardFill.toARGB32())));
      expect(rrects(calls), isNot(contains((rrect, graph.cardFillHover.toARGB32()))));
      expect(calls.where((call) => call.$1 == #drawOval), isEmpty);
      final BoxShadow neutral = ZsElevation.resolve(appearance).ringSelect.boxShadows.single;
      expect(neutral.color, isNot(ZsElevation.night.ringSelect.boxShadows.single.color));
      expect(rrects(calls).first, (rrect.inflate(neutral.spreadRadius), neutral.color.toARGB32()));
      final result = BoxHitTestResult();
      expect(card.hitTest(result, position: rectOf(card, GraphCardSlot.addBookmark).center), isFalse);
    });

    testWidgets('a drop target paints the drop border, ring and hover fill; clearing it repaints the normal look', (
      tester,
    ) async {
      final controller = GraphCardController(now: _now);
      final RenderGraphCard card = await pumpCard(tester, one(), controller);
      final rrect = RRect.fromRectAndRadius(card.cardRect, const Radius.circular(10));
      final int line = GraphTheme.night.dropTargetLine.toARGB32();
      final int ring = ZsElevation.night.ringDrop.boxShadows.first.color.toARGB32();
      final int fill = GraphTheme.night.cardFillHover.toARGB32();
      List<int> colors() => <int>[for (final (RRect _, int c) in rrects(paintCalls(card))) c];

      final Matcher noLine = isNot(contains(line));
      final List<int> before = colors();
      expect(before, noLine);
      controller.dropTarget.value = 'kxwsnptmqrvl';
      await tester.pump();
      final List<int> dropping = colors();
      expect(dropping, containsAll(<int>[line, ring]));
      expect(rrects(paintCalls(card)), contains((rrect, fill)));
      controller.dropTarget.value = null;
      await tester.pump();
      final List<int> cleared = colors();
      expect(cleared, noLine);
      expect(cleared, isNot(contains(ring)));
    });

    for (final reduce in <bool>[false, true]) {
      testWidgets(
        'reduce motion $reduce: the add circle ${reduce ? 'only fades, at scale 1' : 'fades and scales in'}',
        (
          tester,
        ) async {
          final controller = GraphCardController(now: _now);
          final RenderGraphCard card = await pumpCard(
            tester,
            one(),
            controller,
            appearance: ZsAppearance(reduceMotion: reduce),
          );
          controller.hovered.value = 'kxwsnptmqrvl';
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 40));
          final List<(Symbol, List<dynamic>)> calls = paintCalls(card);
          final scales = <double>[
            for (final (Symbol method, List<dynamic> args) in calls)
              if (method == #scale) args.first as double,
          ];
          final ovals = <Color>[
            for (final (Symbol method, List<dynamic> args) in calls)
              if (method == #drawOval) (args[1] as Paint).color,
          ];
          expect(ovals, isNotEmpty);
          expect(ovals.first.a, inExclusiveRange(0, 1), reason: 'mid-fade');
          final Iterable<double> affordance = scales.where((s) => s != 12 / 16);
          if (reduce) {
            expect(affordance.every((s) => s == 1), isTrue);
          } else {
            expect(affordance.any((s) => s > .85 && s < 1), isTrue);
          }
          await tester.pumpAndSettle();
        },
      );
    }

    testWidgets('the affordances fade out when the hover ends', (tester) async {
      final controller = GraphCardController(now: _now)..hovered.value = 'kxwsnptmqrvl';
      final RenderGraphCard card = await pumpCard(tester, one(), controller);
      await tester.pumpAndSettle();
      controller.hovered.value = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final ovals = <Color>[
        for (final (Symbol method, List<dynamic> args) in paintCalls(card))
          if (method == #drawOval) (args[1] as Paint).color,
      ];
      expect(ovals, hasLength(4), reason: 'the add-bookmark and add-tag circles, fill and border each; no •••');
      expect(ovals.first.a, inExclusiveRange(0, 1), reason: 'mid-fade');
      await tester.pumpAndSettle();
      expect(paintCalls(card).where((call) => call.$1 == #drawOval), isEmpty);
    });

    testWidgets('disabled actions paint the affordances at --disabled-opacity and ignore their taps', (tester) async {
      final controller = RecordingController()
        ..hovered.value = 'kxwsnptmqrvl'
        ..actionsEnabled.value = false;
      final RenderGraphCard card = await pumpCard(tester, one(), controller);
      await tester.pumpAndSettle();
      final ovals = <Color>[
        for (final (Symbol method, List<dynamic> args) in paintCalls(card))
          if (method == #drawOval) (args[1] as Paint).color,
      ];
      expect(ovals.first.a, closeTo(GraphTheme.night.cardFillHover.a * .4, 1e-6));
      await tester.tapAt(_at + rectOf(card, GraphCardSlot.addBookmark).center);
      expect(controller.calls, isEmpty);
    });
  });

  group('input and semantics', () {
    testWidgets(
      'the add circle reveals on hover, is hit in the overhang and keeps the hover; not hovered, a tap there misses',
      (tester) async {
        final controller = RecordingController();
        final RenderGraphCard card = await pumpCard(tester, one(), controller);
        final ValueNotifier<String?> hovered = controller.hovered;
        final Rect addSlot = rectOf(card, GraphCardSlot.addBookmark);
        final Offset add = _at + addSlot.center;
        expect(card.cardRect.contains(add - _at), isFalse, reason: 'in the overhang');
        await tester.tapAt(add);
        expect(controller.calls, isEmpty);

        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: _at + card.cardRect.center);
        addTearDown(mouse.removePointer);
        await tester.pump();
        expect(hovered.value, 'kxwsnptmqrvl');
        await mouse.moveTo(add);
        await tester.pump();
        expect(hovered.value, 'kxwsnptmqrvl', reason: 'on the add circle the card stays hovered');
        await mouse.down(add);
        await mouse.up();
        expect(controller.calls.single.$1, 'bookmarks');
        final Rect addSlotOnTap = rectOf(card, GraphCardSlot.addBookmark);
        expect(controller.calls.single.$3, (_at + addSlotOnTap.topLeft) & const Size(20, 20));
        await mouse.moveTo(const Offset(700, 500));
        await tester.pump();
        expect(hovered.value, 'kxwsnptmqrvl', reason: 'the hover intent keeps it for 140 ms');
        await tester.pump(graphHoverIntent);
        expect(hovered.value, isNull);
      },
      variant: macOS,
    );

    testWidgets('a right-click opens the menu at the pointer; a body tap selects; a pill tap opens the bookmarks', (
      tester,
    ) async {
      final controller = RecordingController();
      final RenderGraphCard card = await pumpCard(
        tester,
        one(refs: const <GraphRef>[GraphRef('main')]),
        controller,
      );
      final Offset body = _at + card.cardRect.center;
      await tester.tapAt(body, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
      expect(controller.calls.single, ('menu', 'kxwsnptmqrvl', Rect.fromLTWH(body.dx, body.dy, 0, 0)));
      await tester.tapAt(body);
      expect(controller.calls.last.$1, 'menu', reason: 'the double-click window is still open');
      await tester.pump(graphDoubleClickWindow);
      expect(controller.calls.last.$1, 'select');
      expect(controller.selected.value, 'kxwsnptmqrvl');
      final Rect legend = rectOf(card, GraphCardSlot.legend);
      await tester.tapAt(_at + legend.center);
      expect(controller.calls.last.$1, 'bookmarks');
      final Rect legendOnTap = rectOf(card, GraphCardSlot.legend);
      expect(controller.calls.last.$3, (_at + legendOnTap.topLeft) & legendOnTap.size);
    });

    testWidgets('one semantics node: the label, the selected flag, the identifier and the custom actions', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final controller = RecordingController()..selected.value = 'kxwsnptmqrvl';
      await pumpCard(
        tester,
        one(flags: _imm, refs: const <GraphRef>[GraphRef('main'), GraphRef('dev', synced: false)]),
        controller,
      );
      final Finder graphCard = find.byType(GraphCard);
      final SemanticsNode node = tester.getSemantics(graphCard);
      final SemanticsData data = node.getSemanticsData();
      expect(data.label, 'Immutable, feat: swipe gestures, kxwsnptm, Ralph, 40 minutes ago, Today');
      expect(data.identifier, 'graph-card-kxwsnptmqrvl');
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      expect(data.flagsCollection.isButton, isTrue);
      expect(
        <String>[for (final int id in data.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label!],
        unorderedEquals(<String>['Show menu', 'Bookmarks: main, dev*', 'Create or move a tag here']),
      );
      final RenderGraphCard card = tester.renderObject(graphCard);
      expect(node.rect, card.cardRect);

      await pumpCard(tester, one(), controller);
      final SemanticsNode plainNode = tester.getSemantics(graphCard);
      final SemanticsData plain = plainNode.getSemanticsData();
      expect(
        <String>[for (final int id in plain.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label!],
        // The actions come in id order, which depends on which test registered a label first.
        unorderedEquals(<String>['Show menu', 'Create or move a bookmark here', 'Create or move a tag here']),
      );

      await pumpCard(
        tester,
        one(
          refs: const <GraphRef>[GraphRef('main')],
          tags: const <GraphRef>[
            GraphRef('v1'),
            GraphRef('v2', remote: 'origin'),
          ],
        ),
        controller,
      );
      final SemanticsNode taggedNode = tester.getSemantics(graphCard);
      final SemanticsData tagged = taggedNode.getSemanticsData();
      expect(
        <String>[for (final int id in tagged.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label!],
        <String>['Show menu', 'Bookmarks: main', 'Tags: v1, v2@origin'],
      );

      await pumpCard(
        tester,
        one(
          refs: const <GraphRef>[GraphRef('fix/#123', synced: false)],
          tags: const <GraphRef>[GraphRef('v1#2')],
        ),
        controller,
      );
      final SemanticsData quoted = tester.getSemantics(graphCard).getSemanticsData();
      expect(
        <String>[for (final int id in quoted.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label!],
        unorderedEquals(<String>['Show menu', 'Bookmarks: fix/#123*', 'Tags: v1#2']),
        reason: 'no quotes',
      );

      await pumpCard(tester, one(root: true, flags: _imm, content: null), controller);
      final SemanticsNode rootNode = tester.getSemantics(graphCard);
      final SemanticsData root = rootNode.getSemanticsData();
      expect(root.label, startsWith('root(), '));
      expect(
        <String>[for (final int id in root.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label!],
        <String>['Show menu'],
      );
      semantics.dispose();
    });

    testWidgets('VoiceOver: Show menu opens the menu at the card, Tags: … the tag popover at the pill', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final controller = RecordingController();
      final RenderGraphCard card = await pumpCard(tester, one(tags: const <GraphRef>[GraphRef('v1')]), controller);
      final SemanticsNode node = tester.getSemantics(find.byType(GraphCard));
      int action(String label) => node.getSemanticsData().customSemanticsActionIds!.firstWhere(
        (id) => CustomSemanticsAction.getAction(id)!.label == label,
      );
      node.owner!.performAction(node.id, SemanticsAction.customAction, action('Show menu'));
      final (String, String, Rect) menuCall = controller.calls.last;
      expect(menuCall, ('menu', 'kxwsnptmqrvl', (_at + card.cardRect.topLeft) & card.cardRect.size));
      node.owner!.performAction(node.id, SemanticsAction.customAction, action('Tags: v1'));
      final Rect pill = rectOf(card, GraphCardSlot.tagLegend);
      final (String, String, Rect) tagsCall = controller.calls.last;
      expect(tagsCall, ('tags', 'kxwsnptmqrvl', (_at + pill.topLeft) & pill.size));
      semantics.dispose();
    });
  });

  group('in the viewport', () {
    testWidgets('hover A, then B, selection A → B and a minute tick build no card; only changed dates lay out', (
      tester,
    ) async {
      final RecordedGraphLayout layout = handLayout(
        const <(String, int, int)>[('a', 1, 0), ('b', 1, 1), ('c', 0, 0)],
        timestamps: const <int?>[_now - 30000, _now - 3 * _day, _now - 3 * _day],
        contents: const <GraphCommitContent?>[_content, _content, _content],
      );
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      final host = Host(layout, controller);
      await host.pump(tester);
      host.builds = 0;
      final RenderGraphCard a = host.render(tester, 'a');
      final RenderGraphCard b = host.render(tester, 'b');
      final RenderGraphCard c = host.render(tester, 'c');

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(790, 590));
      addTearDown(mouse.removePointer);
      final ValueNotifier<String?> hovered = controller.hovered;
      await mouse.moveTo(host.rectOf(0).center);
      expect(hovered.value, 'a');
      expect(a.debugNeedsPaint, isTrue);
      expect(b.debugNeedsPaint || c.debugNeedsPaint, isFalse);
      await tester.pumpAndSettle();
      await mouse.moveTo(host.rectOf(1).center);
      expect(hovered.value, 'b');
      expect(a.debugNeedsPaint && b.debugNeedsPaint, isTrue);
      expect(c.debugNeedsPaint, isFalse);
      await tester.pumpAndSettle();
      expect(host.builds, 0);

      controller.selected.value = 'a';
      await tester.pump();
      controller.selected.value = 'b';
      await tester.pump();
      expect(host.builds, 0);

      controller.now.value += 60000;
      expect(a.debugNeedsLayout, isTrue, reason: '"now" → "1m"');
      expect(b.debugNeedsLayout || c.debugNeedsLayout, isFalse, reason: '"3d" stays');
      await tester.pump();
      expect(host.builds, 0);
    }, variant: macOS);

    testWidgets('a mouse drag that starts 5 px above a card pans the canvas', (tester) async {
      final RecordedGraphLayout layout = chainLayout(60);
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      final host = Host(layout, controller);
      await host.pump(tester);
      host.v.jumpTo(300);
      host.h.jumpTo(300);
      await tester.pump();
      // A card fully on screen, not under the pill (it has no refs): 5 px above its top centre.
      final int node =
          <int>[
            for (var i = 0; i < layout.nodeCount; i++) i,
          ].firstWhere(
            (i) => (const Offset(300, 300) & const Size(800, 600)).deflate(40).contains(host.rectOf(i).topCenter),
          );
      final Offset start = host.rectOf(node).topCenter - const Offset(300, 305);
      final TestGesture drag = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(-30, -30));
      await drag.moveBy(const Offset(-30, -30));
      await drag.up();
      await tester.pump();
      final Matcher pastStart = greaterThan(300);
      expect(host.h.offset, pastStart);
      expect(host.v.offset, pastStart);
      expect(controller.selected.value, isNull);
    }, variant: macOS);

    /// A node of [layout] whose card is fully on screen at scroll 0.
    int onScreen(Host host) =>
        <int>[
          for (var i = 0; i < host.layout.nodeCount; i++) i,
        ].firstWhere((i) {
          final Rect screen = (Offset.zero & surface).deflate(40);
          final Rect card = host.rectOf(i);
          return screen.contains(card.bottomRight + const Offset(0, 11)) &&
              screen.contains(card.topRight - const Offset(0, 11));
        });

    testWidgets('a viewport card: its box is the inflated card rect, and a right-click reaches openMenu', (
      tester,
    ) async {
      final RecordedGraphLayout layout = chainLayout(60, cols: 2);
      final controller = RecordingController();
      addTearDown(controller.dispose);
      final host = Host(layout, controller);
      await host.pump(tester);
      final int node = onScreen(host);
      final RenderGraphCard card = host.render(tester, layout.keyOf(node));
      expect(card.size, const Size(240 + 22, 62 + 22));
      expect(card.localToGlobal(card.cardRect.topLeft) & card.cardRect.size, host.rectOf(node));

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: host.rectOf(node).center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(controller.hovered.value, layout.keyOf(node));
      final Offset at = host.rectOf(node).center;
      await tester.tapAt(at, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
      expect(controller.calls.last, ('menu', layout.keyOf(node), Rect.fromLTWH(at.dx, at.dy, 0, 0)));
      expect(card.debugSlots.map((slot) => slot.kind), isNot(contains(GraphCardSlot.tagLegend)));
    }, variant: macOS);

    testWidgets('a press on the overhang half of the add circle never arms the pan', (tester) async {
      // Two columns: a card fully on screen at scroll 0, and the plane scrolls vertically.
      final RecordedGraphLayout layout = chainLayout(60, cols: 2);
      final controller = RecordingController();
      addTearDown(controller.dispose);
      final host = Host(layout, controller);
      await host.pump(tester);
      final int node = onScreen(host);
      final RenderGraphCard card = host.render(tester, layout.keyOf(node));
      final ScrollController h = host.h;
      final ScrollController v = host.v;
      final Rect nodeRect = host.rectOf(node);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: nodeRect.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      // The upper half of the add circle: outside the card rect, in the overhang.
      final Offset above = card.localToGlobal(rectOf(card, GraphCardSlot.addBookmark).center - const Offset(0, 5));
      expect(nodeRect.contains(above), isFalse);
      await mouse.moveTo(above);
      await tester.pump();

      // 3 px is past the mouse's pan slop (2 px): an armed pan would scroll.
      await mouse.down(above);
      await mouse.moveBy(const Offset(3, 3));
      await mouse.up();
      await tester.pump();
      expect(Offset(h.offset, v.offset), Offset.zero);

      // Within the drag threshold (4 px) the press opens the popover, still without a scroll.
      await mouse.moveTo(above);
      await mouse.down(above);
      await mouse.moveBy(const Offset(-1, 0));
      await mouse.up();
      await tester.pump();
      expect(Offset(h.offset, v.offset), Offset.zero);
      expect(controller.calls.last.$1, 'bookmarks');
    }, variant: macOS);

    testWidgets('a click that wobbles up to the drag threshold (4 px) still clicks; past it nothing opens or pans', (
      tester,
    ) async {
      final RecordedGraphLayout layout = chainLayout(60, cols: 2);
      final controller = RecordingController();
      addTearDown(controller.dispose);
      final host = Host(layout, controller);
      await host.pump(tester);
      final int node = onScreen(host);
      final RenderGraphCard card = host.render(tester, layout.keyOf(node));
      final Rect nodeRect = host.rectOf(node);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: nodeRect.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      final Offset add = card.localToGlobal(rectOf(card, GraphCardSlot.addBookmark).center);

      Future<void> press(Offset at, Offset wobble) async {
        await mouse.moveTo(at);
        await tester.pump();
        await mouse.down(at);
        await mouse.moveBy(wobble);
        await mouse.up();
        await tester.pump();
      }

      for (final (Offset at, String call) in <(Offset, String)>[(add, 'bookmarks')]) {
        for (final wobble in const <Offset>[Offset(2, 0), Offset(0, -3), Offset(-2, 2)]) {
          controller.calls.clear();
          await press(at, wobble);
          expect(controller.calls.map((c) => c.$1), <String>[call], reason: '$call after a $wobble wobble');
          expect(Offset(host.h.offset, host.v.offset), Offset.zero);
        }
        controller.calls.clear();
        await press(at, const Offset(5, 0));
        expect(controller.calls, isEmpty, reason: 'past the threshold nothing opens ($call)');
        expect(Offset(host.h.offset, host.v.offset), Offset.zero, reason: 'nor pans');
      }

      // Empty canvas still pans by a short move: between the two columns, beside the card.
      final Offset canvas = nodeRect.centerRight + const Offset(28, 0);
      expect(card.hitTest(BoxHitTestResult(), position: card.globalToLocal(canvas)), isFalse);
      await press(canvas, const Offset(-5, -5));
      expect(Offset(host.h.offset, host.v.offset), isNot(Offset.zero));
      expect(controller.calls, isEmpty);
      // The hover intent's timer runs out before the test ends.
      await tester.pump(graphHoverIntent);
    }, variant: macOS);

    testWidgets('a hovered card that leaves the viewport gives its hover back', (tester) async {
      final RecordedGraphLayout layout = chainLayout(60, cols: 2);
      final controller = RecordingController();
      addTearDown(controller.dispose);
      final host = Host(layout, controller);
      await host.pump(tester);
      final String key = layout.keyOf(onScreen(host));
      // No pointer: the unmounted card gets no onExit, so only its detach can clear the key.
      controller.hovered.value = key;
      await tester.pump();
      host.v.jumpTo(host.v.position.maxScrollExtent);
      await tester.pump();
      expect(
        find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key, skipOffstage: false),
        findsNothing,
      );
      await tester.pump();
      expect(controller.hovered.value, isNull);
    });
  });

  group('the minute tick', () {
    testWidgets('the label speaks the new relative time, and a crossed midnight updates the day label', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      String label() => tester.getSemantics(find.byType(GraphCard)).label;
      var controller = GraphCardController(now: _now);
      await pumpCard(tester, one(ts: _now - 30000), controller);
      final String labelNow = label();
      expect(labelNow, endsWith(', now, Today'));
      controller.now.value += 60000;
      await tester.pump();
      final String labelMinuteLater = label();
      expect(labelMinuteLater, endsWith(', 1 minute ago, Today'));

      // Sep 28 23:59:30 → Sep 29 00:00:30: Sep 27 is no longer "Yesterday", and its calendar days move with it.
      const int lateNight = _now + 12 * _hour - 30000;
      controller = GraphCardController(now: lateNight);
      await pumpCard(tester, one(ts: _now - 23 * _hour), controller);
      final String labelBeforeMidnight = label();
      expect(labelBeforeMidnight, endsWith(', 1 day ago, Yesterday'));
      controller.now.value += 60000;
      await tester.pump();
      final String labelAfterMidnight = label();
      expect(labelAfterMidnight, endsWith(', 2 days ago, Sep 27'));
      semantics.dispose();
    });
  });

  group('Story 10.6: click, double-click, hover intent, hover areas', () {
    RecordedGraphLayout threeCards() => handLayout(
      const <(String, int, int)>[('a', 1, 0), ('b', 1, 1), ('root', 0, 0)],
      edges: const <(int, int)>[(0, 2), (1, 2)],
      root: 2,
      flags: const <int>[0, _imm, _imm],
      contents: const <GraphCommitContent?>[_content, _content, null],
    );

    testWidgets('a click selects only after 220 ms; A then B selects B and builds no card', (tester) async {
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      final host = Host(threeCards(), controller);
      await host.pump(tester);
      host.builds = 0;
      final ValueNotifier<String?> selected = controller.selected;
      await tester.tapAt(host.rectOf(0).center);
      await tester.pump(graphDoubleClickWindow - const Duration(milliseconds: 1));
      expect(selected.value, isNull, reason: 'not before the double-click window passed');
      await tester.pump(const Duration(milliseconds: 1));
      expect(selected.value, 'a');
      await tester.tapAt(host.rectOf(1).center);
      await tester.pump(graphDoubleClickWindow);
      expect(selected.value, 'b');
      expect(host.builds, 0);
    });

    testWidgets('a double-click edits a mutable card once and selects nothing; immutable and root do nothing', (
      tester,
    ) async {
      final edits = <String>[];
      final controller = GraphCardController(now: _now)..onEdit = edits.add;
      addTearDown(controller.dispose);
      final host = Host(threeCards(), controller);
      await host.pump(tester);
      for (final node in <int>[0, 1, 2]) {
        final Offset centre = host.rectOf(node).center;
        await tester.tapAt(centre);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tapAt(centre);
        await tester.pump(graphDoubleClickWindow);
      }
      expect(edits, <String>['a']);
      expect(controller.selected.value, isNull);
    });

    testWidgets('leaving clears the hover 140 ms later; re-entering within it keeps it', (tester) async {
      final controller = GraphCardController(now: _now);
      addTearDown(controller.dispose);
      final host = Host(threeCards(), controller);
      await host.pump(tester);
      final ValueNotifier<String?> hovered = controller.hovered;
      final Offset aCentre = host.rectOf(0).center;
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: aCentre);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(hovered.value, 'a');
      expect(controller.hoverArea.value?.part, GraphCardHoverPart.body);
      await mouse.moveTo(const Offset(790, 590));
      await tester.pump(const Duration(milliseconds: 100));
      await mouse.moveTo(aCentre);
      await tester.pump(graphHoverIntent);
      expect(hovered.value, 'a', reason: 're-entered within the intent');
      await mouse.moveTo(const Offset(790, 590));
      await tester.pump(graphHoverIntent - const Duration(milliseconds: 1));
      expect(hovered.value, 'a');
      await tester.pump(const Duration(milliseconds: 1));
      expect(hovered.value, isNull);
      expect(controller.hoverArea.value, isNull);

      controller.hoverEnabled = false;
      await mouse.moveTo(host.rectOf(1).center);
      await tester.pump();
      expect(hovered.value, isNull, reason: 'hover is off');
    }, variant: macOS);

    testWidgets('the hover area names the bookmark control, the tag pill and the +N tag with their tooltips', (
      tester,
    ) async {
      final controller = GraphCardController(now: _now);
      final RenderGraphCard card = await pumpCard(
        tester,
        one(
          workingCopy: true,
          workspaces: const <String>['default', 'ci', 'docs', 'release', 'scratch'],
          workspaceName: 'default',
          refs: const <GraphRef>[GraphRef('main'), GraphRef('fix/#123', synced: false)],
          tags: const <GraphRef>[GraphRef('v1'), GraphRef('v1#2')],
        ),
        controller,
      );
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at + card.cardRect.center);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(controller.hoverArea.value, (
        part: GraphCardHoverPart.body,
        rect: Offset.zero & card.cardRect.size,
        tooltip: null,
      ));
      Future<GraphCardHoverArea?> at(Offset local) async {
        await mouse.moveTo(_at + local);
        await tester.pump();
        return controller.hoverArea.value;
      }

      final Rect tagLegend = rectOf(card, GraphCardSlot.tagLegend);
      final GraphCardHoverArea? tags = await at(tagLegend.center);
      expect(tags?.part, GraphCardHoverPart.tags);
      expect(tags?.tooltip, 'Tags: v1, v1#2');
      final Rect tagLegendHovered = rectOf(card, GraphCardSlot.tagLegend);
      expect(tags?.rect, tagLegendHovered.shift(-card.cardRect.topLeft));
      final GraphCardHoverArea? legend = await at(rectOf(card, GraphCardSlot.legend).center);
      expect(legend?.part, GraphCardHoverPart.bookmarks);
      expect(legend?.tooltip, 'Bookmarks: main, fix/#123*');
      final GraphCardHoverArea? tag = await at(rectOf(card, GraphCardSlot.moreTag).center);
      expect(tag?.part, GraphCardHoverPart.moreTag);
      final int folded = int.parse(textOf(card, GraphCardSlot.moreTag)!.substring(1));
      final others = <String>['ci', 'docs', 'release', 'scratch'];
      expect(tag?.tooltip, others.sublist(others.length - folded).join(', '));
      await mouse.moveTo(const Offset(790, 590));
      await tester.pump(graphHoverIntent);
      controller.dispose();
    }, variant: macOS);
  });
}

/// A card controller at [_now], disposed when the test ends.
GraphCardController _cardController() {
  final controller = GraphCardController(now: _now);
  addTearDown(controller.dispose);
  return controller;
}
