// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart' show UndoTimelineActions;
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/undo_timeline/operation_changes_model.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_rail_item.dart';
import 'package:zanshin/src/jj_diagram.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_undo_timeline.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

final _now = DateTime(2026, 11, 1, 12);

void main() {
  setUpIconRegistry();
  final AppLocalizations strings = platformStrings();
  late Directory dir;
  late SettingsStore settings;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('zanshin_undo_timeline');
    settings = await SettingsStore.load(File('${dir.path}/settings.json'));
  });

  tearDown(() => dir.deleteSync(recursive: true));

  /// A runner landing its operations in [source], disposed at the test's end.
  FakeTimelineActions timelineActions(FakeTimelineSource source) {
    final actions = FakeTimelineActions(source: source);
    addTearDown(actions.dispose);
    return actions;
  }

  /// Pumps [model]'s pinned panel (or its preview), runs [body], then tears the tree and the model down before the
  /// binding checks its timers.
  Future<void> withTimeline(
    WidgetTester tester,
    FakeTimelineSource source,
    AsyncValueSetter<UndoTimelineModel> body, {
    UndoTimelineActions? actions,
    OperationChangesSource? changes,
    bool preview = false,
    ZsAppearance appearance = const ZsAppearance(),
  }) async {
    useShellWindow(tester);
    final model = UndoTimelineModel(source, clock: () => _now);
    final ShellRailItem item = UndoTimelineRailItem(
      strings,
      model,
      changes: operationChangesOver(
        changes ?? FakeOperationChangesSource(testOpShow(testOperation(0, now: _now), const [])),
        settings,
      ),
      changesView: OperationChangesView.new,
      actions: actions,
    );
    await tester.pumpWidget(
      shellHost(
        Center(
          child: SizedBox(
            width: preview ? 290 : 300,
            height: 600,
            child: preview
                ? Align(
                    alignment: Alignment.topCenter,
                    child: RailPreview(item: item, closing: false),
                  )
                : PinnedPanel(item: item, onClose: () {}),
          ),
        ),
        appearance: appearance,
      ),
    );
    await tester.pump();
    await body(model);
    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
  }

  /// Pins the timeline of [source] in the whole shell and returns its model; both go at the test's end.
  Future<UndoTimelineModel> pinTimeline(WidgetTester tester, FakeTimelineSource source) async {
    useShellWindow(tester);
    final model = UndoTimelineModel(source, clock: () => _now);
    final controller = ShellController();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
      controller.dispose();
    });
    await tester.pumpWidget(
      shellHost(
        FloatingShell(
          controller: controller,
          railItems: <ShellRailItem>[
            UndoTimelineRailItem(
              strings,
              model,
              changes: operationChangesOver(
                FakeOperationChangesSource(testOpShow(testOperation(0, now: _now), const [])),
                settings,
              ),
              changesView: OperationChangesView.new,
              actions: timelineActions(source),
            ),
          ],
        ),
      ),
    );
    controller.activate('undo');
    await tester.pumpAndSettle();
    return model;
  }

  Future<void> hover(WidgetTester tester, Finder target) async {
    final TestGesture gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(tester.getCenter(target));
    await tester.pump();
  }

  testWidgets('the preview lists the 3 newest descriptions with their relative times, and no count', (tester) async {
    await withTimeline(tester, FakeTimelineSource(_log(5)), preview: true, (model) async {
      for (final (String text, String ago) in const <(String, String)>[
        ('operation 0', 'now'),
        ('operation 1', '1h ago'),
        ('operation 2', '2h ago'),
      ]) {
        expect(find.text(text), findsOneWidget);
        expect(find.text(ago), findsOneWidget);
      }
      expect(find.text('operation 3'), findsNothing);
      expect(tester.widget<RailPreview>(find.byType(RailPreview)).item.count, isNull);
    });
  });

  testWidgets('1,000 operations: scrolling to the end reads 50, 100, … 1000; rows off screen are not built', (
    tester,
  ) async {
    final source = FakeTimelineSource(_log(1000));
    await withTimeline(tester, source, (model) async {
      expect(source.limits, <int>[50]);
      final Matcher fewRows = lessThan(40);
      expect(tester.widgetList(_rows).length, fewRows, reason: 'only the rows in view and the cache extent');
      for (var i = 0; i < 200 && find.text('operation 999').evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -4000));
        await tester.pump();
        await tester.pump();
      }
      expect(find.text('operation 999'), findsOneWidget);
      // A full page of 1000 cannot tell it was the last: one more read (1050) finds no more.
      expect(source.limits, <int>[for (var limit = 50; limit <= 1050; limit += 50) limit]);
      expect(find.text('operation 0'), findsNothing);
      final Iterable<Widget> rowsAtEnd = tester.widgetList(_rows);
      expect(rowsAtEnd.length, fewRows);
    });
  });

  testWidgets('the current operation\'s dot is accent-line, the others faint; snapshot rows are at .55', (
    tester,
  ) async {
    final source = FakeTimelineSource(<Operation>[
      testOperation(0, now: _now),
      testOperation(1, now: _now, description: 'snapshot working copy', snapshot: true),
      testOperation(2, now: _now),
    ]);
    await withTimeline(tester, source, (model) async {
      final dots = <Color?>[
        for (final DecoratedBox box in tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)))
          if (box.decoration case BoxDecoration(shape: BoxShape.circle, :final color)) color,
      ];
      final Color faint = ZsColors.night.textFaint;
      expect(dots, <Color?>[ZsColors.night.accentLine, faint, faint]);
      Opacity opacityOf(String text) =>
          tester.widget<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first);
      expect(opacityOf('snapshot working copy').opacity, .55);
      expect(opacityOf('operation 0').opacity, 1);
    });
  });

  testWidgets('the newest row is filled --accent-soft, the others not', (tester) async {
    await withTimeline(tester, FakeTimelineSource(_log(2)), (model) async {
      Color? fillOf(String text) => tester
          .widgetList<DecoratedBox>(find.ancestor(of: find.text(text), matching: find.byType(DecoratedBox)))
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.borderRadius == BorderRadius.circular(6))
          .color;
      expect(fillOf('operation 0'), ZsColors.night.accentSoft);
      expect(fillOf('operation 1'), isNull);
    });
  });

  testWidgets('the args tag shows in mono under the description, the workspace beside the time', (tester) async {
    final source = FakeTimelineSource(<Operation>[testOperation(0, now: _now, args: 'jj new main')]);
    await withTimeline(tester, source, (model) async {
      expect(tester.widget<Text>(find.text('jj new main')).style?.fontFamily, ZsType.monoFamily);
      expect(find.text('now · default'), findsOneWidget);
    });
  });

  testWidgets('Undo on the newest row calls undoOperation once with it; Redo runs redoLast while one is offered', (
    tester,
  ) async {
    final source = FakeTimelineSource(<Operation>[testOperation(0, now: _now, args: 'jj new'), ..._log(3).skip(1)]);
    final FakeTimelineActions actions = timelineActions(source);
    await withTimeline(tester, source, actions: actions, (model) async {
      expect(_buttonOf(tester, 'undo-timeline-redo').onPressed, isNull);
      expect(_buttonOf(tester, 'undo-timeline-redo').disabledReason, strings.undoTimelineNothingToRedo);
      final ZsTooltip undoTip = _tooltipOf(tester, 'undo-timeline-undo');
      expect((undoTip.message, undoTip.cmd), ('Takes back the last operation.', 'jj undo'));
      await tester.tap(_button('undo-timeline-undo'));
      await tester.pump();
      final Matcher oneUndo = hasLength(1);
      expect(actions.undone, oneUndo);
      expect(actions.undone.single.$1, opId(0));
      expect(actions.undone.single.$2.command, 'jj new');

      actions
        ..redoable = const GraphOutcome(GraphUndo(GraphLoggedOperation('x', 'y')))
        ..notifyListeners();
      await tester.pump();
      final ZsTooltip redoTip = _tooltipOf(tester, 'undo-timeline-redo');
      expect((redoTip.message, redoTip.cmd), ('Brings back what the last undo took back.', 'jj redo'));
      await tester.tap(_button('undo-timeline-redo'));
      await tester.pump();
      expect(actions.redos, 1);

      actions
        ..enabled = false
        ..notifyListeners();
      await tester.pump();
      expect(_buttonOf(tester, 'undo-timeline-undo').disabledReason, strings.undoTimelineBusy);
      expect(actions.undone, oneUndo);

      actions.error = const ZanshinFfiException('jj.config_error', 'broken');
      await tester.pump();
      expect(_buttonOf(tester, 'undo-timeline-undo').disabledReason, strings.graphLoadFailed);
    });
  });

  testWidgets("a CLI undo at the head: Undo names the undo's target, Redo is enabled and calls redoOperation", (
    tester,
  ) async {
    final cliUndo = <Operation>[
      testOperation(0, now: _now, description: 'undo: restore to operation ${opId(2)}', args: 'jj undo'),
      testOperation(1, now: _now, args: 'jj new main'),
      testOperation(2, now: _now, args: 'jj describe -m wip'),
    ];
    final source = FakeTimelineSource(cliUndo);
    final FakeTimelineActions actions = timelineActions(source);
    await withTimeline(tester, source, actions: actions, (model) async {
      await tester.tap(_button('undo-timeline-undo'));
      await tester.pump();
      final String headId = opId(0);
      expect(actions.undone.single.$1, headId, reason: 'the head it expects');
      expect(actions.undone.single.$2.id, opId(2), reason: 'jj undo takes back what the undo restored to');

      // The CLI undo is the head again (the landed undo taken back elsewhere).
      source
        ..operations = cliUndo
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await tester.pump();
      await tester.pump();

      expect(_buttonOf(tester, 'undo-timeline-redo').onPressed, isNotNull);
      await tester.tap(_button('undo-timeline-redo'));
      await tester.pump();
      expect(actions.redos, 0);
      expect(actions.redone.single.$1, headId);
      expect(actions.redone.single.$2.command, 'jj new main', reason: "redo restores the undo's parent");
    });
  });

  testWidgets('a CLI undo whose target lies beyond the 50 loaded rows: Undo names that target, read by id', (
    tester,
  ) async {
    final source = FakeTimelineSource(<Operation>[
      testOperation(0, now: _now, description: 'undo: restore to operation ${opId(60)}', args: 'jj undo'),
      for (var i = 1; i < 70; i++) testOperation(i, now: _now, args: i == 60 ? 'jj describe -m far' : null),
    ]);
    final FakeTimelineActions actions = timelineActions(source);
    await withTimeline(tester, source, actions: actions, (model) async {
      expect(_buttonOf(tester, 'undo-timeline-undo').onPressed, isNotNull);
      await tester.tap(_button('undo-timeline-undo'));
      await tester.pump();
      expect(actions.undone.single.$2.id, opId(60));
      expect(actions.undone.single.$2.command, 'jj describe -m far');
    });
  });

  // jj redo follows a redo head to the undo it restored to, restores that undo's parent, and, when the parent is itself
  // a redo, the operation the parent restored. Each operation of the chain beyond the 50 loaded rows is read by id.
  for (final (String name, Map<int, String> descriptions, Map<int, String> args, String expected)
      in <(String, Map<int, String>, Map<int, String>, String)>[
        (
          "a CLI redo of the undo 60, beyond the 50 loaded rows: Redo restores 60's parent, read by id",
          <int, String>{0: 'redo: restore to operation ${opId(60)}', 60: 'undo: restore to operation ${opId(69)}'},
          <int, String>{61: 'jj new far'},
          'jj new far',
        ),
        (
          'a CLI redo of the undo 60 whose parent redid 65, all beyond the 50 loaded rows: Redo restores 65',
          <int, String>{
            0: 'redo: restore to operation ${opId(60)}',
            60: 'undo: restore to operation ${opId(69)}',
            61: 'redo: restore to operation ${opId(65)}',
          },
          <int, String>{65: 'jj describe -m farther'},
          'jj describe -m farther',
        ),
        (
          'a CLI undo over a redo of 65, beyond the 50 loaded rows: Redo restores 65, read by id',
          <int, String>{0: 'undo: restore to operation ${opId(2)}', 1: 'redo: restore to operation ${opId(65)}'},
          <int, String>{65: 'jj describe -m farther'},
          'jj describe -m farther',
        ),
      ]) {
    testWidgets(name, (tester) async {
      final source = FakeTimelineSource(<Operation>[
        for (var i = 0; i < 70; i++) testOperation(i, now: _now, description: descriptions[i], args: args[i]),
      ]);
      final FakeTimelineActions actions = timelineActions(source);
      await withTimeline(tester, source, actions: actions, (model) async {
        expect(_buttonOf(tester, 'undo-timeline-redo').onPressed, isNotNull, reason: 'jj has something to redo');
        await tester.tap(_button('undo-timeline-redo'));
        await tester.pump();
        expect(actions.redone.single.$1, opId(0));
        expect(actions.redone.single.$2.command, expected);
      });
    });
  }

  testWidgets('the focus stays on Undo while it runs disabled and after the new head landed; the same for Redo', (
    tester,
  ) async {
    final source = FakeTimelineSource(_log(3));
    final FakeTimelineActions actions = timelineActions(source)..gate = Completer<void>();
    await withTimeline(tester, source, actions: actions, (model) async {
      Future<void> press(String identifier, String landed) async {
        final FocusNode button = _focusOf(tester, identifier)..requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(actions.running, isTrue);
        expect(_buttonOf(tester, identifier).onPressed, isNull, reason: 'disabled while the runner is busy');
        expect(FocusManager.instance.primaryFocus, same(button), reason: '$identifier keeps the focus while busy');
        final Completer<void> gate = actions.gate!;
        actions.gate = Completer<void>();
        gate.complete();
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(model.operations.first.description, startsWith(landed));
        expect(FocusManager.instance.primaryFocus, same(_focusOf(tester, identifier)), reason: identifier);
        expect(FocusManager.instance.primaryFocus, same(button), reason: '$identifier kept its element');
      }

      await press('undo-timeline-undo', 'undo: ');
      await press('undo-timeline-redo', 'redo: ');
    });
  });

  testWidgets('the focus stays on Restore to here of the restored row, one row lower once the restore landed', (
    tester,
  ) async {
    final source = FakeTimelineSource(_log(4));
    final FakeTimelineActions actions = timelineActions(source)..gate = Completer<void>();
    await withTimeline(tester, source, actions: actions, (model) async {
      Focus.of(tester.element(find.text('operation 2'))).requestFocus();
      await tester.pump();
      await tester.pump();
      final FocusNode restore = _focusOf(tester, 'undo-timeline-restore-2')..requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(actions.restored, <String>[shortOperationId(opId(2))]);
      actions.gate!.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(model.operations[3].id, opId(2), reason: 'the restore landed on top');
      expect(FocusManager.instance.primaryFocus, same(restore));
      expect(_focusOf(tester, 'undo-timeline-restore-3'), same(restore));
    });
  });

  testWidgets('a failing source is read a bounded number of times however many frames pass', (tester) async {
    final source = FakeTimelineSource(_log(60));
    await withTimeline(tester, source, (model) async {
      await tester.drag(find.byType(ListView), const Offset(0, -4000));
      source.refuse = const ZanshinFfiException('jj.io_error', 'disk full');
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect(source.limits.length, lessThanOrEqualTo(2));
      expect(find.text(strings.undoTimelineLoadFailed('disk full')), findsOneWidget, reason: 'the note after the rows');
      expect(find.text('operation 49'), findsOneWidget, reason: 'the rows stay');
    });
  });

  testWidgets('Restore to here shows on hover and restores the row by its 12-hex id', (tester) async {
    final source = FakeTimelineSource(_log(3));
    final FakeTimelineActions actions = timelineActions(source);
    await withTimeline(tester, source, actions: actions, (model) async {
      expect(_button('undo-timeline-restore-1'), findsNothing);
      await hover(tester, find.text('operation 1'));
      final ZsTooltip restoreTip = _tooltipOf(tester, 'undo-timeline-restore-1');
      expect(
        (restoreTip.message, restoreTip.cmd),
        (
          'Sets the whole repository back to how it was after this operation; you can undo that too.',
          'jj op restore ${shortOperationId(opId(1))}',
        ),
      );
      await tester.tap(_button('undo-timeline-restore-1'));
      await tester.pump();
      expect(actions.restored, <String>[shortOperationId(opId(1))]);
    });
  });

  testWidgets(
    'the hover follows the pointer from row to row: only the row under it shows Restore to here and the fill',
    (
      tester,
    ) async {
      final source = FakeTimelineSource(_log(3));
      await withTimeline(tester, source, actions: timelineActions(source), (model) async {
        Color? fillOf(String text) => tester
            .widgetList<DecoratedBox>(find.ancestor(of: find.text(text), matching: find.byType(DecoratedBox)))
            .map((box) => box.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((d) => d.borderRadius == BorderRadius.circular(6))
            .color;
        final Color hover = ZsColors.night.flHover;
        final TestGesture gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(gesture.removePointer);
        await gesture.addPointer(location: Offset.zero);
        for (final (int row, int left) in const <(int, int)>[(1, 2), (2, 1), (1, 2)]) {
          await gesture.moveTo(tester.getCenter(find.text('operation $row')));
          await tester.pump();
          expect(_button('undo-timeline-restore-$row'), findsOneWidget, reason: 'row $row is hovered');
          expect(fillOf('operation $row'), hover, reason: 'row $row is hovered');
          expect(_button('undo-timeline-restore-$left'), findsNothing, reason: 'the pointer left row $left');
          expect(fillOf('operation $left'), isNull, reason: 'the pointer left row $left');
        }
      });
    },
  );

  testWidgets('keyboard focus on a row shows its Restore to here and Show changes; losing it hides them', (
    tester,
  ) async {
    final source = FakeTimelineSource(_log(3));
    await withTimeline(tester, source, actions: timelineActions(source), (model) async {
      final Finder restore = _button('undo-timeline-restore-1');
      expect(restore, findsNothing);
      // The test host has no WidgetsApp traversal shortcuts: focus the node Tab lands on directly.
      final FocusNode row = Focus.of(tester.element(find.text('operation 1')));
      expect(row.canRequestFocus, isTrue, reason: 'Tab can land on the row');
      expect(row.skipTraversal, isFalse);
      row.requestFocus();
      await tester.pump(); // the focus change, then the row's rebuild
      await tester.pump();
      expect(restore, findsOneWidget, reason: 'focus shows the row actions');
      expect(_button('undo-timeline-show-1'), findsOneWidget);
      row.unfocus();
      await tester.pump();
      await tester.pump();
      expect(restore, findsNothing);
    });
  });

  for (final inactive in <bool>[false, true]) {
    testWidgets(
      'an older row with the keyboard focus shows the hover fill and a 2 px focus ring (inactive: $inactive)',
      (
        tester,
      ) async {
        final source = FakeTimelineSource(_log(3));
        await withTimeline(
          tester,
          source,
          actions: timelineActions(source),
          appearance: ZsAppearance(inactive: inactive),
          (model) async {
            BoxDecoration rowOf(String text) => tester
                .widgetList<DecoratedBox>(find.ancestor(of: find.text(text), matching: find.byType(DecoratedBox)))
                .map((box) => box.decoration)
                .whereType<BoxDecoration>()
                .firstWhere((d) => d.borderRadius == BorderRadius.circular(6));
            Focus.of(tester.element(find.text('operation 1'))).requestFocus();
            await tester.pump();
            await tester.pump();
            final BoxDecoration row = rowOf('operation 1');
            if (inactive) {
              expect((row.color, row.border), (null, null));
            } else {
              expect(row.color, ZsColors.night.flHover);
              expect(row.border, Border.all(color: ZsColors.night.focusRing, width: 2));
            }
            expect(rowOf('operation 2').border, isNull);
          },
        );
      },
    );
  }

  testWidgets('VoiceOver reaches Show changes on an older row that is neither hovered nor focused', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final source = FakeTimelineSource(_log(3));
    await withTimeline(tester, source, actions: timelineActions(source), (model) async {
      expect(_button('undo-timeline-show-2'), findsNothing);
      final SemanticsNode row = tester.getSemantics(find.bySemanticsIdentifier('undo-timeline-row-2'));
      const show = CustomSemanticsAction(label: 'Show changes');
      expect(
        row,
        isSemantics(
          customActions: <CustomSemanticsAction>[
            const CustomSemanticsAction(label: 'Restore to here'),
            show,
          ],
        ),
      );
      row.owner!.performAction(row.id, SemanticsAction.customAction, CustomSemanticsAction.getIdentifier(show));
      await tester.pump();
      await tester.pump();
      expect(find.byType(OperationChangesView), findsOneWidget);
      expect(find.text('operation 2'), findsOneWidget, reason: "the view's head names the operation");
      expect(find.text('operation 1'), findsNothing, reason: 'the list is swapped out');
    });
    handle.dispose();
  });

  testWidgets('a click on Restore, Undo or Redo right after the rows moved under the resting pointer does nothing', (
    tester,
  ) async {
    final source = FakeTimelineSource(_log(5));
    // Redo stays enabled whatever the head is.
    final FakeTimelineActions actions = timelineActions(source)
      ..redoable = const GraphOutcome(GraphUndo(GraphLoggedOperation('x', 'y')));
    await withTimeline(tester, source, actions: actions, (model) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      var landed = 0;
      Future<void> land() async {
        source
          ..operations = <Operation>[testOperation(-100 - landed++, now: _now), ...source.operations]
          ..emit(const OpHeadsChangedEvent(0, <String>[]));
        await tester.pump();
        await tester.pump();
      }

      Future<void> click(Offset at) async {
        await mouse.down(at);
        await mouse.up();
        await tester.pump();
      }

      // The newest row's element serves the new head: Undo and Redo stay under the pointer, naming another operation.
      final Offset undo = tester.getCenter(_button('undo-timeline-undo'));
      final Offset redo = tester.getCenter(_button('undo-timeline-redo'));
      await mouse.moveTo(undo);
      await tester.pump();
      await land();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getCenter(_button('undo-timeline-undo')), undo, reason: 'Undo stayed under the pointer');
      await click(undo);
      await click(redo);
      expect(actions.undone, isEmpty, reason: 'within 500 ms of the move');
      expect(actions.redos, 0, reason: 'within 500 ms of the move');
      await tester.pump(const Duration(milliseconds: 100));
      await click(undo);
      expect(actions.undone.single.$2.id, opId(-100), reason: 'after 500 ms, Undo of the head under the pointer');

      // An older row's Restore: the pointer rests on it, the row moves down by one and stays hovered (the pointer now
      // on its texts); the press comes from a touch, which moves no mouse.
      await mouse.moveTo(tester.getCenter(find.text('operation 2')));
      await tester.pump();
      final int before = model.operations.indexWhere((operation) => operation.id == opId(2));
      await mouse.moveTo(tester.getCenter(_button('undo-timeline-restore-$before')));
      await tester.pump();
      await land();
      final int row = model.operations.indexWhere((operation) => operation.id == opId(2));
      expect(_button('undo-timeline-restore-$row'), findsOneWidget, reason: 'the hovered row');
      await tester.tap(_button('undo-timeline-restore-$row'));
      await tester.pump();
      expect(actions.restored, isEmpty, reason: 'within 500 ms of the move');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(_button('undo-timeline-restore-$row'));
      await tester.pump();
      expect(actions.restored, <String>[shortOperationId(opId(2))], reason: 'after 500 ms');

      await land();
      await mouse.moveBy(const Offset(1, 0));
      await tester.pump();
      // The Restore of whichever row is hovered now.
      await tester.tap(
        find.byWidgetPredicate((w) => w is ZsButton && (w.identifier?.startsWith('undo-timeline-restore-') ?? false)),
      );
      await tester.pump();
      expect(actions.restored, hasLength(2), reason: 'a pointer move lifts the guard');
      await tester.pump(const Duration(milliseconds: 500));
    });
  });

  testWidgets('the guard holds pointer clicks only: ↩ on the focused Undo right after the rows moved runs it', (
    tester,
  ) async {
    final source = FakeTimelineSource(_log(5));
    final FakeTimelineActions actions = timelineActions(source);
    await withTimeline(tester, source, actions: actions, (model) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(find.text('operation 2')));
      await tester.pump();
      _focusOf(tester, 'undo-timeline-undo').requestFocus();
      await tester.pump();
      source
        ..operations = <Operation>[testOperation(-100, now: _now), ...source.operations]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await tester.pump();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(actions.undone.single.$2.id, opId(-100), reason: 'a key press is no click on a moved row');
      await tester.pump(const Duration(milliseconds: 500));
    });
  });

  testWidgets("when the head's parent is the root operation, Undo is disabled with a reason", (tester) async {
    final source = FakeTimelineSource(<Operation>[testOperation(0, now: _now, parent: rootOpId), testRoot()]);
    final SemanticsHandle handle = tester.ensureSemantics();
    await withTimeline(tester, source, actions: timelineActions(source), (model) async {
      final ZsButton undo = _buttonOf(tester, 'undo-timeline-undo');
      expect(undo.onPressed, isNull);
      expect(undo.disabledReason, strings.undoTimelineRootParent);
      expect(_tooltipOf(tester, 'undo-timeline-undo').cmd, 'jj undo');

      await hover(tester, find.text('root()'));
      expect(_button('undo-timeline-show-1'), findsOneWidget, reason: 'the root row shows its actions on hover');
      expect(_button('undo-timeline-restore-1'), findsNothing, reason: 'no restore to the root');
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('undo-timeline-row-1')),
        isSemantics(
          label: 'root()',
          customActions: const <CustomSemanticsAction>[CustomSemanticsAction(label: 'Show changes')],
        ),
        reason: 'no restore to the root',
      );
    });
    handle.dispose();
  });

  testWidgets("a root head: Undo is disabled with jj's \"Cannot undo root operation\"; the row reads root()", (
    tester,
  ) async {
    final source = FakeTimelineSource(<Operation>[testRoot()]);
    await withTimeline(tester, source, actions: timelineActions(source), (model) async {
      expect(_buttonOf(tester, 'undo-timeline-undo').disabledReason, 'Cannot undo root operation');
      expect(find.text('root()'), findsOneWidget);
      expect(find.textContaining('ago'), findsNothing, reason: 'the root shows no time');
    });
  });

  testWidgets('without a runner every action is disabled, each tooltip naming its full jj command', (tester) async {
    await withTimeline(tester, FakeTimelineSource(_log(3)), (model) async {
      await hover(tester, find.text('operation 1'));
      final String id = shortOperationId(opId(1));
      for (final (String identifier, String command) in <(String, String)>[
        ('undo-timeline-undo', 'jj undo'),
        ('undo-timeline-redo', 'jj redo'),
        ('undo-timeline-restore-1', 'jj op restore $id'),
      ]) {
        expect(_buttonOf(tester, identifier).onPressed, isNull, reason: identifier);
        expect(_buttonOf(tester, identifier).disabledReason, isNotNull, reason: identifier);
        expect(_tooltipOf(tester, identifier).cmd, command, reason: identifier);
      }
      expect(_buttonOf(tester, 'undo-timeline-undo').disabledReason, strings.undoTimelineNoRunner);
      expect(_buttonOf(tester, 'undo-timeline-show-1').onPressed, isNotNull, reason: 'Show changes needs no runner');
      final ZsTooltip show = _tooltipOf(tester, 'undo-timeline-show-1');
      expect((show.message, show.cmd), ('Lists what this operation changed.', 'jj op show $id'));
    });
  });

  for (final preview in <bool>[false, true]) {
    testWidgets('a stale working copy reads "Working copy is stale" without a Retry (preview: $preview)', (
      tester,
    ) async {
      final source = FakeTimelineSource(_log(3))..refuse = const ZanshinFfiException('jj.stale_working_copy');
      await withTimeline(tester, source, preview: preview, (model) async {
        expect(find.text('Working copy is stale'), findsOneWidget);
        expect(find.text('operation 0'), findsNothing);
        expect(find.text('Retry'), findsNothing);
      });
    });
  }

  group("a failed read with a diagram of jj's", () {
    FakeTimelineSource failing() =>
        FakeTimelineSource(_log(3))..refuse = ZanshinFfiException('jj.config_error', wideJjError);

    testWidgets('the marker stands under the part it marks, VoiceOver says the reason in words', (tester) async {
      await withTimeline(tester, failing(), (model) async {
        final Finder panel = find.byType(PinnedPanel);
        expectWideJjError(tester, panel);
        expect(
          spokenIn(tester, panel),
          containsAllInOrder(<String>[strings.undoTimelineLoadFailed(wideJjErrorSpoken), 'Diagram']),
        );
      });
    });

    testWidgets('in the callout, which VoiceOver never reads, the marker stands under the part it marks, and the '
        'callout is as high as its text', (tester) async {
      await withTimeline(tester, failing(), preview: true, (model) async {
        final Finder callout = find.byType(RailPreview);
        expectWideJjError(tester, callout);
        expect(tester.getSize(callout).height, lessThan(300), reason: 'the window leaves it 600');
      });
    });

    testWidgets('Tab does not move into the callout', (tester) async {
      useShellWindow(tester);
      final model = UndoTimelineModel(failing(), clock: () => _now);
      final controller = ShellController();
      await tester.pumpWidget(
        shellHost(
          FloatingShell(
            controller: controller,
            railItems: <ShellRailItem>[
              demoRailItems.first,
              UndoTimelineRailItem(
                strings,
                model,
                changes: operationChangesOver(
                  FakeOperationChangesSource(testOpShow(testOperation(0, now: _now), const [])),
                  settings,
                ),
                changesView: OperationChangesView.new,
              ),
            ],
          ),
        ),
      );
      final Finder item = find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == 'rail-undo');
      await hover(tester, item);
      await tester.pumpAndSettle(const Duration(milliseconds: 90));
      expect(find.descendant(of: find.byType(RailPreview), matching: find.byType(JjDiagram)), findsOneWidget);
      Focus.of(tester.element(find.descendant(of: item, matching: find.byType(ZanshinIcon)))).requestFocus();
      await tester.pump();
      final stops = <FocusNode?>{};
      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final FocusNode? focus = FocusManager.instance.primaryFocus;
        stops.add(focus);
        expect(focus?.context?.findAncestorWidgetOfExactType<RailPreview>(), isNull);
      }
      expect(stops.length, greaterThan(1), reason: 'Tab moves');
      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
      controller.dispose();
    });
  });

  testWidgets('a failed read after a stale one shows its error instead of "Working copy is stale"', (tester) async {
    final source = FakeTimelineSource(_log(3))..refuse = const ZanshinFfiException('jj.stale_working_copy');
    await withTimeline(tester, source, (model) async {
      expect(find.text('Working copy is stale'), findsOneWidget);
      source
        ..refuse = const ZanshinFfiException('jj.io_error', 'disk full')
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await tester.pump();
      await tester.pump();
      expect(find.text(strings.undoTimelineLoadFailed('disk full')), findsOneWidget);
      expect(find.text('Working copy is stale'), findsNothing);
    });
  });

  testWidgets('VoiceOver reads each row as one node: description, time in words and workspace; the row shows the '
      'short time', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final source = FakeTimelineSource(<Operation>[..._log(2), testOperation(2, now: _now, workspace: null)]);
    final FakeTimelineActions actions = timelineActions(source);
    await withTimeline(tester, source, actions: actions, (model) async {
      expect(find.text('1h ago · default'), findsOneWidget);
      expect(find.text('2h ago'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('undo-timeline-row-2')).label,
        'operation 2, 2 hours ago',
        reason: 'no workspace',
      );
      final SemanticsNode row = tester.getSemantics(find.bySemanticsIdentifier('undo-timeline-row-1'));
      const restore = CustomSemanticsAction(label: 'Restore to here');
      expect(
        row,
        isSemantics(
          label: 'operation 1, 1 hour ago, workspace default',
          customActions: <CustomSemanticsAction>[
            restore,
            const CustomSemanticsAction(label: 'Show changes'),
          ],
        ),
      );
      row.owner!.performAction(row.id, SemanticsAction.customAction, CustomSemanticsAction.getIdentifier(restore));
      expect(actions.restored, <String>[shortOperationId(opId(1))], reason: "VoiceOver's path to the hidden button");
    });
    handle.dispose();
  });

  testWidgets(
    'after an operation landed, Tab goes through the rows in list order, each followed by its buttons, then to '
    'the edge; the list never scrolls back',
    (tester) async {
      // 30 operations: more than the panel shows, less than a page.
      final source = FakeTimelineSource(_log(31).skip(1).toList());
      await pinTimeline(tester, source);
      source
        ..operations = _log(31)
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await tester.pumpAndSettle();
      expect(find.text('operation 0'), findsOneWidget);

      final ScrollPosition list = tester
          .state<ScrollableState>(find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)))
          .position;
      await tabTo(tester, 'panel-close');
      final stops = <String>[
        'undo-timeline-undo',
        'undo-timeline-show-0',
        for (var i = 1; i < 31; i++) ...<String>[
          'undo-timeline-row-$i',
          'undo-timeline-restore-$i',
          'undo-timeline-show-$i',
        ],
        'panel-edge',
      ];
      double offset = list.pixels;
      for (final String stop in stops.take(stops.length - 1)) {
        expect(await tabWalk(tester, 1), <String>[stop]);
        expect(list.pixels, greaterThanOrEqualTo(offset), reason: stop);
        offset = list.pixels;
      }
      expect(offset, greaterThan(0));
      expect(await tabWalk(tester, 1), <String>['panel-edge']);
      // The last row hides its buttons and gets lower, so the end of the list moves up.
      expect(list.pixels, list.maxScrollExtent);
      final Rect view = tester.getRect(find.byType(ListView));
      for (final stop in <String>[...stops.reversed.skip(1), 'panel-close']) {
        expect(await tabWalk(tester, 1, back: true), <String>[stop]);
        if (stop.startsWith('undo-timeline-show') || stop.startsWith('undo-timeline-restore')) {
          final Rect focused = FocusManager.instance.primaryFocus!.rect;
          expect(view.expandToInclude(focused), view, reason: '$stop is in view');
        }
      }
    },
  );

  // `rows`: how many the list has once ⇧Tab is pressed. `reads`: the limits read from then on, no page after page.
  for (final (String list, String? args, int rows, List<int> reads) in <(String, String?, int, List<int>)>[
    ('its rows of one height', null, 100, <int>[150]),
    ('its rows higher below, so the end is further down than it seems', 'jj new', 100, <int>[150]),
    ('which gets a page more on the way to its end', null, 150, <int>[150, 200]),
    ('which gets shorter on the way to its end', null, 60, <int>[100]),
  ]) {
    testWidgets('⇧Tab from the edge into a list still at its top, $list: the last row it had and has, in view', (
      tester,
    ) async {
      final source = FakeTimelineSource(<Operation>[
        for (var i = 0; i < 1000; i++) testOperation(i, now: _now, args: i < 30 ? null : args),
      ]);
      final UndoTimelineModel model = await pinTimeline(tester, source);
      model.loadMore();
      await tester.pumpAndSettle();
      await tabTo(tester, 'panel-edge', back: true);
      expect(source.limits, <int>[50, 100]);
      expect(find.text('operation 99'), findsNothing, reason: 'the list is lazy');

      await pressTab(tester, back: true);
      if (rows > 100) {
        model.loadMore();
      } else if (rows < 100) {
        source
          ..operations = source.operations.take(rows).toList()
          ..emit(const OpHeadsChangedEvent(0, <String>[]));
      }
      await tester.pumpAndSettle();
      final int last = rows < 100 ? rows - 1 : 99;
      expect(focusedIdentifier(), 'undo-timeline-show-$last');
      final Rect view = tester.getRect(find.byType(ListView));
      final Rect focused = FocusManager.instance.primaryFocus!.rect;
      expect(view.expandToInclude(focused), view);
      expect(source.limits.skip(2), reads);
      expect(await tabWalk(tester, 2, back: true), <String>['undo-timeline-restore-$last', 'undo-timeline-row-$last']);
    });
  }

  testWidgets('the pinned Undo Timeline takes the shared panel width: at least 240, the same as Bookmarks', (
    tester,
  ) async {
    useShellWindow(tester);
    final model = UndoTimelineModel(FakeTimelineSource(_log(3)), clock: () => _now);
    final controller = ShellController()..panelWidth = 350;
    Rect panel() => tester.getRect(find.descendant(of: find.byType(PinnedPanel), matching: find.byType(ZsIsland)));
    await tester.pumpWidget(
      shellHost(
        FloatingShell(
          controller: controller,
          railItems: <ShellRailItem>[
            demoRailItems.first,
            UndoTimelineRailItem(
              strings,
              model,
              changes: operationChangesOver(
                FakeOperationChangesSource(testOpShow(testOperation(0, now: _now), const [])),
                settings,
              ),
              changesView: OperationChangesView.new,
            ),
          ],
        ),
      ),
    );
    controller.activate('undo');
    await tester.pumpAndSettle();
    final Rect panelAtStart = panel();
    expect(panelAtStart.width, 350);
    final Finder edge = find.byWidgetPredicate((w) => w is ZsResizeEdge && w.identifier == 'panel-edge');
    final TestGesture drag = await tester.startGesture(tester.getCenter(edge), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(400, 0));
    await tester.pump();
    final Rect panelWidened = panel();
    expect(panelWidened.width, 750, reason: 'no maximum: only 320 of graph must remain');
    await drag.moveBy(const Offset(-800, 0));
    await tester.pump();
    final Rect panelNarrowed = panel();
    expect(panelNarrowed.width, 240);
    await drag.up();
    await tester.pumpAndSettle();
    controller.activate('bookmarks');
    await tester.pumpAndSettle();
    final Rect panelInBookmarks = panel();
    expect(panelInBookmarks.width, 240, reason: 'one width for both panels');
    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
    controller.dispose();
  });
}

List<Operation> _log(int count) => <Operation>[for (var i = 0; i < count; i++) testOperation(i, now: _now)];

Finder _button(String identifier) => find.byWidgetPredicate((w) => w is ZsButton && w.identifier == identifier);

ZsButton _buttonOf(WidgetTester tester, String identifier) => tester.widget<ZsButton>(_button(identifier));

/// The focus node of the button [identifier].
FocusNode _focusOf(WidgetTester tester, String identifier) =>
    Focus.of(tester.element(find.descendant(of: _button(identifier), matching: find.byType(Text)).first));

final Finder _rows = find.byWidgetPredicate((w) => w is Text && (w.data?.startsWith('operation ') ?? false));

ZsTooltip _tooltipOf(WidgetTester tester, String identifier) =>
    tester.widget<ZsTooltip>(find.ancestor(of: _button(identifier), matching: find.byType(ZsTooltip)).first);
