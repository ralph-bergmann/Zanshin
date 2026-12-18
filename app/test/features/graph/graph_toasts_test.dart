// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart' show AsyncValueSetter;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/bold_marks.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_undo_timeline.dart' show testOperation;
import '../../helpers/icon_registry.dart';
import '../../helpers/immutable_refusal.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/toast_lines.dart';
import 'graph_harness.dart';

// Full 32-letter change ids, as the layout keys cards; their shortest prefixes come from the layout.
const _a = 'ovknlmrozzkkkkkkkkkkkkkkkkkkkkkk';
const _b = 'vruxwmqvzzkkkkkkkkkkkkkkkkkkkkkk';
const _c = 'kxqpsytnzzkkkkkkkkkkkkkkkkkkkkkk';
// A divergent change's card and a hidden commit's card, keyed by their commit ids.
const _d = 'd0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0';
const _h = 'e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0';
const _dChange = 'nnnnnnnnzzkkkkkkkkkkkkkkkkkkkkkk';

void main() {
  setUpIconRegistry();

  late ScriptedGraphSource source;
  late _Actions actions;
  late GraphViewModel model;
  late ShellToasts toasts;
  late GraphToasts binding;

  Future<void> start(WidgetTester tester) async {
    source = ScriptedGraphSource(respond: (_) => _layout());
    actions = _Actions();
    model = GraphViewModel()..init(source, actions: actions);
    toasts = ShellToasts();
    binding = GraphToasts(model, toasts);
    useShellWindow(tester);
    await tester.pumpWidget(
      shellHost(
        BackdropGroup(
          child: Center(
            child: ListenableBuilder(
              listenable: toasts,
              builder: (context, _) => toasts.occupied ? ShellToastView(toasts: toasts) : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// A widget test on a started rig, torn down before the binding checks its timers.
  void toastTest(String description, WidgetTesterCallback body) => testWidgets(description, (tester) async {
    await start(tester);
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    binding.dispose();
    model.dispose();
    toasts.dispose();
  });

  /// Runs [action] and lets its toast enter.
  Future<void> run(WidgetTester tester, GraphAction action) async {
    await tester.runAsync(() => model.run(action));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// The newest toast still showing, as its entry builds it.
  ZsToast? shown(WidgetTester tester) {
    final Finder view = find.byType(ShellToastView);
    final ShellToastEntry? current = toasts.current;
    return current == null || view.evaluate().isEmpty ? null : current.build(tester.element(view), () {});
  }

  String? text(WidgetTester tester) => shown(tester)?.message.toPlainText();

  List<String> buttons(WidgetTester tester) => <String>[
    for (final ZsToastAction action in shown(tester)?.actions ?? const <ZsToastAction>[]) action.label,
  ];

  /// The leaf spans of the shown toast's text.
  List<TextSpan> leaves(WidgetTester tester) {
    final spans = <TextSpan>[];
    shown(tester)!.message.visitChildren((span) {
      if (span is TextSpan && span.text != null) {
        spans.add(span);
      }
      return true;
    });
    return spans;
  }

  toastTest('abandon: "Abandoned ‹a›" with Undo; the id is 8 characters, its layout prefix bold', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    expect(text(tester), 'Abandoned ovknlmro');
    expect(buttons(tester), <String>['Undo']);
    final ZsToastAction undo = shown(tester)!.actions.single;
    expect(undo.tooltip, 'Takes back the last operation.');
    expect(undo.cmd, 'jj undo');
    expect(undo.tooltip, isNot(contains(undo.label)));
    expect(boldMarks(shown(tester)!.message), 'Abandoned *ovk*nlmro');
    final TextSpan bold = leaves(tester).firstWhere((span) => span.text == 'ovk');
    expect(bold.style?.fontFamily, ZsType.monoFamily);
  });

  toastTest('a prefix longer than 8 shows in full; of an id the layout lacks nothing is bold', (tester) async {
    await run(tester, const GraphAbandon(<String>[_b, 'zzzzzzzzzzzz']));
    expect(boldMarks(shown(tester)!.message), 'Abandoned *vruxwmqvz* and zzzzzzzz');
  });

  toastTest('several: a localized list', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a, _b, _c]));
    expect(text(tester), 'Abandoned ovknlmro, vruxwmqvz and kxqpsytn');
  });

  toastTest('revert: "Reverted ‹x› — ‹y› undoes it"', (tester) async {
    actions.born = const <String>[_c];
    await run(tester, const GraphRevert(_b));
    expect(text(tester), 'Reverted vruxwmqvz — kxqpsytn undoes it');
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('revert without a new change: "Reverted ‹x›"', (tester) async {
    await run(tester, const GraphRevert(_b));
    expect(text(tester), 'Reverted vruxwmqvz');
  });

  toastTest('squash: -r into its parent, --from into --into, the source falling back to what jj abandoned', (
    tester,
  ) async {
    await run(tester, const GraphSquash(revision: _b));
    expect(text(tester), 'Squashed vruxwmqvz into kxqpsytn');
    await run(tester, const GraphSquash(from: <String>[_a], into: _c));
    expect(text(tester), 'Squashed ovknlmro into kxqpsytn');
    actions.abandoned = const <String>[_a];
    await run(tester, const GraphSquash());
    expect(text(tester), 'Squashed ovknlmro into vruxwmqvz');
  });

  toastTest('squash -r whose parent is not shown: "Squashed ‹x› into its parent", not the first shown ancestor', (
    tester,
  ) async {
    // kxqpsytn is reached from vruxwmqvz over an indirect edge: the parent in between is hidden.
    source.respond = (_) => _layout(operationId: 'op1', indirect: const <int>{1});
    await run(tester, const GraphAbandon(<String>[_a]));
    await tester.runAsync(model.reloaded);
    await tester.pump();
    await run(tester, const GraphSquash(revision: _b));
    expect(text(tester), 'Squashed vruxwmqvz into its parent');
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('the divergent and the hidden card (keyed by commit id) read as their change id with /n; a squash -r of '
      'the hidden one, whose parent sits behind an indirect edge, goes "into its parent"', (tester) async {
    await tester.runAsync(model.reloaded);
    expect(model.layout?.indexOfKey(_h), isNotNull);
    await run(tester, const GraphSquash(revision: _d));
    expect(
      boldMarks(shown(tester)!.message),
      'Squashed *nn*nnnnnn*/1* into *kx*qpsytn',
      reason: "the divergent card's parent edge is direct",
    );
    await run(tester, const GraphSquash(revision: _h));
    expect(boldMarks(shown(tester)!.message), 'Squashed *qq*qqqqqq*/2* into its parent');
    await run(tester, const GraphRebase(source: <String>[_h], onto: <String>[_d]));
    expect(boldMarks(shown(tester)!.message), 'Moved *qq*qqqqqq*/2* onto *nn*nnnnnn*/1*');
    expect(buttons(tester), <String>['Undo']);
  });

  group('a toast names a commit as it is after the verb:', () {
    /// The rig with a layout at a known operation, which [GraphViewModel] asks jj about after a verb.
    Future<void> at(WidgetTester tester, List<FoundChange> commits) async {
      source
        ..respond = ((_) => _layout(operationId: 'before'))
        ..commits = commits;
      await tester.runAsync(model.reloaded);
      await tester.pump();
      expect(model.layout?.operationId, 'before');
    }

    const moved = FoundChange(
      commitId: 'd1d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1',
      sinceCommitId: _d,
      changeId: _dChange,
      commitPrefixLen: 1,
      changePrefixLen: 3,
      changeOffset: 0,
    );

    toastTest('the offset the verb moved, in one read of the verb\'s operation', (tester) async {
      await at(tester, const <FoundChange>[moved]);
      await run(tester, const GraphRebase(source: <String>[_d], onto: <String>[_c]));
      expect(boldMarks(shown(tester)!.message), 'Moved *nnn*nnnnn*/0* onto *kx*qpsytn');
      final ({String operationId, String expression, String shortPrefixes, String? since}) read = source.finds.single;
      expect((read.operationId, read.since), (actions.head, 'before'));
      expect(read.shortPrefixes, source.defaults.shortPrefixes, reason: "the graph's prefixes");
    });

    toastTest('a read jj refuses leaves the success, with what the layout knew', (tester) async {
      await at(tester, const <FoundChange>[moved]);
      for (final failure in <Object>[
        const ZanshinFfiException('jj.io_error', 'disk full'),
        RepoHandleClosedError(),
      ]) {
        source.findFailure = failure;
        await run(tester, const GraphRebase(source: <String>[_d], onto: <String>[_c]));
        expect(boldMarks(shown(tester)!.message), 'Moved *nn*nnnnnn*/1* onto *kx*qpsytn');
        expect(buttons(tester), <String>['Undo']);
        expect(model.actionsEnabled, isTrue);
      }
    });

    toastTest('an abandoned commit keeps its name from before, also once the graph lacks its card', (tester) async {
      await at(tester, const <FoundChange>[moved]);
      source.respond = (_) => handLayout(const <(String, int, int)>[(_c, 0, 0)], operationId: 'after');
      await run(tester, const GraphAbandon(<String>[_d, _a]));
      await tester.runAsync(model.reloaded);
      await tester.pump();
      expect(model.layout?.indexOfKey(_d), isNull);
      expect(boldMarks(shown(tester)!.message), 'Abandoned *nn*nnnnnn*/1* and *ovk*nlmro');
      expect(source.finds, isEmpty);
    });

    toastTest('of the targets the ones jj abandoned, when it skipped hidden ones', (tester) async {
      await at(tester, const <FoundChange>[]);
      actions
        ..abandoned = const <String>[_dChange]
        ..skippedHidden = 1;
      await run(tester, const GraphAbandon(<String>[_d, _h]));
      expect(boldMarks(shown(tester)!.message), endsWith('Abandoned *nn*nnnnnn*/1*'));
    });

    toastTest('a squashed source that jj abandoned keeps its name too, not the /n of a hidden commit', (tester) async {
      await at(tester, const <FoundChange>[
        FoundChange(commitId: 'c$_a', changeId: _a, commitPrefixLen: 1, changePrefixLen: 3, changeOffset: 0),
      ]);
      actions.abandoned = const <String>[_a];
      await run(tester, const GraphSquash(from: <String>[_a], into: _c));
      expect(boldMarks(shown(tester)!.message), 'Squashed *ovk*nlmro into *kx*qpsytn');
    });

    toastTest('the change a revert made, which no layout has yet', (tester) async {
      const inverse = 'ttttttttzzkkkkkkkkkkkkkkkkkkkkkk';
      await at(tester, const <FoundChange>[
        FoundChange(commitId: 'ct', changeId: inverse, commitPrefixLen: 1, changePrefixLen: 2),
      ]);
      actions.born = const <String>[inverse];
      await run(tester, const GraphRevert(_b));
      expect(boldMarks(shown(tester)!.message), 'Reverted *vruxwmqvz* — *tt*tttttt undoes it');
    });

    toastTest('the change a split made, which no layout has yet', (tester) async {
      const rest = 'ttttttttzzkkkkkkkkkkkkkkkkkkkkkk';
      await at(tester, const <FoundChange>[
        FoundChange(commitId: 'ct', changeId: rest, commitPrefixLen: 1, changePrefixLen: 2),
      ]);
      actions.born = const <String>[rest];
      await run(tester, const GraphSplit(_b, message: <String>['x'], paths: <String>['a.txt']));
      expect(boldMarks(shown(tester)!.message), contains('*tt*tttttt'));
    });

    toastTest('an absorb\'s source that jj rewrote, with the /n it has now', (tester) async {
      await at(tester, const <FoundChange>[moved]);
      actions.absorbedInto = const <String>[_c];
      await run(tester, const GraphAbsorb(_d));
      expect(boldMarks(shown(tester)!.message), 'Absorbed *nnn*nnnnn*/0* into 1 change');
    });

    toastTest('an absorb\'s emptied source too, which jj\'s answer does not list as abandoned', (tester) async {
      await at(tester, const <FoundChange>[
        FoundChange(commitId: 'c$_a', changeId: _a, commitPrefixLen: 1, changePrefixLen: 3, changeOffset: 0),
      ]);
      actions.absorbedInto = const <String>[_c];
      await run(tester, const GraphAbsorb(_a));
      expect(boldMarks(shown(tester)!.message), 'Absorbed *ovk*nlmro into 1 change');
    });

    toastTest('the divergent @ a verb ran on as `@`', (tester) async {
      source
        ..respond = ((_) => handLayout(
          const <(String, int, int)>[(_d, 1, 0), (_c, 0, 0)],
          edges: const <(int, int)>[(0, 1)],
          workingCopy: 0,
          changeIds: const <String>[_dChange, _c],
          flags: const <int>[RecordedGraphLayout.flagDivergent, 0],
          offsets: const <int?>[1, null],
          prefixLengths: const <int>[2, 2],
          operationId: 'before',
        ))
        ..commits = const <FoundChange>[moved];
      model.reload();
      await tester.runAsync(model.reloaded);
      await run(tester, const GraphRebase(source: <String>['@'], onto: <String>[_c]));
      expect(boldMarks(shown(tester)!.message), 'Moved *nnn*nnnnn*/0* onto *kx*qpsytn');
    });

    toastTest('verbs whose toast names no change read only a /n that may move, for the menu\'s Undo', (tester) async {
      await at(tester, const <FoundChange>[moved]);
      await run(tester, const GraphNew(parents: <String>[_a]));
      await run(tester, const GraphEdit(_a));
      await run(tester, const GraphDescribe(_a, 'x'));
      await run(tester, const GraphBookmarkDelete(<String>['main']));
      expect(source.finds, isEmpty);
      for (final action in const <GraphAction>[
        GraphNew(parents: <String>[_d]),
        GraphEdit(_d),
        GraphDescribe(_d, 'x'),
      ]) {
        await run(tester, action);
        expect(model.undoable?.nameOf(_d)?.short(), 'nnnnnnnn/0', reason: action.command);
      }
    });

    toastTest('Undo and Redo show a commit id in the command as its change id with /n', (tester) async {
      await at(tester, const <FoundChange>[
        FoundChange(commitId: _d, changeId: _dChange, commitPrefixLen: 1, changePrefixLen: 2, changeOffset: 3),
      ]);
      await run(tester, const GraphAbandon(<String>[_d]));
      await tester.runAsync(model.undoLast);
      await tester.pump();
      expect(text(tester), 'Undid jj abandon nnnnnnnn/3');
      await tester.runAsync(model.redoLast);
      await tester.pump();
      expect(text(tester), 'Redid jj abandon nnnnnnnn/3');
      expect(source.finds.map((read) => read.since), <String?>[null, null]);
    });

    toastTest('a change id in an undone command names its change: no /n, also once it is divergent', (tester) async {
      await at(tester, const <FoundChange>[
        FoundChange(commitId: 'c$_b', changeId: _b, commitPrefixLen: 1, changePrefixLen: 9, changeOffset: 0),
      ]);
      await run(tester, const GraphAbandon(<String>[_b]));
      await tester.runAsync(model.undoLast);
      await tester.pump();
      expect(text(tester), 'Undid jj abandon vruxwmqvz');
    });
  });

  toastTest(
    'a commit id jj does not find stays 12 digits, in the verb and in its Undo and Redo; a full change id its graph id',
    (
      tester,
    ) async {
      const commit = '0123456789abcdef0123456789abcdef01234567';
      await run(tester, const GraphAbandon(<String>[commit]));
      expect(text(tester), 'Abandoned 0123456789ab');
      await tester.tap(find.text('Undo'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(text(tester), 'Undid jj abandon 0123456789ab');
      await tester.tap(find.text('Redo'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(text(tester), 'Redid jj abandon 0123456789ab');

      const full = 'vruxwmqvzyxwvutsrqponmlkzyxwvuts';
      await run(tester, const GraphAbandon(<String>[full]));
      await tester.tap(find.text('Undo'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(text(tester), 'Undid jj abandon vruxwmqv');
    },
  );

  toastTest('Story 10.36 absorb: "Absorbed ‹x› into N change(s)" with Undo; nothing absorbable is "Nothing changed."', (
    tester,
  ) async {
    actions.absorbedInto = const <String>[_c];
    await run(tester, const GraphAbsorb(_b));
    expect(text(tester), 'Absorbed vruxwmqvz into 1 change');
    expect(buttons(tester), <String>['Undo']);
    actions.absorbedInto = const <String>[_a, _c];
    await run(tester, const GraphAbsorb(_b));
    expect(text(tester), 'Absorbed vruxwmqvz into 2 changes');
    actions
      ..noOp = true
      ..warnings = const <ZanshinWarning>[_warning];
    await run(tester, const GraphAbsorb(_b));
    expect(text(tester), 'Nothing changed. · Name and email not configured.');
    expect(buttons(tester), isEmpty);
  });

  toastTest('Story 10.10: the drop verbs — moved onto, inserted after / before, merged, duplicated', (tester) async {
    await run(tester, const GraphRebase(source: <String>[_a], onto: <String>[_c]));
    expect(text(tester), 'Moved ovknlmro onto kxqpsytn');
    await run(tester, const GraphRebase(revisions: <String>[_a], insertAfter: <String>[_c]));
    expect(text(tester), 'Inserted ovknlmro after kxqpsytn');
    await run(tester, const GraphRebase(revisions: <String>[_a], insertBefore: <String>[_c]));
    expect(text(tester), 'Inserted ovknlmro before kxqpsytn');
    await run(tester, const GraphNew(parents: <String>[_c, _a]));
    expect(text(tester), 'Merged ovknlmro and kxqpsytn in a new change');
    await run(tester, const GraphDuplicate(revisions: <String>[_a], onto: <String>[_c]));
    expect(text(tester), 'Duplicated ovknlmro onto kxqpsytn');
  });

  toastTest('bookmarks: created on the revision or @, deleted, moved, renamed', (tester) async {
    await run(tester, const GraphBookmarkCreate(<String>['main'], revision: _b));
    expect(text(tester), 'Created main on vruxwmqvz');
    await run(tester, const GraphBookmarkCreate(<String>['main']));
    expect(text(tester), 'Created main on @');
    actions.at = _a;
    await run(tester, const GraphBookmarkCreate(<String>['main', 'dev']));
    expect(text(tester), 'Created main and dev on ovknlmro');
    await run(tester, const GraphBookmarkDelete(<String>['main']));
    expect(text(tester), 'Deleted main');
    await run(tester, const GraphBookmarkMove(<String>['main'], to: _c));
    expect(text(tester), 'Moved main to kxqpsytn');
    await run(tester, const GraphBookmarkMove(<String>['main']));
    expect(text(tester), 'Moved main to ovknlmro');
    await run(tester, const GraphBookmarkMove(<String>['main'], to: 'trunk() | @-'));
    expect(text(tester), 'Moved main to trunk() | @-', reason: 'a typed revision shows as typed, not cut');
    await run(tester, const GraphBookmarkRename('main', 'trunk'));
    expect(text(tester), 'Renamed main to trunk');
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('a verb run as `@` from a divergent @ (keyed by its commit id) names that card by its change id and /n', (
    tester,
  ) async {
    const wcKey = '0123456789abcdef0123456789abcdef01234567';
    source.respond = (_) => handLayout(
      <(String, int, int)>[(wcKey, 2, 0), (_b, 1, 0), (_c, 0, 0)],
      edges: <(int, int)>[(0, 1), (1, 2)],
      workingCopy: 0,
      changeIds: const <String>[_a, _b, _c],
      flags: const <int>[RecordedGraphLayout.flagDivergent, 0, 0],
      offsets: const <int?>[1, null, null],
      prefixLengths: const <int>[3, 9, 2],
      operationId: 'op1',
    );
    await run(tester, const GraphAbandon(<String>[_c]));
    await tester.runAsync(model.reloaded);
    await tester.pump();
    await run(tester, const GraphAbandon(<String>['@']));
    expect(boldMarks(shown(tester)!.message), 'Abandoned *ovk*nlmro*/1*');
    await run(tester, const GraphBookmarkMove(<String>['main'], to: '@'));
    expect(text(tester), 'Moved main to ovknlmro/1', reason: 'Move existing here… on that card sends `@`');
    actions.at = _a;
    await run(tester, const GraphBookmarkCreate(<String>['main']));
    expect(text(tester), 'Created main on ovknlmro/1', reason: 'without a revision jj takes @');
  });

  toastTest('track / untrack: "Started tracking ‹name@remote›", "Stopped tracking ‹…›", with Undo', (tester) async {
    await run(tester, const GraphBookmarkTrack('release/1.5.x', 'origin'));
    expect(text(tester), 'Started tracking release/1.5.x@origin');
    expect(buttons(tester), <String>['Undo']);
    expect(leaves(tester).last.style?.fontFamily, ZsType.monoFamily);
    await run(tester, const GraphBookmarkUntrack('main', 'origin'));
    expect(text(tester), 'Stopped tracking main@origin');
  });

  toastTest('track / untrack show the name and the remote that jj quotes without quotes', (tester) async {
    await run(tester, const GraphBookmarkTrack('foo--bar', 'origin'));
    expect(text(tester), 'Started tracking foo--bar@origin');
    await run(tester, const GraphBookmarkUntrack('a "b"', 'up--stream'));
    expect(text(tester), 'Stopped tracking a "b"@up--stream');
    await run(tester, const GraphTagTrack('v1', 'up--stream'));
    expect(text(tester), 'Started tracking tag v1@up--stream');
    await run(tester, const GraphTagUntrack('v1+', 'origin'));
    expect(text(tester), 'Stopped tracking tag v1+@origin');
  });

  toastTest('new, edit and describe show no toast; with warnings, the warnings in the warn tone', (tester) async {
    await run(tester, const GraphNew(parents: <String>[_a]));
    await run(tester, const GraphEdit(_b));
    await run(tester, const GraphDescribe(_b, 'x'));
    expect(toasts.current, isNull);

    actions.warnings = const <ZanshinWarning>[_warning, _otherWarning];
    await run(tester, const GraphEdit(_b));
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), 'Name and email not configured. · Method `x` is deprecated.');
    expect(buttons(tester), isEmpty);
  });

  toastTest('a warning jj gives several times shows once, where it came first, with and without an outcome', (
    tester,
  ) async {
    actions.warnings = const <ZanshinWarning>[_warning, _warning, _otherWarning, _warning];
    await run(tester, const GraphAbandon(<String>[_a]));
    expect(
      find.text(
        'Abandoned ovknlmro · Name and email not configured. · Method `x` is deprecated.',
        findRichText: true,
      ),
      findsOneWidget,
    );

    actions.warnings = const <ZanshinWarning>[_warning, _warning];
    await run(tester, const GraphEdit(_b));
    expect(find.text('Name and email not configured.', findRichText: true), findsOneWidget);
  });

  toastTest('a success with warnings adds a warn clause', (tester) async {
    actions.warnings = const <ZanshinWarning>[_warning];
    await run(tester, const GraphAbandon(<String>[_a]));
    expect(text(tester), 'Abandoned ovknlmro · Name and email not configured.');
    final TextSpan clause = leaves(tester).last;
    expect(clause.style?.color, ZsColors.night.warn);
    expect(toasts.badge, 0, reason: 'the toast still shows it');
    await tester.pump(const Duration(seconds: 15));
    expect(toasts.current, isNull, reason: 'it goes by itself');
    expect(toasts.badge, 1, reason: "jj's warning counts until it is seen");
  });

  toastTest('a backwards bookmark move shows jj\'s warning in its toast, with Undo', (tester) async {
    actions.warnings = const <ZanshinWarning>[
      ZanshinWarning(
        code: ZanshinWarningCode.bookmarkMovedBackwards,
        message: 'Moving bookmarks backwards or sideways: main',
      ),
    ];
    await run(tester, const GraphBookmarkMove(<String>['main'], to: _c));
    expect(text(tester), 'Moved main to kxqpsytn · Moving bookmarks backwards or sideways: main');
    expect(leaves(tester).last.style?.color, ZsColors.night.warn);
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('an older toast loses its Undo once a newer own operation exists', (tester) async {
    actions.warnings = const <ZanshinWarning>[_warning];
    await run(tester, const GraphAbandon(<String>[_a]));
    final ShellToastEntry warned = toasts.shown.single;
    List<String> labels(ShellToastEntry entry) => <String>[
      for (final ZsToastAction action in entry.build(tester.element(find.byType(ShellToastView)), () {}).actions)
        action.label,
    ];
    expect(labels(warned), <String>['Undo']);

    actions.warnings = const <ZanshinWarning>[];
    await run(tester, const GraphAbandon(<String>[_c]));
    expect(toasts.shown.first, warned, reason: 'it still shows');
    expect(labels(warned), isEmpty);
    expect(buttons(tester), <String>['Undo'], reason: 'the newer toast has it');
    expect(find.text('Undo'), findsOneWidget);
  });

  toastTest('the message of an undo loses its Redo once a newer own operation exists', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    await tester.runAsync(() => model.undoLast());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final ShellToastEntry undid = toasts.messages.first.entry;
    List<String> labels() => <String>[
      for (final ZsToastAction action in undid.build(tester.element(find.byType(ShellToastView)), () {}).actions)
        action.label,
    ];
    expect(labels(), <String>['Redo']);

    await run(tester, const GraphAbandon(<String>[_c]));
    expect(labels(), isEmpty);
  });

  toastTest('a push toast loses its Undo once the graph lands at a newer own operation', (
    tester,
  ) async {
    final remotes = FakeRemoteSync()
      ..pushAnswer = (_) => pushResult(
        <String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        },
        recorded: true,
        warnings: const <ZanshinWarning>[
          ZanshinWarning(code: ZanshinWarningCode.pushSigningSkippedImmutable, message: 'Skipped signing 1 commits:'),
        ],
      );
    final sync = SyncModel(sync: remotes, graph: model, toasts: toasts, pollSetting: () => RemotePollSetting.off);
    await tester.pump();
    await sync.pushNow(
      const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main']),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(toasts.shown, hasLength(1));
    expect(find.bySemanticsIdentifier('sync-toast-undo'), findsOneWidget);

    source.respond = (_) => _layout(operationId: 'op1');
    await run(tester, const GraphAbandon(<String>[_c]));
    await tester.runAsync(model.reloaded);
    await tester.pump();
    expect(model.layout?.operationId, 'op1');
    expect(find.textContaining('Pushed main to origin'), findsOneWidget, reason: 'the push toast keeps its text');
    expect(find.bySemanticsIdentifier('sync-toast-undo'), findsNothing);
    expect(find.text('Undo'), findsOneWidget, reason: "the abandon's toast has it");
    sync.dispose();
  });

  toastTest('a second stale failure replaces the first', (tester) async {
    source.update = () async => throw const ZanshinFfiException('jj.io_error', 'disk full');
    await tester.runAsync(model.updateStale);
    await tester.pump();
    final ShellToastEntry first = toasts.current!;
    expect(first.kind, isNotNull);
    source.update = () async => throw const ZanshinFfiException('jj.io_error', 'still full');
    await tester.runAsync(model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(toasts.shown, hasLength(1));
    expect(toasts.shows(first), isFalse);
    expect(text(tester), 'Updating the working copy failed — still full');
  });

  toastTest('a kept message names its changes once the model is gone, which keeps no graph', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    final BuildContext context = tester.element(find.byType(ShellToastView));
    final disposedSource = ScriptedGraphSource(respond: (_) => _layout(operationId: 'op0'));
    // A born change makes the landing a transition, which holds both graphs.
    final disposed = GraphViewModel()..init(disposedSource, actions: _Actions()..born = const <String>[_c]);
    final other = ShellToasts();
    final otherBinding = GraphToasts(disposed, other);
    await tester.pump();
    disposedSource.respond = (_) => _layout(operationId: 'op1');
    await tester.runAsync(() => disposed.run(const GraphAbandon(<String>[_a])));
    await tester.runAsync(disposed.reloaded);
    expect(disposed.layout, isNotNull);
    expect(disposed.transition, isNotNull);
    other.leave();
    otherBinding.dispose();
    disposed.dispose();
    expect(disposed.layout, isNull);
    expect(disposed.transition, isNull);
    final InlineSpan message = other.messages.single.entry.build(context, () {}).message;
    expect(message.toPlainText(), 'Abandoned ovknlmro');
    expect(boldMarks(message), 'Abandoned *ovk*nlmro');
    other.dispose();
  });

  toastTest('a verb, a refused commit and an update-stale that end after the project was left join its list', (
    tester,
  ) async {
    final BuildContext context = tester.element(find.byType(BackdropGroup));
    Future<String> late(AsyncValueSetter<GraphViewModel> call, {ZanshinFfiException? refuse}) async {
      final gate = Completer<void>();
      final source = ScriptedGraphSource(respond: (_) => _layout())
        ..update = () async {
          await gate.future;
          throw const ZanshinFfiException('jj.io_error', 'disk full');
        };
      final left = GraphViewModel()
        ..init(
          source,
          actions: _Actions()
            ..gate = gate
            ..refuse = refuse,
        );
      final kept = ShellToasts();
      final leftBinding = GraphToasts(left, kept);
      await tester.pump();
      left.select(_a);
      final Future<void> ended = call(left);
      await tester.pump();
      kept.leave();
      leftBinding.dispose();
      left.dispose();
      // The project is open again before the verb ends: its new objects own the toasts now.
      kept.enter();
      gate.complete();
      await tester.runAsync(() => ended);
      expect(kept.current, isNull);
      final ShellMessage message = kept.messages.single;
      expect(message.live, isFalse, reason: 'its actions would run on the disposed model');
      final String said = message.entry.build(context, () {}).message.toPlainText();
      kept.dispose();
      return said;
    }

    expect(await late((model) => model.run(const GraphAbandon(<String>[_a]))), 'Abandoned ovknlmro');
    expect(
      await late(
        (model) => model.run(const GraphCommit(_a, message: <String>['x'])),
        refuse: const ZanshinFfiException('jj.invalid_input', 'No such path'),
      ),
      'No such path',
      reason: 'the composer that would show it is gone',
    );
    expect(
      await late(
        (model) => model.run(const GraphIgnore(path: 'a', place: IgnorePlace.project, rule: 'a')),
        refuse: const ZanshinFfiException('jj.io_error', 'Read-only file'),
      ),
      'Read-only file',
      reason: 'the ignore dialog is gone too',
    );
    expect(await late((model) => model.updateStale()), 'Updating the working copy failed — disk full');
    expect(
      await late((model) async {
        await model.run(const GraphEdit(_a));
        model.reportRefusal(const GraphAbandon(<String>[_a]), const ZanshinFfiException('jj.io_error', 'No diff'));
      }),
      'No diff',
      reason: 'a read that ended after the project was left',
    );
  });

  toastTest('a success without warnings never counts; a warning-only toast does once it went', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    await tester.pump(const Duration(milliseconds: 6600));
    expect(toasts.current, isNull);
    expect(toasts.badge, 0);
    actions.warnings = const <ZanshinWarning>[_warning];
    await run(tester, const GraphEdit(_b));
    await tester.pump(const Duration(seconds: 15));
    expect(toasts.current, isNull);
    expect(toasts.badge, 1);
    expect(toasts.badgeTone, ZsBadgeTone.warn);
  });

  toastTest('Undo calls undoLast once: "Undid jj …" with Redo follows; its Redo calls redoLast once', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final Matcher once = hasLength(1);
    expect(actions.ran.whereType<GraphUndo>(), once);
    expect(text(tester), 'Undid jj abandon ovknlmro');
    expect(buttons(tester), <String>['Redo']);
    expect(shown(tester)!.actions.single.tooltip, 'Brings back what the last undo took back.');
    expect(shown(tester)!.actions.single.cmd, 'jj redo');

    await tester.tap(find.text('Redo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(actions.ran.whereType<GraphRedo>(), once);
    expect(text(tester), 'Redid jj abandon ovknlmro');
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('after a foreign operation the button goes and the text stays; a late Undo says nothing was undone', (
    tester,
  ) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    actions.head = 'foreign';
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(actions.ran.whereType<GraphUndo>(), isEmpty);
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), 'Nothing undone — another operation came after it');

    await run(tester, const GraphAbandon(<String>[_b]));
    expect(buttons(tester), <String>['Undo']);
    actions.head = 'foreign';
    source.emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(text(tester), 'Abandoned vruxwmqvz');
    expect(buttons(tester), isEmpty);
  });

  toastTest('commit: "Committed ‹x› · “subject”", or "Committed ‹x›" without one; split names the rest', (
    tester,
  ) async {
    actions.born = const <String>[_c];
    await run(tester, const GraphCommit(_a, message: <String>['Fix the parser', 'Body']));
    expect(text(tester), 'Committed ovknlmro · “Fix the parser”');
    expect(buttons(tester), <String>['Undo']);
    await run(tester, const GraphCommit(_a, message: <String>['']));
    expect(text(tester), 'Committed ovknlmro');
    await run(tester, const GraphSplit(_b, message: <String>['Part'], paths: <String>['a.txt']));
    expect(text(tester), 'Split vruxwmqvz — the rest is now kxqpsytn');
    expect(buttons(tester), <String>['Undo']);
    // Its Undo names the change by its full id, as every other verb's.
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Undid jj split -r vruxwmqvz -m Part root-file:a.txt');
  });

  toastTest('Story 10.53: discard: "Discarded ‹what› from @" or "from ‹x›" with Undo; Undo runs jj undo of it', (
    tester,
  ) async {
    await run(
      tester,
      const GraphRestore(
        _a,
        what: GraphDiffWhat(files: 2, hunks: 2, whole: true),
        paths: <String>['a.txt', 'b.txt'],
      ),
    );
    expect(text(tester), 'Discarded 2 files from @');
    expect(buttons(tester), <String>['Undo']);
    await run(
      tester,
      const GraphRestore(
        _b,
        what: GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
        changesIn: _b,
        keep: HunkChoice(left: <String>[], files: <FileSelection>[]),
      ),
    );
    expect(text(tester), 'Discarded a part of x.txt from vruxwmqvz');
    expect(buttons(tester), <String>['Undo']);
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(actions.ran.last, isA<GraphUndo>());
    expect(text(tester), 'Undid jj restore -c vruxwmqvz -i');
  });

  toastTest('Story 10.53: a refused discard of the selection is toasted with jj\'s message', (tester) async {
    actions.refuse = const ZanshinFfiException('jj.stale_selection', 'The selection is out of date');
    model.select(_b);
    await tester.runAsync(
      () => model.run(
        const GraphRestore(
          _b,
          what: GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
          changesIn: _b,
          keep: HunkChoice(left: <String>[], files: <FileSelection>[]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), 'The selection is out of date');
  });

  toastTest('a refused commit or split of the selection shows no toast: the composer shows it', (tester) async {
    actions.refuse = immutableError();
    model.select(_a);
    await tester.runAsync(() => model.run(const GraphCommit(_a, message: <String>['Fix'])));
    await tester.pump();
    expect(toasts.current, isNull);
    model.select(_b);
    await tester.runAsync(() => model.run(const GraphSplit(_b, message: <String>['P'], paths: <String>['a'])));
    await tester.pump();
    expect(toasts.current, isNull);
  });

  toastTest('Story 10.27: a drop of files or hunks: "Moved ‹label› into ‹T›" (after / before) with Undo', (
    tester,
  ) async {
    const one = GraphDiffWhat(files: 1, hunks: 2, whole: true, name: 'a.txt');
    const hunks = GraphDiffWhat(files: 2, hunks: 3, whole: false);
    await run(tester, const GraphSquash(from: <String>[_a], into: _c, paths: <String>['a.txt'], what: one));
    expect(text(tester), 'Moved a.txt into kxqpsytn');
    expect(buttons(tester), <String>['Undo']);
    actions.born = const <String>[_b];
    await run(
      tester,
      const GraphSplit(_a, message: null, paths: <String>['a.txt'], insertAfter: <String>[_c], what: one),
    );
    expect(text(tester), 'Moved a.txt into a new change after kxqpsytn');
    await run(
      tester,
      const GraphSplit(
        _a,
        message: null,
        hunks: HunkChoice(left: <String>[], files: <FileSelection>[]),
        insertBefore: <String>[_c],
        what: hunks,
      ),
    );
    expect(text(tester), 'Moved 3 parts from 2 files into a new change before kxqpsytn');
  });

  toastTest('Story 10.27: a dropped split refused while its change is selected is toasted', (tester) async {
    actions.refuse = immutableError();
    model.select(_a);
    await tester.runAsync(
      () => model.run(
        const GraphSplit(
          _a,
          message: null,
          paths: <String>['a'],
          insertAfter: <String>[_c],
          what: GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'a'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), _immutableText);
  });

  toastTest('a split refused after the selection moved on warns with jj’s message', (tester) async {
    actions.refuse = immutableError();
    model.select(_c);
    await tester.runAsync(() => model.run(const GraphSplit(_b, message: <String>['P'], paths: <String>['a'])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), _immutableText);
  });

  toastTest('Story 10.44: a multi-line refusal shows in mono, its hints one per line after it', (tester) async {
    actions.refuse = const ZanshinFfiException.withReport(
      'jj.invalid_input',
      'Failed to parse name pattern:\n  |\n1 | a b\n  |  ^\n',
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Try quoting the name.', 'See `jj help -k patterns`.'],
    );
    await tester.runAsync(() => model.run(const GraphTagDelete(<String>['a b'])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(
      text(tester),
      'Failed to parse name pattern:\n  |\n1 | a b\n  |  ^\nTry quoting the name.\nSee `jj help -k patterns`.',
    );
    expect(leaves(tester).first.style?.fontFamily, ZsType.monoFamily);
    expect(leaves(tester).last.style?.fontFamily, isNot(ZsType.monoFamily));
    expect(shown(tester)!.maxLines, 12);
  });

  toastTest('a refusal of one line that ends with a line break is no multi-line one: its hint is the second line', (
    tester,
  ) async {
    actions.refuse = const ZanshinFfiException.withReport(
      'jj.config_error',
      'Config error\n',
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Check the config file.'],
    );
    await tester.runAsync(() => model.run(const GraphTagDelete(<String>['v1'])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Config error\nCheck the config file.');
    expect(leaves(tester).map((span) => span.style?.fontFamily), everyElement(isNot(ZsType.monoFamily)));
  });

  toastTest('Story 10.44: forget, tag delete, tag track and untrack say what they did, with Undo', (tester) async {
    await run(tester, const GraphBookmarkForget('feat'));
    expect(text(tester), 'Forgot feat');
    expect(buttons(tester), <String>['Undo']);
    await run(tester, const GraphTagDelete(<String>['v1', 'v2']));
    expect(text(tester), 'Deleted tag v1 and v2');
    await run(tester, const GraphTagTrack('v1', 'origin'));
    expect(text(tester), 'Started tracking tag v1@origin');
    await run(tester, const GraphTagUntrack('v1', 'origin'));
    expect(text(tester), 'Stopped tracking tag v1@origin');
  });

  toastTest('a new tag reads as created, one that moves as moved, each with its change and Undo', (tester) async {
    await run(tester, const GraphTagSet(<String>['v1.5.0'], revision: _b));
    expect(text(tester), 'Created tag v1.5.0 on vruxwmqvz');
    expect(buttons(tester), <String>['Undo']);
    await run(tester, const GraphTagSet(<String>['v1.5.0'], revision: _b, allowMove: true));
    expect(text(tester), 'Moved tag v1.5.0 to vruxwmqvz');
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('an ignore names its rule and how many files it stopped tracking; its Undo says that the rule stays', (
    tester,
  ) async {
    const ignore = GraphIgnore(
      path: 'a.log',
      place: IgnorePlace.global,
      rule: '*.log',
      untrack: <String>['a.log', 'b.log'],
    );
    await run(tester, ignore);
    expect(text(tester), 'Ignored *.log · stopped tracking 2 files');
    expect(leaves(tester).firstWhere((span) => span.text == '*.log').style?.fontFamily, ZsType.monoFamily);
    expect(buttons(tester), <String>['Undo']);
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Tracked again. The rule *.log stays.');

    // A file that was gone from @: only jj's warning says which, so no number claims it.
    actions.warnings = const <ZanshinWarning>[
      ZanshinWarning(code: ZanshinWarningCode.pathsUnmatched, message: 'No matching entries for paths: b.log'),
    ];
    await run(tester, ignore);
    expect(text(tester), 'Ignored *.log · No matching entries for paths: b.log');
  });

  toastTest('an ignore that only wrote its rule has no Undo and no "Nothing changed."', (tester) async {
    actions.noOp = true;
    await run(tester, const GraphIgnore(path: 'a.log', place: IgnorePlace.project, rule: '/a.log'));
    expect(text(tester), 'Ignored /a.log');
    expect(buttons(tester), isEmpty);
  });

  toastTest('a refused ignore is no toast: its dialog shows it', (tester) async {
    actions.refuse = const ZanshinFfiException('jj.path_not_ignored', 'a');
    await run(
      tester,
      const GraphIgnore(path: 'a', place: IgnorePlace.project, rule: 'a', untrack: <String>['a']),
    );
    expect(toasts.current, isNull);
    expect(toasts.badge, 0);
  });

  toastTest('a revision that no longer resolves says so in the CLI’s words, not as a bare id', (tester) async {
    actions.refuse = const ZanshinFfiException('jj.change_not_found', '0803bb67');
    await tester.runAsync(() => model.run(const GraphAbandon(<String>[_b])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), "Revision `0803bb67` doesn't exist");
  });

  toastTest('a refusal: the warn tone with jj’s message, no Undo, gone by itself, uncounted; a stale one shows none', (
    tester,
  ) async {
    actions.refuse = immutableError();
    await tester.runAsync(() => model.run(const GraphAbandon(<String>[_c])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), _immutableText);
    expect(shown(tester)!.maxLines, 12);
    expect(buttons(tester), isEmpty);
    await tester.pump(const Duration(seconds: 16));
    expect(toasts.current, isNull);
    expect(toasts.badge, 0);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    actions.refuse = staleError('stale');
    await tester.runAsync(() => model.run(const GraphAbandon(<String>[_c])));
    await tester.pump();
    expect(toasts.current, isNull);
  });

  toastTest("a verb that wrote no operation says so in the CLI's words for it, keeping its warnings", (tester) async {
    actions
      ..noOp = true
      ..warnings = const <ZanshinWarning>[_warning];
    await run(tester, const GraphBookmarkMove(<String>['main'], to: _c));
    expect(text(tester), 'No bookmarks to update. · Name and email not configured.');
    expect(buttons(tester), isEmpty);
    actions.warnings = const <ZanshinWarning>[];
    await run(tester, const GraphAbandon(<String>[_a]));
    expect(text(tester), 'No revisions to abandon.');
    await run(tester, const GraphBookmarkDelete(<String>['main']));
    expect(text(tester), 'No bookmarks to delete.');
    await run(tester, const GraphBookmarkForget('feat'));
    expect(text(tester), 'No bookmarks to forget.');
    await run(tester, const GraphTagDelete(<String>['v1']));
    expect(text(tester), 'No tags to delete.');
    await run(tester, const GraphSquash(revision: _b));
    expect(text(tester), 'Nothing changed.', reason: 'squash has no words of its own');
  });

  toastTest('a rebase already in place and an op restore to the shown operation show both lines of the CLI', (
    tester,
  ) async {
    actions
      ..noOp = true
      ..skippedRebases = 2;
    await run(tester, const GraphRebase(source: <String>[_a], onto: <String>[_c]));
    expect(text(tester), 'Skipped rebase of 2 commits that were already in place.\nNothing changed.');
    actions.skippedRebases = 0;
    await run(tester, const GraphRebase(source: <String>[_a], onto: <String>[_c]));
    expect(text(tester), 'Nothing changed.', reason: 'jj prints the count only when it is not 0');
    await tester.runAsync(() => model.restoreOperation(_restoreTarget));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      text(tester),
      'Restored to operation: 1a2b3c4d5e6f (2026-01-02 03:04:05) describe commit x\nNothing changed.',
    );
    expect(buttons(tester), isEmpty);
  });

  toastTest('an abandon of hidden commits only shows both lines of the CLI', (tester) async {
    actions
      ..noOp = true
      ..skippedHidden = 2;
    await run(tester, const GraphAbandon(<String>[_a]));
    expect(text(tester), 'Skipping 2 revisions that are already hidden.\nNo revisions to abandon.');
    actions.skippedHidden = 0;
    await run(tester, const GraphAbandon(<String>[_a]));
    expect(text(tester), 'No revisions to abandon.', reason: 'jj prints the count only when it is not 0');
  });

  toastTest('a late Redo after a foreign operation says nothing was redone', (tester) async {
    await run(tester, const GraphAbandon(<String>[_a]));
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    actions.head = 'foreign';
    await tester.tap(find.text('Redo'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(actions.ran.whereType<GraphRedo>(), isEmpty);
    expect(shown(tester)!.tone, ZsToastTone.warn);
    expect(text(tester), 'Nothing redone — another operation came after it');
  });

  toastTest('a binding built on a model that already has a stale result or failure does not toast them', (
    tester,
  ) async {
    await tester.runAsync(model.updateStale);
    source.update = () async => throw const ZanshinFfiException('jj.io_error');
    await tester.runAsync(model.updateStale);
    expect(model.lastStaleRecovery, isNotNull);
    expect(model.staleUpdateError, isNotNull);
    binding.dispose();
    toasts
      ..leave()
      ..enter();
    binding = GraphToasts(model, toasts);

    // An update that ends with the repo closed has neither a result nor a failure of its own.
    source.update = () async => throw RepoHandleClosedError();
    await tester.runAsync(model.updateStale);
    await tester.pump();
    expect(toasts.current, isNull);
  });

  toastTest("stale recovery: jj's sentences, never Undo; a failure has Retry", (tester) async {
    StaleRecovery recovery(StaleRecoveryOutcome outcome) => StaleRecovery(
      outcome: outcome,
      commitId: outcome == StaleRecoveryOutcome.notStale ? null : 'abcdef0123456789',
      checkout: null,
      gitHeadResetOpId: null,
      snapshotStats: const SnapshotStats(untracked: <UntrackedPath>[], invalidUtf8Paths: <String>[]),
      opId: 'op',
      warnings: outcome == StaleRecoveryOutcome.recovered ? const <ZanshinWarning>[_warning] : const <ZanshinWarning>[],
    );
    Future<void> update(StaleRecoveryOutcome outcome) async {
      source.update = () async => recovery(outcome);
      await tester.runAsync(model.updateStale);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await update(StaleRecoveryOutcome.notStale);
    expect(text(tester), 'Attempted recovery, but the working copy is not stale.');
    await update(StaleRecoveryOutcome.updated);
    expect(text(tester), 'Updated working copy to fresh commit abcdef012345');
    await update(StaleRecoveryOutcome.recovered);
    expect(text(tester), 'Created and checked out recovery commit abcdef012345 · Name and email not configured.');
    expect(buttons(tester), isEmpty);
    expect(toasts.shown.map((entry) => entry.warned), <bool>[
      false,
      false,
      true,
    ], reason: 'only the last has a warning');

    source
      ..respond = ((_) => throw staleError('stale'))
      ..update = () async => throw const ZanshinFfiException('jj.io_error', 'disk full');
    await tester.runAsync(model.reloaded);
    await tester.runAsync(model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(tester)!.tone, ZsToastTone.error);
    expect(text(tester), 'Updating the working copy failed — disk full');
    expect(buttons(tester), <String>['Retry']);
    expect(shown(tester)!.actions.single.tooltip, 'Brings the files on disk up to date with the repository’s @.');
    expect(shown(tester)!.actions.single.cmd, 'jj workspace update-stale');

    final int before = source.updates;
    await tester.tap(find.text('Retry'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(source.updates, before + 1);
  });

  toastTest('the message of a failed update-stale has Retry only while the working copy is stale and no update runs', (
    tester,
  ) async {
    source
      ..respond = ((_) => throw staleError('stale'))
      ..update = () async => throw const ZanshinFfiException('jj.io_error', 'disk full');
    await tester.runAsync(model.reloaded);
    await tester.runAsync(model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final Finder retry = find.text('Retry');
    expect(retry, findsOneWidget);

    final answer = Completer<StaleRecovery>();
    source.update = () => answer.future;
    final Future<void> update = model.updateStale();
    await tester.pump();
    expect(retry, findsNothing, reason: 'an update runs');
    answer.completeError(const ZanshinFfiException('jj.stale_working_copy', 'busy'));
    await tester.runAsync(() => update);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(retry, findsOneWidget);

    // Another program updated it.
    source.respond = (_) => _layout();
    await tester.runAsync(model.reloaded);
    await tester.pump();
    expect(find.textContaining('Updating the working copy failed'), findsOneWidget);
    expect(retry, findsNothing);
  });

  toastTest('the Undo Timeline: an undo of a logged operation reads "Undid ‹args› · Redo"; a restore "Restored to '
      'operation: ‹op summary›" with Undo', (tester) async {
    await tester.runAsync(
      () => model.undoOperation(
        'op0',
        const GraphLoggedOperation('op0', 'describe commit 1', args: 'jj describe -m wip'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Undid jj describe -m wip');
    expect(buttons(tester), <String>['Redo']);

    await tester.runAsync(
      () => model.undoOperation(actions.head, GraphLoggedOperation(actions.head, 'new empty commit')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Undid new empty commit', reason: 'no args tag: the description');

    const full = 'yttyvkxxlmnopqrsyttyvkxxlmnopqrs';
    await tester.runAsync(
      () => model.undoOperation(
        actions.head,
        GraphLoggedOperation(actions.head, 'squash commit', args: 'jj squash -r $full'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      text(tester),
      'Undid jj squash -r yttyvkxx',
      reason: "the op log's full change id, cut as the graph shows it",
    );

    await tester.runAsync(() => model.restoreOperation(_restoreTarget));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Restored to operation: 1a2b3c4d5e6f (2026-01-02 03:04:05) describe commit x');
    expect(buttons(tester), <String>['Undo']);
  });

  toastTest('an op restore with a custom op_summary of several lines shows up to twelve, written or not; an Undo of a '
      'command with a message of several lines shows one', (tester) async {
    Future<int> maxLines(String summary) async {
      actions
        ..opSummary = summary
        ..opSummaryDefault = false;
      await tester.runAsync(() => model.restoreOperation(_restoreTarget));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return shown(tester)!.maxLines;
    }

    expect(await maxLines('one'), 1);
    expect(await maxLines('one\ntwo'), 12);
    actions.noOp = true;
    expect(await maxLines('one'), 12, reason: '"Nothing changed." is a line of its own');

    actions.noOp = false;
    await tester.runAsync(
      () => model.undoOperation(
        actions.head,
        GraphLoggedOperation(actions.head, 'commit', args: 'jj commit -m "one\ntwo"'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), contains('\n'));
    expect(shown(tester)!.maxLines, 1);
  });

  toastTest('a success toast paints every line of a warning of several lines', (tester) async {
    actions.warnings = const <ZanshinWarning>[_trunkWarning];
    await run(tester, const GraphRevert(_b));
    expect(text(tester), 'Reverted vruxwmqvz · ${_trunkWarning.message}');
    expectToastLinesPainted(tester);
  });

  toastTest('the toast of a silent verb paints every line of a warning of several lines', (tester) async {
    actions.warnings = const <ZanshinWarning>[_trunkWarning];
    await run(tester, const GraphEdit(_b));
    expect(text(tester), _trunkWarning.message);
    expectToastLinesPainted(tester);
  });

  /// Recovers the stale working copy with [warning] and lets the toast enter.
  Future<void> recover(WidgetTester tester, ZanshinWarning warning) async {
    source.update = () async => StaleRecovery(
      outcome: StaleRecoveryOutcome.updated,
      commitId: 'abcdef0123456789',
      checkout: null,
      gitHeadResetOpId: null,
      snapshotStats: const SnapshotStats(untracked: <UntrackedPath>[], invalidUtf8Paths: <String>[]),
      opId: 'op',
      warnings: <ZanshinWarning>[warning],
    );
    await tester.runAsync(model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  toastTest('a stale recovery paints every line of a warning of several lines', (tester) async {
    await recover(tester, _trunkWarning);
    expect(text(tester), 'Updated working copy to fresh commit abcdef012345 · ${_trunkWarning.message}');
    expectToastLinesPainted(tester);
  });

  toastTest('a success toast shows the whole of a warning without a line break that is wider than the toast', (
    tester,
  ) async {
    actions.warnings = const <ZanshinWarning>[_wideWarning];
    await run(tester, const GraphRevert(_b));
    expect(text(tester), 'Reverted vruxwmqvz · ${_wideWarning.message}');
    expectToastLinesPainted(tester);
  });

  toastTest('the toast of a silent verb shows the whole of a warning wider than the toast', (tester) async {
    actions.warnings = const <ZanshinWarning>[_wideWarning];
    await run(tester, const GraphEdit(_b));
    expect(text(tester), _wideWarning.message);
    expectToastLinesPainted(tester);
  });

  toastTest('a stale recovery shows the whole of a warning wider than the toast', (tester) async {
    await recover(tester, _wideWarning);
    expect(text(tester), 'Updated working copy to fresh commit abcdef012345 · ${_wideWarning.message}');
    expectToastLinesPainted(tester);
  });

  toastTest('a toast with a short warning keeps the height of one line', (tester) async {
    actions.warnings = const <ZanshinWarning>[
      ZanshinWarning(code: ZanshinWarningCode.bookmarkTargetEmpty, message: 'Target revision is empty.'),
    ];
    await run(tester, const GraphBookmarkCreate(<String>['feat'], revision: _b));
    expectToastLinesPainted(tester);
    expect(tester.getSize(find.byType(ZsToast)).height, 36);
  });

  toastTest("a failed update-stale shows the whole of jj's error without a line break that is wider than the toast", (
    tester,
  ) async {
    source.update = () async => throw ZanshinFfiException(
      'jj.jj_lib_error',
      'Failed to write /r/${'a-long-folder-name/' * 6}file.txt: No space left on device (os error 28)',
    );
    await tester.runAsync(model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expectToastLinesPainted(tester);
    expect(tester.getSize(find.byType(ZsToast)).height, greaterThan(36));
  });

  toastTest("a failed update-stale shows jj's error, several lines of it in mono, and its hints, one per line", (
    tester,
  ) async {
    const error =
        'Invalid type or value for snapshot.max-new-file-size\n'
        'Caused by: must start with a number';
    const hint = 'Check the config file: /r/.jj/repo/config.toml';
    source
      ..respond = ((_) => throw staleError('stale'))
      ..update = () async => throw const ZanshinFfiException.withReport(
        'jj.config_error',
        error,
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>[hint],
      );
    await tester.runAsync(model.reloaded);
    await tester.runAsync(model.updateStale);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), 'Updating the working copy failed — $error\n$hint');
    expectToastLinesPainted(tester);
    expect(leaves(tester).singleWhere((span) => span.text == error).style?.fontFamily, ZsType.monoFamily);
    expect(buttons(tester), <String>['Retry']);
  });

  toastTest('a refusal without a line break that is wider than the toast wraps and shows whole', (tester) async {
    // The worker's text for an `-A`/`-B` drop that jj refuses, which has no line break.
    actions.refuse = const ZanshinFfiException(
      'jj.invalid_input',
      'Refusing to create a loop: commit 1234567890ab would be both an ancestor and a descendant of the rebased commits',
    );
    await run(tester, const GraphRebase(revisions: <String>[_a], insertAfter: <String>[_c]));
    expectToastLinesPainted(tester);
    expect(tester.getSize(find.byType(ZsToast)).height, greaterThan(36));
  });

  toastTest('the reason why "Ignore…" has no file shows whole beside an open inspector', (tester) async {
    // The room that the inspector leaves at the least window width.
    tester.view.physicalSize = const Size(320, 800);
    toasts.show(noIgnoreFileToast());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expectToastLinesPainted(tester);
  });

  toastTest('a short refusal keeps the height of one line', (tester) async {
    actions.refuse = immutableError(refusal: immutableRefusal(commitId: '0' * 40));
    await run(tester, const GraphAbandon(<String>[_b]));
    expectToastLinesPainted(tester);
    expect(tester.getSize(find.byType(ZsToast)).height, 36);
  });

  toastTest('a success text wider than the toast stays on one line, with a warning of one line too', (tester) async {
    actions.warnings = const <ZanshinWarning>[_warning];
    await run(tester, GraphBookmarkDelete(<String>[for (var i = 0; i < 12; i++) 'a-long-bookmark-name-$i']));
    expect(toastParagraph(tester).didExceedMaxLines, isTrue);
    expect(tester.getSize(find.byType(ZsToast)).height, 36);
  });

  toastTest('an Undo of a command with a message of several lines shows one, with a warning of one line too', (
    tester,
  ) async {
    actions.warnings = const <ZanshinWarning>[_warning];
    await tester.runAsync(
      () => model.undoOperation(
        actions.head,
        GraphLoggedOperation(actions.head, 'commit', args: 'jj commit -m "one\ntwo"'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester), endsWith(' · ${_warning.message}'));
    expect(tester.getSize(find.byType(ZsToast)).height, 36);
  });

  // Last in the file: the fonts stay loaded, and the tests above lay out in the test font.
  group("in the real fonts the columns of a warning's conflict list line up", () {
    /// The second column starts at the same x in both rows; the list is in the warn colour as a [clause] after a text,
    /// else in the text colour.
    void expectColumns(WidgetTester tester, {required bool clause}) {
      final RenderParagraph paragraph = toastParagraph(tester);
      final starts = <double>[
        for (final Match match in '2-sided'.allMatches(text(tester)!))
          paragraph.getBoxesForSelection(TextSelection(baseOffset: match.start, extentOffset: match.end)).single.left,
      ];
      expect(starts, hasLength(2));
      expect(starts.last, moreOrLessEquals(starts.first, epsilon: .01));
      final TextSpan list = leaves(tester).singleWhere((span) => span.text!.contains('2-sided'));
      final ZsColors colors = ZsColors.of(tester.element(find.byType(ZsToast)));
      expect(list.style?.color, clause ? colors.warn : colors.text);
    }

    toastTest('on a success, where a warning of one line keeps its font', (tester) async {
      await loadAppFonts(tester);
      actions.warnings = const <ZanshinWarning>[_warning, _conflictsWarning];
      await run(tester, const GraphRevert(_b));
      expect(text(tester), 'Reverted vruxwmqvz · ${_warning.message} · ${_conflictsWarning.message}');
      expectColumns(tester, clause: true);
      final TextSpan oneLine = leaves(tester).singleWhere((span) => span.text!.contains(_warning.message));
      expect(oneLine.style?.fontFamily, isNot(ZsType.monoFamily));
    });

    toastTest('on a silent verb', (tester) async {
      await loadAppFonts(tester);
      actions.warnings = const <ZanshinWarning>[_conflictsWarning];
      await run(tester, const GraphEdit(_b));
      expectColumns(tester, clause: false);
    });

    toastTest('on a stale recovery', (tester) async {
      await loadAppFonts(tester);
      await recover(tester, _conflictsWarning);
      expectColumns(tester, clause: true);
    });
  });
}

/// The operation the restore tests go back to; [_Actions.opSummary] is its rendering.
final Operation _restoreTarget = testOperation(
  0,
  now: DateTime(2026, 1, 2, 3, 4, 5),
  description: 'describe commit x\nmore',
);

/// A fake port: each run writes operation `op<n>` (the head follows) with [born], [abandoned], [warnings] and [at],
/// or nothing ([noOp]), or throws [refuse].
class _Actions implements GraphActions {
  final ran = <GraphAction>[];
  var head = 'op0';
  ZanshinFfiException? refuse;

  /// While set, a run waits for it.
  Completer<void>? gate;
  var noOp = false;
  var born = const <String>[];
  var abandoned = const <String>[];
  var warnings = const <ZanshinWarning>[];
  String? at;

  /// The changes an absorb's hunks went into (none when [noOp]).
  var absorbedInto = const <String>[];

  /// The commits a rebase left in place; as `zanshin-jj`, only a rebase counts them.
  var skippedRebases = 0;

  /// The hidden commits an abandon skipped; as `zanshin-jj`, only an abandon counts them.
  var skippedHidden = 0;

  /// An op restore's summary, as `zanshin-jj` renders [_restoreTarget] with jj's default template.
  var opSummary = '1a2b3c4d5e6f (2026-01-02 03:04:05) describe commit x';

  /// Whether [opSummary] comes from jj's default template.
  var opSummaryDefault = true;

  @override
  Future<String> headOpId() async => head;

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    if (gate case final Completer<void> held) {
      await held.future;
    }
    if (refuse case final error?) {
      throw error;
    }
    if (!noOp) {
      head = 'op${ran.length}';
    }
    return MutationResult(
      newOpId: head,
      committed: !noOp,
      newChangeIds: born,
      abandonedChangeIds: abandoned,
      workingCopyChangeId: at,
      finish: null,
      warnings: warnings,
      skippedRebases: action is GraphRebase ? skippedRebases : 0,
      skippedHidden: action is GraphAbandon ? skippedHidden : 0,
      opSummary: action is GraphOpRestore ? opSummary : null,
      opSummaryDefault: action is GraphOpRestore && opSummaryDefault,
    );
  }

  /// The run's warnings arrive as the absorb's own only: its nested mutation carries none, as in jj's answer.
  @override
  Future<AbsorbResult> absorb(String from) async {
    final MutationResult mutation = await run(GraphAbsorb(from));
    return AbsorbResult(
      mutation: MutationResult(
        newOpId: mutation.newOpId,
        committed: mutation.committed,
        newChangeIds: mutation.newChangeIds,
        abandonedChangeIds: mutation.abandonedChangeIds,
        workingCopyChangeId: mutation.workingCopyChangeId,
        finish: mutation.finish,
      ),
      rewrittenChangeIds: noOp ? const <String>[] : absorbedInto,
      sourceChangeId: from,
      numRebased: 0,
      skippedPaths: const <SkippedPath>[],
      warnings: mutation.warnings,
    );
  }
}

const _warning = ZanshinWarning(code: ZanshinWarningCode.identityMissing, message: 'Name and email not configured.');

const _otherWarning = ZanshinWarning(
  code: ZanshinWarningCode.templateDiagnostic,
  message: 'Method `x` is deprecated.',
);

/// A warning without a line break that is wider than the toast, as `zanshin-jj` sends it.
const _wideWarning = ZanshinWarning(
  code: ZanshinWarningCode.identityMissing,
  message:
      'Name and email not configured. Until configured, your commits will be created with the empty identity, and '
      "can't be pushed to remotes.",
);

/// The conflicts of a checked-out commit, as `zanshin-jj` sends them: the paths padded to the longest one plus 3.
const _conflictsWarning = ZanshinWarning(
  code: ZanshinWarningCode.unresolvedConflicts,
  message:
      'There are unresolved conflicts at these paths:\n'
      'WWW.md           2-sided conflict\n'
      'lib/main.dart    2-sided conflict',
);

/// What the toast of [immutableError] says: the CLI's sentence, then its hints, one per line.
const _immutableText =
    'Commit 1234567890ab is immutable\n'
    'Could not modify commit: vruxwmqv 12345678 main | Release 1.0\n'
    'Immutable commits are used to protect shared history.\n'
    'For more information, see:\n'
    '      - https://docs.jj-vcs.dev/latest/config/#set-of-immutable-commits\n'
    '      - `jj help -k config`, "Set of immutable commits"\n'
    'This operation would rewrite 1 immutable commits.';

/// A warning of two lines, as `zanshin-jj` sends it for a `trunk()` alias that does not resolve.
const _trunkWarning = ZanshinWarning(
  code: ZanshinWarningCode.trunkAliasUnresolved,
  message:
      "Failed to resolve `revset-aliases.trunk()`: Revision `main@origin` doesn't exist\n"
      'The `trunk()` alias is temporarily set to `root()`.',
);

/// [_a] → [_b] → [_c] (newest first, each the parent of the one before), @ = [_a], prefix lengths 3, 9 and 2; beside
/// them [_d] (divergent) on [_c] and [_h] (hidden) on [_d] over an indirect edge, both keyed by their commit ids, as
/// jj's layout keys them; at [operationId]; [indirect] more edge positions as `handLayout`'s.
RecordedGraphLayout _layout({String? operationId, Set<int> indirect = const <int>{}}) => handLayout(
  <(String, int, int)>[(_a, 2, 0), (_b, 1, 0), (_c, 0, 0), (_d, 1, 1), (_h, 2, 1)],
  edges: <(int, int)>[(0, 1), (1, 2), (3, 2), (4, 3)],
  indirect: <int>{3, ...indirect},
  workingCopy: 0,
  flags: const <int>[0, 0, 0, RecordedGraphLayout.flagDivergent, RecordedGraphLayout.flagHidden],
  prefixLengths: <int>[3, 9, 2, 2, 2],
  offsets: const <int?>[null, null, null, 1, 2],
  commitIds: const <String>['c$_a', 'c$_b', 'c$_c', _d, _h],
  changeIds: const <String>[_a, _b, _c, _dChange, 'qqqqqqqqzzkkkkkkkkkkkkkkkkkkkkkk'],
  operationId: operationId,
);
