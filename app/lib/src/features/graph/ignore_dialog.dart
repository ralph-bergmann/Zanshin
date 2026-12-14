// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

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
  return <String>[text, ...error.hints].join('\n');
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
    final kind = '*${name.substring(math.max(0, name.lastIndexOf('.')))}'; // change-id-ignore: a file name
    return switch (choice) {
      IgnoreChoice.file => (message: (_) => strings.ignoreOnlyFile, mono: ''),
      IgnoreChoice.name => (
        message: (slot) => here ? strings.ignoreNamedBelow(slot, folder) : strings.ignoreNamed(slot),
        mono: name,
      ),
      IgnoreChoice.extension => (
        message: (slot) => here ? strings.ignoreKindBelow(slot, folder) : strings.ignoreKind(slot),
        mono: kind,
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

/// The matched files in their two groups, at most 150 high, or that there is none. The list builds the rows it shows
/// only: one rule can match a whole repository.
class _Files extends StatelessWidget {
  const _Files({required this.model});

  static const double _maxHeight = 150;

  final IgnoreDialogModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final List<IgnoreMatch> fresh = model.fresh.toList();
    final List<IgnoreMatch> committed = model.committed.toList();
    if (fresh.isEmpty && committed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(strings.ignoreNoMatch),
      );
    }
    final groups = <(String, List<IgnoreMatch>)>[
      if (fresh.isNotEmpty) (strings.ignoreNew, fresh),
      if (committed.isNotEmpty) (strings.ignoreCommitted, committed),
    ];
    final int rows = groups.length + fresh.length + committed.length;
    final double rowHeight = 24 + ZsMetrics.of(context).rowStep;
    Widget? row(BuildContext context, int index) {
      var at = index;
      for (final (String title, List<IgnoreMatch> files) in groups) {
        if (at == 0) {
          return _GroupRow(model: model, title: title, files: files);
        }
        if (at <= files.length) {
          return _FileRow(model: model, file: files[at - 1]);
        }
        at -= files.length + 1;
      }
      return null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: <Widget>[
        SizedBox(
          height: math.min(_maxHeight, rows * rowHeight),
          child: ZsScrollArea(
            controller: model.scroll,
            identifier: 'ignore-files',
            child: ListView.builder(
              controller: model.scroll,
              itemExtent: rowHeight,
              itemCount: rows,
              itemBuilder: row,
            ),
          ),
        ),
        if (model.untrack.length < fresh.length + committed.length) Text(strings.ignoreKept, style: _dim(context)),
      ],
    );
  }
}

/// A group's box, [title] and how many of its [files] are checked.
class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.model, required this.title, required this.files});

  final IgnoreDialogModel model;
  final String title;
  final List<IgnoreMatch> files;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final int on = files.where(model.checked).length;
    final all = on == files.length;
    return _CheckRow(
      value: all
          ? true
          : on == 0
          ? false
          : null,
      label: strings.ignoreStopAll(title),
      onToggle: () => model.check(files, on: !all),
      child: Text.rich(
        TextSpan(
          text: title,
          style: TextStyle(
            color: ZsColors.of(context).text,
            fontWeight: FontWeight.w500,
            fontVariations: const <FontVariation>[FontVariation.weight(500)],
          ),
          children: <InlineSpan>[
            TextSpan(text: '  ${strings.ignoreCount(on, files.length)}', style: _dim(context)),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// [file]'s box and path.
class _FileRow extends StatelessWidget {
  const _FileRow({required this.model, required this.file});

  final IgnoreDialogModel model;
  final IgnoreMatch file;

  @override
  Widget build(BuildContext context) {
    final bool on = model.checked(file);
    final TextStyle style = _mono(context);
    return Padding(
      padding: const EdgeInsets.only(left: 22),
      child: _CheckRow(
        value: on,
        label: context.l10n.ignoreStopFile(file.path),
        onToggle: () => model.check(<IgnoreMatch>[file], on: !on),
        child: LayoutBuilder(
          builder: (context, constraints) => Text(
            cutPath(file.path, fits: (cut) => _fits(context, cut, style, constraints.maxWidth)),
            style: style,
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}

/// A checkbox at [value] (null: mixed) named [label], with [child] beside it, whose click toggles it too.
class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.value, required this.label, required this.onToggle, required this.child});

  final bool? value;
  final String label;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: onToggle,
    child: Row(
      spacing: 8,
      children: <Widget>[
        ZsCheckbox(
          value: value,
          tristate: true,
          label: label,
          tooltip: false,
          onChanged: (_) => onToggle(),
        ),
        Expanded(child: ExcludeSemantics(child: child)),
      ],
    ),
  );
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
