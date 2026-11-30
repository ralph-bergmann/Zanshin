// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show Operation, ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_actions.dart';
import '../graph/graph_view_model.dart' show UndoTimelineActions;
import '../projects/relative_time.dart';
import '../shell/shell_controller.dart';
import 'operation_changes_model.dart';
import 'undo_timeline_model.dart';

/// The rail's "Undo Timeline" item (Story 11.9): the model's hover preview and pinned panel. No count (design question
/// (b)).
class UndoTimelineRailItem extends ShellRailItem {
  /// The item of [model]; [actions] is the runner (the project window passes the graph's view model, Story 10.12;
  /// null shows every action disabled with its command). Show changes opens what [changes] and [changesView] build.
  UndoTimelineRailItem(
    AppLocalizations strings,
    UndoTimelineModel model, {
    required OperationChangesOf changes,
    required OperationChangesViewOf changesView,
    UndoTimelineActions? actions,
  }) : super(
         id: 'undo',
         label: strings.undoTimelineTitle,
         icon: ZI.undo,
         scrolls: true,
         preview: _UndoTimelinePreview(model: model),
         panel: UndoTimelinePanel(model: model, changes: changes, changesView: changesView, actions: actions),
       );
}

/// The Undo Timeline's hover preview (DS ui_kits/desktop/kit.css:68-72, `.zk-ops`/`.zk-op`; chrome.jsx:133): the 3
/// newest operations, "description · when" on one line — the description mono 11.5 in `--text-muted`, ellipsized, the
/// relative time `--fs-sm` in `--text-dim` — or "Working copy is stale".
class _UndoTimelinePreview extends StatelessWidget {
  /// The preview of [model].
  const _UndoTimelinePreview({required this.model});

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
// ignore: extra_lints/avoid_stateful_widget
class UndoTimelinePanel extends StatefulWidget {
  /// The panel of [model], acting through [actions]; Show changes opens what [changes] and [changesView] build.
  const UndoTimelinePanel({
    required this.model,
    required this.changes,
    required this.changesView,
    this.actions,
    super.key,
  });

  /// The list's padding: `.zk-ops` 0 6, the panel body's 10 at the bottom (DS kit.css:68, 87).
  static const _padding = EdgeInsets.fromLTRB(6, 0, 6, 10);

  /// From this many rows before the end, the next page is read.
  static const _ahead = 10;

  /// The timeline's state.
  final UndoTimelineModel model;

  /// Builds the view Show changes opens.
  final OperationChangesOf changes;

  /// Builds the view over the model [changes] builds.
  final OperationChangesViewOf changesView;

  /// The runner, or null.
  final UndoTimelineActions? actions;

  @override
  State<UndoTimelinePanel> createState() => _UndoTimelinePanelState();
}

class _UndoTimelinePanelState extends State<UndoTimelinePanel> {
  final _panel = _UndoTimelinePanelController();

  @override
  void didUpdateWidget(UndoTimelinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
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
        return widget.changesView(model: model, operation: operation, onBack: _panel.back);
      }
      final UndoTimelineModel model = widget.model;
      return Focus(
        focusNode: _panel.list,
        child: ListenableBuilder(
          listenable: Listenable.merge(<Listenable?>[model, widget.actions]),
          builder: (context, _) =>
              _OperationList(model: model, panel: _panel, changes: widget.changes, actions: widget.actions),
        ),
      );
    },
  );
}

/// The operation rows, newest first, with the next page read as the end comes near; the note instead of them, or the
/// failed read after them.
class _OperationList extends StatelessWidget {
  const _OperationList({required this.model, required this.panel, required this.changes, required this.actions});

  final UndoTimelineModel model;
  final _UndoTimelinePanelController panel;

  /// Builds the view Show changes opens.
  final OperationChangesOf changes;

  /// The runner, or null.
  final UndoTimelineActions? actions;

  @override
  Widget build(BuildContext context) {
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
          panel: panel,
          changes: changes,
          actions: actions,
        );
      },
    );
  }
}

/// What the panel owns beside its model: the list's focus and the open operation view.
class _UndoTimelinePanelController extends ChangeNotifier {
  /// The list's focus, where focus returns from the operation view.
  final list = FocusNode(debugLabel: 'undo timeline list', skipTraversal: true);

  /// The operation view shown instead of the list, or null.
  ({Operation operation, OperationChangesModel model})? open;

  // The post-frame focus may run after this controller is disposed.
  var _disposed = false;

  /// Shows [operation]'s changes, built by [changes], instead of the list.
  void show(Operation operation, OperationChangesOf changes) {
    open?.model.dispose();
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

  /// Restore to here: `jj op restore` of [operation] through [actions].
  void restore(Operation operation, UndoTimelineActions actions) =>
      unawaited(actions.restoreOperation(shortOperationId(operation.id)));

  @override
  void dispose() {
    open?.model.dispose();
    list.dispose();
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

String _failed(AppLocalizations strings, UndoTimelineModel model) {
  final ZanshinFfiException error = model.error!;
  return strings.undoTimelineLoadFailed(error.context ?? error.code);
}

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
    required this.changes,
    required this.actions,
    super.key,
  });

  final Operation operation;
  final int index;
  final UndoTimelineModel model;
  final _UndoTimelinePanelController panel;

  /// Builds the view Show changes opens.
  final OperationChangesOf changes;

  /// The runner, or null.
  final UndoTimelineActions? actions;

  bool get _newest => index == 0;

  @override
  Widget build(BuildContext context) => ZsHoverPressBuilder(
    builder: (context, {required hovered, required pressed}) => Focus(
      // The keyboard path to a row's hidden actions: Tab lands on the row, which shows them.
      canRequestFocus: !_newest,
      skipTraversal: _newest,
      includeSemantics: false,
      child: _OperationRowBody(row: this, hovered: hovered),
    ),
  );
}

/// A row's fill, texts and actions, under the row's focus.
class _OperationRowBody extends StatelessWidget {
  const _OperationRowBody({required this.row, required this.hovered});

  final _OperationRow row;
  final bool hovered;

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
            _OperationSummary(row: row, label: label, description: description, when: when),
            if (shown) _OperationButtons(row: row),
          ],
        ),
      ),
    );
  }
}

/// A row's dot and texts under the row's label, with VoiceOver's Restore to here.
class _OperationSummary extends StatelessWidget {
  const _OperationSummary({required this.row, required this.label, required this.description, required this.when});

  final _OperationRow row;

  /// What VoiceOver reads for the row.
  final String label;

  /// The description's first line, or `root()`.
  final String description;

  /// The relative time; null on the root.
  final String? when;

  /// Whether Restore to here can run now.
  bool get _restorable => !row._newest && !row.operation.rootOp && (row.actions?.actionsEnabled ?? false);

  @override
  Widget build(BuildContext context) {
    final Operation operation = row.operation;
    return Semantics(
      container: true,
      identifier: 'undo-timeline-row-${row.index}',
      label: label,
      // VoiceOver's path to Restore to here, which shows only on hover or keyboard focus.
      customSemanticsActions: _restorable
          ? <CustomSemanticsAction, VoidCallback>{
              CustomSemanticsAction(label: context.l10n.undoTimelineRestore): () =>
                  row.panel.restore(operation, row.actions!),
            }
          : null,
      child: ExcludeSemantics(
        // The dot and the texts only: a snapshot row's enabled buttons must not look disabled.
        child: Opacity(
          opacity: operation.isSnapshot ? .55 : 1,
          child: _OperationTexts(
            newest: row._newest,
            description: description,
            args: operationArgs(operation),
            when: when,
            workspace: operation.workspaceName,
          ),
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
        _OperationDot(newest: newest),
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

/// A row's dot: the current operation's accent line, the others faint.
class _OperationDot extends StatelessWidget {
  const _OperationDot({required this.newest});

  final bool newest;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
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
    final UndoTimelineActions? actions = row.actions;
    final Operation operation = row.operation;
    final String short = shortOperationId(operation.id);
    final int n = row.index;
    final _UndoTimelinePanelController panel = row.panel;
    final Widget show = _Action(
      label: strings.undoTimelineShowChanges,
      sentence: strings.tipShowOperation,
      command: jjOpShowCommand(short),
      identifier: 'undo-timeline-show-$n',
      reason: null,
      onPressed: () => panel.show(operation, row.changes),
    );
    final String? runner = actions == null
        ? strings.undoTimelineNoRunner
        : actions.actionsEnabled
        ? null
        : strings.undoTimelineBusy;
    final List<Widget> buttons;
    if (row._newest) {
      buttons = <Widget>[..._undoRedo(strings, row, runner: runner), show];
    } else {
      buttons = <Widget>[
        if (!operation.rootOp)
          _Action(
            label: strings.undoTimelineRestore,
            sentence: strings.tipRestoreOperation,
            command: GraphOpRestore(short).command,
            identifier: 'undo-timeline-restore-$n',
            reason: runner,
            onPressed: () => panel.restore(operation, actions!),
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

/// The newest row's Undo and Redo, disabled with [runner] (no runner, or busy) or with why there is nothing to undo or
/// redo.
List<Widget> _undoRedo(AppLocalizations strings, _OperationRow row, {required String? runner}) {
  final UndoTimelineActions? actions = row.actions;
  final UndoTimelineModel model = row.model;
  final Operation operation = row.operation;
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
  return <Widget>[
    _Action(
      label: strings.undoTimelineUndo,
      sentence: strings.tipUndo,
      command: GraphUndo(undone).command,
      identifier: 'undo-timeline-undo',
      reason: undo,
      onPressed: () => unawaited(actions!.undoOperation(operation.id, undone)),
    ),
    _Action(
      label: strings.undoTimelineRedo,
      sentence: strings.tipRedo,
      command: GraphRedo(undone).command,
      identifier: 'undo-timeline-redo',
      reason: redo,
      onPressed: () => unawaited(
        redoTarget == null
            ? actions!.redoLast()
            : actions!.redoOperation(operation.id, GraphLoggedOperation.of(redoTarget)),
      ),
    ),
  ];
}

/// A Zs button whose tooltip is [sentence] over the jj [command]; disabled with [reason], the reason replaces the
/// sentence (decisions 16.39, 16.44).
class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.sentence,
    required this.command,
    required this.identifier,
    required this.reason,
    required this.onPressed,
  });

  final String label;
  final String sentence;
  final String command;
  final String identifier;
  final String? reason;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String? reason = this.reason;
    return ZsTooltip(
      message: reason ?? sentence,
      cmd: command,
      child: ZsButton(
        label: label,
        onPressed: reason == null ? onPressed : null,
        disabledReason: reason,
        identifier: identifier,
      ),
    );
  }
}
