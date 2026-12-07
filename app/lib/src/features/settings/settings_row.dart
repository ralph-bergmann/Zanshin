// SPDX-License-Identifier: MIT

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_message_text.dart';

/// A Settings row (DS components/settings/SettingsRow.*, settings.css:5-15,19-27): [label] (13), an optional [hint], an
/// [error] and the jj [configKey] in mono under it; [child] on the right, or full width below it when [stack].
///
/// With [onOpen] it is a navigation row: the whole row is one button (click, ↩, Space) showing [child] (a value) and
/// ›; hover `--fl-on`, pressed `--fl-press`.
class SettingsRow extends StatelessWidget {
  /// The row [label] with [child].
  const SettingsRow({
    required this.label,
    this.child,
    this.hint,
    this.error,
    this.configKey,
    this.stack = false,
    this.onOpen,
    this.identifier,
    super.key,
  });

  /// The label.
  final String label;

  /// The control (or, for a navigation row, the value).
  final Widget? child;

  /// A sentence under the label.
  final String? hint;

  /// The last write's error, under the label.
  final String? error;

  /// The jj config key the row writes, in mono.
  final String? configKey;

  /// Whether the control goes full width below the label.
  final bool stack;

  /// Opens the row's page; makes it a navigation row.
  final VoidCallback? onOpen;

  /// The navigation row's Semantics identifier.
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final Widget labels = _RowLabels(label: label, hint: hint, error: error, configKey: configKey);
    final VoidCallback? open = onOpen;
    // The density (DS density.css .zs-setrow, .zs-setrow.is-stack): the minimum gains the step, the padding half of it each side.
    final double step = ZsMetrics.of(context).rowStep;
    if (open == null) {
      return _ControlRow(labels: labels, control: child, stack: stack, step: step);
    }
    return ZsControlCore(
      identifier: identifier,
      onActivate: open,
      ring: ZsRingPlacement.inside,
      ringRadius: ZsMetrics.of(context).radiusWell,
      semantics: SemanticsProperties(button: true, label: label, hint: hint),
      builder: (context, status) => _NavigationRowFace(status: status, labels: labels, value: child, step: step),
    );
  }
}

/// The row's [label] with its optional [hint], [error] and [configKey] under it.
class _RowLabels extends StatelessWidget {
  const _RowLabels({required this.label, required this.hint, required this.error, required this.configKey});

  final String label;
  final String? hint;
  final String? error;
  final String? configKey;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? hint = this.hint;
    final String? error = this.error;
    final String? configKey = this.configKey;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        Text(label, style: ZsType.body.copyWith(height: 1.35, color: colors.text)),
        if (hint != null)
          Text(
            hint,
            style: ZsType.meta.copyWith(fontSize: ZsType.fsId, height: 1.4, color: colors.textDim),
          ),
        if (error != null)
          JjMessageText(
            error,
            style: ZsType.meta.copyWith(fontSize: ZsType.fsId, height: 1.4, color: colors.conflict),
          ),
        if (configKey != null)
          Text(
            configKey,
            style: ZsType.id.copyWith(fontSize: ZsType.fsXs, color: colors.textFaint),
          ),
      ],
    );
  }
}

/// A row with a [control]: beside the [labels], or full width below them when [stack]; [step] is the density's.
class _ControlRow extends StatelessWidget {
  const _ControlRow({required this.labels, required this.control, required this.stack, required this.step});

  final Widget labels;
  final Widget? control;
  final bool stack;
  final double step;

  @override
  Widget build(BuildContext context) {
    final Widget? control = this.control;
    final double half = step / 2;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: 46 + step),
      child: Padding(
        padding: stack
            ? EdgeInsets.fromLTRB(14, 10 + half, 14, 12 + half)
            : EdgeInsets.symmetric(horizontal: 14, vertical: 8 + half),
        child: stack
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: <Widget>[labels, ?control],
              )
            : Row(
                spacing: 16,
                children: <Widget>[
                  Expanded(child: labels),
                  ?control,
                ],
              ),
      ),
    );
  }
}

/// A navigation row's face in [status]: the [labels], then its [value] and ›; [step] is the density's.
class _NavigationRowFace extends StatelessWidget {
  const _NavigationRowFace({required this.status, required this.labels, required this.value, required this.step});

  final ZsControlStatus status;
  final Widget labels;
  final Widget? value;
  final double step;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final Widget? value = this.value;
    return ColoredBox(
      color: status.pressed
          ? colors.flPress
          : status.hovered
          ? colors.flOn
          : const Color(0x00000000),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 46 + step),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8 + step / 2),
          child: Row(
            spacing: 16,
            children: <Widget>[
              Expanded(child: labels),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: <Widget>[
                  ?value,
                  ZanshinIcon(ZI.chevronRight, size: ZsIconSize.sm, color: colors.textDim),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
