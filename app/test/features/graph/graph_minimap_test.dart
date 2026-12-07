// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_day_axis.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_metrics.dart';
import 'package:zanshin/src/features/graph/graph_minimap.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/minimap_raster_input.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/vertical_layout.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

const _dayMs = 86400000;
final _noon = DateTime.utc(2026, 10, 30, 12);
final int _today = DateTime.utc(2026, 10, 30).millisecondsSinceEpoch;

void main() {
  setUpIconRegistry();

  group('labels and the day lookup', () {
    final AppLocalizations strings = platformStrings();
    String day(int ms) => graphDayLabel(strings, ms, nowMs: _noon.millisecondsSinceEpoch, utcOffsetMinutes: 0);

    test('Free: one label per day bucket at its label y; the pill day changes where a label passes the centre', () {
      final GraphLayout layout = handLayout(
        <(String, int, int)>[('a', 32, 0), ('b', 16, 0), ('c', 0, 0)],
        edges: <(int, int)>[(0, 1), (1, 2)],
        unit: 16,
        buckets: <(int, int, int)>[(_today - 5 * _dayMs, 0, 0), (_today - _dayMs, 16, 16), (_today, 32, 32)],
      );
      final rows = UniformRows(layout, GraphMetrics());
      final axis = GraphDayAxis.of(layout, rows);
      final MinimapLabels labels = minimapLabels(
        layout,
        rows,
        strings: strings,
        nowMs: _noon.millisecondsSinceEpoch,
      );
      expect(labels.free, isTrue);
      expect(labels.texts, <String>[strings.dayToday, strings.dayYesterday, day(_today - 5 * _dayMs)]);
      expect(labels.ys, <double>[axis.labelYs[2], axis.labelYs[1], axis.labelYs.first]);

      final double yesterday = labels.ys[1];
      final String fiveDaysAgo = day(_today - 5 * _dayMs);
      expect(minimapDayAt(labels, labels.ys.first - 100), strings.dayToday);
      expect(minimapDayAt(labels, yesterday + 1), strings.dayYesterday);
      expect(minimapDayAt(labels, yesterday + 1.01), fiveDaysAgo);
      expect(minimapDayAt(labels, labels.ys[2] + 500), fiveDaysAgo, reason: 'below the last: the last');
    });

    test(
      'Free: the year boundaries top-down, every day labelled; Compact: a boundary between two labels\' years',
      () {
        int at(int y, int m, int d) => DateTime.utc(y, m, d).millisecondsSinceEpoch;
        // Mar 1 and May 2 lie a shortened stretch (24 units) apart.
        final int may2 = at(2025, 5, 2);
        final int mar1 = at(2023, 3, 1);
        final int feb1 = at(2023, 2, 1);
        final GraphLayout free = handLayout(
          const <(String, int, int)>[('c', 64, 0), ('b', 40, 0), ('a', 16, 0)],
          unit: 16,
          timestamps: <int?>[may2, mar1, feb1],
          buckets: <(int, int, int)>[(feb1, 16, 16), (mar1, 40, 40), (may2, 64, 64)],
        );
        final rows = UniformRows(free, GraphMetrics());
        final MinimapLabels labels = minimapLabels(free, rows, strings: strings, nowMs: _noon.millisecondsSinceEpoch);
        expect(labels.nowYear, 2026);
        expect(labels.years.map((y) => (y.year, y.below)), <(int, int?)>[(2025, 2023), (2023, null)]);
        expect(labels.years.first.y, lessThan(labels.years.last.y), reason: 'ascending y');
        expect(labels.yearTexts, <int, String>{2025: '2025', 2023: '2023'});
        final String may2Label = day(may2);
        expect(labels.texts, <String>[may2Label, day(mar1), day(feb1)]);
        final double card = rows.top(free.indexOfKey('c')!) + GraphMetrics().cardHeight / 2;
        expect(minimapDayAt(labels, card), may2Label);

        final GraphLayout compact = handLayout(
          const <(String, int, int)>[('c', 2, 0), ('b', 1, 0), ('a', 0, 0)],
          edges: const <(int, int)>[(0, 1), (1, 2)],
          timestamps: <int?>[at(2024, 1, 2), at(2023, 12, 30), at(2023, 12, 29)],
        );
        final compactRows = UniformRows(compact, GraphMetrics());
        final MinimapLabels c = minimapLabels(
          compact,
          compactRows,
          strings: strings,
          nowMs: _noon.millisecondsSinceEpoch,
        );
        expect(c.years.map((y) => (y.year, y.below)), <(int, int?)>[(2024, 2023), (2023, null)]);
        expect(c.years.first.y, (c.ys.first + c.ys[1]) / 2);
      },
    );

    test('the source\'s card width follows a published frame and returns to 134 after a retract', () async {
      final GraphLayout layout = _chain(30);
      final metrics = GraphMetrics();
      final vertical = ScrollController();
      addTearDown(vertical.dispose);
      final source = GraphMinimapSource();
      addTearDown(source.dispose);
      final ValueListenable<double> cardWidth = source.cardWidth;
      expect(cardWidth.value, 134);
      source.publish(
        GraphMinimapFrame(
          layout: layout,
          rows: UniformRows(layout, metrics),
          metrics: metrics,
          geometry: null,
          insets: EdgeInsets.zero,
          vertical: vertical,
          horizontal: vertical,
        ),
      );
      final (double x0, double x1) = source.extent;
      expect(cardWidth.value, MinimapSize.of(x1 - x0).card);
      expect(cardWidth.value, greaterThan(134));
      source.retract(vertical);
      await Future<void>.delayed(Duration.zero);
      expect(source.frame, isNull);
      expect(cardWidth.value, 134);
    });

    test('a disposed source keeps no graph', () {
      final GraphLayout layout = _chain(30);
      final metrics = GraphMetrics();
      final vertical = ScrollController();
      addTearDown(vertical.dispose);
      final source = GraphMinimapSource()
        ..publish(
          GraphMinimapFrame(
            layout: layout,
            rows: UniformRows(layout, metrics),
            metrics: metrics,
            geometry: null,
            insets: EdgeInsets.zero,
            vertical: vertical,
            horizontal: vertical,
          ),
        );
      expect(source.frame, isNotNull);
      source.dispose();
      expect(source.frame, isNull);
    });

    test('the size: graph part clamp(span · 0.04 + 16, 60, 160), strip 58 + it, card + 16, kx at most 0.04', () {
      expect(MinimapSize.of(0).card, 134, reason: 'the token without a graph');
      expect(MinimapSize.of(0).kx, 0);
      final mid = MinimapSize.of(2000);
      expect(mid.graph, 96);
      expect(mid.strip, 154);
      expect(mid.card, 170);
      expect(mid.kx, .04);
      final wide = MinimapSize.of(10000);
      expect(wide.graph, 160);
      expect(wide.card, 234);
      expect(wide.kx, closeTo(144 / 10000, 1e-12), reason: 'squeezed once the graph part is full');
      expect(MinimapSize.of(100).graph, 60);
      expect(MinimapSize.of(100).kx, .04);
    });

    test('Compact: a label only where a row is older than the last label; the root and a ts-less node give none', () {
      final int ten = _today + 10 * 3600000;
      final GraphLayout layout = handLayout(
        <(String, int, int)>[('a', 4, 0), ('b', 3, 0), ('c', 3, 1), ('d', 2, 0), ('e', 1, 0), ('root', 0, 0)],
        edges: <(int, int)>[(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (4, 5)],
        root: 5,
        timestamps: <int?>[ten, ten - _dayMs, ten, null, ten - _dayMs, ten - 3 * _dayMs],
      );
      final metrics = GraphMetrics();
      final rows = UniformRows(layout, metrics);
      final MinimapLabels labels = minimapLabels(
        layout,
        rows,
        strings: strings,
        nowMs: _noon.millisecondsSinceEpoch,
      );
      expect(labels.free, isFalse);
      expect(labels.texts, <String>[strings.dayToday, strings.dayYesterday]);
      expect(labels.ys, <double>[rows.topOfRow(4) + metrics.cardHeight / 2, rows.topOfRow(1) + metrics.cardHeight / 2]);

      expect(minimapDayAt(labels, labels.ys.first - 50), strings.dayToday, reason: 'above the first: the first');
      expect(minimapDayAt(labels, labels.ys[1] - 1.01), strings.dayToday);
      expect(minimapDayAt(labels, labels.ys[1] - 1), strings.dayYesterday);
      expect(minimapDayAt(MinimapLabels.empty, 0), isNull);
    });
  });

  group('GraphMinimap in the shell', () {
    late ScriptedGraphSource source;
    late GraphViewModel model;
    late _Recorder shell;
    var runs = 0;
    var hold = false;
    final held = <(MinimapRasterInput, Completer<Uint8List>)>[];

    MinimapRasterInput? lastInput;

    Future<Uint8List> runner(MinimapRasterInput input) async {
      runs++;
      lastInput = input;
      if (hold) {
        final completer = Completer<Uint8List>();
        held.add((input, completer));
        return completer.future;
      }
      return rasterMinimap(input);
    }

    Widget host({bool graph = true}) => shellHost(
      ListenableBuilder(
        listenable: model,
        builder: (context, _) => FloatingShell(
          controller: shell,
          graph: graph ? GraphView(model: model) : null,
          minimap: GraphMinimap(model: model, runRaster: runner),
          minimapWidth: model.minimapSource.cardWidth,
        ),
      ),
    );

    Future<void> pump(WidgetTester tester, {int rows = 200, ValueGetter<GraphLayout>? layout}) async {
      runs = 0;
      held.clear();
      useShellWindow(tester);
      source = ScriptedGraphSource(respond: (_) => layout?.call() ?? _chain(rows));
      model = GraphViewModel()..init(source, clock: () => _noon);
      shell = _Recorder();
      await tester.pumpWidget(host());
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      // The calm timers of the reports.
      await tester.pump(const Duration(seconds: 2));
      model.dispose();
      shell.dispose();
    }

    Rect strip(WidgetTester tester) => minimapStripInset.deflateRect(tester.getRect(find.byType(GraphMinimap)));

    /// The vertical offset a press at strip y [sy] jumps to (graph-view.jsx:505-508).
    double jumpTarget(WidgetTester tester, double sy) {
      final GraphMinimapFrame frame = model.minimapSource.frame!;
      final EdgeInsets insets = frame.insets;
      final double k = strip(tester).height / (frame.rows.contentHeight + insets.top + insets.bottom);
      final ScrollPosition position = frame.vertical.position;
      return (sy / k - (insets.top + (position.viewportDimension - insets.top - insets.bottom) / 2)).clamp(
        0,
        position.maxScrollExtent,
      );
    }

    testWidgets(
      'the card sits at right 12 from the chrome top to 12 above the bottom, as wide as the columns ask; the canvas '
      'publishes its frame',
      (
        tester,
      ) async {
        await pump(tester);
        await tester.pumpAndSettle();
        final GraphMinimapFrame frame = model.minimapSource.frame!;
        final (double x0, double x1) = model.minimapSource.extent;
        final double card = MinimapSize.of(x1 - x0).card;
        expect(model.minimapSource.cardWidth.value, card);
        expect(card, greaterThan(134), reason: 'six columns widen the graph part');
        const ZsMetrics metrics = ZsMetrics.standard;
        final Rect rect = tester.getRect(find.byType(GraphMinimap));
        expect(rect.left, closeTo(1440 - 12 - card, 1e-9));
        expect(rect.right, 1440 - 12);
        expect(rect.top, metrics.chromeTop);
        expect(rect.bottom, 900 - 12);
        expect(strip(tester).width, closeTo(MinimapSize.of(x1 - x0).strip, 1e-9));
        expect(frame.layout, same(model.layout));
        expect(frame.geometry, isNotNull);
        expect(runs, 1);
        await finish(tester);
      },
    );

    testWidgets('a press and a drag jump vertically only, select nothing and feed calm scrolling', (tester) async {
      await pump(tester);
      final GraphMinimapFrame frame = model.minimapSource.frame!;
      final double horizontal = frame.horizontal.offset;
      final String? selected = model.selected;
      final Rect s = strip(tester);

      final TestGesture gesture = await tester.startGesture(
        s.topLeft + const Offset(80, 120),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      final ScrollController vertical = frame.vertical;
      expect(vertical.offset, closeTo(jumpTarget(tester, 120), 1e-6));
      expect(shell.reported, <double>[40]);
      await gesture.moveTo(s.topLeft + const Offset(80, 500));
      await tester.pump();
      expect(vertical.offset, closeTo(jumpTarget(tester, 500), 1e-6));
      expect(shell.reported, <double>[40, 40]);
      await gesture.moveTo(s.topLeft + const Offset(80, 100000));
      await tester.pump();
      expect(vertical.offset, vertical.position.maxScrollExtent, reason: 'clamped');
      await gesture.up();
      await tester.pump();
      expect(frame.horizontal.offset, horizontal);
      expect(model.selected, selected);
      await finish(tester);
    });

    testWidgets('behind a failed load the strip is dimmed and scrolls nothing until a load lands', (tester) async {
      await pump(tester);
      final ScrollController vertical = model.minimapSource.frame!.vertical;
      final double before = vertical.offset;
      // The strip and the day pills above it.
      List<double> dim() => tester
          .widgetList<Opacity>(find.descendant(of: find.byType(GraphMinimap), matching: find.byType(Opacity)))
          .map((o) => o.opacity)
          .toList();
      Future<void> press() async {
        await tester.tapAt(strip(tester).topLeft + const Offset(80, 500), kind: PointerDeviceKind.mouse);
        await tester.pump();
      }

      source.respond = (_) => throw const ZanshinFfiException('jj.config_error', 'broken');
      model.reload();
      await tester.pump();
      await tester.pump();
      await press();
      expect(vertical.offset, before);
      expect(dim(), <double>[ZsMetrics.standard.disabledOpacity, ZsMetrics.standard.disabledOpacity]);

      source.respond = (_) => _chain(200);
      model.reload();
      await tester.pump();
      await tester.pump();
      await press();
      expect(vertical.offset, isNot(before));
      expect(dim(), <double>[1, 1]);
      await finish(tester);
    });

    testWidgets('the wheel over the strip scrolls both axes by its delta and reports it', (tester) async {
      await pump(tester);
      final GraphMinimapFrame frame = model.minimapSource.frame!;
      final ScrollController horizontal = frame.horizontal..jumpTo(0);
      final ScrollController vertical = frame.vertical;
      final v0 = Offset(horizontal.offset, vertical.offset);
      final pointer = TestPointer(9, PointerDeviceKind.mouse, 9);
      await tester.sendEventToBinding(pointer.hover(strip(tester).center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(30, 50)));
      await tester.pump();
      expect(Offset(horizontal.offset, vertical.offset), v0 + const Offset(30, 50));
      expect(shell.reported.last, 80);
      await tester.sendEventToBinding(pointer.removePointer());
      await finish(tester);
    });

    testWidgets('scrolling and a selection change never re-raster; a strip resize re-rasters once', (tester) async {
      await pump(tester);
      final GraphMinimapFrame frame = model.minimapSource.frame!;
      expect(runs, 1);
      for (var i = 0; i < 240; i++) {
        frame.vertical.jumpTo(frame.vertical.offset + 3);
        await tester.pump();
      }
      expect(runs, 1, reason: 'a 240-frame scroll rasters nothing');

      model.select('r120');
      await tester.pump();
      await tester.pump();
      expect(runs, 1, reason: 'the selection is overlay only');

      tester.view.physicalSize = const Size(1440, 800);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(runs, 2);
      await finish(tester);
    });

    testWidgets('a key change while a raster runs: the stale result is dropped, the latest key rasters once after it', (
      tester,
    ) async {
      hold = true;
      addTearDown(() => hold = false);
      await pump(tester);
      expect(held, hasLength(1));
      final int first = held.single.$1.height;

      tester.view.physicalSize = const Size(1440, 800);
      await tester.pump();
      tester.view.physicalSize = const Size(1440, 700);
      await tester.pump();
      expect(runs, 1, reason: 'one raster in flight');

      held.single.$2.complete(rasterMinimap(held.single.$1));
      await tester.pump();
      expect(runs, 2, reason: 'the two resizes coalesce into one raster');
      final int latest = held.last.$1.height;
      expect(latest, lessThan(first));
      expect(latest, (strip(tester).height * tester.view.devicePixelRatio).round(), reason: 'the latest');

      tester.view.physicalSize = const Size(1440, 600);
      await tester.pump();
      expect(runs, 2);
      held.last.$2.completeError(StateError('boom'));
      await tester.pump();
      final Matcher stateError = isA<StateError>();
      expect(tester.takeException(), stateError, reason: 'a failed raster is reported');
      expect(runs, 3, reason: 'a key requested while the failed raster ran still rasters');
      held.last.$2.completeError(StateError('boom again'));
      await tester.pump();
      expect(tester.takeException(), stateError);
      expect(runs, 3, reason: 'a failed key is not retried');
      await finish(tester);
    });

    testWidgets('the canvas going away retracts its frame; the minimap shows an empty card', (tester) async {
      await pump(tester);
      final GraphMinimapSource source = model.minimapSource;
      expect(source.frame, isNotNull);
      await tester.pumpWidget(host(graph: false));
      await tester.pump();
      expect(source.frame, isNull);
      expect(find.byType(GraphMinimap), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('the overlay paints the band, the selection and @ dots and the connector at the mapped places', (
      tester,
    ) async {
      await pump(tester);
      model.select('r120');
      final GraphMinimapFrame frame = model.minimapSource.frame!;
      frame.vertical.jumpTo(frame.vertical.position.maxScrollExtent / 3);
      await tester.pump();

      final Rect s = strip(tester);
      final EdgeInsets insets = frame.insets;
      final double k = s.height / (frame.rows.contentHeight + insets.top + insets.bottom);
      final GraphLayout layout = frame.layout;
      final GraphMetrics metrics = frame.metrics;
      double cx(int node) => metrics.x(layout.colOf(node)) + metrics.cardWidth / 2;
      final xs = <double>[for (var n = 0; n < layout.nodeCount; n++) cx(n)];
      final double x0 = xs.reduce(math.min);
      final double x1 = xs.reduce(math.max);
      final double gw = ((x1 - x0) * .04 + 16).clamp(60, 160);
      final double w = 58 + gw;
      final double kx = math.min(.04, (gw - 16) / (x1 - x0));
      Offset at(String key) {
        final int node = layout.indexOfKey(key)!;
        return Offset(w - 4 - (x1 - cx(node)) * kx, (frame.rows.top(node) + metrics.cardHeight / 2 + insets.top) * k);
      }

      final ScrollPosition position = frame.vertical.position;
      final double vTop = (position.pixels + insets.top) * k;
      final double vBot = (position.pixels + position.viewportDimension - insets.bottom) * k;
      final Finder minimap = find.byType(GraphMinimap);
      final ZsColors colors = ZsColors.of(tester.element(minimap));
      final RenderObject paint = tester.renderObject(
        find.descendant(of: minimap, matching: find.byType(CustomPaint)).first,
      );
      final Offset selectedDot = at('r120');
      final Offset workingCopyDot = at('r100');
      expect(
        paint,
        paints
          ..rrect(
            rrect: RRect.fromRectAndRadius(Rect.fromLTWH(60, vTop, w - 58 + 2, vBot - vTop), const Radius.circular(4)),
            color: colors.flHover,
          )
          ..circle(x: selectedDot.dx, y: selectedDot.dy, radius: 3.2, color: colors.accentLine)
          ..circle(x: workingCopyDot.dx, y: workingCopyDot.dy, radius: 3.2, color: colors.co)
          ..line(p1: Offset(minimapSplit, (vTop + vBot) / 2), p2: Offset(w, (vTop + vBot) / 2)),
      );
      await finish(tester);
    });

    testWidgets(
      'a day pill wider than the label column reaches out of the card: its layer sits above the clipping glass',
      (
        tester,
      ) async {
        await pump(tester);
        final Finder minimap = find.byType(GraphMinimap);
        final ZsColors colors = ZsColors.of(tester.element(minimap));
        final pills = <(Rect, Element)>[];
        for (final Element element in find.descendant(of: minimap, matching: find.byType(CustomPaint)).evaluate()) {
          expect(
            element.renderObject,
            paints..everything((method, arguments) {
              // The pill's fill; a Paint keeps its colour as 32-bit ARGB.
              if (method == #drawRRect && (arguments[1] as Paint).color.toARGB32() == colors.flBgSolid.toARGB32()) {
                pills.add(((arguments.first as RRect).outerRect, element));
              }
              return true;
            }),
          );
        }
        expect(pills, isNotEmpty);
        expect(pills.any((p) => p.$1.left < 0), isTrue, reason: 'the label is wider than the label column');
        for (final (Rect rect, Element element) in pills) {
          expect(rect.right, minimapSplit, reason: 'every pill ends at the label column: $rect');
          expect(
            find.ancestor(
              of: find.byElementPredicate((e) => identical(e, element)),
              matching: find.descendant(
                of: minimap,
                matching: find.byWidgetPredicate((w) => w is ClipRRect || w is ClipRect || w is ClipPath),
              ),
            ),
            findsNothing,
            reason: 'nothing in the minimap clips the pills',
          );
        }
        await finish(tester);
      },
    );

    testWidgets(
      'a history taller than the strip at 2 px a pitch: the minimap scrolls in proportion, the band stays inside, '
      'a press jumps to the content under it, a drag moves the band with the pointer, a node sits at my(y) − ms, the '
      'raster covers a window (Story 10.31)',
      (tester) async {
        await pump(tester, rows: 2000);
        final GraphMinimapFrame frame = model.minimapSource.frame!;
        final Rect s = strip(tester);
        final mapping = MinimapMapping.of(frame, s.height, model.minimapSource.extent);
        final GraphMetrics metrics = frame.metrics;
        final double pitch = metrics.cardHeight + metrics.gapY;
        expect(mapping.k, closeTo(minimapMinPitch / pitch, 1e-9), reason: 'the least density');
        expect(mapping.over, greaterThan(2 * s.height));
        expect(runs, 1);
        expect(lastInput!.height, (3 * s.height * tester.view.devicePixelRatio).round(), reason: 'three strip heights');

        final ScrollPosition position = frame.vertical.position;
        final EdgeInsets insets = frame.insets;
        for (final f in <double>[0, .5, 1]) {
          frame.vertical.jumpTo(position.maxScrollExtent * f);
          await tester.pump();
          await tester.pump();
          final double ms = mapping.msOf(position);
          expect(ms, closeTo(mapping.over * f, 1e-6));
          final double vTop = (position.pixels + insets.top) * mapping.k - ms;
          final double vBot = (position.pixels + position.viewportDimension - insets.bottom) * mapping.k - ms;
          expect(vTop, greaterThanOrEqualTo(-1e-6), reason: 'at $f');
          expect(vBot, lessThanOrEqualTo(s.height + 1e-6), reason: 'at $f');
        }
        expect(runs, greaterThan(1), reason: 'leaving the window re-rasters');

        // A press at strip y 300 jumps to what the strip shows there — the day its hover pill names (Ralph 2026-11-07:
        // a click on "Aug 6" went to March) — although the strip then scrolls along; a drag moves the band with the
        // pointer from there.
        frame.vertical.jumpTo(position.maxScrollExtent / 2);
        await tester.pump();
        final double ms0 = mapping.msOf(position);
        final double c0 = insets.top + (position.viewportDimension - insets.top - insets.bottom) / 2;
        double centre() => (position.pixels + c0) * mapping.k - mapping.msOf(position);
        final TestGesture press = await tester.startGesture(
          s.topLeft + const Offset(80, 300),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        expect((position.pixels + c0) * mapping.k, closeTo(300 + ms0, 1e-6), reason: 'the pressed content');
        expect(
          position.pixels,
          minimapJumpTarget(
            mapping,
            300,
            ms: ms0,
            viewport: position.viewportDimension,
            maxScrollExtent: position.maxScrollExtent,
            insets: insets,
          ),
        );
        final double pressed = centre();
        expect(pressed, isNot(closeTo(300, 1)), reason: 'the strip scrolled along, so the band left the pointer');
        await press.moveBy(const Offset(0, 40));
        await tester.pump();
        expect(centre(), closeTo(pressed + 40, 1e-6), reason: 'the band follows the pointer');
        await press.up();
        await tester.pump();

        // @ (r100) paints at my(top + H/2) − ms.
        final GraphLayout layout = frame.layout;
        final int at = layout.indexOfKey('r100')!;
        frame.vertical.jumpTo(position.maxScrollExtent);
        await tester.pump();
        final double atY = mapping.my(frame.rows.top(at) + metrics.cardHeight / 2) - mapping.over;
        final RenderObject paint = tester.renderObject(
          find.descendant(of: find.byType(GraphMinimap), matching: find.byType(CustomPaint)).first,
        );
        expect(paint, paints..circle(y: atY, radius: 3.2));
        await finish(tester);
      },
    );

    /// The draw calls of [finder]'s render object: (method, arguments).
    List<(Symbol, List<dynamic>)> calls(WidgetTester tester, Finder finder) {
      final out = <(Symbol, List<dynamic>)>[];
      expect(
        tester.renderObject(finder),
        paints..everything((method, arguments) {
          out.add((method, arguments));
          return true;
        }),
      );
      return out;
    }

    Finder overlay() => find.descendant(of: find.byType(GraphMinimap), matching: find.byType(CustomPaint)).first;

    testWidgets(
      'the minimap over years: the year heading its section, the sticky top year, no day label beside a year '
      '(Story 10.31)',
      (tester) async {
        await pump(tester, layout: _history);
        await tester.pumpAndSettle();
        final GraphMinimapFrame frame = model.minimapSource.frame!;
        final ZsColors colors = ZsColors.of(tester.element(find.byType(GraphMinimap)));
        final Rect s = strip(tester);
        final mapping = MinimapMapping.of(frame, s.height, model.minimapSource.extent);
        expect(mapping.over, 0);
        final MinimapLabels labels = minimapLabels(
          frame.layout,
          frame.rows,
          strings: platformStrings(),
          nowMs: _noon.millisecondsSinceEpoch,
        );
        double width(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
          )..layout();
          addTearDown(painter.dispose);
          return painter.width;
        }

        final List<(Symbol, List<dynamic>)> drawn = calls(tester, overlay());
        final paragraphs = <Offset>[
          for (final (Symbol method, List<dynamic> args) in drawn)
            if (method == #drawParagraph) args[1] as Offset,
        ];
        // "2023" heads the section under the 2024 boundary: its text top 3 px below the boundary.
        final MinimapYear boundary = labels.years.firstWhere((y) => y.below == 2023);
        final double sy = mapping.my(boundary.y);
        final TextStyle yearStyle = graphYearStyle(colors);
        final double w2023 = width('2023', yearStyle);
        expect(paragraphs, contains(Offset(minimapSplit - 4 - w2023, sy + 3)));
        // The sticky header: the top section's year, 2025, not this year.
        final double w2025 = width('2025', yearStyle);
        expect(paragraphs, contains(Offset(minimapSplit - 4 - w2025, 3)));
        expect(drawn.where((c) => c.$1 == #drawRect), hasLength(1), reason: 'the header\'s fade');
        // The day at the boundary (Jan 1) is not drawn beside the year.
        final TextStyle labelStyle = ZsType.id.copyWith(fontSize: ZsType.fsXs);
        final int jan1 = labels.texts.indexOf('Jan 1');
        final labelPainter = TextPainter(
          text: TextSpan(text: 'Jan 1', style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        addTearDown(labelPainter.dispose);
        final double ly = mapping.my(labels.ys[jan1]);
        expect((ly - sy).abs(), lessThan(16));
        expect(
          paragraphs,
          isNot(contains(Offset(minimapSplit - 4 - labelPainter.width, ly - labelPainter.height / 2))),
        );
        await finish(tester);
      },
    );

    testWidgets('a history that lies in this year alone gets no sticky header', (tester) async {
      await pump(tester, layout: () => _history(oneYear: true));
      await tester.pumpAndSettle();
      expect(calls(tester, overlay()).where((c) => c.$1 == #drawRect), isEmpty);
      await finish(tester);
    });

    testWidgets(
      'scrolling never trades a day label for its neighbour: the labels are picked in content y, the sticky year and '
      'the pill only hide those they cover',
      (tester) async {
        await pump(tester, layout: () => _daily(400));
        await tester.pumpAndSettle();
        final GraphMinimapFrame frame = model.minimapSource.frame!;
        final mapping = MinimapMapping.of(frame, strip(tester).height, model.minimapSource.extent);
        expect(mapping.over, greaterThan(0), reason: 'the minimap scrolls');
        final MinimapLabels labels = minimapLabels(
          frame.layout,
          frame.rows,
          strings: platformStrings(),
          nowMs: _noon.millisecondsSinceEpoch,
        );
        expect(labels.years.where((y) => y.below != null), isNotEmpty, reason: 'a sticky year when scrolled');
        // Each label's paragraph offset: x from its width, y its content y less ms and half a line.
        final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsXs);
        Size sizeOf(String text) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
          )..layout();
          final Size size = painter.size;
          painter.dispose();
          return size;
        }

        final lefts = <double>[
          for (final String text in labels.texts) minimapSplit - 4 - sizeOf(text).width,
        ];
        final double half = sizeOf('Oct 30').height / 2;

        // Every label drawn at any of 61 offsets, by index.
        final shown = <int>{};
        final ScrollPosition position = frame.vertical.position;
        for (var step = 0; step <= 60; step++) {
          frame.vertical.jumpTo(position.maxScrollExtent * step / 60);
          await tester.pump();
          final double ms = mapping.msOf(position);
          for (final (Symbol method, List<dynamic> args) in calls(tester, overlay())) {
            if (method != #drawParagraph) {
              continue;
            }
            final offset = args[1] as Offset;
            for (var i = 0; i < labels.length; i++) {
              if ((offset.dx - lefts[i]).abs() < 1e-6 &&
                  (offset.dy + half + ms - mapping.my(labels.ys[i])).abs() < 1e-6) {
                shown.add(i);
              }
            }
          }
        }
        expect(shown.length, greaterThan(20));
        final List<int> order = shown.toList()..sort();
        for (var q = 1; q < order.length; q++) {
          expect(
            mapping.my(labels.ys[order[q]]) - mapping.my(labels.ys[order[q - 1]]),
            greaterThanOrEqualTo(18),
            reason: '${labels.texts[order[q - 1]]} and ${labels.texts[order[q]]} both showed',
          );
        }
        await finish(tester);
      },
    );

    testWidgets('a far go-to moves the raster window with the offset, with no further scroll', (tester) async {
      // Taller than the three strip heights a raster window covers; @ (r100) near the oldest end.
      await pump(tester, rows: 2000);
      await tester.pumpAndSettle();
      final GraphMinimapFrame frame = model.minimapSource.frame!;
      final mapping = MinimapMapping.of(frame, strip(tester).height, model.minimapSource.extent);
      expect(mapping.over, greaterThan(2 * strip(tester).height));
      final ScrollPosition position = frame.vertical.position;
      final double before = position.pixels;
      final rasters = runs;
      final double ay = lastInput!.ay;
      model.goTo(before > position.maxScrollExtent / 2 ? 'r1999' : 'r0');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect((before - position.pixels).abs(), greaterThan(3 * position.viewportDimension), reason: 'a far jump');
      expect(runs, rasters + 1, reason: 'the window around the new offset');
      expect(lastInput!.ay, isNot(ay));
      await finish(tester);
    });

    testWidgets('the glass fades only through ZsFade, with no Opacity or FadeTransition above it', (tester) async {
      await pump(tester);
      final Finder glass = find.descendant(of: find.byType(GraphMinimap), matching: find.byType(ZsGlass));
      expect(glass, findsOneWidget);
      expect(find.ancestor(of: glass, matching: find.byType(ZsFade)), findsWidgets);
      expect(find.ancestor(of: glass, matching: find.byType(Opacity)), findsNothing);
      expect(find.ancestor(of: glass, matching: find.byType(FadeTransition)), findsNothing);
      await finish(tester);
    });

    testWidgets('VoiceOver reads one node "Minimap"', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.bySemanticsLabel('Minimap'), findsOneWidget);
      await finish(tester);
      semantics.dispose();
    });

    testWidgets('a minimap without a canvas shows an empty card and rasters nothing', (tester) async {
      useShellWindow(tester);
      final empty = GraphViewModel();
      addTearDown(empty.dispose);
      runs = 0;
      await tester.pumpWidget(shellHost(GraphMinimap(model: empty)));
      await tester.pump();
      expect(find.byType(GraphMinimap), findsOneWidget);
      expect(runs, 0);
      expect(empty.minimapSource.frame, isNull);
    });
  });
}

/// A compact chain of [rows] commits, one a day back from today, spread over six columns, @ at `r100`.
RecordedGraphLayout _chain(int rows) {
  final nodes = <(String, int, int)>[for (int row = rows - 1; row >= 0; row--) ('r$row', row, row % 6)];
  return handLayout(
    nodes,
    edges: <(int, int)>[for (var i = 0; i + 1 < nodes.length; i++) (i, i + 1)],
    workingCopy: nodes.indexWhere((node) => node.$1 == 'r100'),
    timestamps: <int?>[for (final (_, int row, _) in nodes) _today + 10 * 3600000 - (rows - 1 - row) * _dayMs],
  );
}

/// A Free chain of 30 days, one card each two pitches apart (Story 10.31): Dec 20–29 2023, Jan 1–10 2024, a shortened
/// stretch (1½ pitches), then Jun 1–10 of [lastYear]. With [lastYear] 2026 and [oneYear] every day lies in 2026 (Mar
/// 1–30), two pitches apart.
GraphLayout _history({int lastYear = 2025, bool oneYear = false}) {
  const n = 30;
  return handLayout(
    <(String, int, int)>[for (int k = n - 1; k >= 0; k--) ('h$k', _historyRow(k, oneYear: oneYear), k % 3)],
    edges: <(int, int)>[for (var i = 0; i + 1 < n; i++) (i, i + 1)],
    unit: 16,
    timestamps: <int?>[
      for (int k = n - 1; k >= 0; k--) _historyDay(k, lastYear: lastYear, oneYear: oneYear) + 12 * 3600000,
    ],
    buckets: <(int, int, int)>[
      for (var k = 0; k < n; k++)
        (
          _historyDay(k, lastYear: lastYear, oneYear: oneYear),
          _historyRow(k, oneYear: oneYear),
          _historyRow(k, oneYear: oneYear),
        ),
    ],
  );
}

/// The UTC day of [_history]'s card [k]: Dec 20–29 2023, Jan 1–10 2024, then Jun 1–10 of [lastYear]; with [oneYear],
/// Mar 1–30 2026.
int _historyDay(int k, {required int lastYear, required bool oneYear}) => oneYear
    ? DateTime.utc(2026, 3, 1 + k).millisecondsSinceEpoch
    : k < 10
    ? DateTime.utc(2023, 12, 20 + k).millisecondsSinceEpoch
    : k < 20
    ? DateTime.utc(2024, 1, k - 9).millisecondsSinceEpoch
    : DateTime.utc(lastYear, 6, k - 19).millisecondsSinceEpoch;

/// The row of [_history]'s card [k]: two pitches apart, with a 1½-pitch stretch before card 20 unless [oneYear].
int _historyRow(int k, {required bool oneYear}) => oneYear || k < 20 ? 32 * k : 32 * 19 + 24 + 32 * (k - 20);

class _Recorder extends ShellController {
  final reported = <double>[];

  @override
  void reportUserScroll(double amount) {
    reported.add(amount);
    super.reportUserScroll(amount);
  }
}

/// A Free history of [n] days up to today, one card a day two pitches apart: taller than the strip at 2 px a pitch,
/// its day labels 4 strip px apart, across a year boundary.
GraphLayout _daily(int n) {
  int dayOf(int k) => _today - (n - 1 - k) * _dayMs;
  return handLayout(
    <(String, int, int)>[for (int k = n - 1; k >= 0; k--) ('d$k', 32 * k, k % 3)],
    edges: <(int, int)>[for (var i = 0; i + 1 < n; i++) (i, i + 1)],
    unit: 16,
    timestamps: <int?>[for (int k = n - 1; k >= 0; k--) dayOf(k) + 12 * 3600000],
    buckets: <(int, int, int)>[for (var k = 0; k < n; k++) (dayOf(k), 32 * k, 32 * k)],
  );
}
