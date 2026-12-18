// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_error_text.dart';
import '../../l10n/strings.dart';
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;
import 'graph_view_model.dart' show GraphStale;
import 'ignore_flow.dart';

/// Whether there is room for a path shown as `cut`.
typedef PathFits = bool Function(String cut);

/// The ignore dialog (design/Ignore Study.html, variant A): a [ZsConfirmDialog] 480 wide, "Ignore ‹name›". Its form
/// has a label column of 92 and rows 14 apart: what the rule names (radios, the pattern's field under them), the ignore
/// file with what it means, the exact line, and the tracked files the rule matches with their checks. While a committed
/// file is checked the tone is warn, the button says that it stops the tracking, and a box says what that does to
/// others. jj's refusal shows in the same place, in the error tone.
class IgnoreDialog extends StatelessWidget {
  /// The dialog of [model].
  const IgnoreDialog({
    required this.model,
    required this.onConfirm,
    required this.onCancel,
    this.blocked,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// The rule and the matched files.
  final IgnoreDialogModel model;

  /// Why nothing can run now, or null.
  final String? blocked;

  /// Runs on the confirm button.
  final VoidCallback onConfirm;

  /// Runs on Cancel and Esc.
  final VoidCallback onCancel;

  /// Whether the dialog leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final committed = <String>[
        for (final IgnoreMatch file in model.committed)
          if (model.checked(file)) file.path,
      ];
      return ZsConfirmDialog(
        title: strings.ignoreTitle(_parts(model.path).name),
        width: 480,
        tone: committed.isEmpty ? ZsConfirmTone.standard : ZsConfirmTone.warn,
        confirmLabel: committed.isEmpty ? strings.ignoreConfirm : strings.ignoreConfirmStop,
        busy: model.busy,
        closing: closing,
        onConfirm: (model.ready && blocked == null) || model.busy ? onConfirm : null,
        onCancel: onCancel,
        onClosed: onClosed,
        identifier: 'ignore-dialog',
        body: Padding(
          padding: const EdgeInsets.only(top: 4),
          // A refusal must not show under another rule than the one being written.
          child: AbsorbPointer(
            absorbing: model.busy,
            child: ExcludeFocus(
              excluding: model.busy,
              child: _Body(model: model, committed: committed, blocked: blocked),
            ),
          ),
        ),
      );
    },
  );
}

/// The form of [model], the warning for the checked [committed] files, and jj's refusal or why the dialog is [blocked].
class _Body extends StatelessWidget {
  const _Body({required this.model, required this.committed, required this.blocked});

  final IgnoreDialogModel model;
  final List<String> committed;
  final String? blocked;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZanshinFfiException? refusal = model.readError ?? model.error;
    final String? problem = refusal == null ? blocked : ignoreRefusalText(refusal);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: <Widget>[
        _FormRow(
          label: strings.ignoreWhat,
          labelTop: 0,
          child: _What(model: model),
        ),
        _FormRow(
          label: strings.ignorePlace,
          child: _Place(model: model),
        ),
        _FormRow(
          label: strings.ignoreRule,
          child: _Rule(rule: model.rule),
        ),
        _FormRow(
          label: strings.ignoreStop,
          labelTop: 2,
          // Without a rule there is nothing to match, and "No file matches" would promise one.
          child: model.blank ? const SizedBox.shrink() : _Files(model: model),
        ),
        if (committed.isNotEmpty) _CommittedWarning(paths: committed),
        if (problem != null) _Box(identifier: 'ignore-error', error: true, child: Text(problem)),
      ],
    );
  }
}

/// jj's refusal [error] as the CLI prints it, its hints on lines of their own. The paths that are not ignored come
/// without the sentence around them (`cli/src/commands/file/untrack.rs` @ v0.48.0), a stale working copy with
/// operation ids before its sentence.
String ignoreRefusalText(ZanshinFfiException error) {
  final String detail = error.context ?? error.code;
  final List<String> paths = detail.split('\n');
  final String text = error.code == 'jj.stale_working_copy'
      ? GraphStale.fromError(error).message ?? error.code
      : error.code != 'jj.path_not_ignored'
      ? detail
      : paths.length == 1
      ? "'${paths.first}' is not ignored." // l10n-ignore: jj's own words
      : "'${paths.first}' and ${paths.length - 1} other files are not ignored."; // l10n-ignore: jj's own words
  return jjTextWithHints(text, error.hints);
}

/// [path] with its middle cut out until it [fits]: the start names the folder it is in, the end the file.
String cutPath(String path, {required PathFits fits}) {
  if (fits(path)) {
    return path;
  }
  final Characters all = path.characters;
  String keep(int count) => '${all.take(count ~/ 3)}…${all.takeLast(count - count ~/ 3)}';
  var low = 1;
  int high = math.max(1, all.length - 1);
  while (low < high) {
    final int middle = (low + high + 1) ~/ 2;
    if (fits(keep(middle))) {
      low = middle;
    } else {
      high = middle - 1;
    }
  }
  return keep(low);
}

/// Whether [text] in [style] takes at most [width] on one line.
bool _fits(BuildContext context, String text, TextStyle style, double width) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final bool fits = painter.width <= width;
  painter.dispose();
  return fits;
}

/// [path]'s last part, and the folder that holds it with its `/` (empty in the project's own folder).
({String folder, String name}) _parts(String path) {
  final int cut = path.lastIndexOf('/') + 1;
  // change-id-ignore: a path
  return (folder: path.substring(0, cut), name: path.substring(cut));
}

TextStyle _dim(BuildContext context) =>
    ZsType.meta.copyWith(fontSize: 11.5, height: 1.4, color: ZsColors.of(context).textDim);

/// The control text at 400, as the kit's lists and the design system's radios write it.
final TextStyle _regular = ZsType.control.copyWith(
  fontWeight: FontWeight.w400,
  fontVariations: const <FontVariation>[FontVariation.weight(400)],
);

TextStyle _mono(BuildContext context) => ZsType.code.copyWith(color: ZsColors.of(context).text);

/// One row of the form: its [label], [labelTop] lower than the row, and its [child].
class _FormRow extends StatelessWidget {
  const _FormRow({required this.label, required this.child, this.labelTop = 6});

  final String label;
  final double labelTop;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: <Widget>[
      SizedBox(
        width: 92,
        child: Padding(
          padding: EdgeInsets.only(top: labelTop),
          child: Text(label, style: TextStyle(color: ZsColors.of(context).textDim)),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

/// What the rule names: a radio for each choice that fits and one for a typed pattern, whose field follows it.
class _What extends StatelessWidget {
  const _What({required this.model});

  /// A choice's label around its file name, extension or folder, which shows in mono.
  static _WhatLabel _label(
    AppLocalizations strings,
    IgnoreDialogModel model,
    IgnoreChoice choice,
  ) {
    final (:String folder, :String name) = _parts(model.path);
    final here = model.place == IgnorePlace.folder;
    final int dot = math.max(0, name.lastIndexOf('.'));
    final kind = '*${name.substring(dot)}'; // change-id-ignore: a file name
    return switch (choice) {
      IgnoreChoice.file => (message: (_) => strings.ignoreOnlyFile, mono: ''),
      IgnoreChoice.name => (
        message: (slot) => here ? strings.ignoreNamedBelow(slot, folder) : strings.ignoreNamed(slot),
        mono: name,
      ),
      IgnoreChoice.extension || IgnoreChoice.doubleExtension => (
        message: (slot) => here ? strings.ignoreKindBelow(slot, folder) : strings.ignoreKind(slot),
        mono: choice == IgnoreChoice.extension
            ? kind
            : '*${name.substring(name.lastIndexOf('.', dot - 1))}', // change-id-ignore: a file name
      ),
      IgnoreChoice.extensionHere => (
        message: (slot) => folder.isEmpty ? strings.ignoreKindInRoot(slot) : strings.ignoreKindHere(slot, folder),
        mono: kind,
      ),
      IgnoreChoice.folder => (
        message: (slot) => strings.ignoreFolder(slot),
        mono: model.folder ? '${model.path}/' : folder,
      ),
    };
  }

  final IgnoreDialogModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: strings.ignoreWhatChoices,
          child: RadioGroup<_WhatValue>(
            groupValue: (choice: model.choice),
            // Never null: no radio here can be switched off.
            onChanged: (next) => model.choose(next!.choice),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: <Widget>[
                for (final IgnoreChoice choice in model.choices)
                  _WhatRow(model: model, choice: choice, label: _label(strings, model, choice)),
                _WhatRow(model: model, choice: null, label: (message: (_) => strings.ignorePattern, mono: '')),
              ],
            ),
          ),
        ),
        if (model.choice == null)
          ZsTextField(
            controller: model.pattern,
            mono: true,
            label: strings.ignorePattern,
            onChanged: (_) => model.ruleChanged(),
            identifier: 'ignore-pattern',
          ),
      ],
    );
  }
}

/// A radio's value. A null `choice` is the typed pattern, and a group reports null for "nothing chosen".
typedef _WhatValue = ({IgnoreChoice? choice});

/// A text around one slot.
typedef _Slotted = String Function(String slot);

/// A radio's label: `message` around `mono`.
typedef _WhatLabel = ({_Slotted message, String mono});

/// The radio of [choice] (null: the typed pattern) with its [label].
class _WhatRow extends StatelessWidget {
  const _WhatRow({required this.model, required this.choice, required this.label});

  final IgnoreDialogModel model;
  final IgnoreChoice? choice;
  final _WhatLabel label;

  @override
  Widget build(BuildContext context) {
    final (:_Slotted message, :String mono) = label;
    // The code's own line height would make the rows with a name higher than the others.
    final TextStyle monoStyle = _mono(context).copyWith(height: 1);
    final TextStyle style = _regular.copyWith(height: 15 / ZsType.fsControl, color: ZsColors.of(context).text);
    return Semantics(
      container: true,
      identifier: 'ignore-what-${choice?.name ?? 'pattern'}',
      label: message(mono),
      child: ZsHoverPressBuilder(
        builder: (context, {required hovered, required pressed}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => model.choose(choice),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: <Widget>[
              ZsRadio<_WhatValue>(value: (choice: choice), rowHovered: hovered),
              Flexible(
                child: ExcludeSemantics(
                  child: Text.rich(
                    toastSpan(message(toastSlot(0)), <InlineSpan>[TextSpan(text: mono, style: monoStyle)]),
                    style: style,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The list of ignore files, and what a rule in the chosen one means.
class _Place extends StatelessWidget {
  const _Place({required this.model});

  /// The room for a label in the list: 360 wide less the row's insets and its check. The button has as much.
  static const double _labelWidth = 290;

  final IgnoreDialogModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String folder = _parts(model.path).folder;
    ZsSelectOption<IgnorePlace> option(IgnoreTarget target) {
      final (String Function(String path) label, String path) = switch (target.place) {
        IgnorePlace.project => ((_) => strings.ignorePlaceProject, ''),
        IgnorePlace.folder => (strings.ignorePlaceFolder, folder),
        IgnorePlace.infoExclude => (strings.ignorePlaceExclude, target.path),
        IgnorePlace.global => (strings.ignorePlaceGlobal, target.path),
      };
      return ZsSelectOption<IgnorePlace>(
        value: target.place,
        label: label(cutPath(path, fits: (cut) => _fits(context, label(cut), _regular, _labelWidth))),
        text: label(path),
      );
    }

    final List<IgnoreTarget> targets = model.targets;
    bool committed(IgnoreTarget target) => target.place == IgnorePlace.project || target.place == IgnorePlace.folder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: <Widget>[
        ZsSelect<IgnorePlace>(
          label: strings.ignorePlace,
          value: model.place,
          onChanged: model.addTo,
          identifier: 'ignore-place',
          options: <ZsSelectEntry<IgnorePlace>>[
            for (final IgnoreTarget target in targets)
              if (committed(target)) option(target),
            if (!targets.every(committed)) const ZsSelectSeparator<IgnorePlace>(),
            for (final IgnoreTarget target in targets)
              if (!committed(target)) option(target),
          ],
        ),
        Text(
          switch (model.place) {
            IgnorePlace.project || IgnorePlace.folder => strings.ignoreNoteProject,
            IgnorePlace.infoExclude => strings.ignoreNoteExclude,
            IgnorePlace.global => strings.ignoreNoteGlobal,
          },
          style: _dim(context),
        ),
      ],
    );
  }
}

/// The exact line in its well.
class _Rule extends StatelessWidget {
  const _Rule({required this.rule});

  final String rule;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Semantics(
      identifier: 'ignore-rule',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.codeBg,
          border: Border.all(color: colors.flBorder),
          borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
        ),
        child: Padding(
          // `padding:7px 10px` inside the 1 px border.
          padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
          child: Text(rule, style: _mono(context).copyWith(height: ZsType.lhUi)),
        ),
      ),
    );
  }
}

/// A group of the matched files: its `title`, its `files`, whether a parent of `@` has them, and whether they show.
typedef _Group = ({String title, List<IgnoreMatch> files, bool committed, bool open});

/// [model]'s groups with a file, the new files first. All show their files at first if they fit with rows of
/// [rowHeight].
List<_Group> _groups(IgnoreDialogModel model, AppLocalizations strings, double rowHeight) {
  final (groups: int startGroups, files: int startFiles) = model.startSize;
  final bool fits = startGroups * _Files._headingHeight + startFiles * rowHeight <= _Files._maxHeight;
  return <_Group>[
    for (final (String title, Iterable<IgnoreMatch> files, bool committed) in <(String, Iterable<IgnoreMatch>, bool)>[
      (strings.ignoreNew, model.fresh, false),
      (strings.ignoreCommitted, model.committed, true),
    ])
      if (files.isNotEmpty)
        (
          title: title,
          files: files.toList(),
          committed: committed,
          open: model.unfolded(committed: committed) ?? fits,
        ),
  ];
}

/// The matched files in their two groups, at most 160 high (in the compact density two headings with two files each
/// fit), or that there is none. Each group folds; they start unfolded if all of them fit. The list builds the rows it
/// shows only: one rule can match a whole repository.
class _Files extends StatelessWidget {
  const _Files({required this.model});

  static const double _maxHeight = 160;

  /// The height of a heading, its disclosure's.
  static const double _headingHeight = 30;

  final IgnoreDialogModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final double rowHeight = 24 + ZsMetrics.of(context).rowStep;
    final List<_Group> groups = _groups(model, strings, rowHeight);
    if (groups.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(strings.ignoreNoMatch),
      );
    }
    final double height = groups.fold(
      0,
      (sum, group) => sum + _headingHeight + (group.open ? group.files.length * rowHeight : 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: <Widget>[
        SizedBox(
          height: math.min(_maxHeight, height),
          child: ZsScrollArea(
            controller: model.scroll,
            identifier: 'ignore-files',
            child: CustomScrollView(
              controller: model.scroll,
              slivers: <Widget>[
                for (final _Group group in groups) ...<Widget>[
                  SliverToBoxAdapter(
                    // A heading keeps its focus when the group before it goes.
                    key: ValueKey<bool>(group.committed),
                    child: SizedBox(
                      height: _headingHeight,
                      child: _GroupRow(model: model, group: group),
                    ),
                  ),
                  if (group.open)
                    SliverFixedExtentList.builder(
                      itemExtent: rowHeight,
                      itemCount: group.files.length,
                      itemBuilder: (context, index) => _FileRow(model: model, file: group.files[index]),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (!groups.every((group) => group.files.every(model.checked))) Text(strings.ignoreKept, style: _dim(context)),
      ],
    );
  }
}

/// The heading of [group]: the box for all its files, and the control that folds it, with its title and how many of its
/// files are checked. The files are rows of the list and not the disclosure's body, which would build all of them.
class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.model, required this.group});

  final IgnoreDialogModel model;
  final _Group group;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final (:String title, :List<IgnoreMatch> files, :bool committed, :bool open) = group;
    final int on = files.where(model.checked).length;
    final all = on == files.length;
    return Row(
      spacing: 8,
      children: <Widget>[
        ZsCheckbox(
          value: all
              ? true
              : on == 0
              ? false
              : null,
          tristate: true,
          label: strings.ignoreStopAll(title),
          tooltip: false,
          onChanged: (_) => model.check(files, on: !all),
        ),
        Expanded(
          child: Padding(
            // With the disclosure's own 8 the count stays clear of the list's scroll bar (`--scroll-gutter`).
            padding: const EdgeInsets.only(right: 6),
            child: ZsDisclosure(
              label: title,
              meta: strings.ignoreCount(on, files.length),
              open: open,
              onToggle: (next) => model.unfold(committed: committed, on: next),
              identifier: committed ? 'ignore-group-committed' : 'ignore-group-new',
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

/// [file]'s box and path, whose click toggles the box too.
class _FileRow extends StatelessWidget {
  const _FileRow({required this.model, required this.file});

  final IgnoreDialogModel model;
  final IgnoreMatch file;

  @override
  Widget build(BuildContext context) {
    final bool on = model.checked(file);
    final TextStyle style = _mono(context);
    void toggle() => model.check(<IgnoreMatch>[file], on: !on);
    return Padding(
      padding: const EdgeInsets.only(left: 22),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: toggle,
        child: Row(
          spacing: 8,
          children: <Widget>[
            ZsCheckbox(
              value: on,
              label: context.l10n.ignoreStopFile(file.path),
              tooltip: false,
              onChanged: (_) => toggle(),
            ),
            Expanded(
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, constraints) => Text(
                    cutPath(file.path, fits: (cut) => _fits(context, cut, style, constraints.maxWidth)),
                    style: style,
                    maxLines: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What untracking the committed [paths] does to others, and to this disk later.
class _CommittedWarning extends StatelessWidget {
  const _CommittedWarning({required this.paths});

  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return _Box(
      identifier: 'ignore-warning',
      child: Text.rich(
        paths.length == 1
            ? toastSpan(strings.ignoreWarnOne(toastSlot(0)), <InlineSpan>[
                TextSpan(text: paths.single, style: _mono(context)),
              ])
            : TextSpan(text: strings.ignoreWarnMany(paths.length)),
      ),
    );
  }
}

/// A box in the warn or the [error] tone around [child], announced.
class _Box extends StatelessWidget {
  const _Box({required this.identifier, required this.child, this.error = false});

  final String identifier;
  final bool error;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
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
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colors.text),
            child: child,
          ),
        ),
      ),
    );
  }
}
