// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_type.dart';
import 'zs_control.dart';
import 'zs_control_text.dart';
import 'zs_hover_press_builder.dart';
import 'zs_radio.dart';
import 'zs_tooltip.dart';

/// A radio group for one choice among options that need a sentence each (DS components/controls/Radio.{d.ts,jsx,
/// prompt.md}; controls.css:19-34), on `RadioGroup`: rows of a [ZsRadio] and its label (`--fs-control` `--text`)
/// with an optional hint (`--fs-id`, line height 1.4, `--text-dim`), gap 8, the rows 10 apart in a column or
/// 8 × 18 in a wrapping row.
///
/// A click on the label chooses. One Tab stop, the chosen radio (else the first); the arrows move, choose, wrap and
/// skip disabled options. A disabled option sits at .4, row and label together, and carries its reason on a wrapper
/// (a `ZsTooltip` and the radio's hint), overriding Radio.jsx's native disabled (DS readme.md:127). VoiceOver: a
/// radio group named [label] of radios.
class ZsRadioGroup<T> extends StatelessWidget implements ZsControl {
  /// A group of [options] showing [value].
  const ZsRadioGroup({
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.direction = Axis.vertical,
    this.identifier,
    super.key,
  });

  /// The options, in order.
  final List<ZsRadioOption<T>> options;

  /// The chosen value.
  final T? value;

  /// Called with the chosen value; null disables the group.
  final ValueChanged<T>? onChanged;

  /// The group's accessible name.
  final String? label;

  /// A column (default) or a wrapping row.
  final Axis direction;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      for (final ZsRadioOption<T> option in options) _RadioRow<T>(option: option, onChanged: onChanged),
    ];
    return Semantics(
      container: true,
      identifier: identifier,
      label: label,
      explicitChildNodes: true,
      child: RadioGroup<T>(
        groupValue: value,
        onChanged: _chosenOnly(onChanged),
        child: direction == Axis.vertical
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: rows,
              )
            : Wrap(spacing: 18, runSpacing: 8, children: rows),
      ),
    );
  }
}

/// One option of a [ZsRadioGroup].
@immutable
class ZsRadioOption<T> {
  /// An option for [value] labelled [label].
  const ZsRadioOption({required this.value, required this.label, this.hint, this.disabledReason});

  /// The value it chooses.
  final T value;

  /// The label beside the circle.
  final String label;

  /// A dim second line under the label.
  final String? hint;

  /// Why it cannot be chosen; the option stays visible at .4 and carries the reason.
  final String? disabledReason;
}

/// Passes a chosen value on to [onChanged]; `RadioGroup` also reports null, which the group never chooses.
ValueChanged<T?> _chosenOnly<T>(ValueChanged<T>? onChanged) => (chosen) {
  if (chosen != null) {
    onChanged?.call(chosen);
  }
};

// WHY: the State owns the GlobalKey that carries the radio, its focus and its state across the reason's tooltip
// coming and going.
// ignore: extra_lints/avoid_stateful_widget
class _RadioRow<T> extends StatefulWidget {
  const _RadioRow({required this.option, required this.onChanged});

  final ZsRadioOption<T> option;
  final ValueChanged<T>? onChanged;

  @override
  State<_RadioRow<T>> createState() => _RadioRowState<T>();
}

class _RadioRowState<T> extends State<_RadioRow<T>> {
  final GlobalKey _row = GlobalKey(debugLabel: 'ZsRadioGroup row');

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsRadioOption<T> option = widget.option;
    final String? reason = option.disabledReason;
    final bool enabled = widget.onChanged != null && reason == null;
    // The radio's own semantics (checked, enabled, in a mutually exclusive group) merge into this node; it adds only
    // the label and the reason, so no flag of the two overlaps.
    final Widget row = Semantics(
      key: _row,
      container: true,
      label: option.label,
      hint: reason,
      child: ZsHoverPressBuilder(
        builder: (context, {required hovered, required pressed}) => GestureDetector(
          excludeFromSemantics: true,
          onTap: enabled ? () => widget.onChanged?.call(option.value) : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: <Widget>[
              ZsRadio<T>(value: option.value, enabled: enabled, rowHovered: hovered),
              Flexible(
                child: ExcludeSemantics(
                  child: _RadioRowLabel(label: option.label, hint: option.hint, colors: colors),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final Widget dimmed = Opacity(opacity: enabled ? 1 : ZsMetrics.of(context).disabledOpacity, child: row);
    // No ExcludeFocus: a radio disabled while it has the focus keeps it, and takes no Tab stop once it is gone.
    return reason == null
        ? dimmed
        : ZsTooltip(
            message: reason,
            child: IgnorePointer(child: dimmed),
          );
  }
}

/// An option's label and its dim hint line.
class _RadioRowLabel extends StatelessWidget {
  const _RadioRowLabel({required this.label, required this.hint, required this.colors});

  final String label;
  final String? hint;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final String? hint = this.hint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        Text(
          label,
          style: zsSans(ZsType.fsControl, height: 15 / ZsType.fsControl).copyWith(color: colors.text),
        ),
        if (hint != null) Text(hint, style: zsSans(ZsType.fsId, height: 1.4).copyWith(color: colors.textDim)),
      ],
    );
  }
}
