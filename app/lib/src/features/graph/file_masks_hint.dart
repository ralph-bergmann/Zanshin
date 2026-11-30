// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'inspector_text_button.dart';

/// The row below a file list while ticked masks hide some of its files: 30 high, 6 above, a 1 px
/// `--fl-border` line on top, 11.5 `--text-dim`. When [pickable] its 22 px check column holds the hidden files' pick
/// state ([picked]: all / some / none), always shown; then "N files hidden" ("N files match your masks" while
/// [showing]) with the pick part when [pickable], and the buttons Show / Hide and Masks….
class FileMasksHint extends StatelessWidget {
  /// The hint for [count] hidden files.
  const FileMasksHint({
    required this.count,
    required this.showing,
    required this.onShow,
    required this.onMasks,
    this.pickable = false,
    this.picked = false,
    this.onPick,
    super.key,
  });

  /// The check column's width (the inspector's `inspectorCheckGutter`).
  static const double _gutter = 22;

  /// How many files the ticked masks hide.
  final int count;

  /// Whether the hidden files are listed anyway (dimmed).
  final bool showing;

  /// Toggles [showing].
  final VoidCallback onShow;

  /// Opens the masks popover.
  final VoidCallback onMasks;

  /// Whether the hidden files take a checkbox (a selectable change).
  final bool pickable;

  /// The hidden files' pick state: all, none, or null for some.
  final bool? picked;

  /// Picks or unpicks every hidden file.
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String pickPart = !pickable
        ? ''
        : switch (picked) {
            true => strings.fileMasksAllPicked,
            false => strings.fileMasksNonePicked,
            null => strings.fileMasksSomePicked,
          };
    return Semantics(
      identifier: 'inspector-masked-hint',
      container: true,
      child: Container(
        height: 30,
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.flBorder)),
        ),
        child: Row(
          children: <Widget>[
            if (pickable) _HiddenPick(picked: picked, label: strings.fileMasksPickHidden(count), onPick: onPick),
            Expanded(
              child: _HintText(
                text: (showing ? strings.fileMasksMatching(count) : strings.fileMasksHidden(count)) + pickPart,
                color: colors.textDim,
              ),
            ),
            const SizedBox(width: 4),
            InspectorTextButton(
              label: showing ? strings.fileMasksHideShown : strings.fileMasksShow,
              identifier: 'inspector-masked-show',
              onPressed: onShow,
            ),
            const SizedBox(width: 4),
            InspectorTextButton(
              label: strings.fileMasksMasks,
              identifier: 'inspector-masked-masks',
              onPressed: onMasks,
            ),
          ],
        ),
      ),
    );
  }
}

/// The check column of the hidden files' pick state.
class _HiddenPick extends StatelessWidget {
  const _HiddenPick({required this.picked, required this.label, required this.onPick});

  final bool? picked;
  final String label;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: FileMasksHint._gutter,
    child: Center(
      child: ZsCheckbox(
        value: picked,
        tristate: true,
        onChanged: (_) => onPick?.call(),
        label: label,
        size: ZsCheckboxSize.sm,
        identifier: 'inspector-masked-check',
      ),
    ),
  );
}

/// The hint's text, one line, ellipsized.
class _HintText extends StatelessWidget {
  const _HintText({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      text,
      key: const ValueKey<String>('inspector-masked-text'),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: ZsType.secondary.copyWith(fontSize: 11.5, color: color),
    ),
  );
}
