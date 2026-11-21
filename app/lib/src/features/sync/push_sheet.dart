// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_ports.dart' show jjCommand, remoteBookmarkSymbol;
import '../shell/calm_controller.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'push_sheet_model.dart';
import 'remote_sync.dart';
import 'sync_model.dart';

/// Mounts the Push sheet of [sync] over the window while one is open (Story 11.8): a [ZsSheet] in the root overlay,
/// around [child] (the graph slot — not glass, so no glass mounts inside other glass). While it shows — its exit
/// included — it holds the shell's calm scrolling (I1), released when it closes or this host unmounts.
// WHY: the overlay and the calm hold of a shown sheet must end with this host, which is not keyed per project and
// follows the next project's sync; an owner above it would keep the hold after the host leaves the tree.
// ignore: inject_lints/avoid_stateful_widget
class PushSheetHost extends StatefulWidget {
  /// The host of [sync]'s sheet around [child].
  const PushSheetHost({required this.sync, required this.child, super.key});

  /// The open repository's sync.
  final SyncModel sync;

  /// What the host wraps.
  final Widget child;

  @override
  State<PushSheetHost> createState() => _PushSheetHostState();
}

class _PushSheetHostState extends State<PushSheetHost> {
  late final _host = _PushSheetHostController(widget.sync);

  @override
  void initState() {
    super.initState();
    _host.attach();
    // Catches up after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _host.update() : null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _host.follow(widget.sync, shell: ShellScope.maybeOf(context));
  }

  @override
  void didUpdateWidget(PushSheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _host.follow(widget.sync, shell: ShellScope.maybeOf(context));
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
        final PushSheetModel? sheet = _host.shown;
        return sheet == null
            ? const SizedBox.shrink()
            : Positioned.fill(
                child: PushSheet(model: sheet, onClosed: widget.sync.pushSheetClosed),
              );
      },
      child: child,
    ),
    child: widget.child,
  );
}

/// Follows the sync's open Push sheet: shows or hides it in the root overlay and holds the shell's calm scrolling while
/// it shows. Notifies when the shown sheet changes, so the host rebuilds its overlay child.
class _PushSheetHostController extends ChangeNotifier {
  _PushSheetHostController(this._sync);

  /// The overlay that shows the sheet.
  final portal = OverlayPortalController();

  /// The sheet the overlay shows, or null.
  PushSheetModel? shown;

  SyncModel _sync;

  /// The host's shell, which a shown sheet holds calm through.
  ShellController? _shell;
  CalmHold? _hold;

  /// Follows [next] instead, when the host gets another sync, and keeps the host's [shell].
  void follow(SyncModel next, {required ShellController? shell}) {
    _shell = shell;
    if (_sync != next) {
      _sync.removeListener(update);
      _sync = next;
      next.addListener(update);
      update();
    }
  }

  /// Starts following the sync.
  void attach() => _sync.addListener(update);

  /// Shows the sync's current sheet, or hides the overlay without one.
  void update() {
    final PushSheetModel? sheet = _sync.pushSheet;
    if (identical(sheet, shown)) {
      return;
    }
    shown = sheet;
    notifyListeners();
    if (sheet == null) {
      _hold?.release();
      _hold = null;
      portal.hide();
    } else {
      _hold ??= _shell?.openSurface();
      portal.show();
    }
  }

  @override
  void dispose() {
    _sync.removeListener(update);
    _hold?.release();
    super.dispose();
  }
}

/// The Push sheet (Story 11.8 item 7; DS components/push/PushDialog.{jsx,prompt.md}; push.css), over [model]: the
/// remote chips, the rows with their per-remote lines, the bulk choices, the change row, the notes, and the footer's
/// exact command with Cancel and the gold Push (Done after a partial push). Focus starts on Push; ↩ pushes except from
/// the name field (in done it is Done); Esc and Cancel cancel, not while pushing; a click beside it does nothing.
// WHY: Flutter needs a State for the sheet's FocusNodes, the name field's text controller and the scroll controller.
// ignore: inject_lints/avoid_stateful_widget
class PushSheet extends StatefulWidget {
  /// The sheet of [model]; [onClosed] runs once its exit ends.
  const PushSheet({required this.model, this.onClosed, super.key});

  /// The sheet's width (DS PushDialog.jsx:60).
  static const double width = 560;

  /// The sheet's state.
  final PushSheetModel model;

  /// Runs once the exit ends.
  final VoidCallback? onClosed;

  @override
  State<PushSheet> createState() => _PushSheetState();
}

class _PushSheetState extends State<PushSheet> {
  late final _sheet = _PushSheetController(widget.model);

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
      _sheet.showGeneratedName();
      final AppLocalizations strings = context.l10n;
      return ZsSheet(
        semanticLabel: strings.pushSheetTitle,
        onCancel: model.cancel,
        busy: model.phase == PushSheetPhase.pushing,
        closing: model.closing,
        onClosed: widget.onClosed,
        initialFocus: _sheet.push,
        width: PushSheet.width,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.enter): _sheet.enter,
            const SingleActivator(LogicalKeyboardKey.numpadEnter): _sheet.enter,
          },
          child: Semantics(
            identifier: 'push-sheet',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _Header(model: model),
                Flexible(
                  child: ZsScrollArea(
                    controller: _sheet.scroll,
                    child: SingleChildScrollView(
                      controller: _sheet.scroll,
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
                      child: _Body(model: model, name: _sheet.name, nameFocus: _sheet.nameFocus),
                    ),
                  ),
                ),
                _Footer(model: model, push: _sheet.push),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// What the sheet owns beside its model: the focus of Push and of the name field, the name field's text and the
/// scroll position.
class _PushSheetController {
  _PushSheetController(this.model);

  /// Push (or Done), where focus starts.
  final push = FocusNode(debugLabel: 'Push');

  /// The change row's bookmark name.
  final name = ZsTextEditingController();

  /// The focus of the name field.
  final nameFocus = FocusNode(debugLabel: 'Push bookmark name');

  /// The body's scroll position.
  final scroll = ScrollController();

  /// The sheet's state; the widget swaps it when it gets another one.
  PushSheetModel model;

  String? _generated;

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
    push.dispose();
    name.dispose();
    nameFocus.dispose();
    scroll.dispose();
  }
}

/// The title and the remote chips.
class _Header extends StatelessWidget {
  const _Header({required this.model});

  final PushSheetModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final ready = model.phase == PushSheetPhase.ready;
    Widget remoteChip(String remote) {
      final bool isDefault = model.defaultRemotes.contains(remote);
      return ZsTooltip(
        message: isDefault ? strings.pushSheetRemoteDefault : strings.pushSheetRemoteFlag,
        cmd: isDefault ? null : '--remote $remote', // l10n-ignore: jj flag
        child: ZsChip(
          label: remote,
          mono: true,
          size: ZsChipSize.sm,
          on: model.chosen.contains(remote),
          onChanged: ready ? (_) => model.toggleRemote(remote) : null,
          identifier: 'push-remote-$remote',
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      child: Row(
        spacing: 12,
        children: <Widget>[
          Text(
            strings.pushSheetTitle,
            style: ZsType.control.copyWith(
              fontSize: ZsType.fsLg,
              fontWeight: FontWeight.w600,
              fontVariations: const <FontVariation>[FontVariation.weight(600)],
              color: colors.text,
            ),
          ),
          const Spacer(),
          Text(
            strings.pushSheetTo,
            style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.textDim),
          ),
          Flexible(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: <Widget>[
                for (final String remote in model.remoteNames) remoteChip(remote),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The notes, the rows (or after pushing, the results), the change row and the quiet lines.
class _Body extends StatelessWidget {
  const _Body({required this.model, required this.name, required this.nameFocus});

  final PushSheetModel model;
  final ZsTextEditingController name;
  final FocusNode nameFocus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final done = model.phase == PushSheetPhase.done;
    final List<String> remotes = model.chosen;
    final bool hasTags = model.rows.any((key) => key.kind == PushRefKind.tag);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: <Widget>[
        if (model.planError case final ZanshinFfiException error)
          _Note(
            text: <String>[error.context ?? error.code, ...error.hints].join('\n'),
            tone: _NoteTone.error,
            identifier: 'push-plan-error',
          ),
        if (model.pushError case final ZanshinFfiException error)
          _Note(
            text: <String>[error.context ?? error.code, ...error.hints].join('\n'),
            tone: _NoteTone.error,
            identifier: 'push-error',
          ),
        if (done) _DoneNote(model: model),
        if (model.config.signOnPush)
          _Note(
            text: <String>[strings.pushSheetSigning, strings.pushHelpSigning].join('\n'),
            identifier: 'push-signing',
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 7,
          children: <Widget>[
            _SectionHeader(model: model, hasTags: hasTags, done: done),
            if (done)
              _List(
                children: <Widget>[
                  for (final PushRowKey key in _resultRows(model)) _ResultRow(model: model, row: key),
                ],
              )
            else if (model.rows.isNotEmpty)
              _List(
                children: <Widget>[for (final PushRowKey key in model.rows) _Row(model: model, row: key)],
              ),
          ],
        ),
        if (model.change != null && !done) _ChangeRow(model: model, name: name, nameFocus: nameFocus),
        if (!done && model.emptyRemotes.isNotEmpty)
          _Note(text: strings.pushSheetEmptyRemotes(model.emptyRemotes.join(', ')), identifier: 'push-empty-remotes'),
        if (!done && model.phase == PushSheetPhase.ready && model.empty && remotes.isNotEmpty)
          const _Quiet(text: 'Nothing changed.', identifier: 'push-nothing'), // l10n-ignore: jj's text
      ],
    );
  }
}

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
    final ready = model.phase == PushSheetPhase.ready;
    final String remotes = model.chosen.join(', ');
    final String? revset = model.config.gitPushRevset;
    Widget bulk(PushMode mode, String label, String tooltip, {String? cmd}) => ZsTooltip(
      message: tooltip,
      cmd: cmd,
      child: ZsChip(
        label: label,
        size: ZsChipSize.sm,
        on: model.mode == mode,
        onChanged: ready ? (_) => model.setMode(mode) : null,
        identifier: 'push-mode-${mode.name}',
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        spacing: 12,
        children: <Widget>[
          Expanded(
            child: Text(
              (hasTags ? strings.pushSheetBookmarksAndTags : strings.pushSheetBookmarks).toUpperCase(),
              style: ZsType.body.copyWith(
                fontSize: ZsType.fsSm,
                fontWeight: FontWeight.w600,
                fontVariations: const <FontVariation>[FontVariation.weight(600)],
                color: colors.textDim,
              ),
            ),
          ),
          if (!done)
            Wrap(
              spacing: 2,
              children: <Widget>[
                bulk(
                  PushMode.bare,
                  strings.pushSheetBare,
                  revset == null
                      ? strings.pushSheetBareTooltipNoRevset(remotes)
                      : strings.pushSheetBareTooltip(revset, remotes),
                ),
                bulk(
                  PushMode.tracked,
                  strings.pushSheetTracked,
                  strings.pushSheetTracked,
                  cmd: '--tracked',
                ), // l10n-ignore: jj flag
                bulk(PushMode.all, strings.pushSheetAll, strings.pushSheetAll, cmd: '--all'), // l10n-ignore: jj flag
                bulk(
                  PushMode.deleted,
                  strings.pushSheetDeleted,
                  strings.pushSheetDeleted,
                  cmd: '--deleted',
                ), // l10n-ignore: jj flag
              ],
            ),
        ],
      ),
    );
  }
}

/// One row to push: the checkbox, the name, the refusal or rejection lines, one line per remote and the inline chip.
class _Row extends StatelessWidget {
  const _Row({required this.model, required this.row});

  final PushSheetModel model;
  final PushRowKey row;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final bool sent = model.sent(row);
    final bool tickable = model.tickable(row);
    final bool ready = model.phase == PushSheetPhase.ready && model.fixing == null;
    final PushRemoteRefusal? explicit = model.explicitRefusalOf(row);
    final PushCommitRejection? rejection = model.rejectionOf(row);
    final bool multi = model.chosen.length > 1;
    // Story 11.22 (I3): why naming the row is refused shows in every mode; the mode's own skip (the same on every remote
    // it skips on) is a quieter line, only while ticking would still push the row.
    final bool refused = !sent && explicit != null;
    final String? skipRemote = model.chosen.where((remote) => model.skippedOn(row, remote) != null).firstOrNull;
    final PushRefusal? skipped = skipRemote == null ? null : model.skippedOn(row, skipRemote);
    final id = 'push-row-${row.kind.name}-${row.name}';
    final PushAllow? inlineAllow = !multi && rejection != null ? _inlineAllow(model, rejection) : null;
    final subs = <Widget>[
      if (refused)
        _Refused(
          model: model,
          row: row,
          refusal: explicit.refusal,
          remote: explicit.remote,
          identifier: '$id-refused',
        )
      else if (skipped != null && rejection == null)
        _Refused(
          model: model,
          row: row,
          refusal: skipped,
          remote: skipRemote!,
          identifier: '$id-skipped',
          skip: true,
        ),
      if (rejection != null)
        _Rejection(
          model: model,
          rejection: rejection,
          inline: !multi,
          identifier: '$id-help',
          spacing: 3,
          crossAxisAlignment: CrossAxisAlignment.stretch,
        ),
      if (model.fixErrorOf(row) case final String error)
        _Sub(text: error, tone: _Tone.error, identifier: '$id-fix-error'),
    ];
    return _RowShell(
      identifier: id,
      checkbox: ZsCheckbox(
        value: sent,
        label: row.kind == PushRefKind.tag ? '${strings.pushSheetTag} ${row.name}' : row.name,
        onChanged: ready && (sent || tickable) ? (_) => model.toggle(row) : null,
        disabledReason: explicit?.refusal.message ?? rejection?.message,
        identifier: '$id-check',
      ),
      name: _Name(name: row.name, tag: row.kind == PushRefKind.tag),
      subs: subs,
      lines: <Widget>[
        for (final String remote in model.chosen)
          _RemoteLine(
            remote: multi ? remote : null,
            ref: model.refOn(row, remote),
            pill: switch (model.refOn(row, remote)) {
              null => (strings.pushSheetNotSent, _Tone.none),
              _ when refused => (strings.pushSheetRefused, _Tone.warn),
              _ when model.skippedOn(row, remote) != null => (strings.pushSheetSkipped, _Tone.warn),
              _ => null,
            },
          ),
      ],
      trailing: inlineAllow == null ? null : _AllowChip(model: model, flag: inlineAllow, short: true),
    );
  }
}

/// A refusal's lines (Story 11.22): jj's text and hint verbatim — the warn line, or for the mode's [skip] the quiet
/// "tick it to push it anyway" line — then the plain explanation of its kind and, where jj's hint names a command,
/// the fix-it chip.
///
/// The lines sit in a column with the row's spacing, so they lay out as if they were the row's own lines.
class _Refused extends StatelessWidget {
  const _Refused({
    required this.model,
    required this.row,
    required this.refusal,
    required this.remote,
    required this.identifier,
    this.skip = false,
  });

  final PushSheetModel model;
  final PushRowKey row;
  final PushRefusal refusal;
  final String remote;
  final String identifier;
  final bool skip;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final _Fix? fix = _fixFor(strings, model, row, refusal.kind, remote);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: <Widget>[
        if (skip)
          _Sub(
            text: <String>[strings.pushSheetSkipTick(refusal.message), ?refusal.hint].join('\n'),
            identifier: identifier,
          )
        else
          _Sub.refusal(refusal, identifier: identifier),
        _Sub(text: _refusalHelp(strings, refusal.kind, row, remote), tone: _Tone.quiet, identifier: '$identifier-help'),
        if (fix != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                ZsTooltip(
                  message: fix.label,
                  cmd: fix.command,
                  child: ZsChip(
                    label: fix.label,
                    size: ZsChipSize.sm,
                    onChanged: model.phase == PushSheetPhase.ready && model.fixing == null ? (_) => fix.run() : null,
                    identifier: 'push-fix-${row.kind.name}-${row.name}',
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A fix-it chip's label, the command its tooltip shows, and what it runs.
typedef _Fix = ({String label, String command, VoidCallback run});

/// The fix-it for a refusal of [kind] on [remote] (Story 11.22; DS PushDialog.prompt.md "Help for Git switchers"):
/// Track for a non-tracking or new remote bookmark, Fetch for a conflicted remote ref, Push with --deleted for a deleted
/// ref the mode skips; none otherwise. Its tooltip is the command it runs.
_Fix? _fixFor(AppLocalizations strings, PushSheetModel model, PushRowKey row, PushRefusalKind kind, String remote) {
  final String symbol = remoteBookmarkSymbol(row.name, remote);
  final bookmark = row.kind == PushRefKind.bookmark;
  return switch (kind) {
    PushRefusalKind.remoteUntracked || PushRefusalKind.newRemote when bookmark => (
      label: strings.pushFixTrack(symbol),
      command: jjCommand(<String>['bookmark', 'track', symbol]), // l10n-ignore: jj command
      run: () => unawaited(model.track(row, symbol)),
    ),
    PushRefusalKind.remoteConflicted => (
      label: strings.pushFixFetch,
      command: jjCommand(<String>['git', 'fetch']), // l10n-ignore: jj command
      run: () => unawaited(model.fetchAndReplan(row)),
    ),
    PushRefusalKind.deleted when model.mode != PushMode.deleted => (
      label: strings.pushFixDeleted,
      command: jjCommand(<String>['git', 'push', '--deleted']), // l10n-ignore: jj command
      run: () => model.setMode(PushMode.deleted),
    ),
    _ => null,
  };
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
    final bool allowed = flags.every((flag) => flag != null && model.allowed.contains(flag));
    final open = <PushAllow>[
      for (final PushAllow? flag in flags)
        if (flag != null && !model.allowed.contains(flag)) flag,
    ];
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
        if (!hard && (open.length > 1 || (!inline && open.isNotEmpty)))
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[for (final PushAllow flag in open) _AllowChip(model: model, flag: flag, short: false)],
          ),
      ],
    );
  }
}

/// The flag of the one inline "Allow" chip, for a single allowable open reason; null without one.
PushAllow? _inlineAllow(PushSheetModel model, PushCommitRejection rejection) {
  final List<PushAllow?> flags = rejection.reasonKinds.map(PushAllow.of).toList();
  final open = <PushAllow?>[
    for (final PushAllow? flag in flags)
      if (flag == null || !model.allowed.contains(flag)) flag,
  ];
  if (open.length != 1 || open.single == null) {
    return null;
  }
  return open.single;
}

/// An "Allow" chip for [flag]: short inline, long under several reasons.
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
      message: long,
      cmd: flag.flag,
      child: ZsChip(
        label: short ? strings.pushSheetAllow : long,
        size: ZsChipSize.sm,
        onChanged: model.phase == PushSheetPhase.ready ? (on) => model.setAllow(flag, on) : null,
        identifier: 'push-allow-${flag.name}',
      ),
    );
  }
}

/// The row that pushes the change itself, under a generated or chosen bookmark name.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.model, required this.name, required this.nameFocus});

  final PushSheetModel model;
  final ZsTextEditingController name;
  final FocusNode nameFocus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final PushChangeTarget target = model.change!;
    final ready = model.phase == PushSheetPhase.ready;
    final PushCommitRejection? rejection = model.changeRejection;
    final String? refusal = model.changeRefusal;
    final PushAllow? inlineAllow = rejection == null ? null : _inlineAllow(model, rejection);
    final Widget? inline = inlineAllow == null ? null : _AllowChip(model: model, flag: inlineAllow, short: true);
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
                label: strings.pushSheetChange(target.rev),
                onChanged: ready && (model.changeOn || model.changeTickable) ? model.setChange : null,
                disabledReason: refusal ?? rejection?.message,
                identifier: 'push-change-check',
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 7,
                  children: <Widget>[
                    Row(
                      spacing: 10,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            strings.pushSheetChange(target.rev),
                            style: ZsType.body.copyWith(fontSize: ZsType.fsBase, color: colors.text),
                          ),
                        ),
                        ?inline,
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
                        error: model.changeOn && model.named ? model.checkError : null,
                        identifier: 'push-change-name',
                        onChanged: model.setName,
                      ),
                    ),
                    _Sub(text: model.named ? strings.pushSheetChangeNamed : strings.pushSheetChangeGenerated),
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

/// The rows a finished push reports, each pushed ref once, in the order of the result.
List<PushRowKey> _resultRows(PushSheetModel model) {
  final seen = <PushRowKey>{};
  return <PushRowKey>[
    for (final PushRemote remote in model.result?.remotes ?? const <PushRemote>[])
      for (final PushRef ref in remote.refs)
        if (ref.path == PushPath.push && seen.add((kind: ref.kind, name: ref.name))) (kind: ref.kind, name: ref.name),
  ];
}

/// One row of a finished push: what each remote did with the ref, and why it refused.
class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.model, required this.row});

  final PushSheetModel model;
  final PushRowKey row;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final List<PushRemote> remotes = model.result?.remotes ?? const <PushRemote>[];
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
      lines.add(_RemoteLine(remote: multi ? remote.name : null, ref: ref, pill: pill));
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

/// The note after a push: jj's failure, where it stopped, and whether the operation was recorded.
class _DoneNote extends StatelessWidget {
  const _DoneNote({required this.model});

  final PushSheetModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GitPushResult result = model.result!;
    final PushFailure? failure = result.failure;
    final PushRemote? stopped = result.remotes.where((remote) => remote.error != null).firstOrNull;
    final earlier = <String>[
      for (final PushRemote remote in result.remotes)
        if (remote.finished && remote != stopped) remote.name,
    ];
    final String text = <String>[
      ?failure?.message,
      ?failure?.hint,
      if (stopped != null && earlier.isEmpty) strings.pushSheetStoppedAtFirst(stopped.name),
      if (stopped != null && earlier.isNotEmpty) strings.pushSheetStoppedAt(stopped.name, earlier.join(', ')),
      if (stopped?.error case final String error) error,
      if (result.recorded) strings.pushSheetRecorded else strings.pushSheetNotRecorded,
    ].join('\n');
    return _Note(
      text: text,
      tone: stopped != null ? _NoteTone.error : _NoteTone.warn,
      identifier: 'push-done-note',
    );
  }
}

/// The exact command or the progress, the check line, and Cancel with Push (or Done after the push).
class _Footer extends StatelessWidget {
  const _Footer({required this.model, required this.push});

  final PushSheetModel model;

  /// The focus of Push or Done.
  final FocusNode push;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final PushSheetPhase phase = model.phase;
    final done = phase == PushSheetPhase.done;
    final pushing = phase == PushSheetPhase.pushing;
    final String? checkError = model.changeOn && model.named ? null : model.checkError;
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
            if (pushing)
              Column(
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
                    strings.pushSheetPushing(model.chosen.join(', ')),
                    style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.textMuted),
                  ),
                ],
              )
            else if (showCommand && model.phase != PushSheetPhase.loading)
              Semantics(
                label: strings.pushSheetCommand,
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
                      model.request.command,
                      key: const ValueKey<String>('push-command-text'),
                      style: ZsType.id.copyWith(color: colors.text, height: 1.55),
                    ),
                  ),
                ),
              ),
            if (checkError != null && !done) _Sub(text: checkError, tone: _Tone.error),
            Row(
              spacing: 8,
              children: <Widget>[
                Expanded(
                  child: Text(
                    done
                        ? strings.pushSheetRan
                        : model.checking || phase == PushSheetPhase.loading
                        ? strings.pushSheetChecking
                        : strings.pushSheetChecked,
                    style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
                  ),
                ),
                if (done)
                  ZsButton(
                    label: strings.pushSheetDone,
                    variant: ZsButtonVariant.primary,
                    size: ZsButtonSize.md,
                    focusNode: push,
                    identifier: 'push-done',
                    onPressed: model.done,
                  )
                else ...<Widget>[
                  ZsButton(
                    label: strings.pushSheetCancel,
                    size: ZsButtonSize.md,
                    identifier: 'push-cancel',
                    onPressed: pushing ? null : model.cancel,
                  ),
                  ZsButton(
                    label: strings.pushSheetPush,
                    variant: ZsButtonVariant.primary,
                    size: ZsButtonSize.md,
                    busy: pushing,
                    focusNode: push,
                    identifier: 'push-submit',
                    onPressed: model.canPush || pushing ? () => unawaited(model.push()) : null,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _Tone { quiet, add, warn, error, none }

enum _NoteTone { warn, error }

Color _toneColor(ZsColors colors, _Tone tone) => switch (tone) {
  _Tone.quiet => colors.textMuted,
  _Tone.add => colors.add,
  _Tone.warn => colors.warn,
  _Tone.error => colors.rem,
  _Tone.none => colors.textDim,
};

/// The plain explanation of a refusal of [kind] for [key] on [remote] (Story 11.22): chosen by the bridge's kind,
/// never by jj's text.
String _refusalHelp(AppLocalizations strings, PushRefusalKind kind, PushRowKey key, String remote) {
  final tag = key.kind == PushRefKind.tag;
  return switch (kind) {
    PushRefusalKind.localConflicted => strings.pushHelpLocalConflicted(key.name),
    PushRefusalKind.remoteConflicted => strings.pushHelpRemoteConflicted(key.name, remote),
    PushRefusalKind.remoteUntracked when tag => strings.pushHelpRemoteUntrackedTag(key.name, remote),
    PushRefusalKind.remoteUntracked => strings.pushHelpRemoteUntracked(
      key.name,
      remote,
      remoteBookmarkSymbol(key.name, remote),
    ),
    PushRefusalKind.newRemote when tag => strings.pushHelpNewRemoteTag(remote),
    PushRefusalKind.newRemote => strings.pushHelpNewRemote(remoteBookmarkSymbol(key.name, remote)),
    PushRefusalKind.deleted => strings.pushHelpDeleted(key.name),
  };
}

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

/// jj's [action] verbatim, with the change id (its unique prefix bold) inserted before each 12-hex commit id of
/// [ref]'s `before` / `after` and that commit id dimmed (Story 11.22); a side without its change id stays as it is.
List<InlineSpan> _actionSpans(String action, PushRef ref, TextStyle style, ZsColors colors) {
  final spans = <InlineSpan>[];
  var rest = action;
  for (final (String? commit, String? change, int prefix) in <(String?, String?, int)>[
    (ref.before, ref.beforeChangeId, ref.beforeChangePrefixLen),
    (ref.after, ref.afterChangeId, ref.afterChangePrefixLen),
  ]) {
    if (commit == null || change == null || commit.length < 12) {
      continue;
    }
    final String short = commit.substring(0, 12);
    final int at = rest.indexOf(short);
    if (at < 0) {
      continue;
    }
    final String shown = change.substring(0, math.min(change.length, math.max(prefix, 8)));
    final int bold = math.min(prefix, shown.length);
    spans.addAll(<InlineSpan>[
      TextSpan(text: rest.substring(0, at)),
      TextSpan(
        text: shown.substring(0, bold),
        style: style.copyWith(
          fontWeight: FontWeight.w600,
          fontVariations: const <FontVariation>[FontVariation.weight(600)],
        ),
      ),
      TextSpan(text: '${shown.substring(bold)} '),
      TextSpan(
        text: short,
        style: style.copyWith(color: colors.textDim),
      ),
    ]);
    rest = rest.substring(at + short.length);
  }
  spans.add(TextSpan(text: rest));
  return spans;
}

/// The tone of jj's dry-run words: add green, forward quiet, backward, sideways and delete warn.
_Tone _actionTone(String action) {
  if (action.startsWith('add')) {
    return _Tone.add;
  }
  if (action.startsWith('move forward')) {
    return _Tone.quiet;
  }
  return _Tone.warn;
}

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

/// One row: the checkbox, the name with its notes, one line per remote, and an inline chip at the end.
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
      // `.zs-push-row.is-multi` at the density: half the step above and below (DS density.css .zs-push-row.is-multi).
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7 + ZsMetrics.of(context).rowStep / 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: <Widget>[
          Padding(padding: const EdgeInsets.only(top: 2), child: checkbox),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 3,
              children: <Widget>[
                Row(
                  spacing: 10,
                  children: <Widget>[
                    Expanded(child: name),
                    ?trailing,
                  ],
                ),
                ...subs,
                ...lines,
              ],
            ),
          ),
        ],
      ),
    ),
  );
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

/// One remote's line under a row: the remote (with several), jj's words for the move, and a pill.
class _RemoteLine extends StatelessWidget {
  const _RemoteLine({required this.remote, required this.ref, this.pill});

  final String? remote;
  final PushRef? ref;
  final (String, _Tone)? pill;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? action = ref?.action;
    final TextStyle mono = ZsType.id.copyWith(fontSize: ZsType.fsSm);
    final TextStyle style = mono.copyWith(
      color: action == null ? colors.textDim : _toneColor(colors, _actionTone(action)),
    );
    final PushRef? row = ref;
    final (String, _Tone)? pill = this.pill;
    return Row(
      spacing: 10,
      children: <Widget>[
        if (remote case final String remote) Text(remote, style: mono.copyWith(color: colors.textDim)),
        Expanded(
          child: Text.rich(
            TextSpan(children: action == null || row == null ? null : _actionSpans(action, row, style, colors)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (pill != null)
          Text(
            pill.$1,
            style: ZsType.body.copyWith(
              fontSize: ZsType.fsSm,
              fontWeight: FontWeight.w500,
              color: _toneColor(colors, pill.$2),
            ),
          ),
      ],
    );
  }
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
    child: Text(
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
  const _Quiet({required this.text, this.identifier});

  final String text;
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: ZsColors.of(context).textDim),
      ),
    ),
  );
}

/// A note in the warn or error tone (DS push.css:60-65), announced.
class _Note extends StatelessWidget {
  const _Note({required this.text, this.tone = _NoteTone.warn, this.identifier});

  final String text;
  final _NoteTone tone;
  final String? identifier;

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
                child: Text(
                  text,
                  style: ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1.45, color: colors.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
