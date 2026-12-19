// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_move_sheet.dart';
import 'package:zanshin/src/features/graph/graph_popover_warning.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/bold_marks.dart';
import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/fake_graph_drops.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/peek_ids.dart' show recordAnnouncements;
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

final _en = AppLocalizationsEn();

// T (the target) → Y → Z; W beside T on Y's parent Z.
const _t = 'tttttttttttttttttttttttt';
const _y = 'yyyyyyyyyyyyyyyyyyyyyyyy';
const _z = 'zzzzzzzzzzzzzzzzzzzzzzzz';
const _w = 'wwwwwwwwwwwwwwwwwwwwwwww';

/// The worker's refusal of a bookmark move's preview when the repository's `immutable_heads()` does not resolve.
const _immutableHeadsRefusal = ActionRefusal(
  'jj.config_error',
  "Invalid `revset-aliases.immutable_heads()`: Revision `release` doesn't exist",
);

final GraphLayout _layout = _layoutAt(null);

void main() {
  setUpIconRegistry();

  group('graphBookmarkMoveCheck', () {
    Future<GraphMoveCheck?> check(ActionOutcome? outcome, {required String from, String to = _z}) =>
        graphBookmarkMoveCheck(_Drops((_) => outcome), _layout, name: 'b', from: from, to: to);

    test('one preview of jj bookmark move b --to <to>', () async {
      final drops = _Drops((_) => _outcome());
      await graphBookmarkMoveCheck(drops, _layout, name: 'b', from: _t, to: _z);
      final (DropSource source, List<DropLocation> locations) = drops.calls.single;
      expect((source as BookmarkDropSource).name, 'b');
      expect(locations.single.onto, <String>[_z]);
    });

    test(
      'a fast-forward is forward; a move that is not one is backwards or sideways by the layout',
      () async {
        expect(await check(_outcome(), from: _t), (direction: GraphMoveDirection.forward, refusal: null));
        final ActionOutcome needsBackwards = _outcome(backwards: true);
        expect(
          await check(needsBackwards, from: _t),
          (direction: GraphMoveDirection.backwards, refusal: null),
          reason: 'Z is an ancestor of T',
        );
        expect(
          await check(needsBackwards, from: _t, to: _w),
          (direction: GraphMoveDirection.sideways, refusal: null),
        );
        expect(
          await check(needsBackwards, from: 'not-in-the-layout'),
          (direction: GraphMoveDirection.backwards, refusal: null),
          reason: "the flag's own word",
        );
      },
    );

    test('a refusal carries context ?? code; a failed preview is unknown', () async {
      expect(
        await check(
          _outcome(status: ActionStatus.refused, r: _immutableHeadsRefusal),
          from: _t,
        ),
        (direction: GraphMoveDirection.forward, refusal: _immutableHeadsRefusal.context),
      );
      expect(
        await check(
          _outcome(status: ActionStatus.refused, r: const ActionRefusal('jj.no_working_copy', null)),
          from: _t,
        ),
        (direction: GraphMoveDirection.forward, refusal: 'jj.no_working_copy'),
      );
      expect(await check(null, from: _t), isNull);
    });
  });

  group('GraphMoveSheet', () {
    late List<GraphAction> confirmed;
    late int cancelled;

    Future<void> pump(
      WidgetTester tester, {
      bool tag = false,
      GraphRefsRead? read,
      GraphDrops? drops,
      String target = _z,
      GraphUnsignedRead? unsigned,
      GraphLayout? layout,
      ZsChangeId? id,
      Key? key,
      bool closing = false,
    }) async {
      confirmed = <GraphAction>[];
      cancelled = 0;
      await tester.pumpWidget(
        shellHost(
          // The graph beneath: a click there is a click outside the popover.
          Stack(
            children: <Widget>[
              const Positioned.fill(child: ColoredBox(color: Color(0x00000000))),
              Positioned.fill(
                child: GraphMoveSheet(
                  // The same key keeps the open sheet, as a landing of the graph does.
                  key: key ?? UniqueKey(),
                  closing: closing,
                  tag: tag,
                  anchor: (card: const Rect.fromLTWH(40, 100, 300, 80), chip: const Rect.fromLTWH(300, 90, 20, 20)),
                  targetKey: target,
                  id: id ?? ZsChangeId(target, prefix: 2),
                  layout: layout ?? _layout,
                  drops: drops,
                  read: read,
                  unsigned: unsigned,
                  // Not a tear-off: a confirm that waits over a landing must reach this pump's list.
                  onConfirm: (action) => confirmed.add(action),
                  onCancel: () => cancelled++,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(ZsMotion.full.durPop);
    }

    /// Rests on a row, so its questions are asked and answered.
    Future<void> pause(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
      await tester.pump();
    }

    Finder row(String name) => find.bySemanticsIdentifier('move-sheet-row-$name');
    String? text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey<String>(key))).data;
    ZsButton move(WidgetTester tester) =>
        tester.widget<ZsButton>(find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'move-sheet-confirm'));

    final bookmarks = <Bookmark>[
      localRow('feature/auth-flow', _t),
      localRow('feature/onboarding/pager', _w),
      localRow('main', _y),
      localRow('here', _z),
      localRow('deleted', null),
      remoteRow('main', 'origin', _y),
    ];

    testWidgets('"feat" lists the matching bookmarks with the match marked and their change; own and absent left out', (
      tester,
    ) async {
      await pump(tester, read: () async => bookmarks);
      final Finder authFlow = row('feature/auth-flow');
      final Finder mainRow = row('main');
      expect(authFlow, findsOneWidget);
      expect(mainRow, findsOneWidget);
      expect(row('here'), findsNothing, reason: 'already on this change');
      expect(row('deleted'), findsNothing, reason: 'no target');
      final Finder field = find.byType(EditableText);
      await tester.enterText(field, 'feat');
      await tester.pump();
      expect(mainRow, findsNothing);
      expect(authFlow, findsOneWidget);
      expect(row('feature/onboarding/pager'), findsOneWidget);
      final RichText name = tester.widget<RichText>(
        find.descendant(
          of: authFlow,
          matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == 'feature/auth-flow'),
        ),
      );
      TextSpan? feat;
      name.text.visitChildren((span) {
        if (span is TextSpan && span.text == 'feat') {
          feat = span;
        }
        return feat == null;
      });
      expect(feat?.style?.decoration, TextDecoration.underline, reason: 'the match is marked');
      expect(find.text('now on tttttttt about t'), findsOneWidget);
      await tester.enterText(field, 'zzz');
      await tester.pump();
      expect(text(tester, 'move-sheet-empty'), 'No bookmark matches “zzz”.');
      expect(text(tester, 'move-sheet-command'), ' ');
      expect(move(tester).onPressed, isNull);
    });

    testWidgets('a bookmark on the second commit of a divergent change shows that card\'s id and subject', (
      tester,
    ) async {
      const first = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      const second = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
      final GraphLayout divergent = handLayout(
        <(String, int, int)>[(_t, 2, 0), (first, 1, 0), (second, 0, 1)],
        changeIds: const <String>[_t, _y, _y],
        commitIds: const <String>['c$_t', first, second],
        prefixLengths: const <int>[2, 2, 2],
        flags: const <int>[0, RecordedGraphLayout.flagDivergent, RecordedGraphLayout.flagDivergent],
        offsets: const <int?>[null, 0, 1],
        contents: const <GraphCommitContent?>[
          GraphCommitContent(subject: 'about t'),
          GraphCommitContent(subject: 'first'),
          GraphCommitContent(subject: 'second'),
        ],
      );
      await pump(
        tester,
        target: _t,
        layout: divergent,
        read: () async => <Bookmark>[
          localRow('refactor', _y, commit: second, offset: 1),
          localRow('elsewhere', _w, offset: 3),
        ],
      );
      expect(paintedMarks(tester, of: row('refactor')), contains('now on *yy*yyyyyy*/1* second'));
      expect(
        paintedMarks(tester, of: row('elsewhere')),
        contains('now on *ww*wwwwww*/3*'),
        reason: "outside the layout the row's own fields name its commit",
      );
    });

    testWidgets('on a divergent card the command names its change id with /n, and Move runs on its commit', (
      tester,
    ) async {
      const key = '0123456789abcdef0123456789abcdef01234567';
      final GraphLayout divergent = handLayout(
        <(String, int, int)>[(key, 1, 0), (_y, 0, 0)],
        edges: const <(int, int)>[(0, 1)],
        changeIds: const <String>[_w, _y],
        flags: const <int>[RecordedGraphLayout.flagDivergent, 0],
        offsets: const <int?>[1, null],
      );
      await pump(
        tester,
        target: key,
        id: const ZsChangeId(_w, prefix: 2, offset: 1),
        layout: divergent,
        read: () async => <Bookmark>[localRow('main', _y)],
      );
      expect(text(tester, 'move-sheet-command'), 'jj bookmark move main --to wwwwwwww/1');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(confirmed.single, isA<GraphBookmarkMove>().having((a) => a.to, 'to', key));
    });

    testWidgets('on a divergent @ (its card keyed by its commit id) Move runs `--to @`', (tester) async {
      const wcKey = '0123456789abcdef0123456789abcdef01234567';
      final GraphLayout divergentAt = handLayout(
        <(String, int, int)>[(wcKey, 1, 0), (_y, 0, 0)],
        edges: const <(int, int)>[(0, 1)],
        workingCopy: 0,
        changeIds: const <String>['dddddddddddd', _y],
        flags: const <int>[RecordedGraphLayout.flagDivergent, 0],
        offsets: const <int?>[0, null],
      );
      await pump(tester, target: wcKey, layout: divergentAt, read: () async => <Bookmark>[localRow('main', _y)]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(confirmed.single, isA<GraphBookmarkMove>().having((a) => a.to, 'to', '@'));
    });

    testWidgets('reading, failed and nothing to move', (tester) async {
      final read = Completer<List<Bookmark>>();
      await pump(tester, read: () => read.future);
      expect(text(tester, 'move-sheet-empty'), 'Reading bookmarks…');
      read.completeError(const ZanshinFfiException('jj.io_error', 'disk'));
      await tester.pump();
      expect(text(tester, 'move-sheet-empty'), 'Couldn’t read the bookmarks');
      await pump(tester, tag: true, read: () async => <Bookmark>[localRow('v1', _z)]);
      expect(text(tester, 'move-sheet-empty'), 'No tag to move');
    });

    testWidgets('a backwards row keeps Move on with no switch; its pill says jj warns; ↩ runs the plain move', (
      tester,
    ) async {
      final FakeGraphDrops drops = _history();
      await pump(tester, read: () async => bookmarks, drops: drops, target: _y);
      await tester.pump();
      expect(find.text('backwards'), findsOneWidget, reason: 'T is above Y');
      final ZsTooltip tooltip = tester.widget<ZsTooltip>(
        find.ancestor(of: find.text('backwards'), matching: find.byType(ZsTooltip)),
      );
      expect(tooltip.message, 'jj moves it there and shows a warning.');
      final ZsButton moveButton = move(tester);
      expect(moveButton.onPressed, isNotNull);
      expect(find.byKey(const ValueKey<String>('move-sheet-reason')), findsNothing);
      expect(find.bySemanticsIdentifier('move-sheet-allow'), findsNothing);
      expect(text(tester, 'move-sheet-command'), 'jj bookmark move feature/auth-flow --to yyyyyyyy');
      await pause(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(
        confirmed.single,
        isA<GraphBookmarkMove>()
            .having((a) => a.names, 'names', <String>['feature/auth-flow'])
            .having((a) => a.to, 'to', _y)
            .having((a) => a.command, 'command', 'jj bookmark move feature/auth-flow --to $_y'),
      );
      expect(
        <String>[
          for (final (DropsQuestion question, String name) in drops.asked)
            if (question == DropsQuestion.direction) name,
        ],
        unorderedEquals(<String>['feature/auth-flow', 'feature/onboarding/pager', 'here']),
        reason: 'one check per built row',
      );
    });

    group('a move that leaves commits behind', () {
      // Onto Y: `here` (on Z) moves forward, `feature/auth-flow` (on T) backwards, `feature/onboarding/pager` (on W)
      // sideways.
      final rows = <Bookmark>[
        localRow('here', _z),
        localRow('feature/auth-flow', _t),
        localRow('feature/onboarding/pager', _w),
      ];
      final String warning = _en.dragBackwardsWarning;

      Future<void> open(WidgetTester tester, GraphDrops drops) async {
        await pump(tester, read: () async => rows, drops: drops, target: _y);
        await tester.pump();
      }

      testWidgets('↓ to a row that moves backwards: the warning below the list; a forward row has none', (
        tester,
      ) async {
        await open(tester, _history());
        await pause(tester);
        expect(find.textContaining(warning), findsNothing, reason: 'the first row moves forward');
        await press(tester, LogicalKeyboardKey.arrowDown);
        await pause(tester);
        final Finder line = find.text(warning);
        expect(line, findsOneWidget);
        expect(tester.widget<Text>(line).style!.color, ZsColors.of(tester.element(line)).warn);
        expect(
          tester.getTopLeft(line).dy,
          greaterThan(tester.getBottomLeft(row('feature/onboarding/pager')).dy),
          reason: 'below the list',
        );
        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(find.textContaining(warning), findsNothing);
      });

      testWidgets('only the row under the keyboard is asked about a push; with commits there: both sentences', (
        tester,
      ) async {
        final FakeGraphDrops drops = _history(tracked: const <String, String>{'feature/onboarding/pager': _w});
        List<String> pushes() => <String>[
          for (final (DropsQuestion question, String name) in drops.asked)
            if (question == DropsQuestion.push) name,
        ];
        await open(tester, drops);
        await pause(tester);
        expect(pushes(), isEmpty, reason: 'a forward row leaves nothing behind');
        // Past a backwards row, without a pause on it.
        await press(tester, LogicalKeyboardKey.arrowDown);
        await press(tester, LogicalKeyboardKey.arrowDown);
        await pause(tester);
        expect(pushes(), <String>['feature/onboarding/pager']);
        expect(find.text(_en.dragBackwardsWarningRemote), findsOneWidget);
        await press(tester, LogicalKeyboardKey.arrowUp);
        await press(tester, LogicalKeyboardKey.arrowUp);
        await pause(tester);
        expect(pushes(), hasLength(1), reason: 'left before the pause, so not asked');
      });

      testWidgets('when the question about the push fails: the first sentence', (tester) async {
        await open(
          tester,
          _history(tracked: const <String, String>{'feature/auth-flow': _t})..failing.add(DropsQuestion.push),
        );
        await press(tester, LogicalKeyboardKey.arrowDown);
        await pause(tester);
        expect(find.text(warning), findsOneWidget);
      });

      testWidgets('↩ before the warning could show: the warning and no move; the next ↩ moves', (tester) async {
        await open(tester, _history());
        await press(tester, LogicalKeyboardKey.arrowDown);
        await press(tester, LogicalKeyboardKey.enter);
        expect(confirmed, isEmpty);
        expect(find.text(warning), findsOneWidget);
        await press(tester, LogicalKeyboardKey.enter);
        expect(
          confirmed.single,
          isA<GraphBookmarkMove>().having((a) => a.names, 'names', <String>['feature/auth-flow']),
        );
      });

      testWidgets('VoiceOver hears the row the keyboard is on, with its direction, and the warning', (tester) async {
        final List<String> announced = recordAnnouncements(tester);
        await open(tester, _history());
        expect(announced, <String>['here'], reason: 'the first row, once the list is read');
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(announced.skip(1), <String>['feature/auth-flow, backwards']);
        await pause(tester);
        expect(announced.skip(2), <String>[warning]);
        await press(tester, LogicalKeyboardKey.arrowDown);
        await pause(tester);
        expect(announced.skip(3), <String>['feature/onboarding/pager, sideways', warning]);
        await press(tester, LogicalKeyboardKey.arrowDown);
        await pause(tester);
        expect(announced.skip(5), <String>['here'], reason: 'a forward row: only its name');
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(announced.skip(6), <String>['feature/auth-flow, backwards', warning], reason: 'its answers are known');
        await tester.enterText(find.byType(EditableText), 'pager');
        await tester.pump();
        expect(announced.skip(8), <String>['feature/onboarding/pager, sideways', warning], reason: 'a new first row');
      });

      testWidgets('VoiceOver hears a row once its check has answered, so it is not told half of it', (tester) async {
        final List<String> announced = recordAnnouncements(tester);
        final gate = Completer<void>();
        await open(tester, _history()..gates[DropsQuestion.direction] = gate);
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(announced, isEmpty);
        gate.complete();
        await tester.pump();
        await tester.pump();
        expect(announced, <String>['feature/auth-flow, backwards']);
      });
    });

    testWidgets('a sideways row says so; a pending check keeps Move off; a refused row shows the reason', (
      tester,
    ) async {
      final drops = _Drops(
        (name) => name == 'main'
            ? _outcome(status: ActionStatus.refused, r: _immutableHeadsRefusal)
            : _outcome(backwards: name == 'feature/auth-flow'),
      )..gate = Completer<void>();
      final List<String> announced = recordAnnouncements(tester);
      await pump(tester, read: () async => bookmarks, drops: drops, target: _w);
      final ZsButton movePending = move(tester);
      expect(movePending.onPressed, isNull, reason: 'the check is pending');
      expect(find.byKey(const ValueKey<String>('move-sheet-reason')), findsNothing);
      expect(find.text('↩ Move · Esc cancels'), findsOneWidget, reason: 'the hint stays while the check runs');
      drops.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('sideways'), findsOneWidget, reason: 'T and W are on different branches');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(text(tester, 'move-sheet-reason'), _immutableHeadsRefusal.context);
      expect(announced.last, 'main, ${_immutableHeadsRefusal.context}', reason: 'VoiceOver hears why Move is off');
      final ZsButton moveRefused = move(tester);
      expect(moveRefused.onPressed, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(confirmed, isEmpty);
    });

    testWidgets("a refusal with jj's diagram shows its words", (tester) async {
      final drops = _Drops(
        (_) => _outcome(status: ActionStatus.refused, r: ActionRefusal('jj.config_error', wideJjError)),
      );
      await pump(tester, read: () async => bookmarks, drops: drops);
      await tester.pump();
      expect(text(tester, 'move-sheet-reason'), wideJjErrorSpoken);
    });

    testWidgets('↑ ↓ drive the rows, a click picks one; without drops no check runs', (tester) async {
      await pump(tester, read: () async => bookmarks);
      expect(text(tester, 'move-sheet-command'), 'jj bookmark move feature/auth-flow --to zzzzzzzz');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(text(tester, 'move-sheet-command'), 'jj bookmark move feature/onboarding/pager --to zzzzzzzz');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(text(tester, 'move-sheet-command'), 'jj bookmark move main --to zzzzzzzz', reason: 'wraps');
      await tester.tap(row('feature/onboarding/pager'));
      await tester.pump();
      expect(text(tester, 'move-sheet-command'), 'jj bookmark move feature/onboarding/pager --to zzzzzzzz');
      expect(confirmed, isEmpty, reason: 'a click only picks');
      await tester.tap(find.bySemanticsIdentifier('move-sheet-confirm'));
      await tester.pump();
      expect(confirmed.single.command, 'jj bookmark move feature/onboarding/pager --to $_z', reason: 'runs on the key');
    });

    testWidgets('the first Esc detaches the list, the next one cancels', (tester) async {
      await pump(tester, read: () async => bookmarks);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(cancelled, 0);
      expect(text(tester, 'move-sheet-command'), ' ', reason: 'no keyboard row once detached');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(cancelled, 1);
    });

    testWidgets(
      'Story 11.31: a 360-wide popover at the chip beside the card, nothing dimmed; a click outside cancels',
      (
        tester,
      ) async {
        await pump(tester, read: () async => bookmarks);
        expect(find.byType(ZsSheet), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);
        final Rect popover = tester.getRect(find.byType(ZsMenuMaterial));
        expect(popover.width, 360);
        expect(popover.topLeft, const Offset(40 + 300 + 12, 90 - 11), reason: 'right of the card, at the chip − 11');
        expect(find.text('on zzzzzzzz'), findsOneWidget);
        expect(find.text('↩ Move · Esc cancels'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        expect(cancelled, 1);
      },
    );

    final tags = <Bookmark>[
      localRow('v1.5.0-rc1', _t),
      remoteRow('v1.5.0-rc1', 'git', _t),
      remoteRow('v1.5.0-rc1', 'origin', _t),
      localRow('v1.4', _y),
    ];

    testWidgets('a tag on origin warns; a local one gets the --allow-move note; Move runs jj tag set --allow-move', (
      tester,
    ) async {
      final List<String> announced = recordAnnouncements(tester);
      await pump(tester, tag: true, read: () async => tags);
      expect(find.byType(ZsSwitch), findsNothing);
      expect(
        text(tester, 'move-sheet-published'),
        startsWith('v1.5.0-rc1 is on origin — moving it changes a published'),
      );
      expect(text(tester, 'move-sheet-command'), 'jj tag set v1.5.0-rc1 -r zzzzzzzz --allow-move');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(text(tester, 'move-sheet-note'), 'A tag that already exists moves only with --allow-move.');
      expect(announced, <String>['v1.5.0-rc1', 'v1.4'], reason: 'VoiceOver hears the row the keyboard is on');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(
        confirmed.single,
        isA<GraphTagSet>()
            .having((a) => a.names, 'names', <String>['v1.5.0-rc1'])
            .having((a) => a.revision, 'revision', _z)
            .having((a) => a.allowMove, 'allowMove', true),
      );
    });

    testWidgets('Story 11.30: the picked tag warns about the commits it leaves unsigned; Move still runs', (
      tester,
    ) async {
      final asked = <String>[];
      await pump(
        tester,
        tag: true,
        read: () async => tags,
        unsigned: (name) async {
          asked.add(name);
          return name == 'v1.4' ? 1 : null;
        },
      );
      final Finder notice = find.byKey(const ValueKey<String>('move-sheet-unsigned'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(asked, <String>['v1.5.0-rc1']);
      expect(notice, findsNothing, reason: 'nothing left unsigned');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(text(tester, 'move-sheet-unsigned'), startsWith('Moving the tag here makes 1 commit immutable'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(
        confirmed.single,
        isA<GraphTagSet>().having((a) => a.names, 'names', <String>['v1.4']).having((a) => a.revision, 'revision', _z),
        reason: 'a notice, never a refusal',
      );
    });

    testWidgets('Story 11.30: an immediate ↩ on a tag reads first and shows the notice; the next ↩ moves', (
      tester,
    ) async {
      final asked = <String>[];
      await pump(
        tester,
        tag: true,
        read: () async => tags,
        unsigned: (name) async {
          asked.add(name);
          return 1;
        },
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      expect(asked, <String>['v1.4'], reason: 'the confirm reads at once');
      expect(confirmed, isEmpty, reason: 'the notice shows before the tag moves');
      expect(text(tester, 'move-sheet-unsigned'), endsWith('Push first, then move the tag.'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(confirmed.single, isA<GraphTagSet>().having((a) => a.names, 'names', <String>['v1.4']));
      expect(asked, hasLength(1));
    });

    testWidgets('Story 11.30: with nothing left unsigned an immediate ↩ on a tag moves it', (tester) async {
      await pump(tester, tag: true, read: () async => tags, unsigned: (name) async => null);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(confirmed.single, isA<GraphTagSet>().having((a) => a.names, 'names', <String>['v1.4']));
      expect(find.byKey(const ValueKey<String>('move-sheet-unsigned')), findsNothing);
    });

    testWidgets('Move is busy while ↩ on a bookmark waits for the answer, and not after the warning', (tester) async {
      final gate = Completer<void>();
      await pump(
        tester,
        target: _y,
        read: () async => <Bookmark>[localRow('feature/auth-flow', _t)],
        drops: _history()..gates[DropsQuestion.push] = gate,
      );
      await tester.pump();
      expect(move(tester).busy, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(move(tester).busy, isTrue);
      expect(move(tester).label, 'Move');
      expect(find.text('↩ Move · Esc cancels'), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(move(tester).busy, isFalse);
      expect(find.text(_en.dragBackwardsWarning), findsOneWidget);
      expect(confirmed, isEmpty);
    });

    group('the graph lands at another operation', () {
      const key = ValueKey<String>('open sheet');

      /// Every read of the refs, oldest first.
      late List<Completer<List<Bookmark>>> reads;

      setUp(() => reads = <Completer<List<Bookmark>>>[]);

      /// The open picker while the graph shows [operationId]. A second call is a landing.
      Future<void> at(
        WidgetTester tester,
        String operationId, {
        bool tag = false,
        GraphDrops? drops,
        GraphUnsignedRead? unsigned,
        bool closing = false,
      }) => pump(
        tester,
        key: key,
        layout: _layoutAt(operationId),
        target: _y,
        tag: tag,
        drops: drops,
        unsigned: unsigned,
        closing: closing,
        read: () => (reads..add(Completer<List<Bookmark>>())).last.future,
      );

      /// Answers the newest read of the refs with a ref per entry of [refs], its name and its change.
      Future<void> answer(WidgetTester tester, Map<String, String> refs) async {
        expect(reads.last.isCompleted, isFalse, reason: 'the refs are read once per operation');
        reads.last.complete(<Bookmark>[
          for (final MapEntry<String, String>(key: name, value: target) in refs.entries) localRow(name, target),
        ]);
        await tester.pump();
        await tester.pump();
      }

      String? command(WidgetTester tester) => text(tester, 'move-sheet-command');

      for (final tag in <bool>[false, true]) {
        testWidgets(
          '${tag ? 'tags' : 'bookmarks'}: the old rows stay with Move and ↩ off until the new ones are read',
          (
            tester,
          ) async {
            await at(tester, 'op1', tag: tag);
            await answer(tester, <String, String>{'one': _z, 'two': _z});
            expect(move(tester).onPressed, isNotNull);
            await at(tester, 'op2', tag: tag);
            expect(reads, hasLength(2));
            expect(row('one'), findsOneWidget);
            expect(move(tester).onPressed, isNull);
            await press(tester, LogicalKeyboardKey.enter);
            expect(confirmed, isEmpty);
            await answer(tester, <String, String>{'two': _z, 'three': _z});
            expect(row('one'), findsNothing);
            expect(row('three'), findsOneWidget);
          },
        );
      }

      testWidgets('each row is checked again, and an old check that lands late does not count', (tester) async {
        final old = Completer<void>();
        final drops = _Drops((_) => _outcome())..gate = old;
        await at(tester, 'op1', drops: drops);
        await answer(tester, <String, String>{'one': _z});
        expect(drops.calls, hasLength(1));
        drops.gate = null;
        await at(tester, 'op2', drops: drops);
        expect(drops.calls, hasLength(1), reason: 'nothing to check before the refs are read');
        await answer(tester, <String, String>{'one': _t});
        expect(drops.calls, hasLength(2));
        expect(move(tester).onPressed, isNotNull);
        // The fake answers when its gate opens: this is the answer for the old operation.
        drops.answer = (_) => _outcome(backwards: true);
        old.complete();
        await tester.pump();
        await tester.pump();
        expect(find.textContaining(RegExp('backwards|sideways')), findsNothing);
      });

      testWidgets('an old read that lands late does not count', (tester) async {
        await at(tester, 'op1');
        await at(tester, 'op2');
        expect(reads, hasLength(2));
        reads.first.complete(<Bookmark>[localRow('old', _z)]);
        await tester.pump();
        await tester.pump();
        expect(text(tester, 'move-sheet-empty'), 'Reading bookmarks…');
        await answer(tester, <String, String>{'new': _z});
        expect(row('new'), findsOneWidget);
      });

      testWidgets('the read fails: the line says so; the next landing reads again', (tester) async {
        await at(tester, 'op1');
        await answer(tester, <String, String>{'one': _z, 'two': _z});
        await press(tester, LogicalKeyboardKey.arrowDown);
        await at(tester, 'op2');
        reads.last.completeError(const ZanshinFfiException('jj.io_error', 'disk'));
        await tester.pump();
        await tester.pump();
        expect(text(tester, 'move-sheet-empty'), 'Couldn’t read the bookmarks');
        expect(move(tester).onPressed, isNull);
        await at(tester, 'op3');
        expect(text(tester, 'move-sheet-empty'), 'Reading bookmarks…');
        await answer(tester, <String, String>{'one': _z, 'two': _z});
        expect(command(tester), 'jj bookmark move one --to yyyyyyyy', reason: 'the first row, as at the first read');
      });

      testWidgets('the keyboard stays on its ref, and VoiceOver hears no other one', (tester) async {
        final List<String> announced = recordAnnouncements(tester);
        await at(tester, 'op1');
        await answer(tester, <String, String>{'b': _z, 'c': _z});
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(announced, <String>['b', 'c']);
        await at(tester, 'op2');
        await answer(tester, <String, String>{'a': _z, 'b': _z, 'c': _t});
        expect(command(tester), 'jj bookmark move c --to yyyyyyyy');
        expect(announced.skip(2).toSet().difference(<String>{'c'}), isEmpty);
      });

      testWidgets('the same ref moves backwards now: VoiceOver hears it with its direction', (tester) async {
        final List<String> announced = recordAnnouncements(tester);
        final drops = _Drops((_) => _outcome());
        await at(tester, 'op1', drops: drops);
        await answer(tester, <String, String>{'one': _z});
        expect(announced, <String>['one']);
        drops.answer = (_) => _outcome(backwards: true);
        await at(tester, 'op2', drops: drops);
        await answer(tester, <String, String>{'one': _t});
        expect(announced.skip(1), <String>['one, backwards']);
      });

      testWidgets('a push takes the commits off the remote now: the warning says so', (tester) async {
        final tracked = <String, String>{};
        final FakeGraphDrops drops = _history(tracked: tracked);
        await at(tester, 'op1', drops: drops);
        await answer(tester, <String, String>{'feature/auth-flow': _t});
        await pause(tester);
        expect(find.text(_en.dragBackwardsWarning), findsOneWidget);
        // `jj git push` in a terminal.
        tracked['feature/auth-flow'] = _t;
        await at(tester, 'op2', drops: drops);
        await answer(tester, <String, String>{'feature/auth-flow': _t});
        await pause(tester);
        expect(find.text(_en.dragBackwardsWarningRemote), findsOneWidget);
      });

      testWidgets('the ref under the keyboard is far down now: the list shows it', (tester) async {
        final older = <String, String>{for (var i = 0; i < 40; i++) 'v1.$i': _z};
        final newer = <String, String>{for (var i = 0; i < 40; i++) 'v3.$i': _z};
        await at(tester, 'op1', tag: true);
        await answer(tester, <String, String>{'v2': _z, ...newer});
        expect(row('v2').hitTestable(), findsOneWidget);
        await at(tester, 'op2', tag: true);
        await answer(tester, <String, String>{...older, 'v2': _z, ...newer});
        await tester.pump();
        expect(command(tester), startsWith('jj tag set v2 '));
        expect(row('v2').hitTestable(), findsOneWidget);
        // The other rows that are not built when the keyboard goes to them: both ends of the list.
        for (final (LogicalKeyboardKey toEnd, String name) in <(LogicalKeyboardKey, String)>[
          (LogicalKeyboardKey.end, 'v3.39'),
          (LogicalKeyboardKey.home, 'v1.0'),
          (LogicalKeyboardKey.arrowUp, 'v3.39'),
        ]) {
          await press(tester, toEnd);
          expect(command(tester), startsWith('jj tag set $name '));
          expect(tester.getRect(row(name)).bottom, lessThanOrEqualTo(tester.getRect(find.byType(ListView)).bottom));
          expect(row(name).hitTestable(), findsOneWidget);
        }
      });

      for (final (what, refs) in <(String, Map<String, String>)>[
        ('is deleted', <String, String>{'one': _z}),
        ('is on this change now', <String, String>{'one': _z, 'two': _y}),
      ]) {
        testWidgets('the ref under the keyboard $what: no row, and Move is off', (tester) async {
          await at(tester, 'op1');
          await answer(tester, <String, String>{'one': _z, 'two': _z});
          await press(tester, LogicalKeyboardKey.arrowDown);
          await at(tester, 'op2');
          await answer(tester, refs);
          expect(row('one'), findsOneWidget);
          expect(row('two'), findsNothing);
          expect(command(tester), ' ');
          expect(move(tester).onPressed, isNull);
          // With no keyboard row ↩ reaches the field, and a submit unfocuses it.
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pump();
          expect(confirmed, isEmpty);
          expect(
            tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
            isTrue,
            reason: 'so ↓ still goes to a row',
          );
          await at(tester, 'op3');
          await answer(tester, <String, String>{'one': _z, 'two': _z});
          expect(command(tester), ' ', reason: 'it never goes to a row by itself');
        });
      }

      testWidgets('the keyboard goes to another ref while the refs are read again: it stays there', (tester) async {
        await at(tester, 'op1');
        await answer(tester, <String, String>{'one': _z, 'two': _z});
        await at(tester, 'op2');
        await press(tester, LogicalKeyboardKey.arrowDown);
        await answer(tester, <String, String>{'one': _z, 'two': _z});
        expect(command(tester), 'jj bookmark move two --to yyyyyyyy');
      });

      testWidgets('nothing matched the text and now a ref does: the keyboard is on it', (tester) async {
        await at(tester, 'op1');
        await answer(tester, <String, String>{'one': _z});
        await tester.enterText(find.byType(EditableText), 'two');
        await tester.pump();
        await at(tester, 'op2');
        await answer(tester, <String, String>{'one': _z, 'two': _z});
        expect(command(tester), 'jj bookmark move two --to yyyyyyyy');
      });

      testWidgets('Esc closed the list before: it stays closed, and the next Esc cancels', (tester) async {
        await at(tester, 'op1');
        await answer(tester, <String, String>{'one': _z});
        await press(tester, LogicalKeyboardKey.escape);
        await at(tester, 'op2');
        await answer(tester, <String, String>{'two': _z});
        expect(row('two'), findsOneWidget);
        expect(command(tester), ' ');
        await press(tester, LogicalKeyboardKey.escape);
        expect(cancelled, 1);
      });

      testWidgets('Esc before the refs are read: the list stays closed, and the next Esc cancels', (tester) async {
        await at(tester, 'op1');
        await press(tester, LogicalKeyboardKey.escape);
        await answer(tester, <String, String>{'one': _z});
        expect(row('one'), findsOneWidget);
        expect(command(tester), ' ');
        await press(tester, LogicalKeyboardKey.escape);
        expect(cancelled, 1);
      });

      testWidgets('another layout of the same operation: nothing is read or checked again', (tester) async {
        final drops = _Drops((_) => _outcome());
        await at(tester, 'op1', drops: drops);
        await answer(tester, <String, String>{'one': _z});
        await at(tester, 'op1', drops: drops);
        expect(reads, hasLength(1));
        expect(drops.calls, hasLength(1));
        expect(move(tester).onPressed, isNotNull);
      });

      testWidgets('while it closes: the rows and the line stay as they are, and jj is asked nothing', (tester) async {
        final counted = <String>[];
        Future<int?> unsigned(String name) async {
          counted.add(name);
          return 2;
        }

        await at(tester, 'op1', tag: true, unsigned: unsigned);
        await answer(tester, <String, String>{'one': _z});
        await pause(tester);
        final Finder line = find.byKey(const ValueKey<String>('move-sheet-unsigned'));
        expect(line, findsOneWidget);
        await at(tester, 'op2', tag: true, unsigned: unsigned, closing: true);
        expect(reads, hasLength(1));
        expect(move(tester).onPressed, isNotNull);
        expect(line, findsOneWidget);
        expect(counted, <String>['one']);
      });

      group('while ↩ on a tag waits for the answer', () {
        late List<Completer<int?>> counts;
        Future<int?> unsigned(String _) => (counts..add(Completer<int?>())).last.future;

        /// The picker at `op1` with ↩ pressed on `one`, then at `op2`, where the refs are [after].
        Future<void> landWaiting(WidgetTester tester, Map<String, String> after) async {
          counts = <Completer<int?>>[];
          await at(tester, 'op1', tag: true, unsigned: unsigned);
          await answer(tester, <String, String>{'one': _z, 'two': _z});
          await press(tester, LogicalKeyboardKey.enter);
          expect(counts, hasLength(1));
          expect(move(tester).busy, isTrue);
          await at(tester, 'op2', tag: true, unsigned: unsigned);
          await answer(tester, after);
          counts.first.complete();
          await tester.pump();
          expect(confirmed, isEmpty, reason: 'the old answer does not count');
          expect(move(tester).busy, isTrue);
          expect(counts, hasLength(2));
        }

        testWidgets('the new answer has nothing to warn of: one move', (tester) async {
          await landWaiting(tester, <String, String>{'one': _z, 'two': _z});
          counts.last.complete();
          await tester.pump();
          expect(confirmed.single, isA<GraphTagSet>().having((a) => a.names, 'names', <String>['one']));
          expect(move(tester).busy, isFalse);
        });

        testWidgets('the new answer warns: the line and no move', (tester) async {
          await landWaiting(tester, <String, String>{'one': _z, 'two': _z});
          counts.last.complete(2);
          await tester.pump();
          await tester.pump();
          expect(confirmed, isEmpty);
          expect(text(tester, 'move-sheet-unsigned'), startsWith('Moving the tag here makes 2 commits immutable'));
          expect(move(tester).busy, isFalse);
        });

        testWidgets('the tag is gone: no move', (tester) async {
          await landWaiting(tester, <String, String>{'two': _z});
          counts.last.complete();
          await tester.pump();
          expect(confirmed, isEmpty);
          expect(move(tester).busy, isFalse);
        });

        testWidgets('the refs are read last: Move is busy until then, and one move', (tester) async {
          Future<void> answerCounts() async {
            for (final Completer<int?> count in counts.where((count) => !count.isCompleted)) {
              count.complete();
            }
            await tester.pump();
            await tester.pump();
          }

          await landWaiting(tester, <String, String>{'one': _z, 'two': _z});
          await at(tester, 'op3', tag: true, unsigned: unsigned);
          await answerCounts();
          await answerCounts();
          expect(move(tester).busy, isTrue);
          expect(confirmed, isEmpty);
          await answer(tester, <String, String>{'one': _z, 'two': _z});
          await answerCounts();
          expect(move(tester).busy, isFalse);
          expect(confirmed.single, isA<GraphTagSet>().having((a) => a.names, 'names', <String>['one']));
        });

        testWidgets('the picker goes while the refs are read again: jj is not asked again', (tester) async {
          counts = <Completer<int?>>[];
          await at(tester, 'op1', tag: true, unsigned: unsigned);
          await answer(tester, <String, String>{'one': _z});
          await press(tester, LogicalKeyboardKey.enter);
          await at(tester, 'op2', tag: true, unsigned: unsigned);
          counts.single.complete();
          await tester.pump();
          await tester.pumpWidget(const SizedBox());
          await answer(tester, <String, String>{'one': _z});
          expect(counts, hasLength(1));
          expect(confirmed, isEmpty);
        });
      });

      for (final (what, check, shown) in <(String, ActionOutcome, String)>[
        ('still moves backwards: the warning', _outcome(backwards: true), _en.dragBackwardsWarning),
        (
          'jj refuses to move now: its reason',
          _outcome(status: ActionStatus.refused, r: _immutableHeadsRefusal),
          _immutableHeadsRefusal.context!,
        ),
      ]) {
        testWidgets('a waiting ↩ on a bookmark that $what, and no move', (tester) async {
          final push = Completer<void>();
          final drops = _Drops((_) => _outcome(backwards: true))..pushGate = push;
          await at(tester, 'op1', drops: drops);
          await answer(tester, <String, String>{'one': _t});
          await press(tester, LogicalKeyboardKey.enter);
          expect(move(tester).busy, isTrue);
          drops.answer = (_) => check;
          await at(tester, 'op2', drops: drops);
          push.complete();
          await answer(tester, <String, String>{'one': _t});
          await tester.pump();
          expect(find.text(shown), findsOneWidget);
          expect(move(tester).busy, isFalse);
          expect(confirmed, isEmpty);
        });
      }

      testWidgets('a waiting ↩ on a bookmark that moves forward now: one move, without a warning', (tester) async {
        final gate = Completer<void>();
        final FakeGraphDrops drops = _history()..gates[DropsQuestion.push] = gate;
        await at(tester, 'op1', drops: drops);
        await answer(tester, <String, String>{'feature/auth-flow': _t});
        await press(tester, LogicalKeyboardKey.enter);
        expect(move(tester).busy, isTrue);
        drops.bookmarks['feature/auth-flow'] = _z;
        final check = Completer<void>();
        drops.gates[DropsQuestion.direction] = check;
        await at(tester, 'op2', drops: drops);
        gate.complete();
        await tester.pump();
        expect(move(tester).busy, isTrue, reason: 'the refs are not read yet');
        await answer(tester, <String, String>{'feature/auth-flow': _z});
        expect(move(tester).busy, isTrue, reason: 'jj has not told the direction yet');
        check.complete();
        await tester.pump();
        await tester.pump();
        expect(move(tester).busy, isFalse);
        expect(confirmed.single.command, 'jj bookmark move feature/auth-flow --to $_y');
        expect(find.textContaining(_en.dragBackwardsWarning), findsNothing);
      });

      final String before = 'a' * 40;
      for (final (what, commit, workingCopy, to) in <(String, String, int, String)>[
        ('that the snapshot rewrites: Move still runs on @', 'b' * 40, 0, '@'),
        ('that is @ no longer: Move runs on its commit', before, 1, before),
      ]) {
        testWidgets('a waiting ↩ on a divergent @ $what', (tester) async {
          GraphLayout divergent(String operationId, {required String commit, required int workingCopy}) => handLayout(
            <(String, int, int)>[(commit, 1, 0), (_y, 0, 0)],
            edges: const <(int, int)>[(0, 1)],
            workingCopy: workingCopy,
            changeIds: const <String>['dddddddddddd', _y],
            flags: const <int>[RecordedGraphLayout.flagDivergent, 0],
            offsets: const <int?>[0, null],
            operationId: operationId,
          );
          final counts = <Completer<int?>>[];
          Future<void> show(GraphLayout layout) => pump(
            tester,
            key: key,
            tag: true,
            target: before,
            layout: layout,
            read: () async => <Bookmark>[localRow('one', _y)],
            unsigned: (_) => (counts..add(Completer<int?>())).last.future,
          );
          await show(divergent('op1', commit: before, workingCopy: 0));
          await press(tester, LogicalKeyboardKey.enter);
          await show(divergent('op2', commit: commit, workingCopy: workingCopy));
          counts.first.complete();
          await tester.pump();
          counts.last.complete();
          await tester.pump();
          expect(confirmed.single, isA<GraphTagSet>().having((a) => a.revision, 'revision', to));
        });
      }
    });
  });
}

/// The outcome of the move to [name]; null when there is none.
typedef _OutcomeOf = ActionOutcome? Function(String name);

/// Answers every bookmark move by [answer] for its name; records each call.
class _Drops implements GraphDrops {
  _Drops(this.answer);
  final calls = <(DropSource, List<DropLocation>)>[];

  _OutcomeOf answer;
  Completer<void>? gate;
  Completer<void>? pushGate;

  @override
  Future<DropActions> dropActions(DropSource source, List<DropLocation> locations) async {
    calls.add((source, locations));
    await gate?.future;
    final ActionOutcome? outcome = answer((source as BookmarkDropSource).name);
    if (outcome == null) {
      throw const ZanshinFfiException('jj.io_error', 'disk');
    }
    return DropActions(
      actions: <DropAction>[DropAction(verb: DropVerb.bookmarkMove, location: 0, outcome: outcome)],
    );
  }

  @override
  Future<String?> commitOf(String revision) => fail('the picker takes no revision');

  @override
  Future<bool> pushLeavesBehind(String bookmark, {required String to}) async {
    await pushGate?.future;
    return false;
  }
}

/// The moves of the tests' bookmarks in [_layout]'s history; [tracked] as in [FakeGraphDrops].
FakeGraphDrops _history({Map<String, String> tracked = const <String, String>{}}) => FakeGraphDrops(
  parents: const <String, List<String>>{
    _t: <String>[_y],
    _y: <String>[_z],
    _w: <String>[_z],
    _z: <String>[],
  },
  // Not const: a test moves a bookmark, as a command in a terminal does.
  bookmarks: <String, String>{
    'here': _z,
    'feature/auth-flow': _t,
    'feature/onboarding/pager': _w,
  },
  tracked: tracked,
);

ActionOutcome _outcome({ActionStatus status = ActionStatus.available, bool backwards = false, ActionRefusal? r}) =>
    ActionOutcome(status: status, refusal: r, combinedDescriptionNeeded: false, movesBackwards: backwards);

/// The graph as it stands at [operationId].
GraphLayout _layoutAt(String? operationId) => handLayout(
  <(String, int, int)>[(_t, 3, 0), (_y, 2, 0), (_w, 2, 1), (_z, 1, 0)],
  edges: const <(int, int)>[(0, 1), (1, 3), (2, 3)],
  prefixLengths: const <int>[2, 2, 2, 2],
  contents: <GraphCommitContent?>[
    for (final String key in <String>[_t, _y, _w, _z]) GraphCommitContent(subject: 'about ${key[0]}'),
  ],
  operationId: operationId,
);
