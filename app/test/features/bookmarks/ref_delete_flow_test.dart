// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/bookmarks/ref_delete_flow.dart';
import 'package:zanshin/src/features/bookmarks/ref_delete_sheet.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();

  group('the request', () {
    test('"has a remote" means a tracked remote of that name, never git', () {
      final request = RefDeleteRequest.of(RefKind.bookmark, 'feat', <Bookmark>[
        localRow('feat', 'k1'),
        remoteRow('feat', 'origin', 'k1'),
        remoteRow('feat', 'git', 'k1'),
        remoteRow('feat', 'fork', 'k1', tracked: false),
        remoteRow('other', 'upstream', 'k1'),
      ]);
      expect(request.remotes, <String>['origin']);
      expect(request.asks, isTrue);
      expect(RefDeleteRequest.of(RefKind.bookmark, 'wip', <Bookmark>[localRow('wip', 'k1')]).asks, isFalse);
    });

    test('a tracked remote that is "not created yet" does not hold it: no question', () {
      final request = RefDeleteRequest.of(RefKind.bookmark, 'new', <Bookmark>[
        localRow('new', 'k1'),
        remoteRow('new', 'origin', null),
      ]);
      expect(request.asks, isFalse);
    });
  });

  group('the steps', () {
    const bookmark = RefDeleteRequest(kind: RefKind.bookmark, name: 'feature/auth-flow', remotes: <String>['origin']);
    const tag = RefDeleteRequest(kind: RefKind.tag, name: 'v1.5.0-rc1', remotes: <String>['origin', 'upstream']);

    test('a bookmark: forget; delete; delete and push', () {
      expect(_commands(bookmark, RefDeleteChoice.onlyHere), <String>['jj bookmark forget feature/auth-flow']);
      expect(_commands(bookmark, RefDeleteChoice.onPush), <String>['jj bookmark delete feature/auth-flow']);
      expect(_commands(bookmark, RefDeleteChoice.now), <String>[
        'jj bookmark delete feature/auth-flow',
        'jj git push --remote origin --bookmark feature/auth-flow',
      ]);
      expect(refDeleteSteps(bookmark, RefDeleteChoice.now).push?.mode, PushMode.custom);
    });

    test('a tag on two remotes: untrack each, then delete; delete; delete and one push to both', () {
      expect(_commands(tag, RefDeleteChoice.onlyHere), <String>[
        'jj tag untrack v1.5.0-rc1@origin',
        'jj tag untrack v1.5.0-rc1@upstream',
        'jj tag delete v1.5.0-rc1',
      ]);
      expect(_commands(tag, RefDeleteChoice.onPush), <String>['jj tag delete v1.5.0-rc1']);
      expect(_commands(tag, RefDeleteChoice.now), <String>[
        'jj tag delete v1.5.0-rc1',
        'jj git push --remote origin --remote upstream --tag v1.5.0-rc1',
      ]);
    });

    test('a glob-like name goes as an exact pattern', () {
      const glob = RefDeleteRequest(kind: RefKind.bookmark, name: 'fix*', remotes: <String>['origin']);
      expect(_commands(glob, RefDeleteChoice.onlyHere), <String>['jj bookmark forget \'exact:"fix*"\'']);
    });
  });

  group('the runner', () {
    test('runs every step in order; a refused step stops the rest, the push included', () async {
      final rig = BookmarkRig(FakeBookmarkListSource(const <Bookmark>[]));
      addTearDown(rig.dispose);
      await pumpEventQueue();
      const tag = RefDeleteRequest(kind: RefKind.tag, name: 'v1', remotes: <String>['origin', 'upstream']);
      // The recorder's lists: each read below sees the steps run so far.
      final List<GraphAction> ran = rig.actions.ran;
      final Set<String> refuse = rig.actions.refuse;
      expect(await rig.deletes.run(tag, RefDeleteChoice.onlyHere), isTrue);
      expect(ran.map((a) => a.command), <String>[
        'jj tag untrack v1@origin',
        'jj tag untrack v1@upstream',
        'jj tag delete v1',
      ]);

      ran.clear();
      refuse.add('jj tag untrack v1@origin');
      expect(await rig.deletes.run(tag, RefDeleteChoice.onlyHere), isFalse);
      final Iterable<String> commandsAfterRefusal = ran.map((a) => a.command);
      expect(commandsAfterRefusal, <String>['jj tag untrack v1@origin']);

      ran.clear();
      refuse.add('jj tag delete v1');
      expect(await rig.deletes.run(tag, RefDeleteChoice.now), isFalse);
      expect(rig.pushes, isEmpty, reason: 'the delete was refused: nothing pushes');
    });

    test('a failed push reports false; without a push port the push step fails', () async {
      final ran = <String>[];
      Future<GraphActionResult> run(GraphAction action) async {
        ran.add(action.command);
        return const GraphActionDone(GraphOutcome(GraphNew()));
      }

      final RefDeleteSteps steps = refDeleteSteps(
        const RefDeleteRequest(kind: RefKind.bookmark, name: 'x', remotes: <String>['origin']),
        RefDeleteChoice.now,
      );
      expect(await runRefDeleteSteps(steps, run: run, push: (_) async => false), isFalse);
      expect(await runRefDeleteSteps(steps, run: run), isFalse);
      expect(ran, <String>['jj bookmark delete x', 'jj bookmark delete x']);
    });

    test('the flow asks only with a tracked remote; Cancel runs nothing', () async {
      final rig = BookmarkRig(FakeBookmarkListSource(const <Bookmark>[]));
      addTearDown(rig.dispose);
      await pumpEventQueue();
      const asked = RefDeleteRequest(kind: RefKind.bookmark, name: 'feat', remotes: <String>['origin']);
      rig.deletes.delete(asked);
      expect(rig.deletes.pending, same(asked));
      rig.deletes.cancel();
      final RefDeleteRequest? pendingAfterCancel = rig.deletes.pending;
      expect(pendingAfterCancel, isNull);
      rig.deletes.delete(asked);
      rig.deletes.confirm(RefDeleteChoice.onlyHere);
      await pumpEventQueue();
      expect(rig.actions.ran.map((a) => a.command), <String>['jj bookmark forget feat']);
    });
  });

  testWidgets('the sheet: title, body, three choices with commands and notes, the middle one chosen; ⌘↩ confirms', (
    tester,
  ) async {
    useShellWindow(tester);
    final chosen = <RefDeleteChoice>[];
    await tester.pumpWidget(
      shellHost(
        RefDeleteSheet(
          request: const RefDeleteRequest(
            kind: RefKind.tag,
            name: 'v1.5.0-rc1',
            remotes: <String>['origin', 'upstream'],
          ),
          choice: _defaultChoice(),
          onConfirm: chosen.add,
          onCancel: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Delete v1.5.0-rc1?'), findsOneWidget);
    expect(find.text('The tag is also on origin, upstream. Where should it go?'), findsOneWidget);
    expect(find.text('Only here — keep it on origin, upstream', findRichText: true), findsOneWidget);
    expect(
      find.text('Here, and on origin, upstream when you push the deletion  default', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Here and on origin, upstream now', findRichText: true), findsOneWidget);
    expect(find.text('Can’t be undone: origin, upstream lose the tag.'), findsOneWidget);
    expect(
      find.text('jj tag delete v1.5.0-rc1\njj git push --remote origin --remote upstream --tag v1.5.0-rc1'),
      findsOneWidget,
    );
    // The "now" choice in the danger tone.
    final Text now = tester.widget<Text>(
      find.ancestor(of: find.text('Here and on origin, upstream now', findRichText: true), matching: find.byType(Text)),
    );
    expect(now.style?.color, ZsColors.night.rem);
    expect(tester.widget<ZsConfirmDialog>(find.byType(ZsConfirmDialog)).tone, ZsConfirmTone.destructive);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
    expect(chosen, <RefDeleteChoice>[RefDeleteChoice.onPush]);

    await tester.tap(find.text('Only here — keep it on origin, upstream', findRichText: true));
    await tester.pump();
    await tester.tap(find.widgetWithText(ZsButton, 'Delete'));
    await tester.pump();
    expect(chosen.last, RefDeleteChoice.onlyHere);
  });

  for (final (RefKind kind, List<String> remotes, String warning) in const <(RefKind, List<String>, String)>[
    (RefKind.bookmark, <String>['origin'], 'Can’t be undone: origin loses the bookmark.'),
    (RefKind.bookmark, <String>['origin', 'upstream'], 'Can’t be undone: origin, upstream lose the bookmark.'),
    (RefKind.tag, <String>['origin'], 'Can’t be undone: origin loses the tag.'),
    (RefKind.tag, <String>['origin', 'upstream'], 'Can’t be undone: origin, upstream lose the tag.'),
  ]) {
    testWidgets('a ${kind.name} on ${remotes.join(' and ')}: the warning has the verb for that many remotes', (
      tester,
    ) async {
      useShellWindow(tester);
      await tester.pumpWidget(
        shellHost(
          RefDeleteSheet(
            request: RefDeleteRequest(kind: kind, name: 'feat', remotes: remotes),
            choice: _defaultChoice(),
            onConfirm: (_) {},
            onCancel: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(warning), findsOneWidget);
    });
  }

  testWidgets('the pointer over a choice row fills only that row; the fill follows the pointer to another row', (
    tester,
  ) async {
    useShellWindow(tester);
    await tester.pumpWidget(
      shellHost(
        RefDeleteSheet(
          request: const RefDeleteRequest(kind: RefKind.bookmark, name: 'feat', remotes: <String>['origin']),
          choice: _defaultChoice(),
          onConfirm: (_) {},
          onCancel: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    final Finder onlyHere = find.text('Only here — keep it on origin', findRichText: true);
    final Finder now = find.text('Here and on origin now', findRichText: true);
    Color? fill(Finder label) =>
        (tester.widget<DecoratedBox>(find.ancestor(of: label, matching: find.byType(DecoratedBox)).first).decoration
                as BoxDecoration)
            .color;
    final ZsColors colors = ZsColors.of(tester.element(find.byType(RefDeleteSheet)));

    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(onlyHere));
    await tester.pump();
    final Color? onlyHereHovered = fill(onlyHere);
    final Color? nowBeforeHover = fill(now);
    expect(onlyHereHovered, colors.flHover);
    expect(nowBeforeHover, isNull);

    await mouse.moveTo(tester.getCenter(now));
    await tester.pump();
    final Color? nowHovered = fill(now);
    final Color? onlyHereAfterHover = fill(onlyHere);
    expect(nowHovered, colors.flHover);
    expect(onlyHereAfterHover, isNull);
  });

  testWidgets('VoiceOver hears each choice\'s label, its default mark, its commands and its note', (tester) async {
    useShellWindow(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      shellHost(
        RefDeleteSheet(
          request: const RefDeleteRequest(kind: RefKind.bookmark, name: 'feat', remotes: <String>['origin']),
          choice: _defaultChoice(),
          onConfirm: (_) {},
          onCancel: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.bySemanticsLabel(
        'Here, and on origin when you push the deletion, default. jj bookmark delete feat. '
        'Undo works until you push. A plain push skips deletions; the Push window offers to push them.',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^Here and on origin now\. jj bookmark delete feat\. jj git push --remote origin')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a project switch closes the old project\'s open sheet', (tester) async {
    useShellWindow(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final a = BookmarkRig(FakeBookmarkListSource(const <Bookmark>[]));
    final b = BookmarkRig(FakeBookmarkListSource(const <Bookmark>[]));
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    Widget host(RefDeleteFlow flow) => shellHost(RefDeleteHost(flow: flow, child: const SizedBox.expand()));
    await tester.pumpWidget(host(a.deletes));
    a.deletes.delete(const RefDeleteRequest(kind: RefKind.bookmark, name: 'feat', remotes: <String>['origin']));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final Finder sheet = find.bySemanticsIdentifier('ref-delete-sheet');
    expect(sheet, findsOneWidget);

    await tester.pumpWidget(host(b.deletes));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sheet, findsNothing);
    semantics.dispose();
  });

  testWidgets('every new sheet starts at the default choice; the shown and the leaving sheet keep their own', (
    tester,
  ) async {
    useShellWindow(tester);
    final rig = BookmarkRig(FakeBookmarkListSource(const <Bookmark>[]));
    addTearDown(rig.dispose);
    await tester.pumpWidget(shellHost(RefDeleteHost(flow: rig.deletes, child: const SizedBox.expand())));
    RefDeleteChoice? chosen() =>
        tester.widget<RadioGroup<RefDeleteChoice>>(find.byType(RadioGroup<RefDeleteChoice>)).groupValue;
    Future<void> chooseOnlyHere() async {
      await tester.tap(find.text('Only here — keep it on origin', findRichText: true));
      await tester.pump();
    }

    const feat = RefDeleteRequest(kind: RefKind.bookmark, name: 'feat', remotes: <String>['origin']);
    const wip = RefDeleteRequest(kind: RefKind.bookmark, name: 'wip', remotes: <String>['origin']);
    rig.deletes.delete(feat);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await chooseOnlyHere();
    final RefDeleteChoice? chosenFirst = chosen();
    expect(chosenFirst, RefDeleteChoice.onlyHere);

    rig.deletes.delete(feat);
    await tester.pump();
    final RefDeleteChoice? chosenAgain = chosen();
    expect(chosenAgain, RefDeleteChoice.onlyHere, reason: 'the same request keeps its sheet');

    rig.deletes.cancel();
    await tester.pump();
    final RefDeleteChoice? chosenLeaving = chosen();
    expect(chosenLeaving, RefDeleteChoice.onlyHere, reason: 'the leaving sheet keeps its choice');

    rig.deletes.delete(wip);
    await tester.pump();
    expect(find.text('Delete wip?'), findsOneWidget);
    final RefDeleteChoice? chosenNext = chosen();
    expect(chosenNext, RefDeleteChoice.onPush, reason: 'another request is a new sheet');

    await tester.pump(const Duration(milliseconds: 400));
    await chooseOnlyHere();
    rig.deletes.cancel();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RadioGroup<RefDeleteChoice>), findsNothing);

    rig.deletes.delete(wip);
    await tester.pump();
    final RefDeleteChoice? chosenReopened = chosen();
    expect(chosenReopened, RefDeleteChoice.onPush, reason: 'after the sheet is gone, the same request is a new sheet');
    rig.deletes.cancel();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}

List<String> _commands(RefDeleteRequest request, RefDeleteChoice choice) =>
    refDeleteCommands(refDeleteSteps(request, choice));

/// A sheet's chosen option at the default, disposed after the test.
ValueNotifier<RefDeleteChoice> _defaultChoice() {
  final choice = ValueNotifier<RefDeleteChoice>(RefDeleteChoice.onPush);
  addTearDown(choice.dispose);
  return choice;
}
