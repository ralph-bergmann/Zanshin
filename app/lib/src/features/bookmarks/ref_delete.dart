// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_ports.dart';
import '../graph/graph_view_model.dart';
import '../sync/remote_sync.dart';
import 'bookmark_list_model.dart';

/// jj's mirror of the colocated Git refs (`default_ignored_remote_name`, `../jj` v0.47.0 cli/src/cli_util.rs): never a
/// remote a deletion is pushed to.
const _gitRemote = 'git'; // l10n-ignore: jj's remote name

/// One Delete… of a bookmark or tag (Story 10.44): its [kind], [name] and the [remotes] that track it.
@immutable
class RefDeleteRequest {
  /// Delete… of [name], tracked on [remotes].
  const RefDeleteRequest({required this.kind, required this.name, this.remotes = const <String>[]});

  /// Delete… of [name] with the tracked remotes [rows] (a `--all-remotes` list) name; `git` is not a remote, and a
  /// tracked remote without a target (jj's "not created yet") does not hold it.
  factory RefDeleteRequest.of(RefKind kind, String name, Iterable<Bookmark> rows) => RefDeleteRequest(
    kind: kind,
    name: name,
    remotes: <String>[
      for (final Bookmark row in rows)
        if (row.kind case RemoteBookmark(:final String remoteName, tracked: true)
            when row.name == name && remoteName != _gitRemote && row.target != null)
          remoteName,
    ],
  );

  /// A bookmark or a tag.
  final RefKind kind;

  /// Its name.
  final String name;

  /// The remotes that track it; only a tracked remote makes the delete differ from a forget, and only a tracked one
  /// gets the deletion pushed (`find_bookmarks_to_push`, `../jj` v0.47.0 cli/src/commands/git/push.rs:1424-1456).
  final List<String> remotes;

  /// Whether the delete sheet asks where it goes.
  bool get asks => remotes.isNotEmpty;
}

/// Where a deleted ref goes (Story 10.44).
enum RefDeleteChoice {
  /// Only here — the remotes keep it.
  onlyHere,

  /// Here, and on the remotes when the deletion is pushed: the default.
  onPush,

  /// Here and on the remotes now.
  now,
}

/// The verbs one choice runs, in order: jj actions, then at most one push.
typedef RefDeleteSteps = ({List<GraphAction> actions, PushRequest? push});

/// What [choice] runs for [request]: "only here" forgets a bookmark, and untracks a tag on each remote before it
/// deletes it (jj 0.47 has no `tag forget`); "on push" deletes it; "now" deletes it and pushes the deletion to every
/// remote that tracks it.
RefDeleteSteps refDeleteSteps(RefDeleteRequest request, RefDeleteChoice choice) {
  final String name = request.name;
  final tag = request.kind == RefKind.tag;
  final GraphAction delete = tag ? GraphTagDelete(<String>[name]) : GraphBookmarkDelete(<String>[name]);
  return switch (choice) {
    RefDeleteChoice.onlyHere => (
      actions: tag
          ? <GraphAction>[for (final String remote in request.remotes) GraphTagUntrack(name, remote), delete]
          : <GraphAction>[GraphBookmarkForget(name)],
      push: null,
    ),
    RefDeleteChoice.onPush => (actions: <GraphAction>[delete], push: null),
    RefDeleteChoice.now => (
      actions: <GraphAction>[delete],
      push: PushRequest(
        remotes: request.remotes,
        mode: PushMode.custom,
        bookmarks: tag ? const <String>[] : <String>[name],
        tags: tag ? <String>[name] : const <String>[],
      ),
    ),
  };
}

/// [steps]' commands, one per verb, as the sheet shows them.
List<String> refDeleteCommands(RefDeleteSteps steps) => <String>[
  for (final GraphAction action in steps.actions) action.command,
  ?steps.push?.command,
];

/// Runs [steps] in order: each action through [run], the push through [push]; a step that does not end
/// [GraphActionDone] stops the rest. True when every step ran.
Future<bool> runRefDeleteSteps(
  RefDeleteSteps steps, {
  required Future<GraphActionResult> Function(GraphAction action) run,
  Future<bool> Function(PushRequest request)? push,
}) async {
  for (final GraphAction action in steps.actions) {
    if (await run(action) is! GraphActionDone) {
      return false;
    }
  }
  final PushRequest? request = steps.push;
  if (request == null) {
    return true;
  }
  return push != null && await push(request);
}

/// The one delete flow of a project's bookmarks and tags (Story 10.44): the views' Delete… and the card popover's go
/// through [delete]. Without a tracked remote the delete runs at once through [graph] (its toast offers Undo);
/// otherwise [pending] holds the request while [RefDeleteHost]'s sheet asks.
class RefDeleteFlow extends ChangeNotifier {
  /// The flow over [graph]'s runner; the "now" choice pushes through [push].
  RefDeleteFlow({required this.graph, this.push});

  /// The graph's view model: the runner of every verb.
  final GraphViewModel graph;

  /// `SyncModel.pushNow`: true when it pushed.
  final Future<bool> Function(PushRequest request)? push;

  RefDeleteRequest? _pending;

  /// The request the sheet asks about.
  RefDeleteRequest? get pending => _pending;

  /// Delete… of [request]'s ref.
  void delete(RefDeleteRequest request) {
    if (request.asks) {
      _pending = request;
      notifyListeners();
    } else {
      unawaited(run(request, RefDeleteChoice.onPush));
    }
  }

  /// Runs [choice]'s steps for [request].
  Future<bool> run(RefDeleteRequest request, RefDeleteChoice choice) =>
      runRefDeleteSteps(refDeleteSteps(request, choice), run: graph.run, push: push);

  /// The sheet's confirm: [choice] runs for the pending request.
  void confirm(RefDeleteChoice choice) {
    final RefDeleteRequest? request = _pending;
    if (request != null) {
      _pending = null;
      notifyListeners();
      unawaited(run(request, choice));
    }
  }

  /// The sheet's Cancel and Esc.
  void cancel() {
    if (_pending != null) {
      _pending = null;
      notifyListeners();
    }
  }
}

/// Shows [flow]'s delete sheet in the root overlay while it asks, and lets it leave with its exit.
// WHY: the host is not keyed per project and follows the next project's flow; the shown sheet's overlay and its choice
// must stay with the host so the sheet finishes its exit across a project switch, which a per-project owner would cut
// off.
// ignore: inject_lints/avoid_stateful_widget
class RefDeleteHost extends StatefulWidget {
  /// The host of [flow]'s sheet around [child].
  const RefDeleteHost({required this.flow, required this.child, super.key});

  /// The project's delete flow.
  final RefDeleteFlow flow;

  /// The subtree.
  final Widget child;

  @override
  State<RefDeleteHost> createState() => _RefDeleteHostState();
}

class _RefDeleteHostState extends State<RefDeleteHost> {
  late final _host = _RefDeleteHostController(widget.flow);

  @override
  void initState() {
    super.initState();
    _host.attach();
  }

  @override
  void didUpdateWidget(RefDeleteHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _host.follow(widget.flow);
  }

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _host,
    builder: (context, child) => OverlayPortal(
      controller: _host.portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context) {
        final RefDeleteRequest? shown = _host.shown;
        final ValueNotifier<RefDeleteChoice>? choice = _host.choice;
        if (shown == null || choice == null) {
          return const SizedBox.shrink();
        }
        return Positioned.fill(
          child: RefDeleteSheet(
            key: ObjectKey(shown),
            request: shown,
            choice: choice,
            closing: _host.closing,
            onClosed: _host.closed,
            onCancel: widget.flow.cancel,
            onConfirm: widget.flow.confirm,
          ),
        );
      },
      child: child,
    ),
    child: widget.child,
  );
}

/// Follows the flow's pending request: shows its sheet in the root overlay, lets it leave with its exit, and hides
/// the overlay once the exit ends. Notifies when the shown sheet or its exit changes, so the host rebuilds.
class _RefDeleteHostController extends ChangeNotifier {
  _RefDeleteHostController(this._flow);

  /// The overlay that shows the sheet.
  final portal = OverlayPortalController();

  /// The request the sheet shows, or null.
  RefDeleteRequest? shown;

  /// The shown sheet's chosen option: a new one, at the default, with every new sheet.
  ValueNotifier<RefDeleteChoice>? choice;

  /// Whether the shown sheet leaves.
  var closing = false;

  RefDeleteFlow _flow;

  // A post-frame callback may still run after the controller was disposed.
  var _disposed = false;

  /// Starts following the flow, and catches up after the first frame.
  void attach() {
    _flow.addListener(changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => changed());
  }

  /// Follows [next] instead, when the host gets another flow.
  void follow(RefDeleteFlow next) {
    if (!identical(_flow, next)) {
      _flow.removeListener(changed);
      _flow = next;
      next.addListener(changed);
      // An old project's sheet must not stay open: its Cancel would go to a flow nobody hears.
      WidgetsBinding.instance.addPostFrameCallback((_) => changed());
    }
  }

  /// Shows the flow's pending request, or lets the shown sheet leave once nothing is pending.
  void changed() {
    if (_disposed) {
      return;
    }
    final RefDeleteRequest? pending = _flow.pending;
    if (pending != null) {
      // Another request gets a new sheet (it is keyed by the request), so it starts at the default choice.
      if (!identical(pending, shown)) {
        final ValueNotifier<RefDeleteChoice>? previous = choice;
        choice = ValueNotifier<RefDeleteChoice>(RefDeleteChoice.onPush);
        // The previous sheet leaves the tree in the next frame's build.
        if (previous != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
        }
      }
      shown = pending;
      closing = false;
      notifyListeners();
      portal.show();
    } else if (shown != null) {
      closing = true;
      notifyListeners();
    }
  }

  /// The sheet's exit ended: the overlay hides.
  void closed() {
    portal.hide();
    shown = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _flow.removeListener(changed);
    choice?.dispose();
    _disposed = true;
    super.dispose();
  }
}

/// The delete sheet (Story 10.44): a destructive [ZsConfirmDialog] "Delete `name`?" whose body names the remotes and
/// offers the three [RefDeleteChoice]s as a radio group, the default the middle one; each choice shows its label, its
/// commands (mono, one per line) and its note, "now" in the danger tone. Delete (⌘↩) runs the chosen one.
class RefDeleteSheet extends StatelessWidget {
  /// The sheet of [request], with the chosen option in [choice].
  const RefDeleteSheet({
    required this.request,
    required this.choice,
    required this.onConfirm,
    required this.onCancel,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// What it asks about.
  final RefDeleteRequest request;

  /// The chosen option; its owner gives every request a new one, at the middle option.
  final ValueNotifier<RefDeleteChoice> choice;

  /// Runs with the chosen choice.
  final ValueChanged<RefDeleteChoice> onConfirm;

  /// Runs on Cancel and Esc.
  final VoidCallback onCancel;

  /// Whether the sheet leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: choice,
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final String remotes = request.remotes.join(', '); // l10n-ignore: separator
      final tag = request.kind == RefKind.tag;
      return ZsConfirmDialog(
        title: strings.refDeleteTitle(request.name),
        confirmLabel: strings.refDeleteConfirm,
        identifier: 'ref-delete-sheet',
        closing: closing,
        onClosed: onClosed,
        onCancel: onCancel,
        // Delete (⌘↩) does nothing while the sheet leaves.
        onConfirm: () => closing ? null : onConfirm(choice.value),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: <Widget>[
            Text(tag ? strings.refDeleteBodyTag(remotes) : strings.refDeleteBodyBookmark(remotes)),
            Semantics(
              container: true,
              label: strings.refDeleteChoices,
              explicitChildNodes: true,
              child: RadioGroup<RefDeleteChoice>(
                groupValue: choice.value,
                // Null keeps the choice.
                onChanged: (next) => choice.value = next ?? choice.value,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: <Widget>[
                    for (final RefDeleteChoice option in RefDeleteChoice.values)
                      _ChoiceRow(
                        choice: option,
                        on: option == choice.value,
                        chosen: choice,
                        label: switch (option) {
                          RefDeleteChoice.onlyHere => strings.refDeleteOnlyHere(remotes),
                          RefDeleteChoice.onPush => strings.refDeleteOnPush(remotes),
                          RefDeleteChoice.now => strings.refDeleteNow(remotes),
                        },
                        note: switch (option) {
                          RefDeleteChoice.onlyHere =>
                            tag ? strings.refDeleteOnlyHereNoteTag(remotes) : strings.refDeleteOnlyHereNote(remotes),
                          RefDeleteChoice.onPush => strings.refDeleteOnPushNote,
                          RefDeleteChoice.now =>
                            tag ? strings.refDeleteNowNoteTag(remotes) : strings.refDeleteNowNoteBookmark(remotes),
                        },
                        commands: refDeleteCommands(refDeleteSteps(request, option)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// One choice (Refs Study `.rs-choice`): padding 10 12, radius `--radius-card`, `--fl-on` when chosen, `--fl-hover` on
/// hover; the radio, then the label (500 `--fs-control`, with the default mark), the commands (mono `--fs-sm`/1.5,
/// `--text-muted`) and the note (`--fs-id`/1.4, `--text-dim`); "now" in `--rem`. A tap chooses it in [chosen].
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.choice,
    required this.on,
    required this.chosen,
    required this.label,
    required this.note,
    required this.commands,
  });

  final RefDeleteChoice choice;
  final bool on;
  final ValueNotifier<RefDeleteChoice> chosen;
  final String label;
  final String note;
  final List<String> commands;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final danger = choice == RefDeleteChoice.now;
    final bool inactive = ZsAppearance.of(context).inactive;
    final String byDefault = context.l10n.refDeleteDefault;
    return Semantics(
      container: true,
      identifier: 'ref-delete-choice-${choice.name}',
      label: <String>[
        if (choice == RefDeleteChoice.onPush) '$label, $byDefault' else label,
        ...commands,
        note,
      ].join('. '), // l10n-ignore: separator
      child: ZsHoverPressBuilder(
        builder: (context, {required hovered, required pressed}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => chosen.value = choice,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: on
                  ? colors.flOn
                  : hovered && !inactive
                  ? colors.flHover
                  : null,
              borderRadius: BorderRadius.circular(metrics.radiusCard),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: ZsRadio<RefDeleteChoice>(value: choice, rowHovered: hovered),
                  ),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: <Widget>[
                          Text.rich(
                            TextSpan(
                              children: <InlineSpan>[
                                TextSpan(text: label),
                                if (choice == RefDeleteChoice.onPush)
                                  TextSpan(
                                    text: '  $byDefault',
                                    style: ZsType.meta.copyWith(fontSize: ZsType.fsXs, color: colors.textFaint),
                                  ),
                              ],
                            ),
                            style: ZsType.control.copyWith(height: 1.35, color: danger ? colors.rem : colors.text),
                          ),
                          Text(
                            commands.join('\n'),
                            style: ZsType.code.copyWith(height: ZsType.lhUi, color: colors.textMuted),
                          ),
                          Text(
                            note,
                            style: ZsType.meta.copyWith(
                              fontSize: ZsType.fsId,
                              height: 1.4,
                              color: danger ? colors.rem : colors.textDim,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
