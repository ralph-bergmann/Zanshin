// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:material_ui/material_ui.dart' show Theme, ThemeData;
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/bookmarks/bookmark_chip_state.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart' show ListModel;
import 'package:zanshin/src/features/graph/at_pill.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_at_pill.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart';
import 'package:zanshin/src/features/graph/graph_change_id.dart';
import 'package:zanshin/src/features/graph/graph_drag.dart';
import 'package:zanshin/src/features/graph/graph_drop_menu.dart';
import 'package:zanshin/src/features/graph/graph_error_card.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_metrics.dart';
import 'package:zanshin/src/features/graph/graph_minimap.dart';
import 'package:zanshin/src/features/graph/graph_move_sheet.dart';
import 'package:zanshin/src/features/graph/graph_name_sheet.dart';
import 'package:zanshin/src/features/graph/graph_out_of_date_notice.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_ref_popover.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_shortcuts.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_controls.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart';
import 'package:zanshin/src/features/graph/hatch_swatch.dart';
import 'package:zanshin/src/features/graph/ignore_dialog.dart';
import 'package:zanshin/src/features/graph/ignore_flow.dart';
import 'package:zanshin/src/features/graph/inspector_checks_shown.dart';
import 'package:zanshin/src/features/graph/inspector_diff_hunk.dart';
import 'package:zanshin/src/features/graph/inspector_diff_view.dart';
import 'package:zanshin/src/features/graph/inspector_viewed_store.dart';
import 'package:zanshin/src/features/graph/layout_invariant.dart';
import 'package:zanshin/src/features/graph/new_change_button.dart';
import 'package:zanshin/src/features/graph/project_files.dart';
import 'package:zanshin/src/features/graph/project_stack_store.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/stale_notice.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/projects/project_capsule.dart' show ProjectCapsuleMenu;
import 'package:zanshin/src/features/projects/projects_environment.dart' show DiffContext;
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/sync_island.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart' show AppWindowActionsScope;
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart'
    show
        AbsorbResult,
        ActionOutcome,
        ActionStatus,
        Bookmark,
        BookmarkDropSource,
        BookmarkKind,
        Change,
        ChangeActions,
        ConfigFault,
        ConfigScope,
        ConflictState,
        Diff,
        DiffWhitespace,
        DropAction,
        DropActions,
        DropLocation,
        DropSource,
        DropVerb,
        FileChange,
        FileChangeKind,
        FileDiff,
        Hunk,
        HunkKey,
        HunkLine,
        HunkLineKind,
        IgnoreChoice,
        IgnoreMatch,
        IgnoreOptions,
        IgnorePlace,
        IgnoreTarget,
        LocalBookmark,
        MutationResult,
        RemoteBookmark,
        Segment,
        SegmentKind,
        ShowEntry,
        Signature,
        SkippedPath,
        SquashPlan,
        TemplateFault,
        ZanshinFfiException,
        ZanshinWarning;
import 'package:zanshin_settings/zanshin_settings.dart'
    show DiffFileListSetting, DiffLayoutSetting, DiffWhitespaceSetting, FileMask, SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../catalogue_view_model.dart';
import '../demo_projects_window.dart' show NoWindowActions;
import '../graph/fake_content.dart';
import '../graph/fake_graph_search_source.dart';
import '../graph/fake_graph_source.dart';
import '../graph/graph_recordings.g.dart';
import '../graph/graph_stack_recordings.g.dart';
import '../graph/stack_recordings.dart';
import '../graph/synthetic_layout.dart';
import 'projects.dart' show DemoCapsule;

/// The "Graph" folder (Story 10.1, decision 16.30): the fake-data host of every Epic 10 story. "Viewport / Recording"
/// shows the recorded layouts of the design sample and medium-narrow, "Viewport / Scale" the synthetic 10k–100k
/// fixtures, both with fake content (Story 10.3); every `GraphViewOptions` field is a knob, and the left and right
/// insets stand in for the floating chrome; its design-default recording shows the hidden-history marks, with the gap
/// clearance as a knob (Story 10.19). "Viewport / View model" drives a `GraphViewModel` on a fake source over the
/// recordings, with the stale notice and the @ pill over it (Stories 10.5, 10.6). "Viewport / Operation" lands one
/// layout of a pair after the other with a `GraphTransition` (Story 10.20; slow it with the TimeDilation addon).
/// "Card / States" shows one commit card per state (Story 10.3); "Peek / Open" the commit callout and "@ pill /
/// Directions" the pill (Story 10.6); "Stale notice / Variants" the notice with its action, busy, and with Copy (Story
/// 10.5), then the graph's out-of-date notice for a failed watcher, plain and busy. "Load error / Variants" shows the
/// error card per kind of failure, "Load error / Over the graph" the card over the dimmed graph. "Floating shell /
/// Controls" hosts the graph's top-bar controls in the floating shell and the inspector of the selection, a mutable
/// change selected when it opens. "Minimap / Recording" shows the minimap in the floating shell over the view-model
/// demo's graph. "Drop menu / Open" and "Inspector diff / Hunk selection" hold the drag's menu and a partly picked file
/// still for a look. "Ignore dialog" shows the dialog behind a file's "Ignore…" with new files, with a committed file
/// checked, and with jj's refusal.
final graphFolder = WidgetbookFolder(
  name: 'Graph',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Viewport',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Recording',
          builder: (context) {
            final String sample = context.knobs.object.dropdown(
              label: 'recording',
              options: const <String>['design-default', 'design-all', 'design-cli-default', 'medium-narrow'],
            );
            final GraphViewOptions options = _options(context);
            // Story 10.19: the visible line a gap marker keeps to every card, bend, crossing and mark.
            final double clearance = context.knobs.double.slider(
              label: 'gap clearance',
              initialValue: 12,
              min: 4,
              max: 24,
              divisions: 20,
            );
            return _WithClearance(
              clearance: clearance,
              child: _GraphDemo(
                viewModelFactory: catalogueViewModelFactory(_GraphDemoModel.new),
                layout: recordedLayout(sample, options),
                options: options,
                insets: _insets(context),
                nowMs: recordedNowMs(sample),
              ),
            );
          },
        ),
        WidgetbookUseCase(
          name: 'Scale',
          builder: (context) {
            final int size = context.knobs.object.dropdown(
              label: 'nodes',
              options: syntheticSizes,
              labelBuilder: (value) => '${value ~/ 1000}k',
            );
            final GraphViewOptions options = _options(context);
            final RecordedGraphLayout layout = _fixture(
              'synthetic $size ${options.layout.name}',
              () => syntheticLayout(size, free: options.layout == GraphMode.free),
            );
            return _GraphDemo(
              viewModelFactory: catalogueViewModelFactory(_GraphDemoModel.new),
              layout: layout,
              options: options,
              insets: _insets(context),
              nowMs: _syntheticNowMs(layout),
            );
          },
        ),
        WidgetbookUseCase(
          name: 'View model',
          builder: (context) {
            final String revset = context.knobs.object.dropdown(
              label: 'revset',
              options: const <String>['jj log', 'all()'],
            );
            final String stale = context.knobs.object.dropdown(
              label: 'stale cause',
              options: const <String>['none', 'stale', 'sibling_operation', 'operation_not_found'],
            );
            return _ViewModelDemo(
              key: _viewModelDemoKeys[WidgetbookState.of(context)] ??= GlobalKey(),
              viewModelFactory: catalogueViewModelFactory(_ViewModelDemoModel.new),
              revset: revset,
              stacks: context.knobs.boolean(label: 'group stacks', initialValue: true),
              options: _options(context),
              insets: _insets(context),
              staleCause: stale == 'none' ? null : stale,
            );
          },
        ),
        WidgetbookUseCase(
          name: 'Operation',
          builder: (context) {
            final String pair = context.knobs.object.dropdown(label: 'pair', options: _operationPairs);
            final synthetic = pair == _operationPairs.last;
            final GraphViewOptions options = _options(context);
            final free = options.layout == GraphMode.free;
            final String sample = pair.split(' ').first;
            final (GraphLayout from, GraphLayout to) = synthetic
                ? (
                    _fixture('synthetic 10000 ${options.layout.name}', () => syntheticLayout(10000, free: free)),
                    _fixture('synthetic 10001 ${options.layout.name}', () => syntheticLayout(10001, free: free)),
                  )
                : (recordedLayout(sample, options), recordedLayout('design-all', options));
            final int nowMs = synthetic ? _syntheticNowMs(from) : recordedNowMs(sample);
            return _OperationDemo(
              key: _operationDemoKeys[WidgetbookState.of(context)] ??= GlobalKey(),
              viewModelFactory: catalogueViewModelFactory(_OperationDemoModel.new),
              from: from,
              to: to,
              ran: context.knobs.boolean(label: 'run operation'),
              born: context.knobs.boolean(label: 'born', initialValue: true),
              flash: context.knobs.boolean(label: 'flash', initialValue: true),
              options: options,
              insets: _insets(context),
              nowMs: nowMs,
            );
          },
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Minimap',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Recording',
          builder: (context) {
            final String revset = context.knobs.object.dropdown(
              label: 'revset',
              options: const <String>['jj log', 'all()'],
            );
            return _MinimapDemo(
              key: _minimapDemoKeys[WidgetbookState.of(context)] ??= GlobalKey(),
              viewModelFactory: catalogueViewModelFactory(_MinimapDemoModel.new),
              revset: revset,
              options: _options(context),
            );
          },
        ),
        // Story 10.31: nine years with a 400-day quiet stretch every 75 rows, each shortened to 1½ pitches with its day
        // and year labels in it; a minimap sized by its columns and scrolled past its minimum density (DS card *Long
        // history*).
        WidgetbookUseCase(
          name: 'Long history',
          builder: (context) {
            final int lanes = context.knobs.int.slider(label: 'columns', initialValue: 6, min: 1, max: 24);
            return _MinimapDemo(
              key: ValueKey<int>(lanes),
              viewModelFactory: catalogueViewModelFactory(_MinimapDemoModel.new),
              revset: 'jj log',
              options: _options(context),
              layoutOf: (request) => _fixture(
                'long history $lanes ${request.mode.name}',
                () => syntheticLayout(1500, free: request.mode == GraphMode.free, lanes: lanes, longGapEvery: 75),
              ),
            );
          },
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Floating shell',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Controls',
          builder: (context) {
            final double width = context.knobs.double.slider(
              label: 'window width',
              initialValue: 1440,
              min: 880,
              max: 1440,
              divisions: 56,
            );
            const size = Size.fromHeight(900);
            return FittedBox(
              child: SizedBox(
                width: width,
                height: size.height,
                // The 1040 / 920 rules read the window width.
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: Size(width, size.height)),
                  child: _ShellControlsDemo(
                    key: _shellControlsDemoKeys[WidgetbookState.of(context)] ??= GlobalKey(),
                    viewModelFactory: catalogueViewModelFactory(_ShellControlsDemoModel.new),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Peek',
      useCases: <WidgetbookUseCase>[WidgetbookUseCase(name: 'Open', builder: (context) => const _Peeks())],
    ),
    WidgetbookComponent(
      name: '@ pill',
      useCases: <WidgetbookUseCase>[WidgetbookUseCase(name: 'Directions', builder: (context) => const _AtPills())],
    ),
    WidgetbookComponent(
      name: 'Drop menu',
      useCases: <WidgetbookUseCase>[WidgetbookUseCase(name: 'Open', builder: (context) => const _DropMenus())],
    ),
    // Story 10.46: the ref name field and the move picker; Story 11.31: popovers beside the card (DS
    // components/menus/ref-sheets.card.html, card *Ref popovers*).
    WidgetbookComponent(
      name: 'Ref sheets',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Name, replaced',
          builder: (context) => _BesideCard(
            chip: true,
            popover: (context, anchor) => _NameSheet(anchor, 'feature/my new:idea?'),
          ),
        ),
        WidgetbookUseCase(
          name: 'Name, rule error',
          builder: (context) => _BesideCard(popover: (context, anchor) => _NameSheet(anchor, 'release/1.5.')),
        ),
        WidgetbookUseCase(
          name: 'Move to…, backwards',
          builder: (context) => _BesideCard(chip: true, popover: (context, anchor) => _MoveToPopover(anchor)),
        ),
        // jj never answers here: a click on Move, or ↩, makes the button busy for good.
        WidgetbookUseCase(
          name: 'Move to…, waiting for jj',
          builder: (context) =>
              _BesideCard(chip: true, popover: (context, anchor) => _MoveToPopover(anchor, waits: true)),
        ),
        WidgetbookUseCase(
          name: 'Move picker, bookmark',
          builder: (context) =>
              _BesideCard(chip: true, popover: (context, anchor) => _MoveSheet(anchor: anchor, tag: false)),
        ),
        WidgetbookUseCase(
          name: 'Move picker, tag',
          builder: (context) =>
              _BesideCard(chip: true, popover: (context, anchor) => _MoveSheet(anchor: anchor, tag: true)),
        ),
        // Story 11.30: sign-on-push would skip the commits the tag makes immutable.
        WidgetbookUseCase(
          name: 'Create tag, leaves commits unsigned',
          builder: (context) => _BesideCard(popover: (context, anchor) => _TagSheet(anchor, 'v1.5.0')),
        ),
        WidgetbookUseCase(
          name: 'Move picker, tag leaves commits unsigned',
          builder: (context) => _BesideCard(
            chip: true,
            popover: (context, anchor) => _MoveSheet(anchor: anchor, tag: true, unsigned: true),
          ),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Inspector diff',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Hunk selection', builder: (context) => const _HunkSelection()),
        WidgetbookUseCase(
          name: 'Three parts',
          builder: (context) => _ThreeParts(
            layout: context.knobs.object.dropdown(
              label: 'layout',
              options: DiffLayoutSetting.values,
              initialOption: DiffLayoutSetting.unified,
              labelBuilder: (value) => value.name,
            ),
          ),
        ),
        WidgetbookUseCase(
          name: 'Grip strip',
          builder: (context) {
            final ObjectKnobsBuilder knobs = context.knobs.object;
            return _GripStrip(
              layout: knobs.dropdown(
                label: 'layout',
                options: DiffLayoutSetting.values,
                initialOption: DiffLayoutSetting.unified,
                labelBuilder: (value) => value.name,
              ),
              pointer: knobs.dropdown(
                label: 'pointer',
                options: _GripPointer.values,
                initialOption: _GripPointer.nowhere,
                labelBuilder: (value) => value.name,
              ),
            );
          },
        ),
        WidgetbookUseCase(
          name: 'Whitespace ignored',
          builder: (context) => _WhitespaceIgnored(
            viewModelFactory: catalogueViewModelFactory(_WhitespaceIgnoredModel.new),
            layout: context.knobs.object.dropdown(
              label: 'layout',
              options: DiffLayoutSetting.values,
              initialOption: DiffLayoutSetting.unified,
              labelBuilder: (value) => value.name,
            ),
          ),
        ),
        WidgetbookUseCase(
          name: 'Pinned numbers scrolled right',
          builder: (context) => _PinnedNumbers(viewModelFactory: catalogueViewModelFactory(_PinnedNumbersModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Word marks',
          builder: (context) => _WordMarks(
            wordMarks: context.knobs.boolean(label: 'word marks', initialValue: true),
            layout: context.knobs.object.dropdown(
              label: 'layout',
              options: DiffLayoutSetting.values,
              initialOption: DiffLayoutSetting.unified,
              labelBuilder: (value) => value.name,
            ),
          ),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Inspector',
      useCases: <WidgetbookUseCase>[
        // Story 10.38: the files beside the diff from 780 points, above it below 740.
        // Story 10.42: the unpicked boxes show only on hover, which Marionette cannot do — the knob shows them.
        WidgetbookUseCase(
          name: 'Wide',
          builder: (context) => _InspectorAt(
            viewModelFactory: catalogueViewModelFactory(_InspectorAtModel.new),
            width: 900,
            checksShown: context.knobs.boolean(label: 'checkboxes shown'),
          ),
        ),
        WidgetbookUseCase(
          name: 'Narrow',
          builder: (context) =>
              _InspectorAt(viewModelFactory: catalogueViewModelFactory(_InspectorAtModel.new), width: 460),
        ),
        WidgetbookUseCase(
          name: 'Tree',
          builder: (context) => _InspectorAt(
            viewModelFactory: catalogueViewModelFactory(() => _InspectorAtModel(tree: true, longPaths: true)),
            width: 460,
            checksShown: context.knobs.boolean(label: 'checkboxes shown'),
          ),
        ),
        WidgetbookUseCase(
          name: 'Long path',
          builder: (context) => _InspectorAt(
            viewModelFactory: catalogueViewModelFactory(() => _InspectorAtModel(longPaths: true)),
            width: 460,
          ),
        ),
        // Story 10.49: the study's 24 files with the generated ones hidden; the hint row's Show and the funnel's
        // popover are a click away.
        WidgetbookUseCase(
          name: 'File masks',
          builder: (context) => _InspectorAt(
            viewModelFactory: catalogueViewModelFactory(() => _InspectorAtModel(masks: true)),
            width: 460,
          ),
        ),
        WidgetbookUseCase(
          name: 'File menu',
          builder: (context) => _FileMenu(viewModelFactory: catalogueViewModelFactory(_FileMenuModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Line menu',
          builder: (context) => _FileMenu(viewModelFactory: catalogueViewModelFactory(_FileMenuModel.new), line: 12),
        ),
        WidgetbookUseCase(
          name: 'File menu in @',
          builder: (context) =>
              _FileMenu(viewModelFactory: catalogueViewModelFactory(_FileMenuModel.new), workingCopy: true),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Ignore dialog',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'New files',
          builder: (context) => _Ignore(
            viewModelFactory: catalogueViewModelFactory(() => _IgnoreModel(twoExtensions: true)),
          ),
        ),
        WidgetbookUseCase(
          name: 'Committed file checked',
          builder: (context) => _Ignore(
            viewModelFactory: catalogueViewModelFactory(() => _IgnoreModel(choice: IgnoreChoice.extension)),
          ),
        ),
        WidgetbookUseCase(
          name: 'Several hundred files',
          builder: (context) => _Ignore(
            viewModelFactory: catalogueViewModelFactory(
              () => _IgnoreModel(choice: IgnoreChoice.extension, moreFresh: 310, moreCommitted: 38),
            ),
          ),
        ),
        WidgetbookUseCase(
          name: 'Refused',
          builder: (context) => _Ignore(
            viewModelFactory: catalogueViewModelFactory(() => _IgnoreModel(refused: true)),
          ),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Stale notice',
      useCases: <WidgetbookUseCase>[WidgetbookUseCase(name: 'Variants', builder: (context) => const _StaleNotices())],
    ),
    WidgetbookComponent(
      name: 'Load error',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Variants', builder: (context) => const _LoadErrors()),
        WidgetbookUseCase(
          name: 'Over the graph',
          builder: (context) => _LoadErrorDemo(viewModelFactory: catalogueViewModelFactory(_LoadErrorDemoModel.new)),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Toast',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Tones',
          builder: (context) => _Toasts(viewModelFactory: catalogueViewModelFactory(_ToastsModel.new)),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Card',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'States',
          builder: (context) => _CardStates(
            viewModelFactory: catalogueViewModelFactory(_CardStatesModel.new),
            width: context.knobs.double.slider(
              label: 'card width',
              initialValue: 240,
              min: GraphMetrics.minCardWidth,
              max: GraphMetrics.maxCardWidth,
            ),
            detailed: context.knobs.boolean(label: 'detailed cards', initialValue: true),
            workspaceName: context.knobs.string(label: 'our workspace', initialValue: 'default'),
          ),
        ),
        // Story 10.45: the menus shown open (Marionette cannot right-click or hover).
        WidgetbookUseCase(
          name: 'Card menu',
          builder: (context) => _CardMenuOpen(viewModelFactory: catalogueViewModelFactory(_CardMenuOpenModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Tag popover',
          builder: (context) =>
              _CardMenuOpen(viewModelFactory: catalogueViewModelFactory(_CardMenuOpenModel.new), tags: true),
        ),
      ],
    ),
  ],
);

/// The recording of [sample] that [options] ask for, with fake refs and — unless [inlineContent] is false (the content
/// is paged, Story 10.11) — fake content.
RecordedGraphLayout recordedLayout(String sample, GraphViewOptions options, {bool inlineContent = true}) {
  final recording = '$sample ${options.layout.name}';
  return _fixture(inlineContent ? recording : '$recording paged', () {
    final (String input, String output) = graphRecordings[recording]!;
    return RecordedGraphLayout.fromSpec(
      input,
      output,
      content: inlineContent ? fakeContent : null,
      refs: fakeRefs,
      operationId: catalogueOperationId,
    );
  });
}

/// The fakes' answer to [request] on [sample] (Story 10.17): with Group stacks, the stack recording matching its run
/// states ([stackRecordingFor]); otherwise, or for a sample without stack recordings, the ungrouped recording. Content
/// is paged.
RecordedGraphLayout requestedLayout(String sample, GraphRequest request) {
  final String? stacks = stackRecordingFor(sample, request);
  if (stacks == null) {
    return recordedLayout(sample, GraphViewOptions(layout: request.mode), inlineContent: false);
  }
  return _fixture('$stacks paged', () {
    final (String input, String output, _) = graphStackRecordings[stacks]!;
    return RecordedGraphLayout.fromSpec(input, output, refs: fakeRefs, operationId: catalogueOperationId);
  });
}

/// The recording input's `now_ms` for [sample] (every mode of a sample shares one input).
int recordedNowMs(String sample) => _nowMs.putIfAbsent(sample, () {
  final (String input, _) = graphRecordings['$sample free']!;
  return (jsonDecode(input) as Map<String, Object?>)['now_ms']! as int;
});

/// Story 10.43: made-up unchanged lines `start` to `end` (0-based left numbers) of a file with [hunks], each right
/// number shifted as the last hunk line above it says.
List<HunkLine> demoUnchangedLines(List<Hunk> hunks, int start, int end) {
  final paired = <HunkLine>[
    for (final Hunk hunk in hunks)
      for (final HunkLine line in hunk.lines)
        if (line.left != null && line.right != null) line,
  ];
  final lines = <HunkLine>[];
  var shift = 0;
  var above = 0;
  for (int left = start + 1; left <= end; left++) {
    while (above < paired.length) {
      final HunkLine pair = paired[above];
      final int pairLeft = pair.left!;
      if (pairLeft >= left) {
        break;
      }
      shift = pair.right! - pairLeft;
      above++;
    }
    final text = '  // unchanged line $left\n';
    lines.add(
      HunkLine(
        kind: HunkLineKind.context,
        text: text,
        left: left,
        right: left + shift,
        segments: <Segment>[Segment(kind: SegmentKind.equal, text: text)],
      ),
    );
  }
  return lines;
}

GraphViewOptions _options(BuildContext context) => GraphViewOptions(
  layout: context.knobs.object.dropdown(
    label: 'layout',
    options: GraphMode.values,
    labelBuilder: (value) => value.name,
  ),
  detailedCards: context.knobs.boolean(label: 'detailed cards', initialValue: true),
  cardWidth: context.knobs.double.slider(
    label: 'card width',
    initialValue: 240,
    min: GraphMetrics.minCardWidth,
    max: GraphMetrics.maxCardWidth,
  ),
);

/// The one operation every catalogue layout is pinned to, as a worker layout is to its topology's: the search's counts
/// and lookups ask the fakes only with one.
const catalogueOperationId = 'catalogue';

EdgeInsets _insets(BuildContext context) => EdgeInsets.only(
  // 76: the design's rail inset.
  left: context.knobs.double.slider(label: 'left inset', initialValue: 76, max: 480),
  right: context.knobs.double.slider(label: 'right inset', initialValue: 0, max: 480),
);

final _fixtures = <String, RecordedGraphLayout>{};

/// The design sample's every commit with its real parents (design-all, ungrouped): the fakes' `show` (Story 10.19).
GraphLayout _allParents() => recordedLayout('design-all', const GraphViewOptions(), inlineContent: false);

/// The nodes of [all] (`_allParents`) that `jj show` of [commitId] names as its parents, also those the shown revset
/// hides; none for a commit [all] lacks.
List<int> _realParents(GraphLayout all, String commitId) {
  final int? node = all.indexOfCommitId(commitId);
  return node == null ? const <int>[] : fakeShowParents(all, node);
}

final _nowMs = <String, int>{};

/// [child] with the gap clearance set to [clearance] (Story 10.19's knob, decision 16.30).
class _WithClearance extends StatelessWidget {
  const _WithClearance({required this.clearance, required this.child});

  final double clearance;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        // A later extension of a type replaces the earlier one.
        extensions: theme.extensions.values.followedBy(<GraphTheme>[
          GraphTheme.of(context).copyWith(gapClearance: clearance),
        ]),
      ),
      child: child,
    );
  }
}

/// Each fixture is built once, and checked once in debug builds: a fixture that fails a hard invariant is a recording
/// or generator bug, never patched in the view.
RecordedGraphLayout _fixture(String name, ValueGetter<RecordedGraphLayout> build) => _fixtures.putIfAbsent(name, () {
  final RecordedGraphLayout layout = build();
  assert(() {
    final List<LayoutViolation> violations = checkLayoutInvariants(layout);
    if (violations.isNotEmpty) {
      throw StateError('$name fails the layout invariants: ${violations.take(5).join('; ')}');
    }
    return true;
  }());
  return layout;
});

/// A [GraphCanvas] over [layout] on the window canvas, with a card controller whose "now" is [nowMs] (the app's view
/// model owns "now"; the samples keep theirs).
class _GraphDemo extends StatelessWidget {
  const _GraphDemo({
    required this.viewModelFactory,
    required this.layout,
    required this.options,
    required this.insets,
    required this.nowMs,
    this.transition,
  });

  final ViewModelFactory<_GraphDemoModel> viewModelFactory;
  final GraphLayout layout;
  final GraphViewOptions options;
  final EdgeInsets insets;
  final int nowMs;

  /// The operation [layout] lands with (Story 10.20).
  final GraphTransition? transition;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) => Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        GraphCanvas(
          layout: layout,
          cards: model.follow(nowMs),
          options: options,
          insets: insets,
          transition: transition,
        ),
      ],
    ),
  );
}

/// [_GraphDemo]'s card controller.
class _GraphDemoModel extends ChangeNotifier {
  GraphCardController? _cards;
  int? _nowMs;

  @override
  void dispose() {
    _cards?.dispose();
    super.dispose();
  }

  /// The card controller: made with [nowMs] on the first call; its "now" follows a changed [nowMs] after that.
  GraphCardController follow(int nowMs) {
    final GraphCardController cards = _cards ??= GraphCardController(now: nowMs);
    if (_nowMs != null && _nowMs != nowMs) {
      cards.now.value = nowMs;
    }
    _nowMs = nowMs;
    return cards;
  }
}

/// "Viewport / Operation"'s pairs (Story 10.20): a recording and its `all()` view, or the synthetic 10k with one newest
/// change more.
const _operationPairs = <String>[
  'design-default ⇄ design-all',
  'design-cli-default ⇄ design-all',
  'synthetic 10k ⇄ 10k + 1',
];

/// One key per Widgetbook instance (see [_viewModelDemoKeys]): the "run operation" toggle swaps the layouts of one
/// model.
final _operationDemoKeys = Expando<GlobalKey>('operation demo key');

/// "Viewport / Operation" (Story 10.20): [ran] shows [to], else [from]; each toggle lands the other layout with a
/// [GraphTransition] from the shown one — with [born], the first key new in the target whose parent was shown grows
/// out of that parent; with [flash], the first key both show flashes. Slow it down with the TimeDilation addon.
class _OperationDemo extends StatelessWidget {
  const _OperationDemo({
    required this.viewModelFactory,
    required this.from,
    required this.to,
    required this.ran,
    required this.born,
    required this.flash,
    required this.options,
    required this.insets,
    required this.nowMs,
    super.key,
  });

  final ViewModelFactory<_OperationDemoModel> viewModelFactory;
  final GraphLayout from;
  final GraphLayout to;
  final bool ran;
  final bool born;
  final bool flash;
  final GraphViewOptions options;
  final EdgeInsets insets;
  final int nowMs;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) {
      // The layout shown: [to] once [ran], else [from].
      final GraphLayout shown = ran ? to : from;
      return _GraphDemo(
        viewModelFactory: catalogueViewModelFactory(_GraphDemoModel.new),
        layout: shown,
        options: options,
        insets: insets,
        nowMs: nowMs,
        transition: model.transitionFor(shown, ran: ran, born: born, flash: flash),
      );
    },
  );
}

/// [_OperationDemo]'s last shown layout and toggle.
class _OperationDemoModel extends ChangeNotifier {
  GraphLayout? _shown;
  bool? _ran;

  /// The transition from the layout shown last to [shown], or null on the first call and when the toggle stayed.
  GraphTransition? transitionFor(GraphLayout shown, {required bool ran, required bool born, required bool flash}) {
    final GraphLayout? before = _shown;
    final bool? wasRan = _ran;
    _shown = shown;
    _ran = ran;
    if (before == null || wasRan == ran || identical(before, shown)) {
      // Another pair or option: no operation.
      return null;
    }
    final ({String born, String anchor})? birth = born ? _birth(before, shown) : null;
    final String? kept = flash ? _kept(before, shown) : null;
    return GraphTransition(
      from: before,
      to: shown,
      anchor: birth?.anchor,
      born: birth?.born,
      flash: <String>{?kept},
    );
  }
}

/// A synthetic layout's "now": noon of its newest day (0 without days).
int _syntheticNowMs(GraphLayout layout) =>
    layout.bucketCount == 0 ? 0 : layout.bucketValueOf(layout.bucketCount - 1) + 12 * 3600000;

/// The first shown key of [to] that [from] shows too.
String? _kept(GraphLayout from, GraphLayout to) {
  for (var node = 0; node < to.nodeCount; node++) {
    if (!to.isFolded(node) && from.placeOfKey(to.keyOf(node)) != null) {
      return to.keyOf(node);
    }
  }
  return null;
}

/// "Viewport / View model" (Story 10.5): a [GraphViewModel] on a [FakeGraphSource] over the recordings (`jj log` →
/// design-default, `all()` → design-all), bound by [GraphView]; their content is paged with the fake's latency, so
/// the cards show skeletons first (Story 10.11). The knobs switch the revset and the mode
/// through the model (each re-centres on @), and a stale cause makes every layout refuse, so the notice stands over
/// the last layout (or, picked before the first, over the empty canvas).
///
/// Widgetbook 3.25 keys a use case on its route, knobs included (`workbench.dart:82`), so a knob change would build a
/// fresh demo with a fresh model; [_viewModelDemoKeys] moves the one demo, with its source and model, into the new
/// subtree.
class _ViewModelDemo extends StatelessWidget {
  const _ViewModelDemo({
    required this.viewModelFactory,
    required this.revset,
    required this.stacks,
    required this.options,
    required this.insets,
    required this.staleCause,
    super.key,
  });

  final ViewModelFactory<_ViewModelDemoModel> viewModelFactory;
  final String revset;

  /// Group stacks (Story 10.17).
  final bool stacks;
  final GraphViewOptions options;
  final EdgeInsets insets;
  final String? staleCause;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, demo, _) {
      final GraphViewModel model = demo.follow(
        revset: revset,
        stacks: stacks,
        mode: options.layout,
        staleCause: staleCause,
      );
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          GraphView(model: model, options: options, insets: insets),
          Positioned(
            left: 0,
            right: 0,
            top: 12,
            child: Center(
              heightFactor: 1,
              child: ListenableBuilder(
                listenable: model,
                builder: (context, _) => switch (model.stale) {
                  null => const SizedBox.shrink(),
                  final GraphStale stale => StaleNotice(
                    command: stale.command,
                    message: stale.message,
                    busy: model.staleUpdating,
                    onUpdate: () => unawaited(model.updateStale()),
                  ),
                },
              ),
            ),
          ),
          // The shell's bottom slot: 20 px up, centred over the visible graph.
          Positioned(
            left: insets.left,
            right: insets.right,
            bottom: 20,
            child: Center(heightFactor: 1, child: GraphAtPill(model: model)),
          ),
        ],
      );
    },
  );
}

/// One key per Widgetbook instance: its [WidgetbookState] lives as long as the instance, across knob changes, while a
/// re-open (`ZanshinCatalogueModel.open`, a fresh Widgetbook) starts afresh with a new demo and model.
final _viewModelDemoKeys = Expando<GlobalKey>('view model demo key');

/// [_ViewModelDemo]'s fake source and view model, which follow its knobs.
class _ViewModelDemoModel extends ChangeNotifier {
  final _model = GraphViewModel();
  FakeGraphSource? _source;
  String? _revset;
  String? _staleCause;

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  /// Applies the knobs to the view model and returns it; the first call makes the source with [staleCause] and starts
  /// the view model on it.
  GraphViewModel follow({
    required String revset,
    required bool stacks,
    required GraphMode mode,
    required String? staleCause,
  }) {
    final FakeGraphSource? source = _source;
    if (source == null) {
      final int now = recordedNowMs('design-default');
      _model.init(
        _source = FakeGraphSource(
          (request) => requestedLayout(request.revset == 'all()' ? 'design-all' : 'design-default', request),
          staleCause: staleCause,
        )..parentsLayout = _allParents,
        clock: () => DateTime.fromMillisecondsSinceEpoch(now),
        stacks: stacks,
      );
    }
    _model
      ..setMode(mode)
      ..setStacks(stacks);
    if (source == null ? revset == 'all()' : _revset != revset) {
      _model.setRevset(revset == 'all()' ? 'all()' : FakeGraphSource.defaults.log);
    }
    if (source != null && _staleCause != staleCause) {
      source.staleCause = staleCause;
      _model.reload();
    }
    _revset = revset;
    _staleCause = staleCause;
    return _model;
  }
}

/// One key per Widgetbook instance, as [_viewModelDemoKeys].
final _minimapDemoKeys = Expando<GlobalKey>('minimap demo key');

/// "Minimap / Recording" (Story 10.16): the floating shell over a [GraphView] on the view-model demo's fake source,
/// with the minimap in its slot (no inspector, so it shows) and the @ pill.
class _MinimapDemo extends StatelessWidget {
  const _MinimapDemo({
    required this.viewModelFactory,
    required this.revset,
    required this.options,
    this.layoutOf,
    super.key,
  });

  final ViewModelFactory<_MinimapDemoModel> viewModelFactory;
  final String revset;
  final GraphViewOptions options;

  /// The layout of a request; the design recordings when null.
  final GraphLayoutReply? layoutOf;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, demo, _) {
      final GraphViewModel model = demo.follow(revset: revset, mode: options.layout, layoutOf: layoutOf);
      return FloatingShell(
        controller: demo.shell,
        canvas: const ZsCanvas(),
        graph: GraphView(model: model, options: options),
        minimap: GraphMinimap(model: model),
        atPill: GraphAtPill(model: model),
      );
    },
  );
}

/// [_MinimapDemo]'s fake source, view model and shell; the view model follows its knobs.
class _MinimapDemoModel extends ChangeNotifier {
  /// The minimap demo's shell.
  final shell = ShellController();
  final _model = GraphViewModel();
  GraphLayoutReply? _layoutOf;
  // The last layout answered: a given [_MinimapDemo.layoutOf]'s "now" is half a day after its newest day.
  GraphLayout? _last;
  String? _revset;

  @override
  void dispose() {
    _model.dispose();
    shell.dispose();
    super.dispose();
  }

  /// Applies the knobs to the view model and returns it; the source asks the last [layoutOf] handed in, and the first
  /// call starts the view model in [mode].
  GraphViewModel follow({
    required String revset,
    required GraphMode mode,
    required GraphLayoutReply? layoutOf,
  }) {
    _layoutOf = layoutOf;
    final String? old = _revset;
    if (old == null) {
      _start(mode: mode, layoutOf: layoutOf);
    }
    _model.setMode(mode);
    if (old == null ? revset == 'all()' : old != revset) {
      _model.setRevset(revset == 'all()' ? 'all()' : FakeGraphSource.defaults.log);
    }
    _revset = revset;
    return _model;
  }

  /// Starts the view model in [mode] on the fake source; without [layoutOf] the clock stands at the design
  /// recording's "now", with a reply at the last synthetic layout's "now", or at the wall clock before the first
  /// layout.
  void _start({required GraphMode mode, required GraphLayoutReply? layoutOf}) {
    final int? now = layoutOf == null ? recordedNowMs('design-default') : null;
    _model.init(
      FakeGraphSource((request) => _last = (_layoutOf ?? _designRecording)(request))
        ..parentsLayout = layoutOf == null ? _allParents : null,
      clock: () => now != null
          ? DateTime.fromMillisecondsSinceEpoch(now)
          : _last == null
          ? DateTime.now()
          : DateTime.fromMillisecondsSinceEpoch(_syntheticNowMs(_last!)),
      mode: mode,
    );
  }
}

/// The first key of [to] that [from] lacks with a parent [from] shows, and that parent.
({String born, String anchor})? _birth(GraphLayout from, GraphLayout to) {
  for (var node = 0; node < to.nodeCount; node++) {
    if (to.isFolded(node) || from.indexOfKey(to.keyOf(node)) != null) {
      continue;
    }
    final ({int start, int end}) parents = to.parentEdges(node);
    for (int e = parents.start; e < parents.end; e++) {
      final String parent = to.keyOf(to.parentOf(e));
      if (from.placeOfKey(parent) != null) {
        return (born: to.keyOf(node), anchor: parent);
      }
    }
  }
  return null;
}

/// One key per Widgetbook instance, as [_viewModelDemoKeys]: the width knob keeps the store, model and shell.
final _shellControlsDemoKeys = Expando<GlobalKey>('shell controls demo key');

/// "Floating shell / Controls" (Story 10.7): the floating shell over a [GraphView] on the view-model demo's fake
/// source, the graph's controls in VIEW and ACTION and the @ pill; the View options are [GraphPreferences] on a
/// settings file in a temp folder, and New change runs on [_DemoActions]. The width knob sizes the window (its
/// `MediaQuery` too, so the 1040 / 920 rules show).
class _ShellControlsDemo extends StatelessWidget {
  const _ShellControlsDemo({required this.viewModelFactory, super.key});

  final ViewModelFactory<_ShellControlsDemoModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final GraphPreferences? preferences = model.preferences;
      final InspectorViewModel? inspector = model.inspector;
      if (preferences == null || inspector == null) {
        return const ZsCanvas();
      }
      final GraphViewModel graph = model.graph;
      return ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[graph, model.toasts]),
        builder: (context, _) => GraphSearchShortcuts(
          search: model.search,
          child: FloatingShell(
            controller: model.shell,
            cornerItem: NotificationsRailItem(context.l10n, model.toasts, now: graph.now),
            canvas: const ZsCanvas(),
            graph: ListenableBuilder(
              listenable: preferences,
              builder: (context, _) => GraphView(model: graph, options: preferences.options, search: model.search),
            ),
            projectCapsule: DemoCapsule(menu: model.capsuleMenu),
            view: GraphViewControls(model: graph, preferences: preferences, search: model.search),
            syncGroup: SyncIsland(onReload: graph.reload),
            newChange: NewChangeButton(model: graph),
            inspector: inspector.graph.selected == null
                ? null
                : _DemoInspector(model: inspector, bookmarks: model.bookmarks),
            atPill: GraphAtPill(model: graph),
            toast: model.toasts.occupied ? ShellToastView(toasts: model.toasts) : null,
          ),
        ),
      );
    },
  );
}

/// The inspector of [model] with the states of [bookmarks] on its chips, as the project window wires it.
class _DemoInspector extends StatelessWidget {
  const _DemoInspector({required this.model, required this.bookmarks});

  final InspectorViewModel model;
  final ListModel bookmarks;

  @override
  Widget build(BuildContext context) => GraphInspector(
    model: model,
    bookmarkState: (name) => BookmarkChipState(model: bookmarks, name: name),
  );
}

/// The search and bookmark reads over the `all()` recording.
FakeGraphSearchSource _demoSearchSource() => FakeGraphSearchSource(
  () => requestedLayout(
    'design-all',
    GraphRequest(
      revset: 'all()',
      prioritize: FakeGraphSource.defaults.logGraphPrioritize,
      shortPrefixes: FakeGraphSource.defaults.shortPrefixes,
      anchors: const <String>[],
      utcOffsetMin: 0,
    ),
  ),
);

/// [_ShellControlsDemo]'s graph, search, shell, toasts and capsule menu, and the View options and inspector once the
/// settings file in its temp folder loads.
class _ShellControlsDemoModel extends ChangeNotifier {
  final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_graph');
  // Anything but the default search shows the `all()` recording (Story 10.21's fake ports).
  final _source = FakeGraphSource(
    (request) =>
        requestedLayout(request.revset == FakeGraphSource.defaults.log ? 'design-default' : 'design-all', request),
  )..parentsLayout = _allParents;
  final graph = GraphViewModel();
  late final search = GraphSearchController(
    model: graph,
    source: _demoSearchSource(),
    store: MemoryGraphSearchStore(),
  );
  late final bookmarks = ListModel.bookmark(_demoSearchSource(), search: search);
  final shell = ShellController();
  // Story 10.23: the graph's toasts, as the project window wires them.
  final toasts = ShellToasts();
  final capsuleMenu = ProjectCapsuleMenu();
  late final _graphToasts = GraphToasts(graph, toasts);
  final _descriptions = <String, String>{};
  GraphPreferences? preferences;
  InspectorViewModel? inspector;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    graph.removeListener(_selectFirst);
    inspector?.dispose();
    preferences?.dispose();
    bookmarks.dispose();
    search.dispose();
    _graphToasts.dispose();
    graph.dispose();
    toasts.dispose();
    capsuleMenu.dispose();
    shell.dispose();
    _dir.deleteSync(recursive: true);
    super.dispose();
  }

  void start() {
    _graphToasts; // Listening from the start.
    unawaited(_load());
  }

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    if (_disposed) {
      return;
    }
    final int now = recordedNowMs('design-default');
    final preferences = GraphPreferences(store)
      ..init(
        graph,
        _source,
        actions: _DemoActions(_descriptions),
        clock: () => DateTime.fromMillisecondsSinceEpoch(now),
        // A path outside the registry: the stack toggles live in memory for the demo (Story 10.17).
        stackStore: ProjectStackStore(store, '/demo'),
        revset: search.revset,
      );
    graph.addListener(_selectFirst);
    final details = _DemoDetails(graph, _descriptions);
    final inspector = InspectorViewModel(
      graph: graph,
      details: details,
      // A path outside the registry: the Viewed marks live in memory for the demo (Story 10.24).
      viewed: ProjectViewedStore(store, '/demo'),
      settings: store,
    );
    details.afterWrite = inspector.configChanged;
    this.preferences = preferences;
    this.inspector = inspector;
    notifyListeners();
  }

  /// Once the first layout landed, selects its first mutable change other than @, so the inspector shows.
  void _selectFirst() {
    final GraphLayout? layout = graph.layout;
    if (layout == null) {
      return;
    }
    graph.removeListener(_selectFirst);
    for (var node = 0; node < layout.nodeCount; node++) {
      if (node != layout.workingCopyIndex && node != layout.rootIndex && !layout.isImmutable(node)) {
        graph.select(layout.keyOf(node));
        return;
      }
    }
  }
}

/// The demo's verbs: `jj new` and `jj revert` give birth to a change the recording does not show; `jj describe` keeps
/// its text in [descriptions] for [_DemoDetails]. Each reports the operation the recordings are pinned to, as no layout
/// shows another one: a newer one would make the graph look outdated for good.
class _DemoActions implements GraphActions {
  _DemoActions(this.descriptions);

  /// The described changes' descriptions, by key.
  final Map<String, String> descriptions;

  var _born = 0;

  @override
  Future<String> headOpId() async => catalogueOperationId;

  @override
  Future<MutationResult> run(GraphAction action) async {
    if (action is GraphDescribe) {
      descriptions[action.id] = action.description;
    }
    return MutationResult(
      newOpId: catalogueOperationId,
      committed: true,
      newChangeIds: <String>[if (action is GraphNew || action is GraphRevert) 'born${++_born}'],
      abandonedChangeIds: const <String>[],
      workingCopyChangeId: null,
      finish: null,
    );
  }

  /// An absorb that moves nothing: the demo has no line history (jj's "Nothing changed.").
  @override
  Future<AbsorbResult> absorb(String from) async => const AbsorbResult(
    mutation: MutationResult(
      newOpId: catalogueOperationId,
      committed: false,
      newChangeIds: <String>[],
      abandonedChangeIds: <String>[],
      workingCopyChangeId: null,
      finish: null,
    ),
    rewrittenChangeIds: <String>[],
    sourceChangeId: null,
    numRebased: 0,
    skippedPaths: <SkippedPath>[],
  );
}

/// The design recordings: `all()` → design-all, anything else → design-default.
GraphLayout _designRecording(GraphRequest request) =>
    requestedLayout(request.revset == 'all()' ? 'design-all' : 'design-default', request);

/// The demo's inspector reads (Story 10.8), derived from the shown layout: the fake content's subject and author, a
/// body on every third change, `jj show`'s real parents (from design-all), and up to four files whose kinds cycle (a
/// rename among them); a merge and the root change no files. Every verb preview is available.
class _DemoDetails implements GraphDetails {
  _DemoDetails(this._model, this._descriptions, {bool longPaths = false, bool maskStudy = false})
    : _paths = maskStudy
          ? _maskStudy
          : longPaths
          ? _long
          : _short,
      _everyFile = maskStudy;

  // Story 10.49: the file masks study's 24 files (design extras-study.jsx `MASK_FILES`).
  static const _maskStudy = <String>[
    '.claude/skills/create-package/SKILL.md',
    'app/lib/dependency_registration.dart',
    'app/lib/routing/app_router.dart',
    'app/lib/routing/app_routes.dart',
    'app/lib/routing/app_routes.g.dart',
    'app/lib/screens/buildings/automation_overview_screen.dart',
    'app/pubspec.lock',
    'app/pubspec.yaml',
    'docs/packages.dot',
    'docs/packages.png',
    'packages/design/lib/src/widgets/text_field.dart',
    'packages/localization/l10n/app_de.arb',
    'packages/localization/l10n/app_en.arb',
    'packages/localization/lib/src/l10n/core_localizations.dart',
    'packages/localization/lib/src/l10n/core_localizations_de.dart',
    'packages/localization/lib/src/l10n/core_localizations_en.dart',
    'packages/logic_designer/lib/src/domain/models/automation.dart',
    'packages/logic_designer/lib/src/domain/models/automation.freezed.dart',
    'packages/logic_designer/lib/src/domain/models/automation.g.dart',
    'packages/logic_designer/lib/src/presentation/providers/automations_provider.dart',
    'packages/logic_designer/lib/src/presentation/providers/automations_provider.g.dart',
    'packages/logic_designer/lib/src/presentation/widgets/automation_card.dart',
    'packages/logic_designer/pubspec.yaml',
    'pubspec.lock',
  ];

  static const _short = <String>['lib/auth/session.dart', 'lib/ui/onboarding.dart', 'assets/logo.png', 'src/main.rs'];

  // Story 10.39: deep paths whose names must stay whole at 460 points.
  static const _long = <String>[
    'packages/logic_designer/lib/src/presentation/widgets/automation_overview_page.dart',
    'packages/logic_designer/lib/src/presentation/widgets/automation_tile.dart',
    'packages/logic_designer/assets/automation_banner.png',
    'packages/logic_designer/lib/src/data/automation_repository.dart',
  ];

  static const _kinds = <FileChangeKind>[
    FileChangeKind.modified,
    FileChangeKind.added,
    FileChangeKind.renamed,
    FileChangeKind.removed,
  ];

  static const _available = ActionOutcome(
    status: ActionStatus.available,
    refusal: null,
    combinedDescriptionNeeded: false,
    movesBackwards: false,
  );

  /// A hunk of color-words lines in [_colorWords]' notation; its ranges and counts follow from the lines.
  static Hunk _hunk(List<String> specs, {String? symbol}) {
    final lines = <HunkLine>[for (final String spec in specs) _colorWords(spec)];
    Set<int> changed(HunkLineSide side) => <int>{
      for (final HunkLine line in lines)
        if (line.kind != HunkLineKind.context && side(line) != null) side(line)!,
    };
    ({int start, int end}) range(HunkLineSide side) {
      final numbers = <int>[for (final HunkLine line in lines) ?side(line)];
      final int start = numbers.isEmpty ? 0 : numbers.first - 1;
      return (start: start, end: numbers.isEmpty ? start : numbers.reduce(math.max));
    }

    return Hunk(
      before: range((l) => l.left),
      after: range((l) => l.right),
      symbol: symbol,
      sections: const [],
      removed: changed((l) => l.left).length,
      added: changed((l) => l.right).length,
      lines: lines,
    );
  }

  /// Story 5.10: the catalogue's diffs are jj's color-words lines. A Rust file shows Ralph's jj example (an inlined
  /// block, one old line spread over six new ones), any other modified file the stepper edits (one changed line,
  /// an inserted comment) and the widget-test block over the inline limit; an added or removed file a single hunk of
  /// its lines; a `.png` is binary.
  static FileDiff _diffOf(FileChange file, {required bool summary}) {
    final bool binary = file.path.endsWith('.png');
    final bool rust = file.path.endsWith('.rs');
    final List<Hunk> hunks = binary
        ? const <Hunk>[]
        : switch (file.kind) {
            FileChangeKind.added || FileChangeKind.copied => <Hunk>[
              _hunk(<String>[
                "+        1|{+import 'package:flutter/widgets.dart';+}",
                '+        2|',
                '+        3|{+class Onboarding extends StatelessWidget {}+}',
              ]),
            ],
            FileChangeKind.removed => <Hunk>[
              _hunk(<String>['-   1     |[-fn main() {-]', '-   2     |[-}-]']),
            ],
            _ when rust => _rustHunks(),
            _ => _stepperHunks(),
          };
    return FileDiff(
      path: file.path,
      kind: file.kind,
      fromPath: file.fromPath,
      binary: binary,
      modeChange: false,
      sections: const [],
      hunks: summary ? const <Hunk>[] : hunks,
      removed: hunks.fold(0, (sum, hunk) => sum + hunk.removed),
      added: hunks.fold(0, (sum, hunk) => sum + hunk.added),
      fingerprint: file.path.hashCode.toRadixString(16),
      // Story 10.43: room for gap rows above, between and below the hunks.
      leftLineCount: switch (file.kind) {
        _ when binary => 0,
        FileChangeKind.added || FileChangeKind.copied => 0,
        FileChangeKind.removed => 2,
        _ when rust => 2490,
        _ => 64,
      },
    );
  }

  /// Ralph's jj example of a modified Rust file: an inlined block, one old line spread over six new ones.
  static List<Hunk> _rustHunks() => <Hunk>[
    _hunk(symbol: 'fn write_locked_index(', <String>[
      ' 2451 2451|        .map_err(GitResetHeadError::from_git)?;',
      ' 2452 2452|    let lock = out',
      ' 2453 2453|        .into_inner()',
      '~2454 2454|        .map_err(|err| {+{\n+}',
      '+     2455|{+            let (source, out) = err.into_parts();+}',
      '+     2456|{+            let path = out.get_ref().lock_path().to_owned();+}',
      '+     2457|{+            PathError { path, source }+}',
      '+     2458|{+        })+}',
      '~2454 2459|{+        .map_err(+}GitResetHeadError::from_git[-(err.into_error())-])?;',
      ' 2455 2460|    lock.commit()',
      '~2456 2461|        .map_err(|err| {+err.error)\n+}',
      '+     2462|{+        .context(index.path())+}',
      '~2456 2463|{+        .map_err(+}GitResetHeadError::from_git[-(err.error)-])?;',
      ' 2457 2464|    Ok(())',
      ' 2458 2465|}',
    ]),
  ];

  /// The stepper edits of any other modified file: one changed line, an inserted comment and the widget-test block
  /// over the inline limit.
  static List<Hunk> _stepperHunks() => <Hunk>[
    _hunk(symbol: 'class StepperButton extends StatelessWidget {', <String>[
      '   10   10|  @override',
      '   11   11|  Widget build(BuildContext context) => FilledButton(',
      '~  12   12|    child: Text(isLastStep ? [-s.functionWizard_save-]{+saveLabel+} : s.functionWizard_next),',
      '   13   13|  );',
    ]),
    _hunk(symbol: 'Widget stepLabel(Widget label) => Padding(', <String>[
      '~  42   44|  {+// Small side padding.\n+}',
      '~  42   45|{+  +}padding: Spacing.[-spacing8-]{+spacing2+},',
      '   43   46|  child: label,',
    ]),
    _hunk(symbol: 'void main() {', <String>[
      '    7    7|',
      ('-   8     |  // [-Tablet-] [-only: the wide test font overflows-] [-the-] [-compact-] app bar[-,-] '
          '[-which-] [-holds-] [-the-] [-buttons-] on a phone[-.-]'),
      '-   9     |  [-// The-] phone [-layout-] [-is-] [-checked-] on a [-device.-]',
      ("-  10     |[-  testWidgets('shows Funktion speichern instead of Weiter on the last step-]', "
          '(tester) async {'),
      ('+        8|  // {+The+} {+tablet shows the long label.+} {+The+} {+phone+} '
          'app bar{+ has little room and shows the short one.+}'),
      ("+        9|{+  testWidgets('shows Speichern instead of Weiter+} {+on+} {+the+} {+last+} {+step+} "
          "on a phone{+', (tester) async {+}"),
      '+       10|  {+  await openWizard(tester, size:+} phone{+);+}',
      '+       11|{+    await fillGeneralStep(tester);+}',
      '   11   12|    await openWizard(tester, size: tablet);',
    ]),
  ];

  final GraphViewModel _model;
  final Map<String, String> _descriptions;
  final List<String> _paths;

  /// Whether a change with files lists every one of [_paths], all modified (Story 10.49's study).
  final bool _everyFile;

  /// The demo's `diff.color-words.context`: the menu writes it here, never to a real config.
  var _context = 3;

  /// Runs after a write, as the environment's config writes do in the app.
  VoidCallback? afterWrite;

  @override
  Future<ShowEntry> show(String commitId) async {
    final GraphLayout layout = _model.layout!;
    final int node = List<int>.generate(layout.nodeCount, (i) => i).firstWhere((i) => layout.commitIdOf(i) == commitId);
    final String key = layout.keyOf(node);
    final GraphCommitContent content = fakeContent(commitId.hashCode, commitId);
    final GraphLayout all = _allParents();
    final List<int> parents = _realParents(all, commitId);
    final bool merge = layout.parentCountOf(node) >= 2;
    final int files = merge || node == layout.rootIndex
        ? 0
        : _everyFile
        ? _paths.length
        : commitId.hashCode % 5;
    final author = Signature(
      name: content.authorName,
      email: content.authorEmail,
      timestampMillis: layout.timestampOf(node) ?? 0,
      tzOffsetMinutes: 0,
    );
    return ShowEntry(
      change: Change(
        id: layout.changeIdOf(node),
        commitId: commitId,
        parents: parents.map(all.changeIdOf).toList(),
        parentCommitIds: parents.map(all.commitIdOf).toList(),
        description:
            _descriptions[key] ??
            (content.subject.isEmpty
                ? ''
                : node % 3 == 0
                ? '${content.subject}\n\nWhy: the catalogue shows a body under the title.\n'
                : '${content.subject}\n'),
        author: author,
        committer: author,
        isSigned: false,
        conflict: content.conflict ? ConflictState.conflicted : ConflictState.clean,
        conflictedPaths: const <String>[],
        isAnonymous: content.subject.isEmpty,
        divergent: false,
      ),
      fileChanges: <FileChange>[
        for (var i = 0; i < files; i++)
          FileChange(
            path: _paths[i],
            kind: _everyFile ? FileChangeKind.modified : _kinds[i],
            fromPath: !_everyFile && _kinds[i] == FileChangeKind.renamed ? 'assets/icon.png' : null,
          ),
      ],
    );
  }

  @override
  Future<ChangeActions> changeActions(String changeId) async => const ChangeActions(
    newOnto: _available,
    newInsertAfter: _available,
    newInsertBefore: _available,
    edit: _available,
    describe: _available,
    squashIntoParent: _available,
    abandon: _available,
    // The demo's absorb moves nothing, as [_DemoActions.absorb].
    absorb: ActionOutcome(
      status: ActionStatus.noOp,
      refusal: null,
      combinedDescriptionNeeded: false,
      movesBackwards: false,
    ),
  );

  @override
  Future<DiffContext> diffContext() async => (lines: _context, fromRepo: false);

  @override
  Future<void> setDiffContext(int lines) async {
    _context = lines;
    afterWrite?.call();
  }

  /// jj's default: `jj split` moves the change's bookmarks to the rest.
  @override
  Future<bool?> splitLegacyBookmarks() async => true;

  /// Story 10.24: a modified file gets four hunks (in Rust under `fn main()`), the first three with word marks (Story
  /// 10.32), an added or removed one a single hunk of its lines, a `.png` is binary. The demo's lines change in more
  /// than whitespace, so a read at `-b` / `-w` (Story 10.33) answers the same lines.
  @override
  Future<Diff> diff(
    String commitId, {
    List<String> paths = const [],
    bool summary = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    final ShowEntry entry = await show(commitId);
    return Diff(
      files: <FileDiff>[
        for (final FileChange file in entry.fileChanges)
          if (paths.isEmpty || paths.contains(file.path)) _diffOf(file, summary: summary),
      ],
      operationId: 'op',
      commitIds: <String>[commitId],
    );
  }

  /// Story 10.43: a gap row's lines, made up for the demo ([demoUnchangedLines]).
  @override
  Future<List<HunkLine>> diffLines(
    String commitId, {
    required String path,
    required int start,
    required int end,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    final ShowEntry entry = await show(commitId);
    final FileChange? file = entry.fileChanges.where((f) => f.path == path).firstOrNull;
    return file == null ? const <HunkLine>[] : demoUnchangedLines(_diffOf(file, summary: false).hunks, start, end);
  }

  /// Story 10.25: the change's and its first parent's descriptions combined as jj's editor shows them, when both are
  /// set; else none. A drop's squash (Story 10.27) never asks here.
  @override
  Future<SquashPlan> squashPlan(GraphSquash squash) async {
    final String? changeId = squash.revision;
    if (changeId == null) {
      return const SquashPlan(combinedDescription: null);
    }
    final GraphLayout layout = _model.layout!;
    final int node = layout.indexOfKey(changeId)!;
    final ({int start, int end}) edges = layout.parentEdges(node);
    if (edges.start == edges.end) {
      return const SquashPlan(combinedDescription: null);
    }
    final String own = (await show(layout.commitIdOf(node))).change.description;
    final String parent = (await show(layout.commitIdOf(layout.parentOf(edges.start)))).change.description;
    return SquashPlan(combinedDescription: own.isEmpty || parent.isEmpty ? null : '$parent\n$own');
  }
}

/// One color-words line (Story 5.10) as the backend sends it, in `hunks.rs`' test notation: a kind (` ` context, `-`
/// removed, `+` added, `~` changed), the left and right numbers in four columns each (blank for none), `|`, then the
/// text with `[-…-]` around a removed run and `{+…+}` around an added one. The line's `\n` is an equal run unless the
/// text spells it out.
HunkLine _colorWords(String spec) {
  final HunkLineKind kind = switch (spec[0]) {
    '-' => HunkLineKind.removed,
    '+' => HunkLineKind.added,
    '~' => HunkLineKind.changed,
    _ => HunkLineKind.context,
  };
  int? number(String digits) => digits.trim().isEmpty ? null : int.parse(digits.trim());
  final String body = spec.substring(spec.indexOf('|') + 1);
  final segments = <Segment>[];
  void add(SegmentKind segmentKind, String text) => segments.isNotEmpty && segments.last.kind == segmentKind
      ? segments.last = Segment(kind: segmentKind, text: segments.last.text + text)
      : segments.add(Segment(kind: segmentKind, text: text));
  for (final RegExpMatch match in RegExp(r'\[-([\s\S]*?)-\]|\{\+([\s\S]*?)\+\}|([^\[{]+|[\[{])').allMatches(body)) {
    if (match[1] case final String removed?) {
      add(SegmentKind.removed, removed);
    } else if (match[2] case final String added?) {
      add(SegmentKind.added, added);
    } else {
      add(SegmentKind.equal, match[3]!);
    }
  }
  if (!body.contains('\n')) {
    add(SegmentKind.equal, '\n');
  }
  return HunkLine(
    kind: kind,
    text: segments.map((s) => s.text).join(),
    segments: segments,
    left: number(spec.substring(1, 5)),
    right: number(spec.substring(6, 10)),
  );
}

/// "Peek / Open": the commit callout as the hover opens it, for a mutable change, an immutable one, @ and the root;
/// then the inspector's parent peek with its distance line and button.
class _Peeks extends StatelessWidget {
  const _Peeks();

  @override
  Widget build(BuildContext context) {
    const int imm = RecordedGraphLayout.flagImmutable;
    final peeks = <GraphCardData>[
      GraphCardData.of(_single('kxwsnptmqrvl', prefix: 3), 0),
      GraphCardData.of(
        _single(
          'vruxwmqvnklt',
          flags: imm,
          content: const GraphCommitContent(subject: 'release: 1.4.2', authorEmail: 'bob@example.com'),
        ),
        0,
      ),
      GraphCardData.of(_single('ovknlmrotwqs', workingCopy: true), 0),
      GraphCardData.of(_single('zzzzzzzzzzzz', prefix: 1, root: true, flags: imm, content: null), 0),
    ];
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Wrap(
            spacing: 24,
            runSpacing: 24,
            children: <Widget>[
              for (final GraphCardData data in peeks) GraphPeek(data: data, nowMs: _statesNow),
              const _ParentPeekSample(),
            ],
          ),
        ),
      ],
    );
  }
}

/// The inspector's parent peek of an immutable parent three days back.
class _ParentPeekSample extends StatelessWidget {
  const _ParentPeekSample();

  @override
  Widget build(BuildContext context) => GraphPeek(
    data: GraphCardData.of(
      _single(
        'ptvqkmrsxzwl',
        flags: RecordedGraphLayout.flagImmutable,
        age: 3 * 24 * 60 * _minute,
        content: const GraphCommitContent(
          subject: 'feat(onboarding): swipe gestures + haptic feedback',
          description:
              'feat(onboarding): swipe gestures + haptic feedback\n\n'
              'Pages can now be swiped; each page change triggers a light haptic.\n'
              'The dots below follow the swipe instead of jumping.\n'
              'On iPad the gesture also works with the trackpad.\n',
          authorName: 'Ralph Stein',
        ),
      ),
      0,
    ),
    nowMs: _statesNow,
    descLines: 2,
    distance: '3 days earlier · 17 changes between them in the graph',
    action: ZsButton(label: 'Select parent', icon: ZI.parent, onPressed: () {}),
  );
}

/// "@ pill / Directions" (Story 10.6): the pill pointing to each side @ can lie on.
class _AtPills extends StatelessWidget {
  const _AtPills();

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      const ZsCanvas(),
      Center(
        child: Wrap(
          spacing: 24,
          runSpacing: 24,
          children: <Widget>[
            for (final GraphDirection direction in GraphDirection.values)
              AtPill(direction: direction, onPressed: () {}),
          ],
        ),
      ),
    ],
  );
}

/// One state of the card matrix: its label, its one-node layout and the controller state it forces.
typedef _CardCase = ({
  String label,
  RecordedGraphLayout layout,
  bool hover,
  bool selected,
  bool menu,
  bool focus,
  bool disabled,
});

// The States sample's "now": Sep 25 2026, 14:00 UTC.
const _statesNow = 1790344800000;
const _minute = 60000;

const _subject = GraphCommitContent(
  subject: 'feat(onboarding): swipe gestures + haptic feedback',
  authorName: 'Ralph Stein',
  authorEmail: 'ralph@example.com',
);

/// A one-node layout carrying one card's facts.
RecordedGraphLayout _single(
  String id, {
  int prefix = 2,
  int? offset,
  bool workingCopy = false,
  bool root = false,
  int flags = 0,
  List<GraphRef> refs = const <GraphRef>[],
  List<GraphRef> tags = const <GraphRef>[],
  List<String> workspaces = const <String>[],
  String? workspaceName,
  GraphCommitContent? content = _subject,
  int age = 40 * _minute,
  int parents = 1,
}) => RecordedGraphLayout(
  mode: GraphMode.compact,
  unit: 1,
  rows: 1,
  colCount: 1,
  keys: <String>[id],
  cols: Int32List(1),
  nodeRows: Int32List(1),
  parentCounts: Int32List.fromList(<int>[parents]),
  elided: Uint8List(1),
  edgeChildren: Int32List(0),
  edgeParents: Int32List(0),
  edgeKinds: const <GraphEdgeKind>[],
  edgeShapes: const <GraphEdgeShape>[],
  timestamps: <int?>[if (root) null else _statesNow - age],
  changeIds: <String>[id],
  changeIdPrefixLengths: Int32List.fromList(<int>[prefix]),
  commitIds: const <String>['004c20f1b6a98d3e57f2c1a09b84e6d35c7f1a20'],
  commitIdPrefixLengths: Int32List.fromList(const <int>[3]),
  changeOffsets: <int?>[offset],
  flags: Uint8List.fromList(<int>[flags]),
  refs: <List<GraphRef>>[refs],
  tags: <List<GraphRef>>[tags],
  workingCopies: <List<String>>[workspaces],
  contents: <GraphCommitContent?>[content],
  workspaceName: workspaceName,
  rootIndex: root ? 0 : null,
  workingCopyIndex: workingCopy ? 0 : null,
);

List<_CardCase> _cases(String ours) => <_CardCase>[
  ..._stateCases(),
  ..._contentCases(),
  ..._workspaceCases(ours),
  ..._legendCases(),
];

/// A card case named [label] showing [layout], with the forced states.
_CardCase _cardCase(
  String label,
  RecordedGraphLayout layout, {
  bool hover = false,
  bool selected = false,
  bool menu = false,
  bool focus = false,
  bool disabled = false,
}) => (
  label: label,
  layout: layout,
  hover: hover,
  selected: selected,
  menu: menu,
  focus: focus,
  disabled: disabled,
);

/// The cases of the forced states, on a mutable card, on @ and on an immutable card, and the root.
List<_CardCase> _stateCases() {
  const int imm = RecordedGraphLayout.flagImmutable;
  return <_CardCase>[
    _cardCase('base', _single('kxwsnptmqrvl', prefix: 3)),
    _cardCase('hover', _single('kywqlmnrstvp'), hover: true),
    _cardCase('selected', _single('lpmxnvqrtzkw'), selected: true),
    _cardCase('menu open', _single('lqvrsntmwkpx'), menu: true),
    _cardCase('keyboard focus', _single('mrplxqwvtnks'), focus: true),
    _cardCase('@', _single('ovknlmrotwqs', workingCopy: true)),
    _cardCase('@ selected', _single('ovkqrtsmlnwp', workingCopy: true), selected: true),
    _cardCase('immutable', _single('vruxwmqvnklt', flags: imm, refs: const <GraphRef>[GraphRef('main')])),
    _cardCase('immutable hovered', _single('vrtkslwqmnop', flags: imm), hover: true),
    _cardCase('immutable selected', _single('vrnqpsxwtklm', flags: imm), selected: true),
    _cardCase('immutable menu open', _single('vrmzkqlstnwx', flags: imm), menu: true),
    _cardCase('root', _single('zzzzzzzzzzzz', prefix: 1, root: true, flags: imm, content: null)),
  ];
}

/// The cases of a card's content and its change id: no description, empty and conflicted, not loaded, divergent,
/// hidden and a long prefix.
List<_CardCase> _contentCases() => <_CardCase>[
  _cardCase(
    'no description',
    _single(
      'nqxwrptlksmv',
      content: const GraphCommitContent(subject: '', authorName: 'Lena König'),
    ),
  ),
  _cardCase(
    'empty, conflict, merge',
    _single(
      'kxwqtzrsplmn',
      parents: 2,
      content: const GraphCommitContent(
        subject: 'merge: bring iOS keyboard fix into develop',
        authorName: 'Bob',
        empty: true,
        conflict: true,
      ),
    ),
  ),
  _cardCase('content not loaded', _single('tnrkslqwvmpx', content: null)),
  _cardCase('divergent', _single('mzvwutvlqrsk', offset: 1, flags: RecordedGraphLayout.flagDivergent)),
  _cardCase('hidden', _single('mzvqrsktlnwp', offset: 2, flags: RecordedGraphLayout.flagHidden)),
  _cardCase('long prefix', _single('qpvuntsmrkwl', prefix: 10)),
];

/// The cases of a working copy shared with other workspaces, [ours] being our workspace, and of disabled actions.
List<_CardCase> _workspaceCases(String ours) => <_CardCase>[
  _cardCase(
    '2 workspaces',
    _single('ovkwsplmqrtz', workingCopy: true, workspaces: <String>[ours, 'ci'], workspaceName: ours),
  ),
  _cardCase(
    '5 workspaces, long author',
    _single(
      'ovkzrtlqmwsp',
      workingCopy: true,
      workspaces: <String>[ours, 'ci', 'docs', 'release', 'scratch'],
      workspaceName: ours,
      content: const GraphCommitContent(
        subject: 'feat(onboarding): swipe gestures + haptic feedback',
        authorName: 'Maximilian-Alexander Featherstonehaugh',
      ),
    ),
  ),
  _cardCase('quoted name', _single('plkzrtwqmnsv', workspaces: <String>['my ws', ours], workspaceName: ours)),
  _cardCase('actions disabled', _single('rtmswzvklqnp'), hover: true, disabled: true),
];

/// The cases of the bookmark legend and the tag legend.
List<_CardCase> _legendCases() {
  const int imm = RecordedGraphLayout.flagImmutable;
  return <_CardCase>[
    _cardCase(
      'legend: ticket',
      _single('plkmnvxoqrst', refs: const <GraphRef>[GraphRef('feature/ZAN-412_onboarding-swipe')]),
    ),
    _cardCase(
      'legend: path + remote',
      _single('yostqsxwlmkr', refs: const <GraphRef>[GraphRef('release/1.5.x', remote: 'origin')]),
    ),
    _cardCase(
      'legend: + more',
      _single(
        'tnrkqlsmwvxp',
        refs: const <GraphRef>[GraphRef('riverpod'), GraphRef('exp/riverpod-3'), GraphRef('main')],
      ),
    ),
    _cardCase(
      'legend: sigils',
      _single(
        'kxwmqlrtsnvp',
        refs: const <GraphRef>[GraphRef('main', conflicted: true), GraphRef('dev', synced: false)],
      ),
    ),
    _cardCase('legend: unsynced', _single('kxwplsrtmqnv', refs: const <GraphRef>[GraphRef('dev', synced: false)])),
    // The tag legend on the bottom edge (Refs Study section 1).
    _cardCase(
      'tags: bookmark + two tags',
      _single(
        'tnoyqlsvkmrw',
        refs: const <GraphRef>[GraphRef('release/1.5.x')],
        tags: const <GraphRef>[GraphRef('v1.5.0-rc1'), GraphRef('v1.5.0-rc2')],
      ),
    ),
    _cardCase(
      'tags: immutable',
      _single('ypwulmnrkqst', flags: imm, tags: const <GraphRef>[GraphRef('v1.4.2')]),
    ),
    _cardCase('tags: long', _single('wzpmrkoytnql', tags: const <GraphRef>[GraphRef('nightly/2026-11-14-very-long')])),
  ];
}

/// "Card / States" (Story 10.3): one card per state of the matrix, each in its own inflated box with its own
/// controller (hover, selection, menu and focus forced), and the hatch swatch.
// shortcut: the forced hover clears when the pointer leaves the card, and the focus ring shows only under
// traditional (keyboard) highlighting; reopen the use case to see them again.
class _CardStates extends StatelessWidget {
  const _CardStates({
    required this.viewModelFactory,
    required this.width,
    required this.detailed,
    required this.workspaceName,
  });

  final ViewModelFactory<_CardStatesModel> viewModelFactory;
  final double width;
  final bool detailed;
  final String workspaceName;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) {
      final List<_CardCase> matrix = model.matrixFor(workspaceName);
      final ZsColors colors = ZsColors.of(context);
      final TextStyle label = ZsType.meta.copyWith(color: colors.textMuted);
      final double height = detailed ? ZsMetrics.standard.cardHDetailed : ZsMetrics.standard.cardHCompact;
      final double width = this.width.clamp(GraphMetrics.minCardWidth, GraphMetrics.maxCardWidth);
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Wrap(
              spacing: 24,
              runSpacing: 16,
              children: <Widget>[
                for (var i = 0; i < matrix.length; i++)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(left: graphCardOverhang),
                        child: Text(matrix[i].label, style: label),
                      ),
                      SizedBox(
                        width: width + 2 * graphCardOverhang,
                        height: height + 2 * graphCardOverhang,
                        child: GraphCard(layout: matrix[i].layout, node: 0, controller: model.controllers[i]),
                      ),
                    ],
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const HatchSwatch(),
                    const SizedBox(width: 6),
                    Text('Immutable', style: label),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// [_CardStates]' matrix of cases and one forced card controller per case, rebuilt when "our workspace" changes.
class _CardStatesModel extends ChangeNotifier {
  final controllers = <GraphCardController>[];
  late List<_CardCase> _all;
  String? _ours;

  @override
  void dispose() {
    for (final GraphCardController controller in controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  /// The cases with [workspaceName] as our workspace; [controllers] follow them.
  List<_CardCase> matrixFor(String workspaceName) {
    if (_ours != workspaceName) {
      _ours = workspaceName;
      _all = _cases(workspaceName.isEmpty ? 'default' : workspaceName);
      for (final GraphCardController controller in controllers) {
        controller.dispose();
      }
      controllers
        ..clear()
        ..addAll(<GraphCardController>[for (final _CardCase each in _all) _controllerFor(each)]);
    }
    return _all;
  }

  /// A card controller forced to the states of [each].
  GraphCardController _controllerFor(_CardCase each) {
    final String first = each.layout.keyOf(0);
    return GraphCardController(now: _statesNow)
      ..hovered.value = each.hover ? first : null
      ..selected.value = each.selected ? first : null
      ..menuOpen.value = each.menu ? first : null
      ..focused.value = each.focus ? first : null
      ..actionsEnabled.value = !each.disabled;
  }
}

/// "Toast / Tones": a success with Undo, one with a warning clause, a refusal with jj's hints (warn), a failure with
/// Retry, a success of two lines, a refusal of one line wider than the toast (warn) and a success with a warning of two
/// lines, then the live host — Replay shows the next of them through a `ShellToastView`, with its motion and hold, the
/// newest three at once.
class _Toasts extends StatelessWidget {
  const _Toasts({required this.viewModelFactory});

  final ViewModelFactory<_ToastsModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) => Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: <Widget>[
              // As narrow as beside the panels of a small window, so the wide refusal wraps.
              for (var i = 0; i < _toastSamples; i++)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Builder(builder: (context) => _toastSample(context, i, () {})),
                ),
              ZsButton(label: 'Replay', identifier: 'toast-replay', onPressed: model.replay),
              // Room for three toasts of several lines.
              SizedBox(
                height: 360,
                child: ListenableBuilder(
                  listenable: model.toasts,
                  builder: (context, _) => model.toasts.occupied
                      ? Align(
                          alignment: Alignment.bottomCenter,
                          child: ShellToastView(toasts: model.toasts),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// [_Toasts]' live host and the sample Replay shows next.
class _ToastsModel extends ChangeNotifier {
  final toasts = ShellToasts();
  var _next = 0;

  @override
  void dispose() {
    toasts.dispose();
    super.dispose();
  }

  void replay() {
    final int i = _next++ % _toastSamples;
    toasts.show(
      ShellToastEntry(
        tone: switch (i) {
          2 || 5 => ZsToastTone.warn,
          3 => ZsToastTone.error,
          _ => ZsToastTone.success,
        },
        warned: i == 1 || i == 6,
        build: (context, dismiss) => _toastSample(context, i, dismiss),
      ),
    );
  }
}

/// How many samples [_toastSample] has.
const _toastSamples = 7;

/// [_Toasts]' sample [i]; its actions and close call [dismiss].
// WHY: a ShellToastEntry builds a ZsToast, which the toast view reads as data (`forHost`).
// ignore: extra_lints/avoid_returning_widgets
ZsToast _toastSample(BuildContext context, int i, VoidCallback dismiss) {
  final ZsColors colors = ZsColors.of(context);
  final undo = ZsToastAction(
    label: 'Undo',
    tooltip: 'Takes back the last operation.',
    cmd: 'jj undo',
    onPressed: dismiss,
  );
  return switch (i) {
    0 => ZsToast(
      message: _squashed(colors),
      actions: <ZsToastAction>[undo],
      onDismiss: dismiss,
    ),
    1 => ZsToast(
      message: _abandonedWithWarning(colors),
      maxLines: toastMostLines,
      actions: <ZsToastAction>[undo],
      onDismiss: dismiss,
    ),
    2 || 5 => ZsToast(
      tone: ZsToastTone.warn,
      message: i == 2 ? _immutable : _loop,
      maxLines: 12,
      onDismiss: dismiss,
    ),
    3 => ZsToast(
      tone: ZsToastTone.error,
      message: _staleFailure(colors),
      maxLines: toastMostLines,
      actions: <ZsToastAction>[
        ZsToastAction(
          label: 'Retry',
          tooltip: 'Brings the files on disk up to date with the repository’s @.',
          cmd: 'jj workspace update-stale',
          onPressed: dismiss,
        ),
      ],
      onDismiss: dismiss,
    ),
    _ => ZsToast(
      message: i == 4 ? _abandonedAfterSkipping(colors) : _squashedWithTrunkWarning(colors),
      maxLines: 12,
      actions: <ZsToastAction>[undo],
      onDismiss: dismiss,
    ),
  };
}

/// A change id in a sample toast's message: its [bold] prefix, then the [rest].
InlineSpan _toastId(ZsColors colors, {required String bold, required String rest}) => TextSpan(
  children: <TextSpan>[
    TextSpan(
      text: bold,
      style: ZsType.id.copyWith(fontSize: ZsType.fsMd, fontWeight: FontWeight.w600, color: colors.text),
    ),
    TextSpan(
      text: rest,
      style: ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textMuted),
    ),
  ],
);

/// The message of the plain success sample toast.
InlineSpan _squashed(ZsColors colors) => TextSpan(
  children: <InlineSpan>[
    const TextSpan(text: 'Squashed '),
    _toastId(colors, bold: 'ov', rest: 'knlmro'),
    const TextSpan(text: ' into '),
    _toastId(colors, bold: 'vr', rest: 'uxwmqv'),
  ],
);

/// The message of the sample toast with a warning clause that is wider than the toast.
InlineSpan _abandonedWithWarning(ZsColors colors) => toastWithWarnings(
  colors,
  TextSpan(
    children: <InlineSpan>[
      const TextSpan(text: 'Abandoned '),
      _toastId(colors, bold: 'ov', rest: 'knlmro'),
    ],
  ),
  const <ZanshinWarning>[
    ZanshinWarning(
      code: 'jj.identity_missing',
      message:
          'Name and email not configured. Until configured, your commits will be created with the empty identity, and '
          "can't be pushed to remotes.",
    ),
  ],
);

/// The message of the sample toast with a warning of two lines.
InlineSpan _squashedWithTrunkWarning(ZsColors colors) => toastWithWarnings(
  colors,
  _squashed(colors),
  const <ZanshinWarning>[
    ZanshinWarning(
      code: 'jj.trunk_alias_unresolved',
      message:
          "Failed to resolve `revset-aliases.trunk()`: Revision `main@origin` doesn't exist\n"
          'The `trunk()` alias is temporarily set to `root()`.',
    ),
  ],
);

/// The message of the sample failure: jj's error of two lines in mono, then its hint.
InlineSpan _staleFailure(ZsColors colors) => TextSpan(
  children: <InlineSpan>[
    const TextSpan(text: 'Updating the working copy failed — '),
    TextSpan(
      text: 'Invalid type or value for snapshot.max-new-file-size\nCaused by: must start with a number',
      style: ZsType.id.copyWith(color: colors.text),
    ),
    const TextSpan(text: '\nCheck the config file: /Users/me/.config/jj/config.toml'),
  ],
);

/// The message of the sample refusal, as the worker sends it: the CLI's sentence, then its hints.
const _immutable = TextSpan(
  text:
      'Commit 1234abcd5678 is immutable\n'
      'Could not modify commit: vruxwmqv 1234abcd main | Release 1.0\n'
      'Immutable commits are used to protect shared history.\n'
      'For more information, see:\n'
      '      - https://docs.jj-vcs.dev/latest/config/#set-of-immutable-commits\n'
      '      - `jj help -k config`, "Set of immutable commits"\n'
      'This operation would rewrite 1 immutable commits.',
);

/// The message of the sample refusal without a line break that is wider than the toast.
const _loop = TextSpan(
  text: 'Refusing to create a loop: commit 1234abcd5678 would be both an ancestor and a descendant of the rebased commits',
);

/// The message of the sample toast with two lines.
InlineSpan _abandonedAfterSkipping(ZsColors colors) => TextSpan(
  children: <InlineSpan>[
    const TextSpan(text: 'Skipping 1 revisions that are already hidden.\nAbandoned '),
    _toastId(colors, bold: 'ov', rest: 'knlmro'),
  ],
);

/// "Stale notice / Variants" (Story 10.5): the notice for each cause with "Update working copy", one busy, and the
/// notice without the action, offering Copy.
/// The drop menu as it opens (Story 10.10; Marionette cannot hold a drag): below and above a card, "Move here"
/// highlighted.
class _DropMenus extends StatelessWidget {
  const _DropMenus();

  static GraphDropRow _row(GraphDropKind kind, String command) => GraphDropRow(
    kind: kind,
    command: command,
    action: const GraphRebase(source: <String>['a'], onto: <String>['b']),
  );

  @override
  Widget build(BuildContext context) {
    // Priority order, as the preview delivers them; the menu itself runs them bottom-up above a card.
    final rows = <GraphDropRow>[
      _row(GraphDropKind.moveHere, 'jj rebase -s wkumzvop -o nmomqylo'),
      _row(GraphDropKind.moveOnly, 'jj rebase -r wkumzvop -o nmomqylo'),
      _row(GraphDropKind.insertAfter, 'jj rebase -s wkumzvop -A nmomqylo'),
      _row(GraphDropKind.insertBefore, 'jj rebase -s wkumzvop -B nmomqylo'),
      _row(GraphDropKind.squash, 'jj squash --from wkumzvop --into nmomqylo'),
    ];
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        Padding(
          padding: const EdgeInsets.all(32),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 48,
            children: <Widget>[
              GraphDropMenu(rows: rows, highlight: 0, above: false),
              GraphDropMenu(rows: rows, highlight: 0, above: true),
            ],
          ),
        ),
      ],
    );
  }
}

/// Builds a ref popover at its anchor beside the demo card.
typedef _PopoverAt = Widget Function(BuildContext context, GraphRefAnchor anchor);

/// The demo change's subject, in the popovers' heads.
const _popoverSubject = 'feat(onboarding): swipe between steps'; // l10n-ignore: demo data

const _popoverId = ZsChangeId('srkvzmop', prefix: 2); // l10n-ignore: demo data

/// A demo card on the window canvas with the popover [popover] builds at its anchor beside it, as the graph shows a
/// ref popover (Story 11.31): at the bookmark circle on the card's top edge with [chip], else at the card's top.
// WHY: Flutter needs a State to measure the card's global rect after its first frame; the popover hangs at it.
// ignore: extra_lints/avoid_stateful_widget
class _BesideCard extends StatefulWidget {
  const _BesideCard({required this.popover, this.chip = false});

  final _PopoverAt popover;
  final bool chip;

  @override
  State<_BesideCard> createState() => _BesideCardState();
}

class _BesideCardState extends State<_BesideCard> {
  final GlobalKey _card = GlobalKey();
  GraphRefAnchor? _anchor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final RenderObject? box = _card.currentContext?.findRenderObject();
      if (!mounted || box is! RenderBox) {
        return;
      }
      final Rect card = box.localToGlobal(Offset.zero) & box.size;
      setState(() {
        _anchor = (card: card, chip: widget.chip ? Rect.fromLTWH(card.right - 32, card.top - 10, 20, 20) : null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final GraphRefAnchor? anchor = _anchor;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        Positioned(
          left: 40,
          top: 72,
          width: 280,
          child: DecoratedBox(
            key: _card,
            decoration: BoxDecoration(
              color: colors.flBgSolid,
              border: Border.all(color: colors.flBorder),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: <Widget>[
                  Text(_popoverSubject, style: ZsType.body.copyWith(color: colors.text)),
                  Text('srkvzmop', style: ZsType.id.copyWith(color: colors.textDim)), // l10n-ignore: demo data
                ],
              ),
            ),
          ),
        ),
        if (anchor != null) Positioned.fill(child: widget.popover(context, anchor)),
      ],
    );
  }
}

/// The Create bookmark here… popover at [anchor] opened with [text] typed (Story 10.46).
class _NameSheet extends StatelessWidget {
  const _NameSheet(this.anchor, this.text);

  final GraphRefAnchor anchor;
  final String text;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return GraphNameSheet(
      request: GraphNameRequest(
        title: s.nameSheetCreateTitle,
        label: s.nameSheetNameLabel,
        confirm: s.nameSheetCreate,
        action: (text, id) => GraphBookmarkCreate(<String>[text], revision: id),
      ),
      anchor: anchor,
      id: _popoverId,
      subject: _popoverSubject,
      initialText: text,
      onConfirm: (_) {},
      onCancel: () {},
    );
  }
}

/// The Create tag here… popover at [anchor] opened with [text] typed, sign-on-push skipping two commits the tag makes
/// immutable (Story 11.30).
class _TagSheet extends StatelessWidget {
  const _TagSheet(this.anchor, this.text);

  final GraphRefAnchor anchor;
  final String text;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return GraphNameSheet(
      request: GraphNameRequest(
        title: s.nameSheetCreateTagTitle,
        label: s.nameSheetTagNameLabel,
        confirm: s.nameSheetCreate,
        action: (text, id) => GraphTagSet(<String>[text], revision: id),
        tag: true,
      ),
      anchor: anchor,
      id: _popoverId,
      subject: _popoverSubject,
      initialText: text,
      unsigned: (_) async => 2,
      onConfirm: (_) {},
      onCancel: () {},
    );
  }
}

/// The Move to… popover at [anchor] opened with a revision typed that lies behind the bookmark, where a push takes
/// commits off the bookmark on the remote too. With [waits] jj never says so, and a confirm waits for it.
class _MoveToPopover extends StatelessWidget {
  const _MoveToPopover(this.anchor, {this.waits = false});

  final GraphRefAnchor anchor;
  final bool waits;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    const bookmark = 'feature/auth-flow'; // l10n-ignore: demo data
    return GraphNameSheet(
      request: GraphNameRequest(
        title: s.nameSheetMoveToTitle(bookmark),
        label: s.nameSheetRevisionLabel,
        confirm: s.nameSheetMove,
        action: (text, _) => GraphBookmarkMove(const <String>[bookmark], to: text),
        refName: false,
        moves: bookmark,
      ),
      anchor: anchor,
      id: _popoverId,
      subject: _popoverSubject,
      initialText: 'trunk()', // l10n-ignore: demo data
      backwards: (_) => waits ? Completer<bool?>().future : Future<bool?>.value(true),
      onConfirm: (_) {},
      onCancel: () {},
    );
  }
}

/// The demo refs the move picker lists: bookmarks (the pager one on a divergent commit), or tags with one on origin.
List<Bookmark> _moveRefs({required bool tag}) {
  Bookmark ref(String name, String target, {BookmarkKind kind = const LocalBookmark(), int? offset}) => Bookmark(
    name: name,
    target: target,
    targetPrefixLen: 2,
    targetOffset: offset,
    kind: kind,
    conflicted: false,
    synced: true,
  );
  return tag
      ? <Bookmark>[
          ref('v1.5.0-rc1', 'tnoyqlsv'),
          ref('v1.5.0-rc1', 'tnoyqlsv', kind: const RemoteBookmark('origin', tracked: true)),
          ref('v1.4.2', 'wkqmlxvo'),
        ]
      : <Bookmark>[
          ref('feature/auth-flow', 'kmwnqzlt'),
          ref('feature/onboarding/pager', 'lmnuoyrw', offset: 1),
          ref('main', 'tnoyqlsv'),
        ];
}

/// The move picker on `srkvzmop` (Story 10.46); for bookmarks the pager one moves backwards. With [unsigned]
/// (Story 11.30) the picked tag would make three commits immutable that sign-on-push has not signed.
class _MoveSheet extends StatelessWidget {
  const _MoveSheet({required this.anchor, required this.tag, this.unsigned = false});

  final GraphRefAnchor anchor;
  final bool tag;
  final bool unsigned;

  @override
  Widget build(BuildContext context) => GraphMoveSheet(
    key: ValueKey<(bool, bool)>((tag, unsigned)),
    tag: tag,
    anchor: anchor,
    targetKey: 'srkvzmop',
    id: _popoverId,
    subject: _popoverSubject,
    drops: const _MoveDrops(),
    read: () async => _moveRefs(tag: tag),
    unsigned: unsigned ? (_) async => 3 : null,
    onConfirm: (_) {},
    onCancel: () {},
  );
}

/// The move preview of the catalogue: only `feature/onboarding/pager` is not a fast-forward.
class _MoveDrops implements GraphDrops {
  const _MoveDrops();

  @override
  Future<String?> commitOf(String revision) async => null;

  @override
  Future<DropActions> dropActions(DropSource source, List<DropLocation> locations) async => DropActions(
    actions: <DropAction>[
      DropAction(
        verb: DropVerb.bookmarkMove,
        location: 0,
        outcome: ActionOutcome(
          status: ActionStatus.available,
          refusal: null,
          combinedDescriptionNeeded: false,
          movesBackwards: source is BookmarkDropSource && source.name == 'feature/onboarding/pager',
        ),
      ),
    ],
  );

  @override
  Future<bool> pushLeavesBehind(String bookmark, {required String to}) async => false;
}

/// A partly picked file in the inspector (Story 10.26): the mode row picked, hunk 1 and 3 picked, hunk 2 not. Story
/// 10.43: no hunk headers — one checkbox per part, and gap rows for the unchanged lines around the hunks.
class _HunkSelection extends StatelessWidget {
  const _HunkSelection();

  static Hunk _hunk(int start, List<HunkLine> lines, String symbol) => Hunk(
    before: (start: start, end: start + 3),
    after: (start: start, end: start + 3),
    symbol: symbol,
    sections: <HunkKey>[HunkKey(oldStart: start + 1, oldCount: 1, newStart: start + 1, newCount: 1)],
    removed: lines.where((l) => l.kind == HunkLineKind.removed).length,
    added: lines.where((l) => l.kind == HunkLineKind.added).length,
    lines: lines,
  );

  /// Color-words lines (Story 5.10): context, one changed line of [changed] in `[-…-]` / `{+…+}`, context.
  static List<HunkLine> _lines(int start, String changed) => <HunkLine>[
    _colorWords('${'$start'.padLeft(5)} ${'$start'.padLeft(4)}|fn main() {'),
    _colorWords('~${'${start + 1}'.padLeft(4)} ${'${start + 1}'.padLeft(4)}|$changed'),
    _colorWords('${'${start + 2}'.padLeft(5)} ${'${start + 2}'.padLeft(4)}|}'),
  ];

  @override
  Widget build(BuildContext context) {
    final hunks = <Hunk>[
      _hunk(3, _lines(4, '    let a = [-1-]{+2+};'), 'main'),
      _hunk(20, _lines(21, '    log("[-x-]{+y+}");'), 'run'),
      _hunk(40, _lines(41, '    exit([-0-]{+1+})'), 'stop'),
    ];
    final picked = <HunkKey>{hunks.first.sections.single, hunks[2].sections.single};
    final diff = FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: true,
      sections: <HunkKey>[for (final Hunk hunk in hunks) ...hunk.sections],
      hunks: hunks,
      removed: 3,
      added: 3,
      fingerprint: 'f',
      // Story 10.43: gap rows above, between and below the hunks; the arrows open demo lines.
      leftLineCount: 60,
    );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        Padding(
          padding: const EdgeInsets.all(32),
          child: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: InspectorDiffView(
                path: diff.path,
                diff: diff,
                error: null,
                layout: DiffLayoutSetting.unified,
                onLayoutChanged: (_) {},
                partPicked: picked.contains,
                onPartToggled: (_) {},
                readLines: (start, end) async => demoUnchangedLines(hunks, start, end),
                modePicked: true,
                onModeToggled: () {},
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Story 10.38: one hunk of three parts (jj's diff-editor sections), the second picked: a checkbox per part in the
/// gutter and the edge on the second part's lines; Story 10.43: a gap row for the 19 unchanged lines below.
class _ThreeParts extends StatelessWidget {
  const _ThreeParts({required this.layout});

  static const _sections = <HunkKey>[
    HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1),
    HunkKey(oldStart: 5, oldCount: 1, newStart: 5, newCount: 2),
    HunkKey(oldStart: 9, oldCount: 1, newStart: 10, newCount: 1),
  ];

  /// The one hunk of three parts.
  static Hunk _hunk() {
    final lines = <HunkLine>[
      _colorWords('    1    1|fn main() {'),
      _colorWords('~   2    2|    let a = [-1-]{+2+};'),
      _colorWords('    3    3|    let b = 3;'),
      _colorWords('    4    4|    let c = 4;'),
      _colorWords('    5    5|    let d = 5;'),
      _colorWords('-   6     |[-    log("x");-]'),
      _colorWords('+        6|{+    log("y");+}'),
      _colorWords('+        7|{+    log("z");+}'),
      _colorWords('    7    8|    let e = 7;'),
      _colorWords('    8    9|    let f = 8;'),
      _colorWords('    9   10|    let g = 9;'),
      _colorWords('~  10   11|    exit([-0-]{+1+})'),
      _colorWords('   11   12|}'),
    ];
    return Hunk(
      before: (start: 0, end: 11),
      after: (start: 0, end: 12),
      symbol: 'main',
      sections: _sections,
      removed: 3,
      added: 4,
      lines: lines,
    );
  }

  final DiffLayoutSetting layout;

  @override
  Widget build(BuildContext context) {
    final Hunk hunk = _ThreeParts._hunk();
    final diff = FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: _sections,
      hunks: <Hunk>[hunk],
      removed: 3,
      added: 4,
      fingerprint: 'f',
      leftLineCount: 30,
    );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        Padding(
          padding: const EdgeInsets.all(32),
          child: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: InspectorDiffView(
                path: diff.path,
                diff: diff,
                error: null,
                layout: layout,
                onLayoutChanged: (_) {},
                partPicked: (part) => part == _sections[1],
                onPartToggled: (_) {},
                readLines: (start, end) async => demoUnchangedLines(<Hunk>[hunk], start, end),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Where the pointer rests in [_GripStrip]: nowhere, on a part's rows, or on its grip strip.
enum _GripPointer { nowhere, part1, part2, strip1, strip2 }

/// The three parts' grip strips (DS DiffHunk, Hunk Grip Study) with the pointer held where [pointer] says: Marionette
/// cannot hover. Part 2 is picked.
class _GripStrip extends StatelessWidget {
  const _GripStrip({required this.layout, required this.pointer});

  final DiffLayoutSetting layout;
  final _GripPointer pointer;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final painter = TextPainter(
      text: const TextSpan(text: '99', style: ZsType.code),
      textDirection: TextDirection.ltr,
    )..layout();
    final double numberWidth = painter.width.ceilToDouble();
    painter.dispose();
    final hunk = InspectorDiffHunk(
      hunk: _ThreeParts._hunk(),
      layout: layout,
      pin: DiffPin(horizontal: null, digits: 2, numberWidth: numberWidth),
      partPicked: (part) => part == _ThreeParts._sections[1],
      onPartToggled: (_) {},
      partSource: (sections, symbol, strip) => strip,
      hotPart: switch (pointer) {
        _GripPointer.nowhere => null,
        _GripPointer.part1 || _GripPointer.strip1 => 0,
        _GripPointer.part2 || _GripPointer.strip2 => 1,
      },
      gripPart: switch (pointer) {
        _GripPointer.strip1 => 0,
        _GripPointer.strip2 => 1,
        _ => null,
      },
    );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        Padding(
          padding: const EdgeInsets.all(32),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 560,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.codeBg,
                  border: Border.all(color: colors.flBorder),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: hunk),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Story 10.41: whitespace ignored (`jj diff -w`) on Ralph's `text_field.dart`, a `TextField` wrapped in `Semantics(`.
/// The hunk keeps the exact range and shows the ignoring read's lines: the real changes, the re-indented context lines
/// with jj's marks, and one gap row for the 21 re-indented lines `jj diff -w` skips (Show / Hide); one checkbox, whose
/// pick opens the gap. The menu, the checkbox and Show work on the use case's own state.
class _WhitespaceIgnored extends StatelessWidget {
  const _WhitespaceIgnored({required this.viewModelFactory, required this.layout});

  // `text_field.dart`'s old lines 6-32, without their six spaces of indentation.
  static const _fields = <String>[
    'controller: controller,',
    'enabled: enabled,',
    'style: textStyle,',
    'keyboardType: keyboardType,',
    'textInputAction: textInputAction,',
    'textCapitalization: textCapitalization,',
    'autocorrect: autocorrect,',
    'enableSuggestions: enableSuggestions,',
    'focusNode: focusNode,',
    'obscureText: obscureText,',
    'decoration: InputDecoration(',
    '  label: label,',
    '  hintText: hintText,',
    '  helperText: helperText,',
    '  error: error,',
    '  prefixIcon: prefixIcon != null ? Opacity(opacity: opacity, child: prefixIcon) : null,',
    '  suffixIcon: _buildTrailing(),',
    '  counterText: counterText,',
    '  alignLabelWithHint: alignLabelWithHint,',
    '),',
    'onChanged: onChanged,',
    'onSubmitted: onSubmitted,',
    'autofocus: autofocus,',
    'maxLength: maxLength,',
    'minLines: minLines,',
    'maxLines: maxLines,',
    'buildCounter: buildCounter,',
  ];

  static const _sections = <HunkKey>[
    HunkKey(oldStart: 4, oldCount: 20, newStart: 4, newCount: 30),
    HunkKey(oldStart: 25, oldCount: 7, newStart: 35, newCount: 0),
  ];

  static final _head = <HunkLine>[
    _colorWords('    1    1|  Widget build(BuildContext context) {'),
    _colorWords('    2    2|    final prefixIcon = this.prefixIcon;'),
    _colorWords('    3    3|    final opacity = enabled ? 1.0 : 0.38;'),
    _colorWords('    4    4|'),
    _colorWords('~   5    5|    return {+Semantics(+}'),
    _colorWords('+        6|{+      identifier: identifier,+}'),
    _colorWords('~   5    7|{+      child: +}TextField('),
  ];

  static final _tail = <HunkLine>[
    _colorWords('   33   36|    );'),
    _colorWords('   34   37|  }'),
    _colorWords('   35   38|}'),
  ];

  // What plain `jj diff` prints: the exact read, one hunk of two parts.
  static final _hunk = Hunk(
    before: (start: 0, end: 35),
    after: (start: 0, end: 38),
    symbol: null,
    sections: _sections,
    removed: 27,
    added: 30,
    lines: <HunkLine>[
      ..._head,
      for (var i = 0; i < 19; i++) _colorWords(_movedField('~', i)),
      for (var i = 19; i < 27; i++) _colorWords('+     ${_lineNumber(8 + i)}|{+        ${_fields[i]}+}'),
      _colorWords('   25   35|      ),'),
      for (var i = 20; i < 27; i++) _colorWords('-${_lineNumber(6 + i)}     |[-      ${_fields[i]}-]'),
      ..._tail,
    ],
  );

  // What `jj diff -w` prints, and the 27 lines that changed only in whitespace (the backend's list).
  static final _ignoring = FileDiff(
    path: 'packages/design/lib/src/widgets/text_field.dart',
    kind: FileChangeKind.modified,
    fromPath: null,
    binary: false,
    modeChange: false,
    sections: _sections,
    hunks: <Hunk>[
      Hunk(
        before: (start: 0, end: 8),
        after: (start: 0, end: 10),
        symbol: null,
        sections: const <HunkKey>[HunkKey(oldStart: 4, oldCount: 20, newStart: 4, newCount: 30)],
        removed: 1,
        added: 3,
        lines: <HunkLine>[..._head, for (var i = 0; i < 3; i++) _colorWords(_movedField(' ', i))],
      ),
      Hunk(
        before: (start: 29, end: 35),
        after: (start: 31, end: 38),
        symbol: null,
        sections: const <HunkKey>[],
        removed: 0,
        added: 1,
        lines: <HunkLine>[
          for (var i = 24; i < 27; i++) _colorWords(_movedField(' ', i)),
          _colorWords('+       35|{+      ),+}'),
          ..._tail,
        ],
      ),
    ],
    removed: 1,
    added: 4,
    fingerprint: 'w',
    whitespaceLines: <HunkLine>[for (var i = 0; i < 27; i++) _colorWords(_movedField(' ', i))],
  );

  final ViewModelFactory<_WhitespaceIgnoredModel> viewModelFactory;
  final DiffLayoutSetting layout;

  @override
  Widget build(BuildContext context) {
    final diff = FileDiff(
      path: _ignoring.path,
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: _sections,
      hunks: <Hunk>[_hunk],
      removed: 27,
      added: 30,
      fingerprint: 'f',
      // Story 10.43: the file goes on below the hunk.
      leftLineCount: 64,
    );
    return viewModelFactory(
      builder: (context, model, _) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          Padding(
            padding: const EdgeInsets.all(32),
            child: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: InspectorDiffView(
                  path: diff.path,
                  diff: diff,
                  error: null,
                  layout: layout,
                  onLayoutChanged: (_) {},
                  readLines: (start, end) async => demoUnchangedLines(<Hunk>[_hunk], start, end),
                  partPicked: model.picked.contains,
                  onPartToggled: model.togglePart,
                  whitespace: model.whitespace,
                  onWhitespaceChanged: model.setWhitespace,
                  optionsMenu: model.diffOptions,
                  ignoring: model.whitespace == DiffWhitespaceSetting.showAll ? null : _ignoring,
                  contextLines: model.contextLines,
                  onContextLinesChanged: model.setContextLines,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `text_field.dart`'s line [number] as `jj diff` prints it: four places, blank when absent.
String _lineNumber(int? number) => '${number ?? ''}'.padLeft(4);

/// [_WhitespaceIgnored]'s field [i] moved right by two spaces: old 6 + [i] against new 8 + [i], the added spaces
/// marked as jj marks them.
String _movedField(String kind, int i) {
  final String field = _WhitespaceIgnored._fields[i];
  final String rest = field.trimLeft();
  final String lead = ' ' * (6 + field.length - rest.length);
  return '$kind${_lineNumber(6 + i)} ${_lineNumber(8 + i)}|$lead{+  +}$rest';
}

/// [_WhitespaceIgnored]'s picked parts, whitespace mode and context lines.
class _WhitespaceIgnoredModel extends ChangeNotifier {
  final picked = <HunkKey>{};
  final diffOptions = ZsMenuController();
  DiffWhitespaceSetting whitespace = DiffWhitespaceSetting.ignoreAll;
  int? contextLines = 3;

  @override
  void dispose() {
    diffOptions.dispose();
    super.dispose();
  }

  void togglePart(HunkKey part) {
    if (!picked.remove(part)) {
      picked.add(part);
    }
    notifyListeners();
  }

  void setWhitespace(DiffWhitespaceSetting value) {
    whitespace = value;
    notifyListeners();
  }

  void setContextLines(int? lines) {
    contextLines = lines;
    notifyListeners();
  }
}

/// Story 10.38 (deferred-work I1): a unified diff with a short line under a long one, in a bounded well scrolled fully
/// right — the numbers and the part checkboxes stay at the left edge.
class _PinnedNumbers extends StatelessWidget {
  const _PinnedNumbers({required this.viewModelFactory});

  static const _sections = <HunkKey>[
    HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1),
    HunkKey(oldStart: 3, oldCount: 1, newStart: 3, newCount: 1),
  ];

  /// The diff: one hunk with a short line under a long one.
  static FileDiff _diff() {
    final lines = <HunkLine>[
      _colorWords(
        '~   1    1|    let message = [-"a short note"-]{+"a line long enough to leave the well on its right edge"+};',
      ),
      _colorWords('    2    2|    let b = 2;'),
      _colorWords('    3    3|    let c = 3;'),
      _colorWords('~   4    4|    x([-0-]{+1+});'),
    ];
    return FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: _sections,
      hunks: <Hunk>[
        Hunk(
          before: (start: 0, end: 4),
          after: (start: 0, end: 4),
          symbol: 'main',
          sections: _sections,
          removed: 2,
          added: 2,
          lines: lines,
        ),
      ],
      removed: 2,
      added: 2,
      fingerprint: 'f',
    );
  }

  final ViewModelFactory<_PinnedNumbersModel> viewModelFactory;

  @override
  Widget build(BuildContext context) {
    final FileDiff diff = _diff();
    return viewModelFactory(
      init: (model) => model.start(),
      builder: (context, model, _) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: SizedBox(
                width: 420,
                height: 260,
                child: InspectorDiffView(
                  key: model.view,
                  path: diff.path,
                  diff: diff,
                  error: null,
                  layout: DiffLayoutSetting.unified,
                  onLayoutChanged: (_) {},
                  partPicked: (part) => part == _sections[1],
                  onPartToggled: (_) {},
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// [_PinnedNumbers]' key on its diff view, scrolled fully right after the first frame.
class _PinnedNumbersModel extends ChangeNotifier {
  final GlobalKey view = GlobalKey();

  void start() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => view.currentContext?.visitChildElements(_scrollRight));
}

/// Scrolls every horizontal scrollable below [element] to its end.
void _scrollRight(Element element) {
  if (element is StatefulElement && element.state is ScrollableState) {
    final state = element.state as ScrollableState;
    if (state.axisDirection == AxisDirection.right) {
      state.position.jumpTo(state.position.maxScrollExtent);
    }
  }
  element.visitChildElements(_scrollRight);
}

/// Story 10.38: the inspector at a fixed [width] on the demo's first mutable change — 900 puts the files beside the
/// diff, 460 above it. Story 10.39: [_InspectorAtModel.tree] lists the files as a tree, [_InspectorAtModel.longPaths]
/// gives them deep paths. Story 10.49: [_InspectorAtModel.masks] lists the file masks study's 24 files with
/// `*.g.dart, *.freezed.dart` ticked.
class _InspectorAt extends StatelessWidget {
  const _InspectorAt({required this.viewModelFactory, required this.width, this.checksShown = false});

  final ViewModelFactory<_InspectorAtModel> viewModelFactory;
  final double width;
  final bool checksShown;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final InspectorViewModel? inspector = model.inspector;
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          if (inspector != null)
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: width,
                  height: 760,
                  child: checksShown
                      ? InspectorChecksShown(
                          child: _DemoInspector(model: inspector, bookmarks: model.bookmarks),
                        )
                      : _DemoInspector(model: inspector, bookmarks: model.bookmarks),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// [_InspectorAt]'s inspector over the demo's graph, on settings in a temp folder.
class _InspectorAtModel extends ChangeNotifier {
  _InspectorAtModel({this.tree = false, this.longPaths = false, this.masks = false});

  final bool tree;
  final bool longPaths;
  final bool masks;
  final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_inspector');
  final _source = FakeGraphSource((request) => requestedLayout('design-default', request))..parentsLayout = _allParents;
  final _model = GraphViewModel();
  late final _search = GraphSearchController(
    model: _model,
    source: _demoSearchSource(),
    store: MemoryGraphSearchStore(),
  );
  late final bookmarks = ListModel.bookmark(_demoSearchSource(), search: _search);
  final _descriptions = <String, String>{};
  InspectorViewModel? inspector;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _model.removeListener(_selectFirst);
    inspector?.dispose();
    bookmarks.dispose();
    _search.dispose();
    _model.dispose();
    _dir.deleteSync(recursive: true);
    super.dispose();
  }

  void start() => unawaited(_load());

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    if (tree) {
      await store.update((s) => s.copyWith.general(diffFileList: DiffFileListSetting.tree));
    }
    if (masks) {
      await store.update(
        (s) => s.copyWith.general(
          fileMasks: const <FileMask>[
            FileMask(mask: '*.g.dart, *.freezed.dart', active: true),
            FileMask(mask: 'core_localizations*.dart'),
            FileMask(mask: '*.lock'),
            FileMask(mask: 'docs/*.png'),
          ],
        ),
      );
    }
    if (_disposed) {
      return;
    }
    final int now = recordedNowMs('design-default');
    _model
      ..addListener(_selectFirst)
      ..init(_source, actions: _DemoActions(_descriptions), clock: () => DateTime.fromMillisecondsSinceEpoch(now));
    final details = _DemoDetails(_model, _descriptions, longPaths: longPaths, maskStudy: masks);
    final inspector = InspectorViewModel(
      graph: _model,
      details: details,
      viewed: ProjectViewedStore(store, '/demo'),
      settings: store,
    );
    details.afterWrite = inspector.configChanged;
    this.inspector = inspector;
    notifyListeners();
  }

  /// Selects the first mutable change other than @ that has files.
  void _selectFirst() {
    final GraphLayout? layout = _model.layout;
    if (layout == null) {
      return;
    }
    _model.removeListener(_selectFirst);
    for (var node = 0; node < layout.nodeCount; node++) {
      final bool files = layout.parentCountOf(node) < 2 && layout.commitIdOf(node).hashCode % 5 >= 3;
      if (node != layout.workingCopyIndex && node != layout.rootIndex && !layout.isImmutable(node) && files) {
        _model.select(layout.keyOf(node));
        return;
      }
    }
  }
}

/// Story 10.45: the card menu of a change without refs, its last group Create bookmark here… / Create tag here…; or,
/// with [tags], the tag popover of a change with a tag on origin and a local one (Refs Study section 1). Nothing runs.
class _CardMenuOpen extends StatelessWidget {
  const _CardMenuOpen({required this.viewModelFactory, this.tags = false});

  /// The tag popover's tags: one on origin and its local copy, and a local one.
  static const _tags = <Bookmark>[
    Bookmark(name: 'v1.5.0-rc1', target: 'c', kind: LocalBookmark(), conflicted: false, synced: true),
    Bookmark(
      name: 'v1.5.0-rc1',
      target: 'c',
      kind: RemoteBookmark('origin', tracked: true),
      conflicted: false,
      synced: true,
    ),
    Bookmark(
      name: 'release/2026-11',
      target: 'c',
      kind: LocalBookmark(),
      conflicted: false,
      synced: true,
    ),
  ];

  final ViewModelFactory<_CardMenuOpenModel> viewModelFactory;
  final bool tags;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final RecordedGraphLayout layout = tags
        ? _single(
            'tnoyqlsvkmrw',
            refs: const <GraphRef>[GraphRef('release/1.5.x')],
            tags: const <GraphRef>[GraphRef('v1.5.0-rc1'), GraphRef('release/2026-11')],
          )
        : _single('srkvzmopqtnl');
    return viewModelFactory(
      init: (model) => model.start(),
      builder: (context, model, _) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          ZsMenuAnchor(
            controller: model.menu,
            maxWidth: 360,
            cmdMaxWidth: 200,
            headLeading: ZsChangeIdText(graphChangeId(layout, 0)),
            subject: tags ? null : _subject.subject,
            entries: tags
                ? graphTagMenuEntries(
                    strings,
                    layout,
                    0,
                    blocked: null,
                    run: (_) {},
                    tags: _tags,
                    ask: (_) {},
                    delete: (_) {},
                  )
                : graphCardMenuEntries(
                    strings,
                    layout,
                    0,
                    blocked: null,
                    run: (_) {},
                    onDescribe: (_) {},
                    ask: (_) {},
                  ),
            builder: (context, _) => const SizedBox.expand(),
          ),
        ],
      ),
    );
  }
}

/// [_CardMenuOpen]'s menu controller, opened after the first frame.
class _CardMenuOpenModel extends ChangeNotifier {
  final menu = ZsMenuController();

  @override
  void dispose() {
    menu.dispose();
    super.dispose();
  }

  void start() => WidgetsBinding.instance.addPostFrameCallback((_) => menu.open(position: const Offset(24, 24)));
}

/// The ignore dialog of a log file in `build/` in the state of its model.
class _Ignore extends StatelessWidget {
  const _Ignore({required this.viewModelFactory});

  final ViewModelFactory<_IgnoreModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => unawaited(model.start()),
    builder: (context, model, _) => Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        if (model.flow.dialog case final IgnoreDialogModel dialog)
          IgnoreDialog(model: dialog, onConfirm: model.flow.confirm, onCancel: () {}),
      ],
    ),
  );
}

/// The dialog's flow over a scripted repository whose jj refuses every untrack. With [choice] that choice is made and
/// the committed files are checked; [refused] presses the confirm button. `*.log` matches [moreFresh] new and
/// [moreCommitted] committed files beside the named ones. With [twoExtensions] the clicked file has the choice for both.
class _IgnoreModel extends ChangeNotifier {
  _IgnoreModel({
    this.choice,
    this.refused = false,
    this.moreFresh = 0,
    this.moreCommitted = 0,
    this.twoExtensions = false,
  }) {
    flow.addListener(notifyListeners);
  }

  final IgnoreChoice? choice;
  final bool refused;
  final int moreFresh;
  final int moreCommitted;
  final bool twoExtensions;
  late final _name = twoExtensions ? 'out.min.log' : 'out.log';
  final _graph = GraphViewModel();
  late final flow = IgnoreFlow(
    graph: _graph,
    options: (path, {required folder}) async => IgnoreOptions(
      targets: const <IgnoreTarget>[
        IgnoreTarget(place: IgnorePlace.project, path: '.gitignore'),
        IgnoreTarget(place: IgnorePlace.folder, path: 'build/.gitignore'),
        IgnoreTarget(place: IgnorePlace.infoExclude, path: '.git/info/exclude'),
        IgnoreTarget(place: IgnorePlace.global, path: '~/.config/git/ignore'),
      ],
      rules: <(IgnoreChoice, IgnorePlace), String>{
        for (final place in IgnorePlace.values) ...<(IgnoreChoice, IgnorePlace), String>{
          (IgnoreChoice.file, place): place == IgnorePlace.folder ? '/$_name' : '/build/$_name',
          (IgnoreChoice.name, place): _name,
          (IgnoreChoice.extension, place): '*.log',
          if (twoExtensions) (IgnoreChoice.doubleExtension, place): '*.min.log',
          (IgnoreChoice.extensionHere, place): place == IgnorePlace.folder ? '/*.log' : '/build/*.log',
          if (place != IgnorePlace.folder) (IgnoreChoice.folder, place): '/build/',
        },
      },
    ),
    matches: (path, place, rule) async => <IgnoreMatch>[
      if (rule == '*.log' || rule == '/build/')
        for (var i = 1; i <= moreFresh; i++) IgnoreMatch(path: 'build/jobs/job_$i.log', committed: false),
      IgnoreMatch(path: 'build/$_name', committed: false),
      if (rule == '*.log' || rule == '/build/') const IgnoreMatch(path: 'build/server.log', committed: false),
      if (rule == '*.log') ...<IgnoreMatch>[
        const IgnoreMatch(path: 'logs/audit.log', committed: true),
        for (var i = 1; i <= moreCommitted; i++) IgnoreMatch(path: 'logs/day_$i.log', committed: true),
        const IgnoreMatch(path: 'test/fixtures/expected.log', committed: true),
      ],
    ],
  );
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    flow.dispose();
    _graph.dispose();
    super.dispose();
  }

  Future<void> start() async {
    _graph.init(FakeGraphSource(_designRecording), actions: const _RefusedUntrack());
    await flow.open('build/$_name', folder: false);
    final IgnoreDialogModel? dialog = flow.dialog;
    if (dialog == null || _disposed) {
      return;
    }
    if (choice != null) {
      dialog
        ..choose(choice)
        ..check(const <IgnoreMatch>[IgnoreMatch(path: 'logs/audit.log', committed: true)], on: true);
    }
    if (refused) {
      // A verb runs once the graph has loaded.
      _graph.addListener(_confirm);
      _confirm();
    }
  }

  void _confirm() {
    if (_graph.actionsEnabled) {
      _graph.removeListener(_confirm);
      unawaited(flow.confirm());
    }
  }
}

/// jj's answer when a later `!` rule takes the file back.
class _RefusedUntrack implements GraphActions {
  const _RefusedUntrack();

  static const _notIgnoredHint =
      'Files that are not ignored will be added back by the next command.\n'
      "Make sure they're ignored, then try again.";

  @override
  Future<String> headOpId() async => catalogueOperationId;

  @override
  Future<MutationResult> run(GraphAction action) async => throw const ZanshinFfiException.withReport(
    'jj.path_not_ignored',
    'build/out.log',
    precondition: null,
    warnings: <ZanshinWarning>[],
    hints: <String>[_notIgnoredHint],
  );

  @override
  Future<AbsorbResult> absorb(String from) => throw UnimplementedError();
}

/// An inspector context menu shown open (Marionette cannot right-click), on a change other than @ — or, with
/// [workingCopy], on @ — with IntelliJ chosen: a file row's, or a diff line's at [line]. The path is in a temp folder;
/// nothing starts.
class _FileMenu extends StatelessWidget {
  const _FileMenu({required this.viewModelFactory, this.line, this.workingCopy = false});

  final ViewModelFactory<_FileMenuModel> viewModelFactory;
  final int? line;
  final bool workingCopy;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final ProjectFiles? files = model.files;
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ZsCanvas(),
          if (files != null)
            ZsMenuAnchor(
              controller: model.menu,
              maxWidth: inspectorMenuMaxWidth,
              cmdMaxWidth: inspectorMenuHintMaxWidth,
              entries: inspectorPathMenu(
                context,
                files,
                path: 'src/automation_overview_page.dart',
                onDisk: true,
                workingCopy: workingCopy,
                line: line,
                onIgnore: workingCopy ? () {} : null,
              ),
              builder: (context, _) => const SizedBox.expand(),
            ),
        ],
      );
    },
  );
}

/// [_FileMenu]'s state: the repo in a temp folder, its settings and the menu, opened once the files load.
class _FileMenuModel extends ChangeNotifier {
  final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_files');
  final _toasts = ShellToasts();
  final menu = ZsMenuController();
  ProjectFiles? files;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _toasts.dispose();
    menu.dispose();
    _dir.deleteSync(recursive: true);
    super.dispose();
  }

  void start() {
    Directory('${_dir.path}/repo/src').createSync(recursive: true);
    File('${_dir.path}/repo/src/automation_overview_page.dart').writeAsStringSync('');
    unawaited(_load());
  }

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    await store.update((s) => s.copyWith.general(editor: 'idea'));
    if (_disposed) {
      return;
    }
    files = ProjectFiles(
      root: '${_dir.path}/repo',
      settings: store,
      toasts: _toasts,
      start: (_, _, _) async {},
    );
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) => menu.open(position: const Offset(24, 24)));
  }
}

/// Story 5.14: Ralph's jj example block and the widget-test block as `jj diff` prints them (the lines `hunks.rs`' tests
/// pin), with the Settings › Changed words switch as the [wordMarks] knob — off, no fill, only changed lines keep their
/// parts in their hue — and the diff [layout] as a knob.
class _WordMarks extends StatelessWidget {
  const _WordMarks({required this.wordMarks, required this.layout});

  static const _jjExample = <String>[
    ' 2453 2453|        .into_inner()',
    '~2454 2454|        .map_err(|err| {+{\n+}',
    '+     2455|{+            let (source, out) = err.into_parts();+}',
    '+     2456|{+            let path = out.get_ref().lock_path().to_owned();+}',
    '+     2457|{+            PathError { path, source }+}',
    '+     2458|{+        })+}',
    '~2454 2459|{+        .map_err(+}GitResetHeadError::from_git[-(err.into_error())-])?;',
    ' 2455 2460|    lock.commit()',
    '~2456 2461|        .map_err(|err| {+err.error)\n+}',
    '+     2462|{+        .context(index.path())+}',
    '~2456 2463|{+        .map_err(+}GitResetHeadError::from_git[-(err.error)-])?;',
    ' 2457 2464|    Ok(())',
  ];

  static const _jjWidget = <String>[
    '    7    7|',
    ('-   8     |  // [-Tablet-] [-only: the wide test font overflows-] [-the-] [-compact-] app bar[-,-] '
        '[-which-] [-holds-] [-the-] [-buttons-] on a phone[-.-]'),
    '-   9     |  [-// The-] phone [-layout-] [-is-] [-checked-] on a [-device.-]',
    "-  10     |[-  testWidgets('shows Funktion speichern instead of Weiter on the last step-]', (tester) async {",
    ('+        8|  // {+The+} {+tablet shows the long label.+} {+The+} {+phone+} '
        'app bar{+ has little room and shows the short one.+}'),
    ("+        9|{+  testWidgets('shows Speichern instead of Weiter+} {+on+} {+the+} {+last+} {+step+} "
        "on a phone{+', (tester) async {+}"),
    '+       10|  {+  await openWizard(tester, size:+} phone{+);+}',
    '+       11|{+    await fillGeneralStep(tester);+}',
    '+       12|',
    '+       13|{+    for (var i = 0; i < 3; i++) {+}',
    '+       14|{+      await tester.tap(withIdentifier(SemanticsIdentifiers.functionWizard_next));+}',
    '+       15|{+      await tester.pumpAndSettle();+}',
    '+       16|{+    }+}',
    '+       17|',
    "+       18|{+    expect(find.text('Speichern'), findsWidgets);+}",
    "+       19|{+    expect(find.text('Funktion speichern'), findsNothing);+}",
    "+       20|{+    expect(find.text('Weiter'), findsNothing);+}",
    '+       21|{+  });+}',
    '+       22|',
    ("+       23|{+  testWidgets('shows Funktion speichern instead of Weiter on+} {+the+} {+last+} {+step+} "
        "on a {+tablet+}', (tester) async {"),
    '   11   24|    await openWizard(tester, size: tablet);',
  ];

  final bool wordMarks;

  final DiffLayoutSetting layout;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      const ZsCanvas(),
      SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: <Widget>[
                _WordMarksView(
                  path: 'lib/src/git.rs',
                  specs: _jjExample,
                  symbol: 'fn write_locked_index(',
                  wordMarks: wordMarks,
                  layout: layout,
                ),
                _WordMarksView(
                  path: 'test/function_wizard_test.dart',
                  specs: _jjWidget,
                  symbol: 'void main() {',
                  wordMarks: wordMarks,
                  layout: layout,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

/// One block of [_WordMarks]: the hunk [specs] print, at [path] under [symbol].
class _WordMarksView extends StatelessWidget {
  const _WordMarksView({
    required this.path,
    required this.specs,
    required this.symbol,
    required this.wordMarks,
    required this.layout,
  });

  final String path;
  final List<String> specs;
  final String? symbol;
  final bool wordMarks;
  final DiffLayoutSetting layout;

  @override
  Widget build(BuildContext context) {
    final Hunk hunk = _DemoDetails._hunk(specs, symbol: symbol);
    return InspectorDiffView(
      path: path,
      diff: FileDiff(
        path: path,
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const [],
        hunks: <Hunk>[hunk],
        removed: hunk.removed,
        added: hunk.added,
        fingerprint: 'f',
      ),
      wordMarks: wordMarks,
      error: null,
      layout: layout,
      onLayoutChanged: (_) {},
    );
  }
}

class _StaleNotices extends StatelessWidget {
  const _StaleNotices();

  @override
  Widget build(BuildContext context) {
    final causes = <GraphStale>[
      for (final String cause in <String>['stale', 'sibling_operation', 'operation_not_found'])
        GraphStale.fromError(FakeGraphSource.staleError(cause)),
    ];
    final GraphStale first = causes.first;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ZsCanvas(),
        SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: <Widget>[
              for (final GraphStale stale in causes)
                StaleNotice(command: stale.command, message: stale.message, onUpdate: () {}),
              StaleNotice(command: first.command, message: first.message, onUpdate: () {}, busy: true),
              StaleNotice(command: first.command, message: first.message),
              // The watcher-failed variant in the same slot, with a simulated watcher message.
              GraphOutOfDateNotice(
                message: 'Input/output error (os error 5) about ["/r/.jj/repo/op_heads/heads"]',
                onReload: () {},
              ),
              GraphOutOfDateNotice(
                message: 'Input/output error (os error 5) about ["/r/.jj/repo/op_heads/heads"]',
                onReload: () {},
                busy: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// jj's refusal for a broken `templates.op_summary` in the user's config, as the worker sends it.
const _brokenTemplate = ZanshinFfiException.withReport(
  'jj.config_error',
  "Failed to parse template: Method `frst_line` doesn't exist for type `String`",
  precondition: null,
  warnings: <ZanshinWarning>[],
  hints: <String>['Did you mean `first_line`?'],
  configFault: ConfigFault(
    setting: 'templates.op_summary',
    path: '/Users/ralph/.config/jj/config.toml',
    scope: ConfigScope.user,
    template: TemplateFault(
      before: 'separate(" ", id.short(), description.',
      faulty: 'frst_line',
      after: '())',
      reason: "Method `frst_line` doesn't exist for type `String`",
    ),
  ),
);

/// The error card for a broken template, one in a file Zanshin does not edit, another broken setting, a broken file, a
/// diagram wider than the card, a failure without a setting, a failing search, and the card with little room.
class _LoadErrors extends StatelessWidget {
  const _LoadErrors();

  static const _errors = <ZanshinFfiException>[
    _brokenTemplate,
    ZanshinFfiException.withReport(
      'jj.config_error',
      'Failed to parse template: Syntax error: expected <template>',
      precondition: null,
      warnings: <ZanshinWarning>[],
      configFault: ConfigFault(
        setting: 'templates.commit_summary',
        path: '/etc/jj/config.toml',
        template: TemplateFault(
          before: 'description +',
          faulty: '+',
          after: '',
          reason: 'Syntax error: expected <template>',
        ),
      ),
    ),
    ZanshinFfiException.withReport(
      'jj.config_error',
      'Invalid type or value for revsets.log\ninvalid type: integer `3`, expected a string',
      precondition: null,
      warnings: <ZanshinWarning>[],
      configFault: ConfigFault(
        setting: 'revsets.log',
        path: '/Users/ralph/.config/jj/config.toml',
        scope: ConfigScope.user,
      ),
    ),
    ZanshinFfiException.withReport(
      'jj.config_error',
      'Configuration cannot be parsed as TOML document\nCaused by: TOML parse error at line 1, column 6\n'
          '  |\n1 | [user\n  |      ^\nunclosed table, expected `]`\n',
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Check the config file: /Users/ralph/.config/jj/config.toml'],
      configFault: ConfigFault(path: '/Users/ralph/.config/jj/config.toml', scope: ConfigScope.user),
    ),
    ZanshinFfiException.withReport(
      'jj.revset_parse_error',
      ' --> 1:77\n  |\n'
          '1 | trunk()..@ | ancestors(immutable_heads().., 2) | author(substring:"lena") | bookmark()\n'
          '  |                                                                             ^------^\n'
          "  |\n  = Function `bookmark` doesn't exist",
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Did you mean `bookmarks`, `remote_bookmarks`?'],
    ),
    ZanshinFfiException.withReport(
      'jj.backend_error',
      'Object 1f3a9c27d04be86512aa of type commit not found',
      precondition: null,
      warnings: <ZanshinWarning>[],
    ),
  ];

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      const ZsCanvas(),
      SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Wrap(
          spacing: 24,
          runSpacing: 24,
          children: <Widget>[
            for (final ZanshinFfiException error in _errors)
              GraphErrorCard(
                error: error,
                onRetry: () {},
                onOpenConfigFile: error.configFault?.scope == null ? null : () {},
              ),
            GraphErrorCard.search(
              error: const ZanshinFfiException.withReport(
                'jj.revset_resolution_error',
                "Revision `release-2.0` doesn't exist",
                precondition: null,
                warnings: <ZanshinWarning>[],
                hints: <String>['Did you mean `release-2.1`?'],
              ),
              search: 'release-2.0.. & author(substring:"lena")',
              onShowAll: () {},
              onEditSearch: () {},
            ),
            // As wide as in the smallest window with the inspector open, and too low: the message scrolls between the
            // title and the buttons.
            SizedBox(
              width: 296,
              height: 240,
              child: GraphErrorCard(error: _brokenTemplate, onRetry: () {}, onOpenConfigFile: () {}),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The floating shell after its graph loaded once and then failed: the card over the dimmed graph and minimap. Retry
/// loads the graph.
class _LoadErrorDemo extends StatelessWidget {
  const _LoadErrorDemo({required this.viewModelFactory});

  final ViewModelFactory<_LoadErrorDemoModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, demo, _) => AppWindowActionsScope(
      actions: const NoWindowActions(),
      child: FloatingShell(
        controller: demo.shell,
        canvas: const ZsCanvas(),
        graph: GraphView(model: demo.graph),
        minimap: GraphMinimap(model: demo.graph),
        atPill: GraphAtPill(model: demo.graph),
      ),
    ),
  );
}

/// [_LoadErrorDemo]'s shell and graph: the second load fails.
class _LoadErrorDemoModel extends ChangeNotifier {
  _LoadErrorDemoModel() {
    final int now = recordedNowMs('design-default');
    graph
      ..addListener(_failOnce)
      ..init(FakeGraphSource(_layout), clock: () => DateTime.fromMillisecondsSinceEpoch(now));
  }

  /// The demo's shell.
  final shell = ShellController();

  /// The demo's graph.
  final graph = GraphViewModel();
  var _loads = 0;

  @override
  void dispose() {
    graph.dispose();
    shell.dispose();
    super.dispose();
  }

  RecordedGraphLayout _layout(GraphRequest request) =>
      ++_loads == 2 ? throw _brokenTemplate : requestedLayout('design-default', request);

  void _failOnce() {
    if (graph.layout != null) {
      graph
        ..removeListener(_failOnce)
        ..reload();
    }
  }
}
