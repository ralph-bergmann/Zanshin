// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'inspector_check.dart';

/// The width of the file and folder rows' check column (Story 10.42; design calm-study.css `.cs-gut`).
const double inspectorCheckGutter = 22;

/// A row's check column (design calm-study.css `.cs-gut`): 22 px at the row's left edge, the box centred and shown on
/// demand.
class InspectorCheckGutter extends StatelessWidget {
  /// The column of the box of [value].
  const InspectorCheckGutter({
    required this.value,
    required this.onPick,
    required this.label,
    required this.identifier,
    super.key,
  });

  /// The box's value: picked, not picked, or null for half-picked.
  final bool? value;

  /// Toggles [value].
  final VoidCallback? onPick;

  /// What VoiceOver reads for the box.
  final String label;

  /// The box's identifier.
  final String identifier;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: inspectorCheckGutter,
    child: Center(
      child: InspectorCheck(
        value: value,
        child: ZsCheckbox(
          value: value,
          tristate: true,
          onChanged: (_) => onPick?.call(),
          label: label,
          // The row's tooltip shows the path, only while the row cuts it (InspectorCutTooltip).
          tooltip: false,
          size: ZsCheckboxSize.sm,
          identifier: identifier,
        ),
      ),
    ),
  );
}
