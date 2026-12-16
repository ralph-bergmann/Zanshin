// SPDX-License-Identifier: MIT

// The layout recorded from the real-shapes fixture: a REAL worker lays the fixture out and must give the committed
// recording (`ZANSHIN_RECORD_LAYOUTS=1` rewrites it); the cards built from the recording carry jj's keys, change ids
// and commit ids, which differ where jj's do.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/backend_graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/render_graph_card.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../../helpers/bold_marks.dart';
import '../../helpers/fixture_repos.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/peek_ids.dart';
import '../../helpers/recorded_fixture_layout.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';
import 'graph_card_test.dart' as card_test;

void main() {
  group('real worker', () {
    late ZanshinWorker worker;

    setUpAll(() async {
      worker = await startTestWorker();
    });

    tearDownAll(() => worker.close());

    test(
      'the fixture lays out as recorded, its hidden commit included',
      () async {
        final (path: _, :RepoHandle handle) = await openFixtureRepo(worker, 'real-shapes');
        final String hidden = (await handle.evolog(
          revset: 'description(exact:"Write notes")',
        )).first.predecessorCommitIds.single;
        final LogDefaults defaults = await handle.logDefaults();
        final BackendGraphLayout layout = await handle
            .graphLayout(
              revset: 'all() | $hidden',
              anchors: defaultGraphAnchors,
              utcOffsetMin: 0,
              prioritize: defaults.logGraphPrioritize,
              shortPrefixes: defaults.shortPrefixes,
            )
            .then((reply) => BackendGraphLayout(reply.topology, reply.grid, utcOffsetMinutes: 0));
        final String json = fixtureLayoutJson(layout);

        final File file = fixtureLayoutFile('real-shapes');
        if (Platform.environment['ZANSHIN_RECORD_LAYOUTS'] == '1') {
          file
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(json);
        }
        expect(json, file.readAsStringSync());
        expect(recordedFixtureLayout('real-shapes').indexOfKey(hidden), isNotNull);
      },
    );
  });

  group('cards from the recording', () {
    setUpIconRegistry();
    // Read lazily: a recording run rewrites the file after the tests are declared.
    late final RecordedGraphLayout layout = recordedFixtureLayout('real-shapes');
    late final int divergent = <int>[
      for (var i = 0; i < layout.nodeCount; i++)
        if (layout.isDivergent(i)) i,
    ].first;
    late final int plain = <int>[
      for (var i = 0; i < layout.nodeCount; i++)
        if (!layout.isDivergent(i) && !layout.isHidden(i) && i != layout.rootIndex) i,
    ].first;

    test('the layout read back from the recording records the same', () {
      expect(fixtureLayoutJson(layout), fixtureLayoutFile('real-shapes').readAsStringSync());
    });

    test('the recording holds a divergent, a hidden and a plain node', () {
      expect(layout.isDivergent(divergent), isTrue);
      expect(<int>[
        for (var i = 0; i < layout.nodeCount; i++)
          if (layout.isHidden(i)) i,
      ], hasLength(1));
      expect(layout.isDivergent(plain), isFalse);
    });

    for (final (String name, bool isDivergent) in const <(String, bool)>[('divergent', true), ('plain', false)]) {
      testWidgets('a $name card: its key, change id and commit id differ as jj says', (tester) async {
        final node = isDivergent ? divergent : plain;
        final String changeId = layout.changeIdOf(node);
        final String commitId = layout.commitIdOf(node);
        expect(changeId, isNot(commitId));
        expect(layout.keyOf(node), isDivergent ? commitId : changeId);

        final controller = card_test.RecordingController();
        final RenderGraphCard card = await card_test.pumpCard(tester, layout, controller, node: node);
        final List<String> id = card_test.textOf(card, GraphCardSlot.id)!.split('/');
        expect(changeId, startsWith(id.first));
        expect(commitId, isNot(startsWith(id.first)));
        expect(id.skip(1).toList(), isDivergent ? <String>['${layout.changeOffsetOf(node)}'] : isEmpty);

        await tester.tapAt(const Offset(20, 20) + card.cardRect.center);
        await tester.pump(graphDoubleClickWindow);
        expect(controller.calls.last, ('select', isDivergent ? commitId : changeId, Rect.zero));
      });
    }

    // The recorded prefix itself is checked against jj by the real-worker test above.
    testWidgets("the peek shows the commit id: the recording carries jj's commit prefix", (tester) async {
      final int prefix = layout.commitIdPrefixLengthOf(plain);
      expect(prefix, greaterThan(0));
      await tester.pumpWidget(shellHost(Center(child: GraphPeek(data: GraphCardData.of(layout, plain), nowMs: 0))));

      final String shown = layout.commitIdOf(plain).substring(0, math.max(prefix, 8));
      expect(
        paintedMarks(tester, of: peekIds['git']).first,
        '*${shown.substring(0, prefix)}*${shown.substring(prefix)}',
      );
    });
  });
}
