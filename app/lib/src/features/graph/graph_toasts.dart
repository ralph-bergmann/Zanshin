// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffWhitespaceSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_ref.dart';
import '../shell/shell_toasts.dart';
import 'graph_actions.dart';
import 'graph_change_id.dart';
import 'graph_drag.dart';
import 'graph_inspector.dart' show InspectorPicksCleared, InspectorViewModel;
import 'graph_layout.dart';
import 'graph_outcome_names.dart' show graphFullChangeId, graphFullCommitId;
import 'graph_view_model.dart';

/// The graph's toasts: every published [GraphViewModel.outcome] that toasts per [graphOutcomeEntry], and each new
/// stale-recovery result or failure of [GraphViewModel.updateStale], shown through [toasts]. With an [inspector], also
/// each whitespace-mode switch that cleared its picks ([InspectorViewModel.picksCleared]), with Undo while the
/// inspector still offers it; the toast goes with the offer. `ProjectModule.graphToasts` provides it for the project
/// window; what a verb still running at [dispose] ends with joins the project's messages.
class GraphToasts {
  /// The toasts of [model], and of [inspector] when given, in [toasts].
  GraphToasts(this.model, this.toasts, {this._inspector})
    : _recovery = model.lastStaleRecovery,
      _failure = model.staleUpdateError {
    model.outcome.addListener(_outcome);
    model.staleUpdated.addListener(_staleUpdated);
    inspector?.picksCleared.addListener(_picksCleared);
  }

  /// The graph's view model.
  final GraphViewModel model;

  /// The project's toasts, which end the messages' actions when the project is left.
  final ShellToasts toasts;

  InspectorViewModel? _inspector;

  StaleRecovery? _recovery;
  ZanshinFfiException? _failure;

  // The toast of the last switch that cleared picks, while it may still show.
  ShellToastEntry? _cleared;

  var _disposed = false;

  /// The inspector of [model]'s selection; null for none, and once the project was left: the kept messages reach this
  /// object, and must not keep the inspector's diffs.
  InspectorViewModel? get inspector => _inspector;

  /// The project was left: from now on only a verb that still runs reports, without a toast.
  void dispose() {
    _disposed = true;
    inspector?.picksCleared.removeListener(_picksCleared);
    _inspector = null;
  }

  void _outcome() {
    final GraphOutcome? outcome = model.outcome.value;
    final ShellToastEntry? entry = outcome == null ? null : graphOutcomeEntry(outcome, model: model, toasts: toasts);
    if (entry != null) {
      _show(entry);
    }
  }

  void _show(ShellToastEntry entry) => toasts.show(entry, live: !_disposed);

  void _staleUpdated() {
    final StaleRecovery? recovery = model.lastStaleRecovery;
    if (!identical(recovery, _recovery)) {
      _recovery = recovery;
      if (recovery != null) {
        _show(_staleResultEntry(recovery));
      }
    }
    final ZanshinFfiException? failure = model.staleUpdateError;
    if (!identical(failure, _failure)) {
      _failure = failure;
      if (failure != null) {
        _show(_staleFailureEntry(failure));
      }
    }
  }

  // A new switch replaces the toast of the one before; none reported takes it away.
  void _picksCleared() {
    if (_cleared case final ShellToastEntry old) {
      toasts.hide(old);
      _cleared = null;
    }
    if (inspector?.picksCleared.value case final InspectorPicksCleared cleared) {
      final ShellToastEntry entry = _picksClearedEntry(cleared);
      _cleared = entry;
      toasts.show(entry);
    }
  }

  /// A plain toast that the switch to [cleared]'s mode cleared the picks, with Undo while the inspector offers it.
  ShellToastEntry _picksClearedEntry(InspectorPicksCleared cleared) => ShellToastEntry(
    tone: ZsToastTone.success,
    listenable: inspector?.picksCleared,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      return ZsToast(
        message: TextSpan(
          text: cleared.to == DiffWhitespaceSetting.showAll
              ? strings.toastPicksClearedShowing
              : strings.toastPicksClearedIgnoring,
        ),
        actions: <ZsToastAction>[
          if (identical(inspector?.picksCleared.value, cleared))
            ZsToastAction(
              label: strings.toastUndo,
              tooltip: strings.tipUndoPicksCleared,
              identifier: 'inspector-picks-toast-undo',
              onPressed: () {
                dismiss();
                inspector?.undoClearedPicks();
              },
            ),
        ],
        onDismiss: dismiss,
        identifier: 'inspector-picks-toast',
      );
    },
  );

  ShellToastEntry _staleResultEntry(StaleRecovery recovery) => ShellToastEntry(
    tone: ZsToastTone.success,
    warned: recovery.warnings.isNotEmpty,
    build: (context, dismiss) {
      final ZsColors colors = ZsColors.of(context);
      // jj's `short_commit_hash`: 12 hex digits.
      final String commit = _shortCommit(recovery.commitId ?? '');
      // jj's own sentences (`cli_util.rs:678`, `:723`, `:1557` @ v0.46.0).
      final InlineSpan text = switch (recovery.outcome) {
        StaleRecoveryOutcome.notStale => const TextSpan(
          text: 'Attempted recovery, but the working copy is not stale.', // l10n-ignore: jj's text
        ),
        StaleRecoveryOutcome.updated => TextSpan(
          children: <InlineSpan>[
            const TextSpan(text: 'Updated working copy to fresh commit '), // l10n-ignore: jj's text
            toastMono(colors, commit),
          ],
        ),
        StaleRecoveryOutcome.recovered => TextSpan(
          children: <InlineSpan>[
            const TextSpan(text: 'Created and checked out recovery commit '), // l10n-ignore: jj's text
            toastMono(colors, commit),
          ],
        ),
      };
      final (:int maxLines, :InlineSpan? lead) = toastLines(text, recovery.warnings);
      return ZsToast(
        message: toastWithWarnings(colors, text, recovery.warnings),
        maxLines: maxLines,
        lead: lead,
        onDismiss: dismiss,
        identifier: 'graph-toast',
      );
    },
  );

  ShellToastEntry _staleFailureEntry(ZanshinFfiException failure) => ShellToastEntry(
    tone: ZsToastTone.error,
    kind: ShellToastKind.graphStaleFailure,
    // The list keeps the message: on a fresh working copy its Retry would only end the last operation's Undo.
    listenable: model,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      return ZsToast(
        tone: ZsToastTone.error,
        message: toastSpan(strings.toastStaleUpdateFailed(toastSlot(0)), <InlineSpan>[_refusal(context, failure)]),
        maxLines: toastMostLines,
        actions: <ZsToastAction>[
          if (model.stale != null && !model.staleUpdating)
            ZsToastAction(
              label: strings.toastRetry,
              tooltip: strings.tipUpdateStale,
              cmd: 'jj workspace update-stale', // l10n-ignore: jj command
              identifier: 'graph-toast-retry',
              onPressed: () {
                dismiss();
                unawaited(model.updateStale());
              },
            ),
        ],
        onDismiss: dismiss,
        identifier: 'graph-toast',
      );
    },
  );
}

/// The toast for [outcome], or null when it shows none (Story 10.23 item 2; the I/O matrix): a success says what it did
/// in the past tense, with Undo while it is [GraphViewModel.undoable] (Redo while [GraphViewModel.redoable]) and its
/// warnings as warn clauses; `new`, `edit` and `describe` toast only their warnings; a refusal shows jj's message in
/// the warn tone, a stale working copy's none (the stale notice is that surface), a composer run's (commit / split)
/// none while its change is still selected (the composer shows it). A commit has the name [GraphOutcome.names] gives it,
/// else the one [GraphViewModel.layout] does.
ShellToastEntry? graphOutcomeEntry(GraphOutcome outcome, {required GraphViewModel model, required ShellToasts toasts}) {
  final ZanshinFfiException? error = outcome.error;
  if (error != null) {
    return _refusalEntry(outcome, error, model);
  }
  final List<ZanshinWarning> warnings = outcome.warnings;
  final GraphAction action = outcome.action;
  // A new change on two or more parents is a drop's New merge change (Story 10.10): it says so.
  final bool silent =
      (action is GraphNew && action.parents.length < 2) || action is GraphEdit || action is GraphDescribe;
  if (silent) {
    return _warningsEntry(warnings);
  }
  return _successEntry(outcome, action, warnings, model: model, toasts: toasts);
}

/// The warn toast when a confirmed verb (a delete or rename sheet's) ran nothing: the working copy is stale, [graph]'s
/// load failed, or another action runs.
ShellToastEntry nothingRanToast(GraphViewModel graph) {
  // Read now: the toast keeps its reason when the graph recovers while it shows.
  final stale = graph.stale != null;
  final failed = graph.error != null;
  return ShellToastEntry(
    tone: ZsToastTone.warn,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      final String reason = stale
          ? strings.staleTitle
          : failed
          ? strings.graphLoadFailed
          : strings.bookmarksBusy;
      return ZsToast(
        tone: ZsToastTone.warn,
        message: TextSpan(text: strings.toastNothingRan(reason)),
        onDismiss: dismiss,
        identifier: 'graph-toast',
      );
    },
  );
}

/// The warn toast of jj's refusal [error].
ShellToastEntry refusalToast(ZanshinFfiException error) => ShellToastEntry(
  tone: ZsToastTone.warn,
  build: (context, dismiss) => ZsToast(
    tone: ZsToastTone.warn,
    message: _refusal(context, error),
    // A refusal without a line break can still be wider than the toast.
    maxLines: toastMostLines,
    onDismiss: dismiss,
    identifier: 'graph-toast',
  ),
);

/// The warn toast when "Ignore…" finds no ignore file that jj reads.
ShellToastEntry noIgnoreFileToast() => ShellToastEntry(
  tone: ZsToastTone.warn,
  build: (context, dismiss) => ZsToast(
    tone: ZsToastTone.warn,
    message: TextSpan(text: context.l10n.toastNoIgnoreFile),
    maxLines: toastMostLines,
    onDismiss: dismiss,
    identifier: 'graph-toast',
  ),
);

/// The warn toast of jj's refusal [error] of [outcome], or null when the stale notice, the composer or the ignore dialog
/// shows it.
ShellToastEntry? _refusalEntry(GraphOutcome outcome, ZanshinFfiException error, GraphViewModel model) {
  // The ignore dialog stays open with the refusal, until the project is left: the closed model has no layout.
  if (outcome.action is GraphIgnore && model.layout != null) {
    return null;
  }
  // The composer shows its own refusals — only while its change is still selected.
  final String? composed = switch (outcome.action) {
    // A dropped split ([GraphSplit.what]) is no composer run: its refusal is toasted.
    GraphCommit(:final String id) || GraphSplit(:final String id, what: null) => id,
    _ => null,
  };
  if (error.code == 'jj.stale_working_copy' || (composed != null && composed == model.selected)) {
    return null;
  }
  return refusalToast(error);
}

/// The warn toast of a silent verb's [warnings], or null when it has none.
ShellToastEntry? _warningsEntry(List<ZanshinWarning> warnings) {
  if (warnings.isEmpty) {
    return null;
  }
  return ShellToastEntry(
    tone: ZsToastTone.warn,
    warned: true,
    build: (context, dismiss) => ZsToast(
      tone: ZsToastTone.warn,
      message: toastWithWarnings(ZsColors.of(context), null, warnings),
      maxLines: toastMostLines,
      onDismiss: dismiss,
      identifier: 'graph-toast',
    ),
  );
}

/// The success toast of [outcome] of [action]: what it did, its [warnings], and Undo or Redo while it may.
ShellToastEntry _successEntry(
  GraphOutcome outcome,
  GraphAction action,
  List<ZanshinWarning> warnings, {
  required GraphViewModel model,
  required ShellToasts toasts,
}) => ShellToastEntry(
  tone: ZsToastTone.success,
  warned: warnings.isNotEmpty,
  listenable: model,
  build: (context, dismiss) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    // A verb that wrote no operation says so in the CLI's words for that verb; an ignore wrote its rule.
    final InlineSpan text = outcome.undoable || action is GraphUndo || action is GraphRedo || action is GraphIgnore
        ? _text(strings, colors, outcome, model.layout)
        : _noOpText(strings, colors, outcome, model.layout);
    final (:int maxLines, :InlineSpan? lead) = _successLines(action, text, warnings);
    return ZsToast(
      message: toastWithWarnings(colors, text, warnings),
      maxLines: maxLines,
      lead: lead,
      actions: <ZsToastAction>[
        if (identical(model.undoable, outcome))
          ZsToastAction(
            label: strings.toastUndo,
            tooltip: strings.tipUndo,
            cmd: 'jj undo', // l10n-ignore: jj command
            identifier: 'graph-toast-undo',
            onPressed: () {
              dismiss();
              unawaited(_guarded(model.undoLast, toasts, (strings) => strings.toastNothingUndone));
            },
          ),
        if (identical(model.redoable, outcome))
          ZsToastAction(
            label: strings.toastRedo,
            tooltip: strings.tipRedo,
            cmd: 'jj redo', // l10n-ignore: jj command
            identifier: 'graph-toast-redo',
            onPressed: () {
              dismiss();
              unawaited(_guarded(model.redoLast, toasts, (strings) => strings.toastNothingRedone));
            },
          ),
      ],
      onDismiss: dismiss,
      identifier: 'graph-toast',
    );
  },
);

/// The lines the success toast of [action] shows of its [text] and [warnings], as [toastLines] gives them.
({int maxLines, InlineSpan? lead}) _successLines(
  GraphAction action,
  InlineSpan text,
  List<ZanshinWarning> warnings,
) {
  // Only these put the CLI's lines in their text; another verb's may hold a command whose message has several.
  final bool cliLines = action is GraphAbandon || action is GraphRebase || action is GraphOpRestore;
  return cliLines && text.toPlainText().contains('\n')
      ? (maxLines: toastMostLines, lead: null)
      : toastLines(text, warnings);
}

/// jj's refusal [error] as a toast shows it: its text — a multi-line one (a caret diagram) in mono, so its
/// columns line up — then its hints, one per line. A line break at the text's end goes: it would show as an empty line
/// before the hints.
InlineSpan _refusal(BuildContext context, ZanshinFfiException error) {
  final String? detail = error.context?.trimRight();
  final String text = error.code == 'jj.change_not_found' && detail != null
      ? context.l10n.toastRevisionNotFound(detail)
      : detail ?? error.code;
  return TextSpan(
    children: <InlineSpan>[
      TextSpan(
        text: text,
        style: text.contains('\n') ? ZsType.id.copyWith(color: ZsColors.of(context).text) : null,
      ),
      for (final String hint in error.hints) TextSpan(text: '\n$hint'), // l10n-ignore: jj's hint, verbatim
    ],
  );
}

/// Undo or redo through [run]; when another operation came after Zanshin's, the warn toast says nothing happened
/// ([message]).
Future<void> _guarded(
  AsyncValueGetter<GraphActionResult> run,
  ShellToasts toasts,
  LocalizedText message,
) async {
  final GraphActionResult result = await run();
  if (result is GraphActionDisabled && result.reason == GraphDisabledReason.foreignOperation) {
    toasts.show(
      ShellToastEntry(
        tone: ZsToastTone.warn,
        build: (context, dismiss) => ZsToast(
          tone: ZsToastTone.warn,
          message: TextSpan(text: message(context.l10n)),
          onDismiss: dismiss,
          identifier: 'graph-toast',
        ),
      ),
    );
  }
}

/// The CLI's status line when `tx.finish` writes no operation (v0.48.0 `cli/src/cli_util.rs:1283`).
const _nothingChanged = 'Nothing changed.'; // l10n-ignore: jj's own words

/// The CLI's words when a verb writes no operation, by action type, read from `../jj` at v0.48.0; a verb not listed
/// says [_nothingChanged] (squash, absorb, restore, diffedit, bookmark track and untrack, tag set, track and untrack).
/// The pin-bump steps of project-context.md check this table at each new tag.
const _noOpWords = <Type, String>{
  GraphAbandon: 'No revisions to abandon.', // l10n-ignore: jj's own words (abandon.rs:109)
  GraphRevert: 'No revisions to revert.', // l10n-ignore: jj's own words (revert.rs:112)
  GraphDuplicate: 'No revisions to duplicate.', // l10n-ignore: jj's own words (duplicate.rs:121)
  GraphBookmarkDelete: 'No bookmarks to delete.', // l10n-ignore: jj's own words (bookmark/delete.rs:65)
  GraphBookmarkMove: 'No bookmarks to update.', // l10n-ignore: jj's own words (bookmark/move.rs:120)
  GraphBookmarkForget: 'No bookmarks to forget.', // l10n-ignore: jj's own words (bookmark/forget.rs:71)
  GraphTagDelete: 'No tags to delete.', // l10n-ignore: jj's own words (tag/delete.rs:55)
};

/// What [outcome]'s verb says when it wrote no operation: its [_skipped] line or op restore's target line
/// (operation/restore.rs:62 @ v0.48.0) comes before the verb's words.
InlineSpan _noOpText(AppLocalizations strings, ZsColors colors, GraphOutcome outcome, GraphLayout? layout) {
  final GraphAction action = outcome.action;
  final InlineSpan? first = action is GraphOpRestore ? _text(strings, colors, outcome, layout) : _skipped(outcome);
  final String words = _noOpWords[action.runtimeType] ?? _nothingChanged;
  return _lines(first, TextSpan(text: words));
}

/// The CLI's line for the commits [outcome]'s verb left alone, printed before what it did: a rebase's already in place
/// (`print_move_commits_stats`, rebase.rs:630-635 @ v0.48.0), an abandon's already hidden (abandon.rs:99-105). Null
/// for none.
InlineSpan? _skipped(GraphOutcome outcome) {
  final MutationResult? result = outcome.result;
  final int inPlace = result?.skippedRebases ?? 0;
  final int hidden = result?.skippedHidden ?? 0;
  return switch (outcome.action) {
    GraphRebase() when inPlace > 0 => TextSpan(
      text: 'Skipped rebase of $inPlace commits that were already in place.', // l10n-ignore: jj's own words
    ),
    GraphAbandon() when hidden > 0 => TextSpan(
      text: 'Skipping $hidden revisions that are already hidden.', // l10n-ignore: jj's own words
    ),
    _ => null,
  };
}

/// [first] on a line before [rest], or [rest] alone.
InlineSpan _lines(InlineSpan? first, InlineSpan rest) => TextSpan(
  children: <InlineSpan>[
    if (first != null) ...<InlineSpan>[first, const TextSpan(text: '\n')], // l10n-ignore: the CLI's line break
    rest,
  ],
);

/// What [outcome]'s verb did, from its action's fields and jj's result.
// WHY: exhaustive switch over a sealed type: one case per subtype keeps the compile-time check.
// ignore: extra_lints/avoid_high_cyclomatic_complexity
InlineSpan _text(AppLocalizations strings, ZsColors colors, GraphOutcome outcome, GraphLayout? layout) {
  final text = _OutcomeText(strings, colors, outcome, layout);
  final _ToastText? said = switch (outcome.action) {
    GraphAbandon() ||
    GraphRevert() ||
    GraphAbsorb() ||
    GraphRebase() ||
    GraphDuplicate() ||
    GraphCommit() ||
    GraphRestore() => text.changeVerb(),
    // GraphNew answers null with one parent.
    GraphSquash() || GraphSplit() || GraphNew() => text.squashSplitNewVerb(),
    GraphBookmarkCreate() ||
    GraphBookmarkDelete() ||
    GraphBookmarkMove() ||
    GraphBookmarkRename() ||
    GraphBookmarkTrack() ||
    GraphBookmarkUntrack() ||
    GraphBookmarkForget() => text.bookmarkVerb(),
    GraphTagSet() || GraphTagDelete() || GraphTagTrack() || GraphTagUntrack() => text.tagVerb(),
    GraphIgnore(:final String rule, :final List<String> untrack) => text.ignored(rule, untrack.length),
    GraphUndo() || GraphRedo() || GraphOpRestore() => text.opVerb(),
    // Never an outcome's own action, only what a GraphUndo undid.
    GraphEdit() || GraphDescribe() || GraphLoggedOperation() => null,
  };
  return _lines(_skipped(outcome), said == null ? const TextSpan() : toastSpan(said.message, said.parts));
}

/// A toast's message with its slots, and the spans that fill them.
typedef _ToastText = ({String message, List<InlineSpan> parts});

/// What [outcome]'s verb did, one verb family per method, from its action's fields and jj's result.
class _OutcomeText {
  _OutcomeText(this.strings, this.colors, this.outcome, this.layout);

  final AppLocalizations strings;
  final ZsColors colors;
  final GraphOutcome outcome;
  final GraphLayout? layout;
  final String s0 = toastSlot(0);
  final String s1 = toastSlot(1);

  MutationResult? get result => outcome.result;
  List<String> get born => outcome.born;
  List<String> get flash => outcome.flash;

  InlineSpan id(String id) {
    // A verb run as `@` from a divergent working-copy card names that card.
    final String key = id == graphWorkingCopySymbol ? outcome.workingCopyKey ?? id : id;
    final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textMuted);
    return switch (nameOf(key)) {
      final ZsChangeId name => name.span(style, strong: colors.text),
      null when _commitIdKey.hasMatch(key) => TextSpan(text: _shortCommit(key), style: style),
      null => ZsChangeId(key).span(style, strong: colors.text),
    };
  }

  /// What the outcome calls the commit [key], else what the graph shows now; null when neither knows it.
  ZsChangeId? nameOf(String key) =>
      outcome.nameOf(key) ??
      switch (layout?.indexOfKey(key)) {
        final int node => graphChangeId(layout!, node),
        null => null,
      };

  /// [command] (an op log entry's, which names full ids) with each full id as the graph shows the commit. A change id
  /// in it names its change, so it gets no `/n`; a commit id nobody knows stays its first 12 digits.
  String shortIds(String command) => command
      .replaceAllMapped(graphFullChangeId, (match) {
        final String id = match[0]!;
        return ZsChangeId(id, prefix: nameOf(id)?.prefix ?? 0).short();
      })
      .replaceAllMapped(graphFullCommitId, (match) => nameOf(match[0]!)?.short() ?? _shortCommit(match[0]!));

  InlineSpan ids(List<String> changeIds) => toastList(strings, <InlineSpan>[for (final String c in changeIds) id(c)]);

  InlineSpan names(RefKind kind, List<String> refs) =>
      toastList(strings, <InlineSpan>[for (final String n in refs) name(kind, n)]);

  /// The local ref [name], or the one on [remote].
  InlineSpan name(RefKind kind, String name, {String? remote}) =>
      toastMono(colors, shownRefName(name, remote), ref: ShellRef(kind, name, remote: remote));

  InlineSpan target(String? changeId) =>
      changeId == null ? toastMono(colors, '@') : id(changeId); // l10n-ignore: jj's symbol

  /// Abandon, revert, absorb, rebase, duplicate, commit and restore; null for another action.
  _ToastText? changeVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphAbandon(ids: final List<String> targets):
        // Which of the targets were hidden only jj knows.
        final bool skipped = (result?.skippedHidden ?? 0) > 0;
        message = strings.toastAbandoned(s0);
        parts = <InlineSpan>[ids(skipped ? result!.abandonedChangeIds : targets)];
      case GraphRevert(id: final String reverted):
        final String? inverse = born.firstOrNull;
        message = inverse == null ? strings.toastRevertedAlone(s0) : strings.toastReverted(s0, s1);
        parts = <InlineSpan>[id(reverted), ?(inverse == null ? null : id(inverse))];
      case GraphAbsorb(id: final String source):
        // The flash is the changes the hunks went into.
        message = strings.toastAbsorbed(flash.length, s0);
        parts = <InlineSpan>[id(source)];
      case GraphRebase(
        :final List<String> source,
        :final List<String> revisions,
        :final List<String> onto,
        :final List<String> insertAfter,
        :final List<String> insertBefore,
      ):
        message = insertAfter.isNotEmpty
            ? strings.toastRebasedAfter(s0, s1)
            : insertBefore.isNotEmpty
            ? strings.toastRebasedBefore(s0, s1)
            : strings.toastRebasedOnto(s0, s1);
        parts = <InlineSpan>[
          ids(<String>[...source, ...revisions]),
          ids(<String>[...onto, ...insertAfter, ...insertBefore]),
        ];
      case GraphDuplicate(:final List<String> revisions, :final List<String> onto):
        message = strings.toastDuplicated(s0, s1);
        parts = <InlineSpan>[ids(revisions), ids(onto)];
      case GraphCommit(id: final String committed, message: final List<String> paragraphs):
        final String subject = (paragraphs.firstOrNull ?? '').split('\n').first;
        message = subject.isEmpty ? strings.toastCommittedAlone(s0) : strings.toastCommitted(s0, s1);
        parts = <InlineSpan>[id(committed), TextSpan(text: subject)];
      case GraphRestore(:final GraphDiffWhat what, :final String? changesIn):
        message = strings.toastDiscarded(s0, s1);
        parts = <InlineSpan>[TextSpan(text: graphDiffLabel(strings, what)), target(changesIn)];
      default:
        return null;
    }
    return (message: message, parts: parts);
  }

  /// Squash, split and new; null for another action. Each of them has two cases whose order matters, so the cases of
  /// one type stay together, in their order.
  _ToastText? squashSplitNewVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphSquash(:final GraphDiffWhat what, :final String? into):
        // Dragged files or hunks.
        message = strings.toastMovedInto(s0, s1);
        parts = <InlineSpan>[TextSpan(text: graphDiffLabel(strings, what)), target(into)];
      case GraphSplit(:final GraphDiffWhat what, :final List<String> insertAfter, :final List<String> insertBefore):
        message = insertAfter.isNotEmpty ? strings.toastMovedNewAfter(s0, s1) : strings.toastMovedNewBefore(s0, s1);
        parts = <InlineSpan>[
          TextSpan(text: graphDiffLabel(strings, what)),
          ids(<String>[...insertAfter, ...insertBefore]),
        ];
      case GraphSquash(:final String? revision, :final List<String> from, into: null)
          when from.isEmpty && flash.isEmpty:
        // `-r`'s parent is not shown: no card to name.
        message = strings.toastSquashedIntoParent(s0);
        parts = <InlineSpan>[squashSource(revision, from)];
      case GraphSquash(:final String? revision, :final List<String> from):
        message = strings.toastSquashed(s0, s1);
        parts = <InlineSpan>[squashSource(revision, from), target(flash.firstOrNull)];
      case GraphNew(:final List<String> parents) when parents.length > 1:
        // `jj new T S`: the drop names the source second.
        message = strings.toastMerged(s0, s1);
        parts = <InlineSpan>[id(parents.last), ids(parents.sublist(0, parents.length - 1))];
      case GraphSplit(id: final String split):
        final String? rest = born.firstOrNull;
        message = rest == null ? strings.toastSplitAlone(s0) : strings.toastSplit(s0, s1);
        parts = <InlineSpan>[id(split), ?(rest == null ? null : id(rest))];
      default:
        return null;
    }
    return (message: message, parts: parts);
  }

  /// A squash's source: `-r`, else `--from`, else what jj abandoned.
  InlineSpan squashSource(String? revision, List<String> from) => revision != null
      ? id(revision)
      : from.isNotEmpty
      ? ids(from)
      : target(result?.abandonedChangeIds.firstOrNull);

  /// The bookmark verbs; null for another action.
  _ToastText? bookmarkVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphBookmarkCreate(names: final List<String> created, :final String? revision):
        message = strings.toastBookmarkCreated(s0, s1);
        parts = <InlineSpan>[names(RefKind.bookmark, created), target(revision ?? result?.workingCopyChangeId)];
      case GraphBookmarkDelete(names: final List<String> deleted):
        message = strings.toastBookmarkDeleted(s0);
        parts = <InlineSpan>[names(RefKind.bookmark, deleted)];
      case GraphBookmarkMove(names: final List<String> moved, :final String? to):
        message = strings.toastBookmarkMoved(s0, s1);
        // Move to… sends typed revset text: a card key or `@` reads as an id, other text as typed.
        parts = <InlineSpan>[
          names(RefKind.bookmark, moved),
          if (to != null && to != graphWorkingCopySymbol && nameOf(to) == null)
            toastMono(colors, to)
          else
            target(to ?? result?.workingCopyChangeId),
        ];
      case GraphBookmarkRename(:final String oldName, :final String newName):
        message = strings.toastBookmarkRenamed(s0, s1);
        parts = <InlineSpan>[name(RefKind.bookmark, oldName), name(RefKind.bookmark, newName)];
      case GraphBookmarkTrack(name: final String tracked, :final String remote):
        message = strings.toastBookmarkTracked(s0);
        parts = <InlineSpan>[name(RefKind.bookmark, tracked, remote: remote)];
      case GraphBookmarkUntrack(name: final String untracked, :final String remote):
        message = strings.toastBookmarkUntracked(s0);
        parts = <InlineSpan>[name(RefKind.bookmark, untracked, remote: remote)];
      case GraphBookmarkForget(name: final String forgotten):
        message = strings.toastBookmarkForgot(s0);
        parts = <InlineSpan>[name(RefKind.bookmark, forgotten)];
      default:
        return null;
    }
    return (message: message, parts: parts);
  }

  /// The tag verbs; null for another action.
  _ToastText? tagVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphTagSet(names: final List<String> set, :final String? revision, :final bool allowMove):
        message = allowMove ? strings.toastTagMoved(s0, s1) : strings.toastTagSet(s0, s1);
        parts = <InlineSpan>[names(RefKind.tag, set), target(revision ?? result?.workingCopyChangeId)];
      case GraphTagDelete(names: final List<String> deleted):
        message = strings.toastTagDeleted(s0);
        parts = <InlineSpan>[names(RefKind.tag, deleted)];
      case GraphTagTrack(name: final String tracked, :final String remote):
        message = strings.toastTagTracked(s0);
        parts = <InlineSpan>[name(RefKind.tag, tracked, remote: remote)];
      case GraphTagUntrack(name: final String untracked, :final String remote):
        message = strings.toastTagUntracked(s0);
        parts = <InlineSpan>[name(RefKind.tag, untracked, remote: remote)];
      default:
        return null;
    }
    return (message: message, parts: parts);
  }

  /// The ignored [rule] and how many files of the [untracked] left jj's tracking. No number while a warning names files
  /// that were gone already: only the warning says which.
  _ToastText ignored(String rule, int untracked) {
    final bool gone = outcome.warnings.any((warning) => warning.code == ZanshinWarningCode.pathsUnmatched);
    return (
      message: outcome.undoable && !gone ? strings.toastIgnoredStopped(s0, untracked) : strings.toastIgnored(s0),
      parts: <InlineSpan>[toastMono(colors, rule)],
    );
  }

  /// Undo, redo and op restore; null for another action.
  _ToastText? opVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphUndo(of: GraphIgnore(:final String rule)):
        message = strings.toastTrackedAgain(s0);
        parts = <InlineSpan>[toastMono(colors, rule)];
      case GraphUndo(:final GraphAction of):
        message = strings.toastUndid(s0);
        parts = <InlineSpan>[toastMono(colors, shortIds(of.command))];
      case GraphRedo(:final GraphAction of):
        message = strings.toastRedid(s0);
        parts = <InlineSpan>[toastMono(colors, shortIds(of.command))];
      case GraphOpRestore(:final String operation):
        // jj's own template starts with the short id, which keeps the id style; a user's template is plain text.
        final String? summary = result?.opSummary;
        final bool idFirst = summary == null || (result!.opSummaryDefault && summary.startsWith(operation));
        message = 'Restored to operation: ${idFirst ? '$s0$s1' : s0}'; // l10n-ignore: jj's own words (`jj op restore`)
        parts = idFirst
            ? <InlineSpan>[toastMono(colors, operation), TextSpan(text: summary?.substring(operation.length))]
            // A template may end its line itself, as jj's `builtin_op_log_oneline` does; the toast has no line after it.
            : <InlineSpan>[TextSpan(text: summary.replaceFirst(RegExp(r'[\r\n]+$'), ''))];
      default:
        return null;
    }
    return (message: message, parts: parts);
  }
}

/// A card key that is a commit id: hex digits, which a change id (letters k–z) never has.
final _commitIdKey = RegExp(r'^[0-9a-f]+$');

/// The first 12 hex digits of [commitId], as jj's `commit_id.short()` shows it.
// change-id-ignore: a commit id
String _shortCommit(String commitId) => commitId.substring(0, math.min(12, commitId.length));
