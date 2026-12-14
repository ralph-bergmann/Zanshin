// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:inject_flutter/inject_flutter.dart';

import '../bookmarks/bookmark_chip_state.dart';
import '../bookmarks/list_model.dart' show RefKind;
import '../bookmarks/ref_delete_flow.dart';
import '../graph/active_graph.dart';
import '../graph/graph_at_pill.dart';
import '../graph/graph_inspector.dart';
import '../graph/graph_minimap.dart';
import '../graph/graph_out_of_date_notice.dart';
import '../graph/graph_preferences.dart';
import '../graph/graph_view.dart';
import '../graph/graph_view_controls.dart';
import '../graph/graph_view_model.dart';
import '../graph/ignore_host.dart';
import '../graph/immutable_reasons.dart';
import '../graph/new_change_button.dart';
import '../graph/stale_notice.dart';
import '../graph/unsaved_drafts_question_host.dart';
import '../sync/leave_sheet_host.dart';
import '../sync/push_sheet_host.dart';
import '../sync/sync_island.dart';
import 'project_graph_host_view_model.dart';
import 'project_scope.dart';

part 'project_graph_host.factory.dart';

/// Builds the project window around the graph's [slots].
// A named type: the DI generator writes an inline function type into the graph's factory without import prefixes.
typedef ProjectGraphSlotsBuilder = Widget Function(BuildContext context, ProjectGraphSlots slots);

/// The project window's graph: its [ProjectGraphHostViewModel] holds one [ProjectScope] per open repository and
/// publishes the graph to the menu bar.
class ProjectGraphHost extends StatelessWidget {
  /// The graph of the open project's repository.
  @assistedInject
  const ProjectGraphHost({
    required this.viewModelFactory,
    required this.activeGraph,
    @assisted required this.builder,
    @assisted super.key,
  });

  /// Binds the host's view model, which owns the open repository's scope.
  final ViewModelFactory<ProjectGraphHostViewModel> viewModelFactory;

  /// The project window's graph, which this host publishes to.
  final ActiveGraph activeGraph;

  /// Builds the window around the graph's slots; it rebuilds when the model or the preferences change.
  final ProjectGraphSlotsBuilder builder;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (vm) => vm.start(activeGraph),
    builder: (context, vm, _) => _Slots(vm: vm, builder: builder),
  );
}

/// What the project window's shell shows of the graph (Story 10.12): the slot widgets, all null without an open
/// repository but [sync], which then shows disabled.
@immutable
class ProjectGraphSlots {
  const ProjectGraphSlots._({
    required this.sync,
    this.scope,
    this.graph,
    this.view,
    this.newChange,
    this.inspector,
    this.minimap,
    this.atPill,
    this.staleNotice,
  });

  /// The slots of the open [scope], with the sync island's Reload running [onReload].
  factory ProjectGraphSlots._of(ProjectScope scope, {required VoidCallback onReload}) {
    final GraphViewModel model = scope.model;
    final GraphPreferences preferences = scope.preferences;
    return ProjectGraphSlots._(
      scope: scope,
      graph: _Graph(scope: scope),
      view: GraphViewControls(
        key: ObjectKey(scope),
        model: model,
        preferences: preferences,
        search: scope.search,
      ),
      sync: SyncIsland(onReload: onReload, sync: scope.sync),
      newChange: NewChangeButton(model: model),
      // The shell plays the inspector's exit and fades the stale notice out when their slot turns null.
      inspector: model.selected == null ? null : GraphInspector(model: scope.inspector, bookmarkState: _chipOf(scope)),
      minimap: preferences.showMinimap ? GraphMinimap(model: model, key: ObjectKey(scope)) : null,
      atPill: GraphAtPill(model: model),
      staleNotice: switch ((model.stale, model.degraded)) {
        (final GraphStale stale, _) => StaleNotice(
          command: stale.command,
          message: stale.message,
          busy: model.staleUpdating,
          onUpdate: () => unawaited(model.updateStale()),
        ),
        (null, final String message) => ListenableBuilder(
          listenable: scope.sync,
          builder: (_, _) => GraphOutOfDateNotice(message: message, busy: scope.sync.reloading, onReload: onReload),
        ),
        (null, null) => null,
      },
    );
  }

  /// The open repository's objects.
  final ProjectScope? scope;

  /// The graph itself.
  final Widget? graph;

  /// VIEW: the graph's controls.
  final Widget? view;

  /// ACTION's sync island: Reload, Fetch and Push (Story 11.8).
  final Widget sync;

  /// ACTION: New change.
  final Widget? newChange;

  /// The inspector, while a change is selected.
  final Widget? inspector;

  /// The minimap, while the View › Show Minimap preference is on (Story 10.16).
  final Widget? minimap;

  /// The @ pill.
  final Widget? atPill;

  /// The stale notice, while the working copy is stale; else the out-of-date notice, while the watcher failed. The
  /// stale notice wins: jj refuses until the working copy is updated, and a Reload cannot help.
  final Widget? staleNotice;
}

/// [scope]'s graph, keyed by the scope, so a project switch mounts fresh states (no old search text, selection or
/// scroll). The Push opener, the delete sheet, the ignore dialog, the unsaved drafts' question and the leave sheet mount
/// from the graph slot, inside the shell's scope, outside any glass.
class _Graph extends StatelessWidget {
  const _Graph({required this.scope});

  final ProjectScope scope;

  @override
  Widget build(BuildContext context) {
    final RefDeleteFlow refDelete = scope.refDelete;
    return LeaveSheetHost(
      model: scope.leave,
      child: RefDeleteHost(
        flow: refDelete,
        child: PushSheetHost(
          sync: scope.sync,
          child: UnsavedDraftsQuestionHost(
            key: ObjectKey(scope),
            question: scope.draftsQuestion,
            child: IgnoreHost(
              flow: scope.ignore,
              child: GraphView(
                model: scope.model,
                options: scope.preferences.options,
                inspectorModel: scope.inspector,
                bookmarks: scope.remoteBookmarks,
                deleteBookmark: (name, rows) => refDelete.delete(RefDeleteRequest.of(RefKind.bookmark, name, rows)),
                tags: scope.remoteTags,
                deleteTag: (name, rows) => refDelete.delete(RefDeleteRequest.of(RefKind.tag, name, rows)),
                tagUnsigned: scope.tagUnsigned,
                search: scope.search,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the inspector's bookmark chips show of [scope]'s bookmark list.
InspectorBookmarkState _chipOf(ProjectScope scope) =>
    (name) => BookmarkChipState(model: scope.bookmarks, name: name);

/// The graph's slots of [vm]'s scope, handed to [builder].
class _Slots extends StatelessWidget {
  const _Slots({required this.vm, required this.builder});

  final ProjectGraphHostViewModel vm;

  final ProjectGraphSlotsBuilder builder;

  @override
  Widget build(BuildContext context) {
    final ProjectScope? scope = vm.scope;
    // One ListenableBuilder either way, so nothing below remounts when a project opens or closes.
    if (scope == null) {
      return ListenableBuilder(
        listenable: Listenable.merge(const <Listenable>[]),
        builder: (context, _) => ImmutableReasonScope(
          reasons: null,
          child: builder(context, const ProjectGraphSlots._(sync: SyncIsland(onReload: null))),
        ),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[scope.model, scope.preferences]),
      builder: (context, _) => ImmutableReasonScope(
        reasons: scope.reasons,
        child: builder(context, ProjectGraphSlots._of(scope, onReload: vm.reload)),
      ),
    );
  }
}
