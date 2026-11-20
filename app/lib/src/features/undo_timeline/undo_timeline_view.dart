// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show Operation;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_ports.dart';
import '../graph/graph_view_model.dart' show UndoTimelineActions;
import '../projects/relative_time.dart';
import '../shell/shell_controller.dart';
import 'operation_changes.dart';
import 'undo_timeline_model.dart';

/// The rail's "Undo Timeline" item (Story 11.9): the model's hover preview and pinned panel. No count (design question
/// (b)).
class UndoTimelineRailItem extends ShellRailItem {
  /// The item of [model]; [actions] is the runner (the project window passes the graph's view model, Story 10.12;
  /// null shows every action disabled with its command). Show changes opens what [changes] builds.
  UndoTimelineRailItem(
    AppLocalizations strings,
    UndoTimelineModel model, {
    required OperationChangesOf changes,
    UndoTimelineActions? actions,
  }) : super(
         id: 'undo',
         label: strings.undoTimelineTitle,
         icon: ZI.undo,
         scrolls: true,
         preview: UndoTimelinePreview(model: model),
         panel: UndoTimelinePanel(model: model, changes: changes, actions: actions),
       );
}

/// The Undo Timeline's hover preview (DS ui_kits/desktop/kit.css:68-72, `.zk-ops`/`.zk-op`; chrome.jsx:133): the 3
/// newest operations, "description · when" on one line — the description mono 11.5 in `--text-muted`, ellipsized, the
/// relative time `--fs-sm` in `--text-dim` — or "Working copy is stale".
class UndoTimelinePreview extends StatelessWidget {
  /// The preview of [model].
  const UndoTimelinePreview({required this.model, super.key});

  /// The timeline's state.
  final UndoTimelineModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final ZsColors colors = ZsColors.of(context);
      if (_note(strings, model) case final String note) {
        return _Note(note);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final Operation operation in model.operations.take(3))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        operation.rootOp ? 'root()' : _firstLine(operation.description), // l10n-ignore: jj's text
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: ZsType.id.copyWith(color: colors.textMuted),
                      ),
                    ),
                    if (!operation.rootOp)
                      Text(
                        lastOpenedLabel(strings, _time(operation), model.now),
                        style: ZsType.meta.copyWith(color: colors.textDim),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// The Undo Timeline's pinned panel (Story 11.9): the operation log as a lazy list (the panel's scroll area), newest
/// first, a page more read as the end comes near. Rows: a dot (the current operation `--accent-line`, decision 16.43;
/// the others `--text-faint`), the description's first line, the `args` tag in mono when the operation has one
/// (Claude's proposal, prototype defect 76), the relative time and the workspace; snapshots at .55. The newest row
/// carries Undo and Redo; the others show Restore to here on hover or keyboard focus, and every row Show changes
/// (Story 10.29), which swaps the list for the operation's [OperationChangesView] until Esc or Back. A disabled
/// button names its reason, its tooltip the full jj command (decisions 16.39, 16.44).
// WHY: Flutter needs a State for the list's FocusNode.
// ignore: inject_lints/avoid_stateful_widget
class UndoTimelinePanel extends StatefulWidget {
  /// The panel of [model], acting through [actions]; Show changes opens what [changes] builds.
  const UndoTimelinePanel({required this.model, required this.changes, this.actions, super.key});

  /// The list's padding: `.zk-ops` 0 6, the panel body's 10 at the bottom (DS kit.css:68, 87).
  static const _padding = EdgeInsets.fromLTRB(6, 0, 6, 10);

  /// From this many rows before the end, the next page is read.
  static const _ahead = 10;

  /// The timeline's state.
  final UndoTimelineModel model;

  /// Builds the view Show changes opens.
  final OperationChangesOf changes;

  /// The runner, or null.
  final UndoTimelineActions? actions;

  @override
  State<UndoTimelinePanel> createState() => _UndoTimelinePanelState();
}

class _UndoTimelinePanelState extends State<UndoTimelinePanel> {
  late final _panel = _UndoTimelinePanelController(changes: widget.changes, actions: widget.actions);

  @override
  void didUpdateWidget(UndoTimelinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _panel
      ..changes = widget.changes
      ..actions = widget.actions;
    // Another repository: the open view read the old one.
    if (!identical(oldWidget.model, widget.model)) {
      _panel.close();
    }
  }

  @override
  void dispose() {
    _panel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _panel,
    builder: (context, _) {
      if (_panel.open case (:final Operation operation, :final OperationChangesModel model)) {
        return OperationChangesView(model: model, operation: operation, onBack: _panel.back);
      }
      final UndoTimelineModel model = widget.model;
      return Focus(
        focusNode: _panel.list,
        child: ListenableBuilder(
          listenable: Listenable.merge(<Listenable?>[model, widget.actions]),
          builder: (context, _) {
            final AppLocalizations strings = context.l10n;
            if (_note(strings, model) case final String note) {
              return ListView(primary: true, padding: UndoTimelinePanel._padding, children: <Widget>[_Note(note)]);
            }
            final List<Operation> operations = model.operations;
            final String? failed = model.error == null ? null : _failed(strings, model);
            return ListView.builder(
              primary: true,
              padding: UndoTimelinePanel._padding,
              itemCount: operations.length + (failed == null ? 0 : 1),
              itemBuilder: (context, index) {
                if (index >= operations.length) {
                  return _Note(failed!);
                }
                if (index >= operations.length - UndoTimelinePanel._ahead) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => model.loadMore());
                }
                return _OperationRow(
                  key: ValueKey<String>(operations[index].id),
                  operation: operations[index],
                  index: index,
                  model: model,
                  panel: _panel,
                );
              },
            );
          },
        ),
      );
    },
  );
}

/// What the panel owns beside its model: the list's focus, the open operation view, the hovered row and the runner
/// the rows act through.
class _UndoTimelinePanelController extends ChangeNotifier {
  _UndoTimelinePanelController({required this.changes, required this.actions});

  /// The list's focus, where focus returns from the operation view.
  final list = FocusNode(debugLabel: 'undo timeline list', skipTraversal: true);

  /// The hovered row's element, or null. The element stands for the row, so a row built anew starts unhovered, as
  /// a row's own State would.
  final hovered = ValueNotifier<BuildContext?>(null);

  /// Builds the view Show changes opens; the panel swaps it when it gets another one.
  OperationChangesOf changes;

  /// The runner, or null; the panel swaps it when it gets another one.
  UndoTimelineActions? actions;

  /// The operation view shown instead of the list, or null.
  ({Operation operation, OperationChangesModel model})? open;

  // Stands in for the State's `mounted`: the post-frame focus may run after the panel is gone.
  var _disposed = false;

  /// Shows [operation]'s changes instead of the list.
  void show(Operation operation) {
    open?.model.dispose();
    // The rows leave without a pointer exit.
    hovered.value = null;
    open = (operation: operation, model: changes(operation: operation.id));
    notifyListeners();
  }

  /// Returns from the operation view to the list, and focus to the list after the frame.
  void back() {
    open?.model.dispose();
    open = null;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        list.requestFocus();
      }
    });
  }

  /// Closes the operation view without a notify: the panel rebuilds after its widget changed anyway.
  void close() {
    open?.model.dispose();
    open = null;
  }

  /// The pointer left [row].
  void exit(BuildContext row) {
    if (identical(hovered.value, row)) {
      hovered.value = null;
    }
  }

  /// Restore to here: `jj op restore` of [operation].
  void restore(Operation operation) => unawaited(actions!.restoreOperation(shortOperationId(operation.id)));

  @override
  void dispose() {
    open?.model.dispose();
    list.dispose();
    hovered.dispose();
    _disposed = true;
    super.dispose();
  }
}

/// What shows instead of the rows: "Working copy is stale" (no Retry, decision 16.28), or a failed read with no rows.
String? _note(AppLocalizations strings, UndoTimelineModel model) {
  if (model.stale) {
    return strings.staleTitle;
  }
  if (model.error != null && model.operations.isEmpty) {
    return _failed(strings, model);
  }
  return null;
}

String _failed(AppLocalizations strings, UndoTimelineModel model) =>
    strings.undoTimelineLoadFailed(model.error!.context ?? model.error!.code);

String _firstLine(String text) {
  final int end = text.indexOf('\n');
  return end < 0 ? text : text.substring(0, end);
}

DateTime _time(Operation operation) => DateTime.fromMillisecondsSinceEpoch(operation.timestampMillis);

/// A line of `--fs-sm` text in `--text-dim` (DS kit.css:68, `.zk-co-more`'s look).
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Text(text, style: ZsType.meta.copyWith(color: ZsColors.of(context).textDim)),
  );
}

/// One operation's row; the hover and the keyboard focus show its hidden actions.
class _OperationRow extends StatelessWidget {
  const _OperationRow({
    required this.operation,
    required this.index,
    required this.model,
    required this.panel,
    super.key,
  });

  final Operation operation;
  final int index;
  final UndoTimelineModel model;
  final _UndoTimelinePanelController panel;

  bool get _newest => index == 0;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => panel.hovered.value = context,
    onExit: (_) => panel.exit(context),
    child: Focus(
      // The keyboard path to a row's hidden actions: Tab lands on the row, which shows them.
      canRequestFocus: !_newest,
      skipTraversal: _newest,
      includeSemantics: false,
      child: ValueListenableBuilder<BuildContext?>(
        valueListenable: panel.hovered,
        builder: (_, hovered, _) => _OperationRowBody(row: this, hovered: identical(hovered, context)),
      ),
    ),
  );
}

/// A row's fill, texts and actions, under the row's focus.
class _OperationRowBody extends StatelessWidget {
  const _OperationRowBody({required this.row, required this.hovered});

  final _OperationRow row;
  final bool hovered;

  /// Whether Restore to here can run now.
  bool get _restorable => !row._newest && !row.operation.rootOp && (row.panel.actions?.actionsEnabled ?? false);

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final bool inactive = ZsAppearance.of(context).inactive;
    final Operation operation = row.operation;
    final bool newest = row._newest;
    final bool root = operation.rootOp;
    // jj op log shows the root as `root()` with no time (`format_root_operation`).
    final String description = root ? 'root()' : _firstLine(operation.description); // l10n-ignore: jj's text
    final String? args = operationArgs(operation);
    final String? when = root ? null : lastOpenedLabel(strings, _time(operation), row.model.now);
    final String? workspace = operation.workspaceName;
    final String label = when == null
        ? description
        : workspace == null
        ? strings.undoTimelineRow(description, when)
        : strings.undoTimelineRowWorkspace(description, when, workspace);
    // The row's Focus counts a focused button inside it too.
    final bool shown = newest || hovered || Focus.of(context).hasFocus;
    return DecoratedBox(
      decoration: BoxDecoration(
        // The current row's fill is the prototype's `.side-row.active` (design/float.css:175).
        color: newest ? colors.accentSoft : (hovered && !inactive ? colors.flHover : null),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              container: true,
              identifier: 'undo-timeline-row-${row.index}',
              label: label,
              // VoiceOver's path to Restore to here, which shows only on hover or keyboard focus.
              customSemanticsActions: _restorable
                  ? <CustomSemanticsAction, VoidCallback>{
                      CustomSemanticsAction(label: strings.undoTimelineRestore): () => row.panel.restore(operation),
                    }
                  : null,
              child: ExcludeSemantics(
                // The dot and the texts only: a snapshot row's enabled buttons must not look disabled.
                child: Opacity(
                  opacity: operation.isSnapshot ? .55 : 1,
                  child: _OperationTexts(
                    newest: newest,
                    description: description,
                    args: args,
                    when: when,
                    workspace: workspace,
                  ),
                ),
              ),
            ),
            if (shown) _OperationButtons(row: row),
          ],
        ),
      ),
    );
  }
}

/// A row's dot, description, `args` tag and "when · workspace" line.
class _OperationTexts extends StatelessWidget {
  const _OperationTexts({
    required this.newest,
    required this.description,
    required this.args,
    required this.when,
    required this.workspace,
  });

  final bool newest;
  final String description;
  final String? args;
  final String? when;
  final String? workspace;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? args = this.args;
    final String? when = this.when;
    final String? workspace = this.workspace;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: SizedBox.square(
            dimension: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: newest ? colors.accentLine : colors.textFaint,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                description,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: ZsType.secondary.copyWith(color: colors.text),
              ),
              if (args != null)
                Text(
                  args,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: ZsType.id.copyWith(color: colors.textMuted),
                ),
              if (when != null)
                Text(
                  workspace == null ? when : '$when · $workspace',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: ZsType.meta.copyWith(color: colors.textDim),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A row's actions: Undo, Redo and Show changes on the newest row, Restore to here and Show changes on the others.
class _OperationButtons extends StatelessWidget {
  const _OperationButtons({required this.row});

  final _OperationRow row;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final UndoTimelineActions? actions = row.panel.actions;
    final UndoTimelineModel model = row.model;
    final Operation operation = row.operation;
    final String short = shortOperationId(operation.id);
    final int n = row.index;
    final Widget show = _Action(
      label: strings.undoTimelineShowChanges,
      command: jjOpShowCommand(short),
      identifier: 'undo-timeline-show-$n',
      reason: null,
      onPressed: () => row.panel.show(operation),
    );
    final String? runner = actions == null
        ? strings.undoTimelineNoRunner
        : actions.actionsEnabled
        ? null
        : strings.undoTimelineBusy;
    final List<Widget> buttons;
    if (row._newest) {
      final Operation undoTarget = model.undoTarget(operation);
      final undone = GraphLoggedOperation.of(undoTarget);
      // Zanshin's own undo, else any undo-operation `jj redo` would take back (a CLI undo too).
      final Operation? redoTarget = actions?.redoable == null ? model.redoTarget(operation) : null;
      final String? undo =
          runner ??
          (undoTarget.rootOp
              ? 'Cannot undo root operation' // l10n-ignore: jj's own words (`jj undo`)
              : model.headOnRoot
              ? strings.undoTimelineRootParent
              : null);
      final String? redo =
          runner ?? (actions!.redoable == null && redoTarget == null ? strings.undoTimelineNothingToRedo : null);
      buttons = <Widget>[
        _Action(
          label: strings.undoTimelineUndo,
          command: GraphUndo(undone).command,
          identifier: 'undo-timeline-undo',
          reason: undo,
          onPressed: () => unawaited(actions!.undoOperation(operation.id, undone)),
        ),
        _Action(
          label: strings.undoTimelineRedo,
          command: GraphRedo(undone).command,
          identifier: 'undo-timeline-redo',
          reason: redo,
          onPressed: () => unawaited(
            redoTarget == null
                ? actions!.redoLast()
                : actions!.redoOperation(operation.id, GraphLoggedOperation.of(redoTarget)),
          ),
        ),
        show,
      ];
    } else {
      buttons = <Widget>[
        if (!operation.rootOp)
          _Action(
            label: strings.undoTimelineRestore,
            command: GraphOpRestore(short).command,
            identifier: 'undo-timeline-restore-$n',
            reason: runner,
            onPressed: () => row.panel.restore(operation),
          ),
        show,
      ];
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 15),
      child: Wrap(spacing: 6, runSpacing: 4, children: buttons),
    );
  }
}

/// A Zs button; disabled with [reason], its tooltip then the reason over the jj [command] (decisions 16.39, 16.44).
class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.command,
    required this.identifier,
    required this.reason,
    required this.onPressed,
  });

  final String label;
  final String command;
  final String identifier;
  final String? reason;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String? reason = this.reason;
    return ZsTooltip(
      message: reason ?? command,
      cmd: reason == null ? null : command,
      child: ZsButton(
        label: label,
        onPressed: reason == null ? onPressed : null,
        disabledReason: reason,
        identifier: identifier,
      ),
    );
  }
}
