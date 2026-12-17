// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_message_text.dart';
import '../../l10n/strings.dart';
import '../graph/graph_actions.dart'
    show GraphBookmarkRename, exactNamePattern, jjCommand, remoteBookmarkSymbol, shellQuote;
import '../graph/graph_card_menu.dart' show GraphNameRequest;
import '../graph/graph_name_sheet.dart';
import '../shell/shell_toasts.dart' show toastListText;
import 'push_early_rows.dart';
import 'push_outcome.dart';
import 'push_sheet_model.dart';
import 'remote_sync.dart';

/// The Push window's content (DS components/push/PushDialog.{jsx,prompt.md}; push.css; Feedback Study 4c), over
/// [model]: the window header with the title and the remote chips, the rows with their per-remote lines, the bulk
/// choices, the change row, the notes, and the footer's exact commands with Cancel and the gold Push (Done after a
/// partial push, with Push again beside it when there were several). The line of a second remote
/// ([PushSheetModel.isSecond]), and that of a new remote in a row that another remote blocks, starts with a small
/// checkbox of its own; in the blocked row it is off and disabled while the row is not sent, and only a mode starts to
/// send it. Focus starts on Push. Push (in done: Done) is the default button: ↩ runs it wherever the focus is, a row
/// checkbox or Cancel included, except from the name field; while Push is off ↩ does nothing. Space acts on the focused
/// control. Esc and Cancel cancel. While the push runs Cancel reads Stop, and it and Esc stop the push; above the buttons
/// a note then says what the stopped push reached, with a Fetch from those remotes. The body fills the window and scrolls
/// above the footer: its content never sizes the window.
///
/// The remotes and the bulk choices take a click as soon as the remotes are read. From the opening and from each change of
/// the remotes until all dry runs have answered, the early rows ([PushSheetModel.earlyRows]) stand in: a preview of the
/// rows with the same lines, as far as jj's lists tell them. The place of the checkbox stays open until the mode's dry
/// run ticks it, and so does the direction of a move that no list tells. The dry runs' rows count and replace them.
// WHY: Flutter needs a State for the sheet's FocusNodes, the name field's text controller and the scroll controller.
// ignore: extra_lints/avoid_stateful_widget
class PushSheet extends StatefulWidget {
  /// The content of [model].
  const PushSheet({required this.model, super.key});

  /// The sheet's state.
  final PushSheetModel model;

  @override
  State<PushSheet> createState() => _PushSheetState();
}

class _PushSheetState extends State<PushSheet> {
  late final _sheet = _PushSheetController(widget.model);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _sheet.push.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(PushSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sheet.model = widget.model;
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.model,
    builder: (context, _) {
      final PushSheetModel model = widget.model;
      _sheet
        ..showGeneratedName()
        ..followPush(enabled: model.canPush);
      final AppLocalizations strings = context.l10n;
      final _RenamePopover rename = _sheet.rename;
      // The keys sit above the sheet's scope, so they work while the scope itself holds focus (a disabled Push gave it
      // up); the popover in the overlay stays outside them and keeps its own ↩ and Esc.
      return OverlayPortal(
        controller: rename.portal,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: (context) => _RenameOverlay(model: model, rename: rename, strings: strings),
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): model.cancel,
          },
          child: ZsDefaultButtonScope(
            onDefault: _sheet.enter,
            child: FocusScope(
              node: _sheet.scope,
              autofocus: true,
              child: _SheetWindow(model: model, sheet: _sheet),
            ),
          ),
        ),
      );
    },
  );
}

/// "Rename mine…"'s name popover over the Push window, while [rename] has a row to rename.
class _RenameOverlay extends StatelessWidget {
  const _RenameOverlay({required this.model, required this.rename, required this.strings});

  final PushSheetModel model;
  final _RenamePopover rename;

  /// The sheet's strings, read where the sheet sits rather than in the root overlay.
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: rename,
    builder: (context, _) {
      final PushRowKey? row = rename.row;
      final Rect? at = rename.at;
      if (row == null || at == null) {
        return const SizedBox.shrink();
      }
      return Positioned.fill(
        child: GraphNameSheet(
          // A popover reopened for another row while it fades starts afresh on that row's name.
          key: ValueKey<PushRowKey>(row),
          request: GraphNameRequest(
            title: strings.nameSheetRenameTitle(row.name),
            label: strings.nameSheetNameLabel,
            confirm: strings.nameSheetRename,
            action: (text, _) => GraphBookmarkRename(row.name, text),
            initialText: _proposedRename(model, row),
            proposed: true,
          ),
          // Beside the row it was asked from.
          anchor: (card: at, chip: null),
          id: null,
          closing: rename.closing,
          onClosed: rename.closed,
          onCancel: rename.close,
          onConfirm: (text) => rename.confirm(model, text),
        ),
      );
    },
  );
}

/// The Push window: the header with the remotes, the scrolling body, and the footer.
class _SheetWindow extends StatelessWidget {
  const _SheetWindow({required this.model, required this.sheet});

  final PushSheetModel model;

  /// The sheet's focus nodes, name field, scroll position and rename popover.
  final _PushSheetController sheet;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'push-sheet',
    container: true,
    explicitChildNodes: true,
    child: ZsWindowScaffold(
      title: context.l10n.pushSheetTitle,
      // The remotes may take three quarters of the header beside the title.
      header: <Widget>[Flexible(flex: 3, child: _Remotes(model: model))],
      body: LayoutBuilder(
        builder: (context, body) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: LayoutBuilder(
                builder: (context, list) => ZsScrollArea(
                  controller: sheet.scroll,
                  child: SingleChildScrollView(
                    controller: sheet.scroll,
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                    child: _Body(
                      model: model,
                      name: sheet.name,
                      nameFocus: sheet.nameFocus,
                      onRename: sheet.rename.open,
                      footer: body.maxHeight - list.maxHeight,
                    ),
                  ),
                ),
              ),
            ),
            _Footer(model: model, push: sheet.push),
          ],
        ),
      ),
    ),
  );
}

/// What the sheet owns beside its model: the focus of Push and of the name field, the name field's text and the
/// scroll position.
class _PushSheetController {
  _PushSheetController(this.model);

  /// Push (or Done), where focus starts.
  final push = FocusNode(debugLabel: 'Push');

  /// The sheet's focus scope.
  final scope = FocusScopeNode(debugLabel: 'Push sheet');

  /// The change row's bookmark name.
  final name = ZsTextEditingController();

  /// The focus of the name field.
  final nameFocus = FocusNode(debugLabel: 'Push bookmark name');

  /// The body's scroll position.
  final scroll = ScrollController();

  /// "Rename mine…"'s name popover.
  final rename = _RenamePopover();

  /// The sheet's state; the widget swaps it when it gets another one.
  PushSheetModel model;

  String? _generated;
  var _pushEnabled = false;
  var _disposed = false;

  /// Push turned [enabled]: once it is built enabled, it takes focus back when a disabled Push left it to the sheet's
  /// scope — never from a control or field that holds it, nor from another window.
  void followPush({required bool enabled}) {
    final bool turnedOn = enabled && !_pushEnabled;
    _pushEnabled = enabled;
    if (turnedOn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && scope.hasPrimaryFocus && _pushEnabled) {
          push.requestFocus();
        }
      });
    }
  }

  /// Puts the model's generated name into the field whenever it changes, until the user names the bookmark.
  void showGeneratedName() {
    final String? generated = model.generatedName;
    if (generated != _generated && !model.named) {
      _generated = generated;
      name.text = generated ?? '';
    }
  }

  /// ↩: Done once pushed, else Push — but not from the name field, where ↩ belongs to the field.
  void enter() {
    if (model.phase == PushSheetPhase.done) {
      model.done();
    } else if (!nameFocus.hasFocus) {
      unawaited(model.push());
    }
  }

  void dispose() {
    _disposed = true;
    push.dispose();
    scope.dispose();
    name.dispose();
    nameFocus.dispose();
    scroll.dispose();
    rename.dispose();
  }
}

/// "Rename mine…"'s name popover (in the Push window's root overlay): the row whose bookmark it renames, the row's
/// global rect it hangs beside, and whether it leaves.
class _RenamePopover extends ChangeNotifier {
  /// The overlay that shows the popover.
  final portal = OverlayPortalController();

  /// The row whose bookmark the popover renames, or null.
  PushRowKey? row;

  /// That row's global rect.
  Rect? at;

  /// Whether the popover leaves.
  var closing = false;

  /// Opens the popover for [row] beside [at].
  void open(PushRowKey row, Rect at) {
    this.row = row;
    this.at = at;
    closing = false;
    notifyListeners();
    portal.show();
  }

  /// Renames the row's bookmark to [text] through [model], and lets the popover leave.
  void confirm(PushSheetModel model, String text) {
    if (row case final PushRowKey row) {
      unawaited(model.rename(row, text));
    }
    close();
  }

  /// Lets the popover leave.
  void close() {
    closing = true;
    notifyListeners();
  }

  /// The popover's exit ended: the overlay hides.
  void closed() {
    portal.hide();
    row = null;
    at = null;
    notifyListeners();
  }
}

/// The window header's "to" and the remote chips; the window scaffold shows the title.
class _Remotes extends StatelessWidget {
  const _Remotes({required this.model});

  final PushSheetModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Text(
            strings.pushSheetTo,
            style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.textDim),
          ),
        ),
        // Many or long remote names scroll sideways inside the header instead of overflowing it.
        Flexible(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: <Widget>[
                for (final String remote in model.remoteNames) _RemoteChip(model: model, remote: remote),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The chip of [remote], on while it is chosen; a remote that is not a default names its `--remote` flag.
class _RemoteChip extends StatelessWidget {
  const _RemoteChip({required this.model, required this.remote});

  final PushSheetModel model;
  final String remote;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final bool isDefault = model.defaultRemotes.contains(remote);
    return ZsTooltip(
      message: isDefault ? strings.tipPushRemoteDefault(remote) : strings.tipPushRemoteExtra(remote),
      cmd: isDefault ? null : '--remote ${shellQuote(exactNamePattern(remote))}', // l10n-ignore: jj flag
      child: ZsChip(
        label: remote,
        mono: true,
        size: ZsChipSize.sm,
        on: model.chosen.contains(remote),
        onChanged: model.choosable ? (_) => model.toggleRemote(remote) : null,
        identifier: 'push-remote-$remote',
      ),
    );
  }
}

/// jj's errors and the note after a push, the rows (or after pushing, the results), the change row, and last what every
/// dry run can change: above the rows it would move them.
class _Body extends StatelessWidget {
  const _Body({
    required this.model,
    required this.name,
    required this.nameFocus,
    required this.onRename,
    required this.footer,
  });

  final PushSheetModel model;
  final ZsTextEditingController name;
  final FocusNode nameFocus;
  final _RenameAt onRename;

  /// The footer's height.
  final double footer;

  @override
  Widget build(BuildContext context) {
    final done = model.phase == PushSheetPhase.done;
    final bool hasTags = <PushRowKey>[
      ...model.rows,
      for (final PushEarlyRow row in model.earlyRows) row.key,
    ].any((key) => key.kind == PushRefKind.tag);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: <Widget>[
            if (model.planError case final ZanshinFfiException error)
              _Note(text: _errorText(error), tone: _NoteTone.error, identifier: 'push-plan-error'),
            if (model.pushError case final ZanshinFfiException error)
              _Note(text: _errorText(error), tone: _NoteTone.error, identifier: 'push-error'),
            if (done) _DoneNote(model: model),
            // Keyed: a control the user is in must keep the focus, whatever comes or goes around it.
            _Rows(
              key: const ValueKey<String>('push-rows'),
              model: model,
              hasTags: hasTags,
              done: done,
              onRename: onRename,
            ),
            if (model.change != null && !done)
              _ChangeRow(
                key: const ValueKey<String>('push-change-row'),
                model: model,
                name: name,
                nameFocus: nameFocus,
              ),
          ],
        ),
        _NotesBelow(model: model, hasTags: hasTags, footer: footer),
      ],
    );
  }
}

/// What a push the user stopped says: the remotes it [reached] may have taken refs jj did not record, or nothing was
/// sent. [later] says that an earlier push of the same click went through.
String pushStoppedText(AppLocalizations strings, List<String> reached, {bool later = false}) {
  if (reached.isEmpty) {
    return later ? strings.pushStoppedLaterNothing : strings.pushStoppedNothing;
  }
  final String remotes = toastListText(strings, reached);
  return later ? strings.pushStoppedLater(remotes, reached.length) : strings.pushStopped(remotes, reached.length);
}

/// jj's text of [error]: its context (else its code), then its hints, one per line.
String _errorText(ZanshinFfiException error) => <String>[error.context ?? error.code, ...error.hints].join('\n');

/// What every dry run can change: the remotes that get nothing or that there is nothing to push, then, while sign-on-push
/// is set, how many commits the push signs, once the dry run says, with what signing does, and the commits it skips.
/// Together with the [footer] they keep the room they once took, so that no row moves when one of them gets shorter or
/// goes, or the footer's command does.
class _NotesBelow extends StatelessWidget {
  const _NotesBelow({required this.model, required this.hasTags, required this.footer});

  final PushSheetModel model;
  final bool hasTags;

  /// The footer's height.
  final double footer;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final done = model.phase == PushSheetPhase.done;
    final String emptyRemotes = model.emptyRemotes.join(', ');
    final PushSignPlan? signPlan = model.signPlan;
    final List<UnsignedCommit> skipped = signPlan?.skipped ?? const <UnsignedCommit>[];
    final notes = <Widget>[
      if (!done && emptyRemotes.isNotEmpty)
        _Note(
          text: model.requests.length > 1
              ? strings.pushSheetEmptyPush(emptyRemotes)
              : strings.pushSheetEmptyRemotes(emptyRemotes),
          identifier: 'push-empty-remotes',
        ),
      if (model.phase == PushSheetPhase.ready && model.empty && model.chosen.isNotEmpty)
        _NothingToPush(model: model, hasTags: hasTags),
      if (model.config.signOnPush) ...<Widget>[
        _Note(
          // Keyed: it must not take over the live region of a note that goes above it.
          key: const ValueKey<String>('push-signing'),
          text: <String>[
            switch (signPlan) {
              null => strings.pushSheetSigning,
              final PushSignPlan plan => strings.pushSheetSigningPlan(plan.toSign.length),
            },
            strings.pushHelpSigning,
          ].join('\n'),
          identifier: 'push-signing',
        ),
        if (skipped.isNotEmpty)
          _Note(
            text: strings.pushSheetSigningSkipped(skipped.length),
            identifier: 'push-signing-skipped',
            details: _SkippedCommits(commits: skipped),
          ),
      ],
    ];
    return _KeptHeight(
      footer: footer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // The gap goes with its note: without one there is no gap below the rows.
          for (final Widget note in notes) Padding(key: note.key, padding: const EdgeInsets.only(top: 14), child: note),
        ],
      ),
    );
  }
}

/// Keeps the greatest height its child and the [footer] below the scroll view had together at the same width. A scroll
/// view at its end moves its content as soon as that gets shorter or the view gets higher, so the rows would jump by
/// what the child or the footer loses.
class _KeptHeight extends SingleChildRenderObjectWidget {
  const _KeptHeight({required this.footer, required Widget super.child});

  final double footer;

  @override
  _RenderKeptHeight createRenderObject(BuildContext context) => _RenderKeptHeight(footer);

  @override
  void updateRenderObject(BuildContext context, _RenderKeptHeight renderObject) => renderObject.footer = footer;
}

class _RenderKeptHeight extends RenderProxyBox {
  _RenderKeptHeight(this._footer);

  double _footer;
  double? _width;
  double _tallest = 0;

  double get footer => _footer;
  set footer(double value) {
    if (value != _footer) {
      _footer = value;
      markNeedsLayout();
    }
  }

  @override
  void performLayout() {
    // Another width breaks the lines elsewhere: the height from before says nothing about it.
    if (constraints.maxWidth != _width) {
      _width = constraints.maxWidth;
      _tallest = 0;
    }
    final Size wanted = (child!..layout(constraints, parentUsesSize: true)).size;
    _tallest = math.max(_tallest, wanted.height + _footer);
    size = constraints.constrain(Size(wanted.width, _tallest - _footer));
  }
}

/// The rows' title with the bulk chips, then the rows to push (until all dry runs for the remotes have answered, the
/// early rows), or after pushing, the results.
class _Rows extends StatelessWidget {
  const _Rows({required this.model, required this.hasTags, required this.done, required this.onRename, super.key});

  final PushSheetModel model;
  final bool hasTags;
  final bool done;
  final _RenameAt onRename;

  @override
  Widget build(BuildContext context) {
    final List<PushRowKey> rows = model.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 7,
      children: <Widget>[
        _SectionHeader(model: model, hasTags: hasTags, done: done),
        if (done)
          _List(
            children: <Widget>[for (final PushRowKey key in model.resultRows) _ResultRow(model: model, row: key)],
          )
        else if (rows.isNotEmpty)
          _List(
            children: <Widget>[
              for (final PushRowKey key in rows) _Row(model: model, row: key, onRename: onRename),
            ],
          )
        else if (model.earlyRows.isNotEmpty)
          // Keyed: each change of the remotes is a list of its own, whose places wait anew.
          _EarlyRows(key: ObjectKey(model.chosen), model: model),
      ],
    );
  }
}

/// The quiet line when nothing would be pushed: of the rows' kinds, and of the change when it could be ticked.
class _NothingToPush extends StatelessWidget {
  const _NothingToPush({required this.model, required this.hasTags});

  final PushSheetModel model;
  final bool hasTags;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsChangeId? change = model.changeTickable ? model.change?.shown : null;
    final String kinds = (hasTags ? PushRefKind.tag : PushRefKind.bookmark).name;
    return _Quiet(
      text: change == null
          ? strings.pushSheetNothingToPush(kinds)
          : strings.pushSheetNothingToPushOrChange(kinds, change.short()),
      changeId: change,
      identifier: 'push-nothing',
    );
  }
}

/// jj's default `revsets.git-push`: the bare chip's tooltip names the revset only when the user configured another.
const _defaultGitPushRevset = 'remote_bookmarks(remote=exact:remote)..@'; // l10n-ignore: jj's default revset

/// The rows' title and the bulk mode chips.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.model, required this.hasTags, required this.done});

  final PushSheetModel model;
  final bool hasTags;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String remotes = model.chosen.join(' / ');
    final String kinds = (hasTags ? PushRefKind.tag : PushRefKind.bookmark).name;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        spacing: 12,
        children: <Widget>[
          Expanded(
            child: Text(
              hasTags ? strings.pushSheetBookmarksAndTags : strings.pushSheetBookmarks,
              style: ZsType.body.copyWith(
                fontSize: ZsType.fsSm,
                fontWeight: FontWeight.w600,
                fontVariations: const <FontVariation>[FontVariation.weight(600)],
                color: colors.textDim,
              ),
            ),
          ),
          if (!done) _BulkChips(model: model, kinds: kinds, remotes: remotes),
        ],
      ),
    );
  }
}

/// The bulk mode chips: bare, tracked, all and deleted.
class _BulkChips extends StatelessWidget {
  const _BulkChips({required this.model, required this.kinds, required this.remotes});

  final PushSheetModel model;

  /// The rows' kinds, as the tooltips name them.
  final String kinds;

  /// The chosen remotes, as the tooltips name them.
  final String remotes;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String? revset = model.config.gitPushRevset;
    return Wrap(
      spacing: 2,
      children: <Widget>[
        _BulkChip(
          model: model,
          mode: PushMode.bare,
          label: strings.pushSheetBare,
          tooltip: revset == null || revset == _defaultGitPushRevset
              ? strings.pushSheetBareTooltip(kinds, remotes)
              : strings.pushSheetBareTooltipRevset(kinds, revset),
        ),
        _BulkChip(
          model: model,
          mode: PushMode.tracked,
          label: strings.pushSheetTracked,
          tooltip: strings.pushSheetTrackedTooltip(kinds),
        ),
        _BulkChip(
          model: model,
          mode: PushMode.all,
          label: strings.pushSheetAll,
          tooltip: strings.pushSheetAllTooltip(kinds),
        ),
        _BulkChip(
          model: model,
          mode: PushMode.deleted,
          label: strings.pushSheetDeleted,
          tooltip: strings.pushSheetDeletedTooltip(kinds, remotes),
        ),
      ],
    );
  }
}

/// A bulk mode chip: its tooltip says what the mode picks, then the command.
class _BulkChip extends StatelessWidget {
  const _BulkChip({required this.model, required this.mode, required this.label, required this.tooltip});

  final PushSheetModel model;
  final PushMode mode;
  final String label;
  final String tooltip;

  @override
  Widget build(BuildContext context) => ZsTooltip(
    message: tooltip,
    cmd: PushRequest(remotes: model.remotesArg, mode: mode).command,
    child: ZsChip(
      label: label,
      size: ZsChipSize.sm,
      on: model.mode == mode,
      onChanged: model.choosable ? (_) => model.setMode(mode) : null,
      identifier: 'push-mode-${mode.name}',
    ),
  );
}

/// Opens "Rename mine…"'s name popover for a row, beside the row's global rect.
typedef _RenameAt = void Function(PushRowKey row, Rect at);

/// The early rows of [model], whose open places stay empty for a moment and then show their Skeletons.
// WHY: Flutter needs a State for the Skeletons' timer, which starts with the rows.
// ignore: extra_lints/avoid_stateful_widget
class _EarlyRows extends StatefulWidget {
  const _EarlyRows({required this.model, super.key});

  final PushSheetModel model;

  @override
  State<_EarlyRows> createState() => _EarlyRowsState();
}

class _EarlyRowsState extends State<_EarlyRows> {
  /// How long the places stay empty: twice `--delay-skeleton`, as the dry runs mostly answer sooner, and one wait for all
  /// places, so that they fill together.
  static const _delay = Duration(milliseconds: 300);

  late final Timer _wait;
  var _skeletons = false;

  @override
  void initState() {
    super.initState();
    _wait = Timer(_delay, () => setState(() => _skeletons = true));
  }

  @override
  void dispose() {
    _wait.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _List(
    children: <Widget>[
      for (final PushEarlyRow row in widget.model.earlyRows)
        _EarlyRow(model: widget.model, row: row, skeletons: _skeletons),
    ],
  );
}

/// A row before all dry runs have answered: the name and, per chosen remote, the line as far as jj's lists tell it. It
/// claims nothing that only a dry run knows: the checkbox is an open place until the mode's dry run says whether it
/// sends the row, and then disabled; a direction that no list tells stays an open place. An open place shows a Skeleton
/// once [skeletons] is set. It takes the same room in both states and as what comes there, so no row changes its height;
/// only where the line has room for "forward" but not for the one letter more of "backward" and "sideways" does it break
/// with the answer.
class _EarlyRow extends StatelessWidget {
  const _EarlyRow({required this.model, required this.row, required this.skeletons});

  final PushSheetModel model;
  final PushEarlyRow row;
  final bool skeletons;

  @override
  Widget build(BuildContext context) {
    final PushRowKey key = row.key;
    final AppLocalizations strings = context.l10n;
    final List<String> remotes = model.chosen;
    final bool several = remotes.length > 1;
    final id = 'push-early-${key.kind.name}-${key.name}';
    return _RowShell(
      identifier: id,
      checkbox: switch (model.tickOf(key)) {
        null => _OpenCheck(size: ZsCheckboxSize.md, skeleton: skeletons),
        final bool sent => ZsCheckbox(value: sent, label: _checkLabel(strings, key), identifier: '$id-check'),
      },
      name: _Name(name: key.name, tag: key.kind == PushRefKind.tag),
      subs: const <Widget>[],
      lines: <Widget>[
        for (final String remote in remotes)
          _RemoteLine(
            remote: remote,
            several: several,
            line: row.lines[remote],
            skeleton: skeletons,
            check: model.hasCreatePlace(key, remote) ? _OpenCheck(size: ZsCheckboxSize.sm, skeleton: skeletons) : null,
            room: _pillRoom(strings, model, key, remote),
          ),
      ],
    );
  }
}

/// The place of a checkbox of [size] that only a dry run can fill, with a [skeleton] or empty.
class _OpenCheck extends StatelessWidget {
  const _OpenCheck({required this.size, required this.skeleton});

  final ZsCheckboxSize size;
  final bool skeleton;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size.side,
    child: skeleton ? ZsSkeleton(height: size.side, radius: size.radius, waits: false) : null,
  );
}

/// The name of [row]'s checkbox.
String _checkLabel(AppLocalizations strings, PushRowKey row) =>
    row.kind == PushRefKind.tag ? '${strings.pushSheetTag} ${row.name}' : row.name;

/// One row to push: the checkbox, the name, the refusal, untracked or rejection lines, one line per remote and the
/// inline chip.
class _Row extends StatelessWidget {
  const _Row({required this.model, required this.row, required this.onRename});

  final PushSheetModel model;
  final PushRowKey row;
  final _RenameAt onRename;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final bool sent = model.sent(row);
    final bool open = sent || model.tickable(row);
    final PushRemoteRefusal? explicit = model.explicitRefusalOf(row);
    final PushCommitRejection? rejection = model.rejectionOf(row);
    final PushBlock? blocked = model.blockedOf(row);
    final bool multi = model.chosen.length > 1;
    final id = 'push-row-${row.kind.name}-${row.name}';
    final String? reason = _disabledReason(strings, row, explicit, blocked, rejection);
    final PushAllow? inlineAllow = !multi && rejection != null ? _inlineAllow(rejection) : null;
    return _RowShell(
      identifier: id,
      checkbox: ZsCheckbox(
        value: sent,
        label: _checkLabel(strings, row),
        onChanged: model.ready && open ? (_) => model.toggle(row) : null,
        // A reason disables the control, so it stands only while the row cannot be ticked.
        disabledReason: open ? null : reason,
        identifier: '$id-check',
      ),
      name: _Name(name: row.name, tag: row.kind == PushRefKind.tag),
      subs: _rowSubs(
        model,
        row,
        id: id,
        // Also while a mode sends the row to another remote: the rows below must not move with a tick.
        refusedBy: explicit,
        rejection: rejection,
        blocked: blocked,
        multi: multi,
        onRename: () => _renameBeside(context, row, onRename),
      ),
      lines: _remoteLines(strings, model, row, id: id, reason: reason),
      trailing: inlineAllow == null ? null : _AllowChip(model: model, flag: inlineAllow, short: true),
    );
  }
}

/// Runs [onRename] for [row] with the rect of the row at [context] when "Rename mine…" is picked, so the popover hangs
/// beside where the row is then.
void _renameBeside(BuildContext context, PushRowKey row, _RenameAt onRename) {
  final RenderObject? box = context.findRenderObject();
  if (box is RenderBox && box.hasSize) {
    onRename(row, box.localToGlobal(Offset.zero) & box.size);
  }
}

/// Why a checkbox of [row] is disabled while it is: the refusal of naming it, the untracked ref that blocks it, or the
/// commit check's rejection, the first there is.
String? _disabledReason(
  AppLocalizations strings,
  PushRowKey row,
  PushRemoteRefusal? explicit,
  PushBlock? blocked,
  PushCommitRejection? rejection,
) => switch (explicit) {
  (:final PushRefusal refusal, :final String remote) when _conflictedUntracked(refusal) =>
    strings.pushHelpRemoteConflicted(row.name, remote),
  (:final PushRefusal refusal, remote: _) => refusal.message,
  null => blocked == null ? rejection?.message : _blockNote(strings, row, blocked),
};

/// The lines under [row]'s name: the refusal of naming it ([refusedBy]), the untracked ref that blocks it, the commit
/// check, and the failed fix-it.
List<Widget> _rowSubs(
  PushSheetModel model,
  PushRowKey row, {
  required String id,
  required PushRemoteRefusal? refusedBy,
  required PushCommitRejection? rejection,
  required PushBlock? blocked,
  required bool multi,
  required VoidCallback onRename,
}) => <Widget>[
  if (refusedBy != null)
    _Refused(model: model, row: row, refusal: refusedBy.refusal, remote: refusedBy.remote, identifier: '$id-refused'),
  if (blocked != null)
    _Blocked(model: model, row: row, block: blocked, onRename: onRename, identifier: '$id-untracked'),
  if (rejection != null)
    _Rejection(
      model: model,
      rejection: rejection,
      inline: !multi,
      identifier: '$id-help',
      spacing: 3,
      crossAxisAlignment: CrossAxisAlignment.stretch,
    ),
  if (model.fixErrorOf(row) case final String error) _Sub(text: error, tone: _Tone.error, identifier: '$id-fix-error'),
];

/// [row]'s line per chosen remote, each with its pill. Where creating the ref is a choice of its own
/// ([PushSheetModel.hasCreatePlace]) the line has the small checkbox for it, dimmed while that is off; [reason] is why a
/// checkbox of the row is disabled while it is.
List<Widget> _remoteLines(
  AppLocalizations strings,
  PushSheetModel model,
  PushRowKey row, {
  required String id,
  required String? reason,
}) => <Widget>[
  for (final String remote in model.chosen)
    if (model.hasCreatePlace(row, remote))
      _SecondLine(
        model: model,
        row: row,
        remote: remote,
        reason: model.creatable(row, remote) ? null : reason,
        identifier: '$id-$remote-check',
      )
    else
      _RemoteLine(
        remote: remote,
        several: model.chosen.length > 1,
        line: switch (model.refOn(row, remote)) {
          null => null,
          final PushRef ref => pushLineOf(ref),
        },
        pill: _pillOf(strings, model, row, remote),
        room: _pillRoom(strings, model, row, remote),
      ),
];

/// The pill of [row]'s line for [remote]: refused, behind, diverged, or not sent, where the push leaves a ticked row out
/// or has nothing to send; null when the line says it all.
(String, _Tone)? _pillOf(AppLocalizations strings, PushSheetModel model, PushRowKey row, String remote) {
  final PushRef? ref = model.refOn(row, remote);
  if (ref == null) {
    return (strings.pushSheetNotSent, _Tone.none);
  }
  if (model.refusalOn(row, remote) != null) {
    return (strings.pushSheetRefused, _Tone.warn);
  }
  return switch (ref.untracked) {
    PushUntracked.remoteAhead => (strings.pushSheetBehind, _Tone.none),
    PushUntracked.diverged => (strings.pushSheetDiverged, _Tone.warn),
    PushUntracked.equal ||
    PushUntracked.localAhead ||
    null => model.sent(row) && !model.goesTo(row, remote) ? (strings.pushSheetNotSent, _Tone.none) : null,
  };
}

/// Every text that can stand at the right of [row]'s line for [remote], for whose widest it keeps room: neither a tick
/// nor the dry runs' answer then break the line anew and move the rows below. None with one remote, whose line has no
/// such text to come or go.
List<String> _pillRoom(AppLocalizations strings, PushSheetModel model, PushRowKey row, String remote) =>
    model.hasCreatePlace(row, remote)
    ? <String>[strings.pushSheetNotCreated, strings.pushSheetCreated(row.kind.name)]
    : model.chosen.length > 1
    ? <String>[strings.pushSheetNotSent, strings.pushSheetRefused, strings.pushSheetBehind, strings.pushSheetDiverged]
    : const <String>[];

/// [row]'s line for a second remote [remote], or for a new one of a blocked row: the small checkbox that creates the ref
/// there, and at the right what the push does, both with the tooltip that says why. While it cannot be ticked the
/// [reason] stands there instead, as the tooltip asks for a tick.
class _SecondLine extends StatelessWidget {
  const _SecondLine({
    required this.model,
    required this.row,
    required this.remote,
    required this.reason,
    required this.identifier,
  });

  final PushSheetModel model;
  final PushRowKey row;
  final String remote;
  final String? reason;
  final String identifier;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String name = row.name;
    final String? reason = this.reason;
    final bool on = model.goesTo(row, remote);
    final String text = on ? strings.pushSheetCreated(row.kind.name) : strings.pushSheetNotCreated;
    final String tip = on ? strings.tipPushCreated(name, remote) : strings.tipPushNotCreated(name, remote);
    // Only a command the footer shows: a mode creates the ref without one.
    final String? command = model.tracks
        .where((track) => track.key == row && track.remote == remote)
        .firstOrNull
        ?.command;
    final ({String message, String? command}) says = reason == null
        ? (message: tip, command: command)
        : (message: reason, command: null);
    return _RemoteLine(
      remote: remote,
      several: true,
      line: switch (model.refOn(row, remote)) {
        null => null,
        final PushRef ref => pushLineOf(ref),
      },
      dimmed: !on,
      // Around the box also while that shows its reason itself: if the tooltip went, the box would be built anew and lose
      // the focus, and the next Space would go to another control.
      check: ZsTooltip(
        message: says.message,
        cmd: says.command,
        child: ZsCheckbox(
          value: on,
          size: ZsCheckboxSize.sm,
          label: strings.pushSheetCreateLabel(name, remote, text),
          tooltip: false,
          disabledReason: reason,
          onChanged: model.ready && reason == null ? (_) => model.toggleCreate(row, remote) : null,
          identifier: identifier,
        ),
      ),
      pill: (text, on ? _Tone.add : _Tone.none),
      pillTip: says,
      room: _pillRoom(strings, model, row, remote),
    );
  }
}

/// Whether [refusal] is that of an untracked ref whose target on the remote is a conflict: of the untracked ones, the
/// bridge compares every other with the local ref.
bool _conflictedUntracked(PushRefusal refusal) => refusal.kind == PushRefusalKind.remoteUntracked;

/// A refusal's lines: jj's text and hint verbatim, then the plain explanation of its kind and, where a fetch ends it, the
/// Fetch chip. An untracked ref that is conflicted on the remote has the explanation alone and fetches from that remote:
/// jj's hint to track it would make the local ref conflicted too.
///
/// The lines sit in a column with the row's spacing, so they lay out as if they were the row's own lines.
class _Refused extends StatelessWidget {
  const _Refused({
    required this.model,
    required this.row,
    required this.refusal,
    required this.remote,
    required this.identifier,
  });

  final PushSheetModel model;
  final PushRowKey row;
  final PushRefusal refusal;
  final String remote;
  final String identifier;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final bool untracked = _conflictedUntracked(refusal);
    final List<String>? from = untracked ? <String>[remote] : null;
    final String? help = _refusalHelp(strings, refusal.kind, row, remote);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: <Widget>[
        if (!untracked) _Sub.refusal(refusal, identifier: identifier),
        if (help != null)
          _Sub(
            text: help,
            tone: untracked ? _Tone.warn : _Tone.quiet,
            identifier: untracked ? identifier : '$identifier-help',
          ),
        if (untracked || refusal.kind == PushRefusalKind.remoteConflicted)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ZsTooltip(
                message: strings.tipPushFixFetch,
                cmd: fetchCommand(from),
                child: ZsChip(
                  label: strings.pushFixFetch,
                  size: ZsChipSize.sm,
                  onChanged: model.ready ? (_) => unawaited(model.fetchAndReplan(row, remotes: from)) : null,
                  identifier: 'push-fix-${row.kind.name}-${row.name}',
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The note of an untracked same-name ref that blocks [row] (DS PushDialog "Push without thinking about tracking").
String _blockNote(AppLocalizations strings, PushRowKey row, PushBlock block) => switch (block.untracked) {
  PushUntracked.diverged => strings.pushUntrackedDiverged(block.remote, row.name),
  _ => strings.pushUntrackedRemoteAhead(block.remote, row.name),
};

/// The lines of a row an untracked same-name ref blocks: the note (quiet when the remote is ahead, warn when the two
/// diverged), then "Bring it in" (`jj bookmark track` / `jj tag track`) and, for a diverged bookmark, "Rename mine…",
/// which runs [onRename].
class _Blocked extends StatelessWidget {
  const _Blocked({
    required this.model,
    required this.row,
    required this.block,
    required this.onRename,
    required this.identifier,
  });

  final PushSheetModel model;
  final PushRowKey row;
  final PushBlock block;
  final VoidCallback onRename;
  final String identifier;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final diverged = block.untracked == PushUntracked.diverged;
    final String name = row.name;
    final String kind = row.kind.name;
    final String symbol = remoteBookmarkSymbol(name, block.remote);
    final String renameCommand = GraphBookmarkRename(name, _proposedRename(model, row)).command;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: <Widget>[
        _Sub(
          text: _blockNote(strings, row, block),
          tone: diverged ? _Tone.warn : _Tone.quiet,
          identifier: identifier,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _ActionChip(
                model: model,
                label: strings.pushFixBringIn,
                tooltip: diverged
                    ? strings.pushFixBringInDivergedTooltip(name)
                    : strings.pushFixBringInAheadTooltip(name, block.remote),
                cmd: jjCommand(<String>[kind, 'track', symbol]), // l10n-ignore: jj command
                onPressed: () => unawaited(model.track(row, symbol)),
                identifier: 'push-bring-$kind-$name',
              ),
              if (diverged && row.kind == PushRefKind.bookmark)
                _ActionChip(
                  model: model,
                  label: strings.pushFixRename,
                  tooltip: strings.pushFixRenameTooltip,
                  cmd: renameCommand,
                  onPressed: onRename,
                  identifier: 'push-rename-$name',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The name "Rename mine…" proposes for [row]: its name with the first `-2`, `-3`, … no bookmark row of the sheet has.
// shortcut: only the sheet's rows are checked, so a name another local bookmark holds is refused by jj on the row;
// check all local bookmarks if that shows up.
String _proposedRename(PushSheetModel model, PushRowKey row) {
  final taken = <String>{
    for (final PushRowKey other in model.rows)
      if (other.kind == PushRefKind.bookmark) other.name,
  };
  for (var n = 2; ; n++) {
    final candidate = '${row.name}-$n';
    if (!taken.contains(candidate)) {
      return candidate;
    }
  }
}

/// An action chip of a blocked row, enabled while the sheet is ready and no fix-it runs.
class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.model,
    required this.label,
    required this.tooltip,
    required this.cmd,
    required this.onPressed,
    required this.identifier,
  });

  final PushSheetModel model;
  final String label;
  final String tooltip;
  final String cmd;
  final VoidCallback onPressed;
  final String identifier;

  @override
  Widget build(BuildContext context) => ZsTooltip(
    message: tooltip,
    cmd: cmd,
    child: ZsChip(
      label: label,
      size: ZsChipSize.sm,
      onChanged: model.ready ? (_) => onPressed() : null,
      identifier: identifier,
    ),
  );
}

/// The commit check's lines: jj's message, or "Allowed · pushed with …"; the plain explanation of its reasons; the
/// long chips under several reasons.
///
/// The lines sit in a column with the parent's [spacing] and [crossAxisAlignment], so they lay out as if they were the
/// parent's own lines.
class _Rejection extends StatelessWidget {
  const _Rejection({
    required this.model,
    required this.rejection,
    required this.inline,
    required this.spacing,
    required this.crossAxisAlignment,
    this.identifier,
  });

  final PushSheetModel model;
  final PushCommitRejection rejection;
  final bool inline;
  final double spacing;
  final CrossAxisAlignment crossAxisAlignment;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final List<PushAllow?> flags = rejection.reasonKinds.map(PushAllow.of).toList();
    final Set<PushAllow> allowedFlags = model.allowed;
    final bool allowed = flags.every((flag) => flag != null && allowedFlags.contains(flag));
    // The chips follow every reason, allowed or not, so an allowed one can be taken back; none when a reason has no
    // flag.
    final bool hard = flags.contains(null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAxisAlignment,
      spacing: spacing,
      children: <Widget>[
        if (allowed)
          _Sub(
            text: context.l10n.pushSheetAllowedWith(flags.nonNulls.map((f) => f.flag).join(' ')),
            tone: _Tone.warn,
          )
        else ...<Widget>[
          _Sub(text: <String>[rejection.message, ...rejection.hints].join('\n'), tone: _Tone.warn),
          _Sub(text: _rejectionHelp(context.l10n, rejection), tone: _Tone.quiet, identifier: identifier),
        ],
        if (!hard && (flags.length > 1 || !inline))
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final PushAllow flag in flags.nonNulls) _AllowChip(model: model, flag: flag, short: false),
            ],
          ),
      ],
    );
  }
}

/// The flag of the one inline "Allow" chip, for a rejection of a single allowable reason; null otherwise. Allowed or
/// not: the chip stays, so a second tap takes the allow back.
PushAllow? _inlineAllow(PushCommitRejection rejection) {
  final List<PushRejectReason> reasons = rejection.reasonKinds;
  return reasons.length == 1 ? PushAllow.of(reasons.single) : null;
}

/// An "Allow" chip for [flag], on while it is allowed: short inline, long under several reasons.
class _AllowChip extends StatelessWidget {
  const _AllowChip({required this.model, required this.flag, required this.short});

  final PushSheetModel model;
  final PushAllow flag;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String long = switch (flag) {
      PushAllow.emptyDescription => strings.pushSheetAllowEmptyDescription,
      PushAllow.private => strings.pushSheetAllowPrivate,
      PushAllow.conflicts => strings.pushSheetAllowConflicts,
    };
    return ZsTooltip(
      message: switch (flag) {
        PushAllow.emptyDescription => strings.tipPushAllowEmptyDescription,
        PushAllow.private => strings.tipPushAllowPrivate,
        PushAllow.conflicts => strings.tipPushAllowConflicts,
      },
      cmd: flag.flag,
      child: ZsChip(
        label: short ? strings.pushSheetAllow : long,
        size: ZsChipSize.sm,
        on: model.allowed.contains(flag),
        onChanged: model.ready ? (on) => model.setAllow(flag, on) : null,
        identifier: 'push-allow-${flag.name}',
      ),
    );
  }
}

/// The row that pushes the change itself, under a generated or chosen bookmark name.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.model, required this.name, required this.nameFocus, super.key});

  final PushSheetModel model;
  final ZsTextEditingController name;
  final FocusNode nameFocus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final PushChangeTarget target = model.change!;
    final bool open = model.changeOn || model.changeTickable;
    final PushCommitRejection? rejection = model.changeRejection;
    final String? refusal = model.changeRefusal;
    return Semantics(
      identifier: 'push-change',
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.flHover,
          borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusWell),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: <Widget>[
              ZsCheckbox(
                value: model.changeOn,
                label: strings.pushSheetChange(target.shown.short()),
                onChanged: model.ready && open ? model.setChange : null,
                // In words: the row beside it draws jj's diagram, which a tooltip can neither scroll nor line up.
                disabledReason: open
                    ? null
                    : refusal == null
                    ? rejection?.message
                    : JjMessage(refusal).spoken,
                identifier: 'push-change-check',
              ),
              Expanded(
                child: _ChangeDetails(
                  model: model,
                  target: target,
                  rejection: rejection,
                  refusal: refusal,
                  name: name,
                  nameFocus: nameFocus,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The change row's text beside its checkbox: the title with the inline "Allow" chip, why it is refused, the commit
/// check, the bookmark name field and where the name comes from.
class _ChangeDetails extends StatelessWidget {
  const _ChangeDetails({
    required this.model,
    required this.target,
    required this.rejection,
    required this.refusal,
    required this.name,
    required this.nameFocus,
  });

  final PushSheetModel model;
  final PushChangeTarget target;
  final PushCommitRejection? rejection;
  final String? refusal;
  final ZsTextEditingController name;
  final FocusNode nameFocus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ready = model.phase == PushSheetPhase.ready;
    final PushCommitRejection? rejection = this.rejection;
    final String? refusal = this.refusal;
    final PushAllow? inlineAllow = rejection == null ? null : _inlineAllow(rejection);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 7,
      children: <Widget>[
        Row(
          spacing: 10,
          children: <Widget>[
            Expanded(
              child: _Sentence(
                text: strings.pushSheetChange(target.shown.short()),
                changeId: target.shown,
                style: ZsType.body.copyWith(fontSize: ZsType.fsBase, color: ZsColors.of(context).text),
              ),
            ),
            if (inlineAllow != null) _AllowChip(model: model, flag: inlineAllow, short: true),
          ],
        ),
        if (refusal != null) _Sub(text: refusal, tone: _Tone.warn),
        if (rejection != null)
          _Rejection(
            model: model,
            rejection: rejection,
            inline: true,
            identifier: 'push-change-help',
            spacing: 7,
            crossAxisAlignment: CrossAxisAlignment.start,
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: ZsTextField(
            controller: name,
            focusNode: nameFocus,
            mono: true,
            label: strings.pushSheetChangeName,
            enabled: ready && model.changeOn,
            error: _nameHasError(model) ? model.changeCheckError : null,
            identifier: 'push-change-name',
            onChanged: model.setName,
          ),
        ),
        _Sub(text: model.named ? strings.pushSheetChangeNamed : strings.pushSheetChangeGenerated),
      ],
    );
  }
}

/// Whether the error of the push with the change shows under the typed bookmark name instead of in the footer. A diagram
/// always shows in the footer, because the field cannot scroll it.
bool _nameHasError(PushSheetModel model) =>
    model.changeOn && model.named && !JjMessage(model.changeCheckError ?? '').hasDiagram;

/// One row of a finished push: what each remote did with the ref, and why it refused.
class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.model, required this.row});

  final PushSheetModel model;
  final PushRowKey row;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final List<PushRemote> remotes = model.outcome?.remotes ?? const <PushRemote>[];
    final bool multi = remotes.length > 1;
    final lines = <Widget>[];
    final subs = <Widget>[];
    for (final remote in remotes) {
      final PushRef? ref = remote.refs.where((r) => r.kind == row.kind && r.name == row.name).firstOrNull;
      if (ref == null) {
        continue;
      }
      final (String, _Tone) pill = switch (ref.status) {
        PushRefStatus.pushed => (strings.pushSheetPushed, _Tone.add),
        PushRefStatus.leaseRejected => (strings.pushSheetMovedOn(remote.name), _Tone.warn),
        PushRefStatus.remoteRejected => (strings.pushSheetRejected, _Tone.error),
        PushRefStatus.notReached => (strings.pushSheetNotReached, _Tone.none),
      };
      lines.add(_RemoteLine(remote: remote.name, several: multi, line: pushLineOf(ref), pill: pill));
      if (ref.statusReason case final String reason) {
        subs.add(_Sub(text: reason, tone: ref.status == PushRefStatus.remoteRejected ? _Tone.error : _Tone.warn));
      }
    }
    final identifier = 'push-result-${row.kind.name}-${row.name}';
    return _RowShell(
      identifier: identifier,
      checkbox: ZsCheckbox(value: true, label: row.name, identifier: '$identifier-check'),
      name: _Name(name: row.name, tag: row.kind == PushRefKind.tag),
      subs: subs,
      lines: lines,
    );
  }
}

/// The note after a push: the user's stop, or jj's failure, where the push stopped, and what jj recorded.
class _DoneNote extends StatelessWidget {
  const _DoneNote({required this.model});

  final PushSheetModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final PushOutcome outcome = model.outcome!;
    if (model.stopped case final List<String> reached) {
      return _Note(
        text: pushStoppedText(strings, reached, later: outcome.later),
        identifier: 'push-done-note',
      );
    }
    final PushFailure? failure = outcome.failure;
    final List<PushRemote> remotes = outcome.failed?.remotes ?? const <PushRemote>[];
    final PushRemote? stopped = remotes.where((remote) => remote.error != null).firstOrNull;
    final String text = <String>[
      if (failure != null) pushFailureText(failure),
      // The remote's error would repeat the failure's message: they differ only after a cancel, which is not shown here.
      if (stopped != null) _stoppedAtText(strings, stopped, remotes, later: outcome.later),
      _recordedText(strings, outcome),
    ].join('\n');
    return _Note(
      text: text,
      tone: stopped != null || outcome.failed == null ? _NoteTone.error : _NoteTone.warn,
      identifier: 'push-done-note',
    );
  }
}

/// Where the push to [remotes] stopped, and which of them already had their refs; [later] says that an earlier push of the
/// same click went through.
String _stoppedAtText(
  AppLocalizations strings,
  PushRemote stopped,
  List<PushRemote> remotes, {
  required bool later,
}) {
  final String name = stopped.name;
  final earlier = <String>[
    for (final PushRemote remote in remotes)
      if (remote.finished && remote != stopped) remote.name,
  ];
  if (earlier.isNotEmpty) {
    return strings.pushSheetStoppedAt(name, toastListText(strings, earlier), earlier.length);
  }
  return later ? strings.pushSheetStoppedAtLater(name) : strings.pushSheetStoppedAtFirst(name);
}

/// What jj recorded of [outcome]: every push, none, or only the first ones.
String _recordedText(AppLocalizations strings, PushOutcome outcome) => switch (outcome.recorded) {
  0 => strings.pushSheetNotRecorded,
  final int recorded when recorded == outcome.pushes => strings.pushSheetRecorded,
  final int recorded => strings.pushSheetOnlyFirstRecorded(recorded),
};

/// The exact command or the progress, the check line, the note of a stopped push, and Cancel with Push (or Done after
/// the push).
class _Footer extends StatelessWidget {
  const _Footer({required this.model, required this.push});

  final PushSheetModel model;

  /// The focus of Push or Done.
  final FocusNode push;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final PushSheetPhase phase = model.phase;
    final done = phase == PushSheetPhase.done;
    final pushing = phase == PushSheetPhase.pushing;
    final String? checkError = _nameHasError(model) ? model.refsCheckError : model.checkError;
    final bool showCommand = !model.empty || done;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.flBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: <Widget>[
            if (pushing) _Progress(model: model) else if (showCommand) _Command(model: model),
            if (checkError != null && !done) _Sub(text: checkError, tone: _Tone.error),
            if (model.stopped case final List<String> reached when !done) _StoppedNote(model: model, reached: reached),
            _FooterActions(model: model, push: push),
          ],
        ),
      ),
    );
  }
}

/// The note after the user stopped the push, with a Fetch from the remotes it [reached].
class _StoppedNote extends StatelessWidget {
  const _StoppedNote({required this.model, required this.reached});

  final PushSheetModel model;
  final List<String> reached;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return _Note(
      text: pushStoppedText(strings, reached),
      identifier: 'push-stopped-note',
      details: reached.isEmpty
          ? null
          : Align(
              alignment: AlignmentDirectional.topStart,
              child: ZsTooltip(
                message: strings.syncFetchTooltip(toastListText(strings, reached)),
                cmd: fetchCommand(reached),
                child: ZsChip(
                  label: strings.menuFetch,
                  size: ZsChipSize.sm,
                  onChanged: model.ready && !model.fetching ? (_) => unawaited(model.fetchStopped()) : null,
                  identifier: 'push-stopped-fetch',
                ),
              ),
            ),
    );
  }
}

/// The push's progress bar and what it pushes to.
class _Progress extends StatelessWidget {
  const _Progress({required this.model});

  final PushSheetModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, constraints) => ZsProgressBar(
            value: model.progress,
            width: constraints.maxWidth,
            label: strings.pushSheetProgress,
            identifier: 'push-progress',
          ),
        ),
        Text(
          strings.pushSheetPushing(model.destinations.join(', ')),
          style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: ZsColors.of(context).textMuted),
        ),
      ],
    );
  }
}

/// The exact commands the push runs, in a code well.
class _Command extends StatelessWidget {
  const _Command({required this.model});

  final PushSheetModel model;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Semantics(
      label: context.l10n.pushSheetCommand,
      identifier: 'push-command',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.codeBg,
          border: Border.all(color: colors.flBorder),
          borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text(
            // One line per operation, the tracking first.
            <String>[for (final PushTrack track in model.tracks) track.command, model.command].join('\n'),
            key: const ValueKey<String>('push-command-text'),
            style: ZsType.id.copyWith(color: colors.text, height: 1.55),
          ),
        ),
      ),
    );
  }
}

/// The check line, then Cancel (Stop while the push runs) with Push, or Done after the push, and Push again beside it when
/// it was one of several.
class _FooterActions extends StatelessWidget {
  const _FooterActions({required this.model, required this.push});

  final PushSheetModel model;

  /// The focus of Push or Done.
  final FocusNode push;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final PushSheetPhase phase = model.phase;
    final pushing = phase == PushSheetPhase.pushing;
    return Row(
      spacing: 8,
      children: <Widget>[
        Expanded(
          child: Text(
            _checkHint(strings, model),
            style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: ZsColors.of(context).textDim),
          ),
        ),
        if (phase == PushSheetPhase.done)
          _DoneActions(model: model, push: push)
        else ...<Widget>[
          ZsButton(
            label: pushing ? strings.pushSheetStop : strings.pushSheetCancel,
            semanticLabel: pushing ? strings.pushStopName : null,
            size: ZsButtonSize.md,
            identifier: 'push-cancel',
            onPressed: model.cancel,
          ),
          ZsButton(
            label: strings.pushSheetPush,
            variant: ZsButtonVariant.primary,
            size: ZsButtonSize.md,
            busy: pushing,
            focusNode: push,
            identifier: 'push-submit',
            disabledReason: model.fetching ? strings.pushSheetWaitFetch : null,
            onPressed: model.canPush || pushing ? () => unawaited(model.push()) : null,
          ),
        ],
      ],
    );
  }
}

/// Done, and Push again beside it when the push was one of several.
class _DoneActions extends StatelessWidget {
  const _DoneActions({required this.model, required this.push});

  final PushSheetModel model;
  final FocusNode push;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: <Widget>[
        if (model.outcome case PushOutcome(pushes: > 1))
          ZsButton(
            label: strings.pushSheetAgain,
            size: ZsButtonSize.md,
            identifier: 'push-again',
            onPressed: () => unawaited(model.pushAgain()),
          ),
        ZsButton(
          label: strings.pushSheetDone,
          variant: ZsButtonVariant.primary,
          size: ZsButtonSize.md,
          focusNode: push,
          identifier: 'push-done',
          onPressed: model.done,
        ),
      ],
    );
  }
}

/// The footer's word on the check of [model]'s command; empty while the command runs unchecked, as no dry run checks it
/// any more.
String _checkHint(AppLocalizations strings, PushSheetModel model) => switch (model.phase) {
  PushSheetPhase.done => strings.pushSheetRan,
  _ when !model.checking => strings.pushSheetChecked,
  PushSheetPhase.pushing => '',
  _ => strings.pushSheetChecking,
};

enum _Tone { quiet, add, warn, error, none }

enum _NoteTone { warn, error }

Color _toneColor(ZsColors colors, _Tone tone) => switch (tone) {
  _Tone.quiet => colors.textMuted,
  _Tone.add => colors.add,
  _Tone.warn => colors.warn,
  _Tone.error => colors.rem,
  _Tone.none => colors.textDim,
};

/// The plain explanation of a refusal of [kind] for [key] on [remote]: chosen by the bridge's kind, never by jj's text.
/// A new or a deleted ref has none, as the window creates the one and jj refuses no deleted one that is named by hand.
String? _refusalHelp(AppLocalizations strings, PushRefusalKind kind, PushRowKey key, String remote) => switch (kind) {
  PushRefusalKind.localConflicted => strings.pushHelpLocalConflicted(key.name),
  PushRefusalKind.remoteConflicted ||
  PushRefusalKind.remoteUntracked => strings.pushHelpRemoteConflicted(key.name, remote),
  PushRefusalKind.newRemote || PushRefusalKind.deleted => null,
};

/// The plain explanation of [rejection]'s reasons, one sentence group per reason (Story 11.22).
String _rejectionHelp(AppLocalizations strings, PushCommitRejection rejection) => <String>[
  for (final PushRejectReason reason in rejection.reasonKinds)
    switch (reason) {
      PushRejectReason.noDescription =>
        rejection.workingCopy ? strings.pushHelpNoDescriptionWorkingCopy : strings.pushHelpNoDescription,
      PushRejectReason.noAuthor => strings.pushHelpNoAuthor,
      PushRejectReason.conflicts => strings.pushHelpConflicts,
      PushRejectReason.private => strings.pushHelpPrivate,
    },
].join(' ');

/// What a push does to a ref, as far as [line] tells it: Zanshin's sentence for one that is new or deleted on [remote]
/// (null: the remote stands before the sentence), else jj's words for the move ([_moveSpans]).
List<InlineSpan> _lineSpans(
  PushLine line, {
  required String? remote,
  required bool skeleton,
  required AppLocalizations strings,
  required TextStyle style,
  required ZsColors colors,
}) {
  switch (line) {
    case (kind: PushActionKind.add, from: _, :final PushLineTarget to):
      final String at = _idText(to);
      final String text = remote == null ? strings.pushSheetNewThere(at) : strings.pushSheetNew(remote, at);
      return _sentenceSpans(text, to, style, colors);
    case (kind: PushActionKind.delete, :final PushLineTarget from, to: _):
      final String at = _idText(from);
      final String text = remote == null ? strings.pushSheetDeleteThere(at) : strings.pushSheetDelete(remote, at);
      return _sentenceSpans(text, from, style, colors);
    case _:
      return _moveSpans(line, skeleton: skeleton, style: style, colors: colors);
  }
}

/// The sentence [text] with the ids of [at] in it drawn as everywhere in the sheet.
List<InlineSpan> _sentenceSpans(String text, PushLineTarget at, TextStyle style, ZsColors colors) {
  final String ids = _idText(at);
  // From the end: a remote's name may hold the same text.
  final int start = text.lastIndexOf(ids);
  return <InlineSpan>[
    // change-id-ignore: the sentence before the ids
    TextSpan(text: text.substring(0, start)),
    ..._idSpans(at.change, at.commit, style, colors),
    TextSpan(text: text.substring(start + ids.length)),
  ];
}

/// A no-break space: what it joins stays in one row when a line breaks.
const _glue = '\u{A0}';

/// jj's words for the move of [line], which breaks only between its two commits. Two commits without a kind are a move
/// whose direction is open: its place shows a Skeleton with [skeleton].
List<InlineSpan> _moveSpans(
  PushLine line, {
  required bool skeleton,
  required TextStyle style,
  required ZsColors colors,
}) {
  final (:PushActionKind? kind, :PushLineTarget? from, :PushLineTarget? to) = line;
  final bool both = from != null && to != null;
  return <InlineSpan>[
    if (kind != null)
      TextSpan(text: 'move$_glue${kind.name}$_glue') // l10n-ignore: jj's words
    else if (both && from.commit != to.commit) ...<InlineSpan>[
      const TextSpan(text: 'move$_glue'), // l10n-ignore: jj's word
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: SizedBox(width: _directionWidth, height: 10, child: skeleton ? const ZsSkeleton(waits: false) : null),
      ),
      const TextSpan(text: _glue),
    ],
    if (from != null) ...<InlineSpan>[
      const TextSpan(text: 'from$_glue'), // l10n-ignore: jj's word
      ..._idSpans(from.change, from.commit, style, colors),
    ],
    if (both) const TextSpan(text: ' '),
    if (to != null) ...<InlineSpan>[
      const TextSpan(text: 'to$_glue'), // l10n-ignore: jj's word
      ..._idSpans(to.change, to.commit, style, colors),
    ],
  ];
}

/// The width of an open direction: "forward", the most common one, so that the ids after it stay where they are; the
/// two others are one character longer. A character of [ZsType.id] (JetBrains Mono) is 600 of 1000 units wide.
const double _directionWidth = 7 * .6 * ZsType.fsSm;

/// The text of [_idSpans] for [at].
String _idText(PushLineTarget at) => '${_joined(at.change.short())}$_glue${_shortCommit(at.commit)}';

/// [id] with a joiner, which has no width, after the "/" of a divergent change's `/n`: a line may break there too. Of
/// the two joiners Unicode has, JetBrains Mono knows this one, so no other font comes in and changes the row's height.
String _joined(String id) => id.replaceAll('/', '/\u{FEFF}');

/// A commit as the sheet names it: its [change] id, then the [commit] id's first 12 hex digits dimmed. Both stay in one
/// row.
List<InlineSpan> _idSpans(ZsChangeId change, String commit, TextStyle style, ZsColors colors) => <InlineSpan>[
  _joinedSpan(change.span(style, strong: style.color ?? colors.text)),
  const TextSpan(text: _glue),
  TextSpan(
    text: _shortCommit(commit),
    style: style.copyWith(color: colors.textDim),
  ),
];

/// [id] with every text of it [_joined].
TextSpan _joinedSpan(TextSpan id) => TextSpan(
  text: id.text == null ? null : _joined(id.text!),
  style: id.style,
  children: <InlineSpan>[
    for (final InlineSpan part in id.children ?? const <InlineSpan>[]) _joinedSpan(part as TextSpan),
  ],
);

// change-id-ignore: a commit id
String _shortCommit(String commit) => commit.substring(0, math.min(12, commit.length));

/// The commits sign-on-push skips, one line each (Story 11.30): at most [_skippedShown], then "and N more".
class _SkippedCommits extends StatelessWidget {
  const _SkippedCommits({required this.commits});

  static const _skippedShown = 10;

  final List<UnsignedCommit> commits;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.text);
    final int more = commits.length - _skippedShown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        for (final UnsignedCommit commit in commits.take(_skippedShown))
          Text.rich(
            TextSpan(
              children: _idSpans(
                ZsChangeId(commit.changeId, prefix: commit.changePrefixLen, offset: commit.changeOffset),
                commit.commitId,
                style,
                colors,
              ),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        if (more > 0)
          Text(
            context.l10n.pushSheetSigningMore(more),
            style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
          ),
      ],
    );
  }
}

/// The tone of a line by its [kind]: new green, forward quiet, backward, sideways and delete warn; quiet while the kind
/// is open.
_Tone _actionTone(PushActionKind? kind) => switch (kind) {
  PushActionKind.add => _Tone.add,
  PushActionKind.forward || null => _Tone.quiet,
  PushActionKind.backward || PushActionKind.sideways || PushActionKind.delete => _Tone.warn,
};

/// The rows' well (DS push.css:20).
class _List extends StatelessWidget {
  const _List({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: ZsColors.of(context).flHover,
      borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusWell),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 1, children: children),
    ),
  );
}

/// One row: the checkbox, the name with its notes, one line per remote, and an inline chip at the end. Tab goes from the
/// checkbox to the small ones in the lines, which belong to it, and then to the chips, also those above the lines.
class _RowShell extends StatelessWidget {
  const _RowShell({
    required this.identifier,
    required this.checkbox,
    required this.name,
    required this.subs,
    required this.lines,
    this.trailing,
  });

  final String identifier;
  final Widget checkbox;
  final Widget name;
  final List<Widget> subs;
  final List<Widget> lines;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    container: true,
    child: Padding(
      // `.zs-push-row` at the density: half the step above and below (DS density.css .zs-push-row).
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7 + ZsMetrics.of(context).rowStep / 2),
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: <Widget>[
            _TabOrder(
              1,
              child: Padding(padding: const EdgeInsets.only(top: 2), child: checkbox),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 3,
                children: <Widget>[
                  Row(
                    spacing: 10,
                    children: <Widget>[
                      Expanded(child: name),
                      if (trailing case final Widget trailing) _TabOrder(3, child: trailing),
                    ],
                  ),
                  for (final Widget sub in subs) _TabOrder(3, child: sub),
                  for (final Widget line in lines) _TabOrder(2, child: line),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Places what takes the focus in [child] at [place] in a row's Tab order.
class _TabOrder extends StatelessWidget {
  const _TabOrder(this.place, {required this.child});

  final double place;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusTraversalOrder(order: NumericFocusOrder(place), child: child);
}

class _Name extends StatelessWidget {
  const _Name({required this.name, required this.tag});

  final String name;
  final bool tag;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Row(
      spacing: 7,
      children: <Widget>[
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ZsType.id.copyWith(
              fontSize: ZsType.fsBase,
              fontWeight: FontWeight.w500,
              fontVariations: const <FontVariation>[FontVariation.weight(500)],
              color: colors.text,
            ),
          ),
        ),
        if (tag)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: colors.borderStrong),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              child: Text(
                context.l10n.pushSheetTag,
                style: ZsType.body.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  fontVariations: const <FontVariation>[FontVariation.weight(600)],
                  color: colors.textMuted,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One remote's line under a row, before the dry runs answer, after them and after the push: what the push does to the
/// ref there, as far as [line] tells it, and a pill. The remote stands in the sentence of a ref that is new or deleted
/// there; with [several] it stands before every line instead, after the [check] of a second remote.
///
/// A line that does not fit in one row breaks at its spaces, except at a [_glue].
class _RemoteLine extends StatelessWidget {
  const _RemoteLine({
    required this.remote,
    required this.several,
    required this.line,
    this.skeleton = false,
    this.dimmed = false,
    this.check,
    this.pill,
    this.pillTip,
    this.room = const <String>[],
  });

  final String remote;
  final bool several;
  final PushLine? line;

  /// Whether an open direction shows a Skeleton.
  final bool skeleton;

  /// Whether the push leaves out what the line says.
  final bool dimmed;

  /// The small checkbox that creates the ref there, or its open place until the dry runs answer.
  final Widget? check;
  final (String, _Tone)? pill;

  /// The pill's tooltip and its command. The [check] says both to VoiceOver, with the pill.
  final ({String message, String? command})? pillTip;

  /// The texts that can take the pill's place; the line keeps room for the widest of them.
  final List<String> room;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle mono = ZsType.id.copyWith(fontSize: ZsType.fsSm);
    final PushLine? line = this.line;
    final TextStyle style = mono.copyWith(
      color: dimmed ? colors.textDim : _toneColor(colors, _actionTone(line?.kind)),
    );
    // As high a line as the ids': a pill that comes with the dry runs must not make the row taller.
    final TextStyle meta = ZsType.meta.copyWith(
      fontWeight: FontWeight.w500,
      fontVariations: const <FontVariation>[FontVariation.weight(500)],
    );
    return _Beside(
      check: check,
      before: several ? Text(remote, style: mono.copyWith(color: colors.textDim)) : null,
      line: Text.rich(
        TextSpan(
          children: line == null
              ? null
              : _lineSpans(
                  line,
                  remote: several ? null : remote,
                  skeleton: skeleton,
                  strings: context.l10n,
                  style: style,
                  colors: colors,
                ),
        ),
        style: style,
      ),
      after: switch (pill) {
        null => null,
        (final String label, final _Tone tone) => Text(
          label,
          style: meta.copyWith(color: _toneColor(colors, tone)),
        ),
      },
      afterTip: pillTip,
      room: <Text>[for (final String text in room) Text(text, style: meta)],
    );
  }
}

/// [line] between [before], after its [check], and [after], which stand on its first row. Where they leave less room than
/// the line's widest part needs, as beside a long remote name, [after] goes below the line, and [before] above it if it
/// alone takes too much. The place of [after] is as wide as the widest text of [room], and stays without it.
class _Beside extends StatelessWidget {
  const _Beside({
    required this.check,
    required this.before,
    required this.line,
    required this.after,
    required this.afterTip,
    required this.room,
  });

  final Widget? check;
  final Text? before;
  final Text line;
  final Text? after;
  final ({String message, String? command})? afterTip;
  final List<Text> room;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final Text? name = before;
      final Widget? start = name == null ? null : _RemoteName(check: check, name: name);
      final double place = _placeOf(context, <Text>[...room, ?after]);
      final Text? like = room.firstOrNull ?? after;
      final Widget? end = like == null ? null : _LineEnd(text: after, tip: afterTip, width: place, like: like);
      final double left = name == null ? 0 : _sizeOf(context, name).row + (check == null ? 0 : _checkPlace);
      final (:bool above, :bool below) = _breaksOf(box.maxWidth, _sizeOf(context, line).part, left, place);
      return _BrokenLine(above: above, below: below, start: start, line: line, end: end);
    },
  );
}

/// [line] in a row between [start] and [end]; the one that is [above] or [below] has a row of its own.
class _BrokenLine extends StatelessWidget {
  const _BrokenLine({
    required this.above,
    required this.below,
    required this.start,
    required this.line,
    required this.end,
  });

  final bool above;
  final bool below;
  final Widget? start;
  final Text line;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final Widget? end = this.end;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (above) ?start,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: _lineGap,
          children: <Widget>[
            if (!above) ?start,
            Expanded(child: line),
            if (!below) ?end,
          ],
        ),
        if (below && end != null) Align(alignment: AlignmentDirectional.centerEnd, child: end),
      ],
    );
  }
}

/// Between a line and what stands beside it.
const double _lineGap = 10;

/// What gets a row of its own in [width], above or below a line whose widest part is [part] wide: the [left] side, zero
/// for none, or the [right] one.
({bool above, bool below}) _breaksOf(double width, double part, double left, double right) {
  final double start = left == 0 ? 0 : left + _lineGap;
  final bool above = start + part > width;
  return (above: above, below: (above ? 0 : start) + part + _lineGap + right > width);
}

/// How wide the place of the widest of [texts] is. Rounded up: in a place a fraction of a pixel too narrow the text itself
/// would break.
double _placeOf(BuildContext context, List<Text> texts) =>
    texts.map((text) => _sizeOf(context, text).row).fold<double>(0, math.max).ceilToDouble();

/// The place of a second remote's check with its distance to the remote's name.
final double _checkPlace = ZsCheckboxSize.sm.side + 6;

/// The [name] of a remote before its line, after the [check] of a second remote.
class _RemoteName extends StatelessWidget {
  const _RemoteName({required this.check, required this.name});

  final Widget? check;
  final Text name;

  @override
  Widget build(BuildContext context) => check == null
      ? name
      : Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: _checkPlace,
              child: Padding(
                // Centres it on the name's row, which it must not make higher.
                padding: const EdgeInsets.only(top: 1),
                child: Align(alignment: AlignmentDirectional.topStart, heightFactor: 1, child: check),
              ),
            ),
            Flexible(child: name),
          ],
        );
}

/// The place of [width] at the right end of a line with its [text], whose [tip] a checkbox says to VoiceOver. Without a
/// text it is as high as one [like] it, as it can have a row of its own.
class _LineEnd extends StatelessWidget {
  const _LineEnd({required this.text, required this.tip, required this.width, required this.like});

  final Text? text;
  final ({String message, String? command})? tip;
  final double width;
  final Text like;

  @override
  Widget build(BuildContext context) {
    final Text? text = this.text;
    if (text == null) {
      return SizedBox(width: width, height: _sizeOf(context, like).height);
    }
    return SizedBox(
      width: width,
      child: Align(
        alignment: AlignmentDirectional.topEnd,
        heightFactor: 1,
        child: switch (tip) {
          null => text,
          (:final String message, :final String? command) => ExcludeSemantics(
            child: ZsTooltip(message: message, cmd: command, child: text),
          ),
        },
      ),
    );
  }
}

/// How wide and high [text] is in one row, and how wide its widest part is that no row breaks.
({double row, double part, double height}) _sizeOf(BuildContext context, Text text) {
  final painter = TextPainter(
    text: TextSpan(
      // The text engine takes an open direction for a word of its own; its place is as wide as "forward".
      text: (text.data ?? text.textSpan!.toPlainText()).replaceAll(
        String.fromCharCode(PlaceholderSpan.placeholderCodeUnit),
        PushActionKind.forward.name,
      ),
      style: DefaultTextStyle.of(context).style.merge(text.style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final ({double height, double part, double row}) size = (
    row: painter.width,
    part: painter.minIntrinsicWidth,
    height: painter.height,
  );
  painter.dispose();
  return size;
}

/// A note line under a row's name.
class _Sub extends StatelessWidget {
  const _Sub({required this.text, this.tone = _Tone.none, this.identifier});

  /// jj's refusal with its hint.
  _Sub.refusal(PushRefusal refusal, {this.identifier})
    : text = <String>[refusal.message, ?refusal.hint].join('\n'),
      tone = _Tone.warn;

  final String text;
  final _Tone tone;
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    child: JjMessageText(
      text,
      style: ZsType.body.copyWith(
        fontSize: ZsType.fsSm,
        height: 1.4,
        color: _toneColor(ZsColors.of(context), tone),
      ),
    ),
  );
}

/// A centred quiet sentence (DS push.css:66).
class _Quiet extends StatelessWidget {
  const _Quiet({required this.text, this.changeId, this.identifier});

  final String text;

  /// The change [text] names.
  final ZsChangeId? changeId;
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: _Sentence(
        text: text,
        changeId: changeId,
        textAlign: TextAlign.center,
        style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: ZsColors.of(context).textDim),
      ),
    ),
  );
}

/// [text] in [style], the id of [changeId] in it as jj shows it.
class _Sentence extends StatelessWidget {
  const _Sentence({required this.text, required this.changeId, required this.style, this.textAlign});

  final String text;
  final ZsChangeId? changeId;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text.rich(
    changeId?.within(
          text,
          ZsType.id.copyWith(fontSize: style.fontSize, color: style.color),
          strong: ZsColors.of(context).text,
        ) ??
        TextSpan(text: text),
    textAlign: textAlign,
    style: style,
  );
}

/// A note in the warn or error tone (DS push.css:60-65), announced.
class _Note extends StatelessWidget {
  const _Note({required this.text, this.tone = _NoteTone.warn, this.identifier, this.details, super.key});

  final String text;
  final _NoteTone tone;
  final String? identifier;

  /// Shown under [text], e.g. the commits the note is about.
  final Widget? details;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final error = tone == _NoteTone.error;
    return Semantics(
      identifier: identifier,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: error ? colors.remBg : colors.warnBg,
          borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 9,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: ZanshinIcon(
                  error ? ZI.alert : ZI.conflict,
                  size: ZsIconSize.md,
                  color: error ? colors.rem : colors.warn,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: <Widget>[
                    JjMessageText(
                      text,
                      style: ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1.45, color: colors.text),
                    ),
                    ?details,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
