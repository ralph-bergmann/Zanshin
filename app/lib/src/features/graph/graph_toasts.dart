// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffWhitespaceSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_toasts.dart';
import 'graph_actions.dart';
import 'graph_drag.dart';
import 'graph_inspector.dart' show InspectorPicksCleared, InspectorViewModel;
import 'graph_layout.dart';
import 'graph_view_model.dart';

/// The graph's toasts (Story 10.23): every published [GraphViewModel.outcome] that toasts per [graphOutcomeEntry], and
/// each new stale-recovery result or failure of [GraphViewModel.updateStale], shown through [toasts]. With an
/// [inspector], also each whitespace-mode switch that cleared its picks ([InspectorViewModel.picksCleared]), with Undo;
/// the toast goes when the inspector reports none any more. `ProjectModule.graphToasts` provides it for the project
/// window; [dispose] stops listening.
class GraphToasts {
  /// The toasts of [model], and of [inspector] when given, in [toasts].
  GraphToasts(this.model, this.toasts, {this.inspector})
    : _recovery = model.lastStaleRecovery,
      _failure = model.staleUpdateError {
    model.outcome.addListener(_outcome);
    model.addListener(_changed);
    inspector?.picksCleared.addListener(_picksCleared);
  }

  /// The graph's view model.
  final GraphViewModel model;

  /// The window's toast queue.
  final ShellToasts toasts;

  /// The inspector of [model]'s selection; null for none.
  final InspectorViewModel? inspector;

  // Its toasts that may still show: several can, in the stack.
  final _shown = <ShellToastEntry>[];
  StaleRecovery? _recovery;
  ZanshinFfiException? _failure;

  // The toast of the last switch that cleared picks, while it may still show.
  ShellToastEntry? _cleared;

  /// Stops listening and hides its toasts that still show: their Undo, Redo or Retry would run on a disposed model.
  void dispose() {
    model.outcome.removeListener(_outcome);
    model.removeListener(_changed);
    inspector?.picksCleared.removeListener(_picksCleared);
    _shown.forEach(toasts.dismiss);
  }

  void _show(ShellToastEntry entry) {
    _shown
      ..retainWhere(toasts.shows)
      ..add(entry);
    toasts.show(entry);
  }

  void _outcome() {
    final GraphOutcome? outcome = model.outcome.value;
    final ShellToastEntry? entry = outcome == null ? null : graphOutcomeEntry(outcome, model: model, toasts: toasts);
    if (entry != null) {
      _show(entry);
    }
  }

  void _changed() {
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
      toasts.dismiss(old);
      _cleared = null;
    }
    if (inspector?.picksCleared.value case final InspectorPicksCleared cleared) {
      final ShellToastEntry entry = _picksClearedEntry(cleared);
      _cleared = entry;
      _show(entry);
    }
  }

  /// A plain toast that the switch to [cleared]'s mode cleared the picks, with Undo.
  ShellToastEntry _picksClearedEntry(InspectorPicksCleared cleared) => ShellToastEntry(
    tone: ZsToastTone.success,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      return ZsToast(
        message: TextSpan(
          text: cleared.to == DiffWhitespaceSetting.showAll
              ? strings.toastPicksClearedShowing
              : strings.toastPicksClearedIgnoring,
        ),
        actions: <ZsToastAction>[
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
    stays: recovery.warnings.isNotEmpty,
    build: (context, dismiss) {
      final ZsColors colors = ZsColors.of(context);
      // jj's `short_commit_hash`: 12 hex digits.
      final String full = recovery.commitId ?? '';
      final String commit = full.substring(0, math.min(12, full.length));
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
      final InlineSpan message = toastWithWarnings(colors, text, recovery.warnings, monoLines: true);
      return ZsToast(
        message: message,
        maxLines: _maxLines(message),
        onDismiss: dismiss,
        identifier: 'graph-toast',
      );
    },
  );

  ShellToastEntry _staleFailureEntry(ZanshinFfiException failure) => ShellToastEntry(
    tone: ZsToastTone.error,
    kind: ShellToastKind.graphStaleFailure,
    build: (context, dismiss) {
      final AppLocalizations strings = context.l10n;
      return ZsToast(
        tone: ZsToastTone.error,
        message: TextSpan(text: strings.toastStaleUpdateFailed(failure.context ?? failure.code)),
        actions: <ZsToastAction>[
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
/// none while its change is still selected (the composer shows it). The ids are jj's shortest unique
/// prefix bold, max(prefix, 8) characters, the prefix from [GraphViewModel.layout] (2 when it lacks the id).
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

/// The warn toast when a confirmed verb (a delete or rename sheet's) ran nothing: another action runs, or the working
/// copy is [stale].
ShellToastEntry nothingRanToast({required bool stale}) => ShellToastEntry(
  tone: ZsToastTone.warn,
  build: (context, dismiss) {
    final AppLocalizations strings = context.l10n;
    return ZsToast(
      tone: ZsToastTone.warn,
      message: TextSpan(text: strings.toastNothingRan(stale ? strings.staleTitle : strings.bookmarksBusy)),
      onDismiss: dismiss,
      identifier: 'graph-toast',
    );
  },
);

/// The warn toast of jj's refusal [error] of [outcome], or null when the stale notice or the composer shows it.
ShellToastEntry? _refusalEntry(GraphOutcome outcome, ZanshinFfiException error, GraphViewModel model) {
  // The composer shows its own refusals — only while its change is still selected.
  final String? composed = switch (outcome.action) {
    // A dropped split ([GraphSplit.what]) is no composer run: its refusal is toasted.
    GraphCommit(:final String id) || GraphSplit(:final String id, what: null) => id,
    _ => null,
  };
  if (error.code == 'jj.stale_working_copy' || (composed != null && composed == model.selected)) {
    return null;
  }
  return ShellToastEntry(
    tone: ZsToastTone.warn,
    build: (context, dismiss) => ZsToast(
      tone: ZsToastTone.warn,
      message: _refusal(context, error),
      // A refusal without a line break can still be wider than the toast.
      maxLines: _mostLines,
      onDismiss: dismiss,
      identifier: 'graph-toast',
    ),
  );
}

/// The warn toast of a silent verb's [warnings], or null when it has none.
ShellToastEntry? _warningsEntry(List<ZanshinWarning> warnings) {
  if (warnings.isEmpty) {
    return null;
  }
  return ShellToastEntry(
    tone: ZsToastTone.warn,
    stays: warnings.isNotEmpty,
    build: (context, dismiss) {
      final InlineSpan message = toastWithWarnings(ZsColors.of(context), null, warnings, monoLines: true);
      return ZsToast(
        tone: ZsToastTone.warn,
        message: message,
        maxLines: _maxLines(message),
        onDismiss: dismiss,
        identifier: 'graph-toast',
      );
    },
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
  stays: warnings.isNotEmpty,
  listenable: model,
  build: (context, dismiss) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    // A verb that wrote no operation says so in the CLI's words for that verb.
    final InlineSpan text = outcome.undoable || action is GraphUndo || action is GraphRedo
        ? _text(strings, colors, outcome, model.layout)
        : _noOpText(strings, colors, outcome, model.layout);
    final bool undo = identical(model.undoable, outcome);
    final bool redo = identical(model.redoable, outcome);
    return ZsToast(
      message: toastWithWarnings(colors, text, warnings, monoLines: true),
      maxLines: _successLines(action, text, warnings),
      actions: <ZsToastAction>[
        if (undo)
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
        if (redo)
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

/// The most lines the success toast of [action] shows of its [text] and [warnings].
int _successLines(GraphAction action, InlineSpan text, List<ZanshinWarning> warnings) {
  if (warnings.any((w) => w.message.contains('\n'))) {
    return _mostLines;
  }
  // Only these put the CLI's lines in their text; another verb's may hold a command whose message has several.
  return action is GraphAbandon || action is GraphRebase || action is GraphOpRestore ? _maxLines(text) : 1;
}

/// The most lines a toast shows of a refusal, or of a text with a line break: room for a refusal's caret diagram, its
/// hints and lines that wrap, while a long `op_summary` cannot fill the window.
const _mostLines = 12;

/// The most lines a toast that is no refusal shows of [message]: one without a line break, else [_mostLines].
int _maxLines(InlineSpan message) => message.toPlainText().contains('\n') ? _mostLines : 1;

/// jj's refusal [error] as the warn toast shows it: its text — a multi-line one (a caret diagram) in mono, so its
/// columns line up — then its hints, one per line.
InlineSpan _refusal(BuildContext context, ZanshinFfiException error) {
  final String? detail = error.context;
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
    // A verb run as `@` from a divergent working-copy card names that card, as before it ran.
    final String key = id == graphWorkingCopySymbol ? outcome.workingCopyKey ?? id : id;
    return _commitIdKey.hasMatch(key)
        ? _changeId(colors, key, _commitPrefix(layout, key), length: _commitShown)
        : _changeId(colors, key, _prefix(layout, key));
  }

  InlineSpan ids(List<String> changeIds) => toastList(strings, <InlineSpan>[for (final String c in changeIds) id(c)]);

  InlineSpan names(List<String> bookmarks) =>
      toastList(strings, <InlineSpan>[for (final String n in bookmarks) toastMono(colors, n)]);

  InlineSpan target(String? changeId) =>
      changeId == null ? toastMono(colors, '@') : id(changeId); // l10n-ignore: jj's symbol

  /// Abandon, revert, absorb, rebase, duplicate, commit and restore; null for another action.
  _ToastText? changeVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphAbandon(ids: final List<String> targets):
        // Which of the targets were hidden only jj knows: both a hidden and a divergent one are named by commit id.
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
        parts = <InlineSpan>[names(created), target(revision ?? result?.workingCopyChangeId)];
      case GraphBookmarkDelete(names: final List<String> deleted):
        message = strings.toastBookmarkDeleted(s0);
        parts = <InlineSpan>[names(deleted)];
      case GraphBookmarkMove(names: final List<String> moved, :final String? to):
        message = strings.toastBookmarkMoved(s0, s1);
        // Move to… sends typed revset text: a card key or `@` reads as an id, other text as typed.
        parts = <InlineSpan>[
          names(moved),
          if (to != null && to != graphWorkingCopySymbol && layout?.indexOfKey(to) == null)
            toastMono(colors, to)
          else
            target(to ?? result?.workingCopyChangeId),
        ];
      case GraphBookmarkRename(:final String oldName, :final String newName):
        message = strings.toastBookmarkRenamed(s0, s1);
        parts = <InlineSpan>[toastMono(colors, oldName), toastMono(colors, newName)];
      case GraphBookmarkTrack(:final String name, :final String remote):
        message = strings.toastBookmarkTracked(s0);
        parts = <InlineSpan>[toastMono(colors, '$name@$remote')]; // l10n-ignore: jj's symbol
      case GraphBookmarkUntrack(:final String name, :final String remote):
        message = strings.toastBookmarkUntracked(s0);
        parts = <InlineSpan>[toastMono(colors, '$name@$remote')]; // l10n-ignore: jj's symbol
      case GraphBookmarkForget(:final String name):
        message = strings.toastBookmarkForgot(s0);
        parts = <InlineSpan>[toastMono(colors, name)];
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
      case GraphTagSet(names: final List<String> set, :final String? revision):
        message = strings.toastTagSet(s0, s1);
        parts = <InlineSpan>[names(set), target(revision ?? result?.workingCopyChangeId)];
      case GraphTagDelete(names: final List<String> deleted):
        message = strings.toastTagDeleted(s0);
        parts = <InlineSpan>[names(deleted)];
      case GraphTagTrack(:final String name, :final String remote):
        message = strings.toastTagTracked(s0);
        parts = <InlineSpan>[toastMono(colors, '$name@$remote')]; // l10n-ignore: jj's symbol
      case GraphTagUntrack(:final String name, :final String remote):
        message = strings.toastTagUntracked(s0);
        parts = <InlineSpan>[toastMono(colors, '$name@$remote')]; // l10n-ignore: jj's symbol
      default:
        return null;
    }
    return (message: message, parts: parts);
  }

  /// Undo, redo and op restore; null for another action.
  _ToastText? opVerb() {
    final List<InlineSpan> parts;
    final String message;
    switch (outcome.action) {
      case GraphUndo(:final GraphAction of):
        message = strings.toastUndid(s0);
        parts = <InlineSpan>[toastMono(colors, _shortIds(of.command, layout))];
      case GraphRedo(:final GraphAction of):
        message = strings.toastRedid(s0);
        parts = <InlineSpan>[toastMono(colors, _shortIds(of.command, layout))];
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

/// A full change id: jj's 32 letters k–z.
final _fullChangeId = RegExp(r'\b[k-z]{32}\b');

/// A full commit id: 40 hex digits, the key of a hidden or divergent card.
final _fullCommitId = RegExp(r'\b[0-9a-f]{40}\b');

/// A card key that is a commit id: hex digits, which a change id (letters k–z) never has.
final _commitIdKey = RegExp(r'^[0-9a-f]+$');

/// How many hex digits a commit id shows, as jj's `commit_id.short()` and a command show it (`graphShortIdOf`).
const _commitShown = 12;

/// [command] (an op log entry's, which names full ids) with each full change id cut to the id the graph shows,
/// max(prefix, 8) characters, and each full commit id to its first 12 hex digits.
String _shortIds(String command, GraphLayout? layout) => command
    .replaceAllMapped(_fullChangeId, (match) {
      final String id = match[0]!;
      return id.substring(0, math.max(_prefix(layout, id), 8));
    })
    .replaceAllMapped(_fullCommitId, (match) => match[0]!.substring(0, _commitShown));

/// jj's shortest unique prefix of [changeId] in [layout]; 2 when the layout lacks it (as the search does).
int _prefix(GraphLayout? layout, String changeId) {
  final int? node = layout?.indexOfKey(changeId);
  return node == null ? 2 : layout!.changeIdPrefixLengthOf(node);
}

/// The shortest unique prefix of the commit-id key [key] in [layout]; 0 when unknown (nothing bold).
int _commitPrefix(GraphLayout? layout, String key) {
  final int? node = layout?.indexOfKey(key);
  return node == null ? 0 : layout!.commitIdPrefixLengthOf(node);
}

/// An id with jj's shortest unique prefix bold, one text (decision 16.35): [length] characters, else max(prefix, 8).
InlineSpan _changeId(ZsColors colors, String id, int prefix, {int? length}) {
  final int shown = math.min(id.length, length ?? math.max(prefix, 8));
  final int bold = math.min(prefix, shown);
  final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textMuted);
  return TextSpan(
    children: <TextSpan>[
      TextSpan(
        text: id.substring(0, bold),
        style: style.copyWith(
          fontWeight: FontWeight.w600,
          fontVariations: const <FontVariation>[FontVariation.weight(600)],
          color: colors.text,
        ),
      ),
      TextSpan(text: id.substring(bold, shown), style: style),
    ],
  );
}
