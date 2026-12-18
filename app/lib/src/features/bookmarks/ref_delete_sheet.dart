// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'list_model.dart';
import 'ref_delete_flow.dart';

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
            _ChoiceList(request: request, choice: choice, remotes: remotes),
          ],
        ),
      );
    },
  );
}

/// The three choices of [request] as a radio group; a pick sets [choice].
class _ChoiceList extends StatelessWidget {
  const _ChoiceList({required this.request, required this.choice, required this.remotes});

  final RefDeleteRequest request;
  final ValueNotifier<RefDeleteChoice> choice;

  /// The remotes, joined for the texts.
  final String remotes;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final tag = request.kind == RefKind.tag;
    final int count = request.remotes.length;
    return Semantics(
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
                    tag
                        ? strings.refDeleteNowNoteTag(remotes, count)
                        : strings.refDeleteNowNoteBookmark(remotes, count),
                },
                commands: refDeleteCommands(refDeleteSteps(request, option)),
              ),
          ],
        ),
      ),
    );
  }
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
        builder: (context, {required hovered, required pressed}) => _ChoiceBox(
          row: this,
          hovered: hovered,
          byDefault: byDefault,
        ),
      ),
    );
  }
}

/// [row]'s tap area and fill, [hovered] or not, around its radio and its texts.
class _ChoiceBox extends StatelessWidget {
  const _ChoiceBox({required this.row, required this.hovered, required this.byDefault});

  final _ChoiceRow row;
  final bool hovered;

  /// The default mark.
  final String byDefault;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final bool inactive = ZsAppearance.of(context).inactive;
    final RefDeleteChoice choice = row.choice;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => row.chosen.value = choice,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: row.on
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
                child: _ChoiceText(
                  choice: choice,
                  label: row.label,
                  note: row.note,
                  commands: row.commands,
                  byDefault: byDefault,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A choice's texts, which its row's label already reads: the [label] (with the default mark on the middle one), the
/// [commands] and the [note].
class _ChoiceText extends StatelessWidget {
  const _ChoiceText({
    required this.choice,
    required this.label,
    required this.note,
    required this.commands,
    required this.byDefault,
  });

  final RefDeleteChoice choice;
  final String label;
  final String note;
  final List<String> commands;

  /// The default mark.
  final String byDefault;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final danger = choice == RefDeleteChoice.now;
    return ExcludeSemantics(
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
    );
  }
}
