// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Paints the button in [status].
typedef InspectorFlatButtonBuilder = Widget Function(ZsControlStatus status);

/// A flat button on [ZsControlCore]: a click or Space runs [onPressed], and ↩ too unless it is a checkbox ([checked]
/// set) or sits inside a sheet, dialog or form with a default button, where ↩ runs that default; [builder] paints it
/// per state.
class InspectorFlatButton extends StatelessWidget {
  /// The button reading [label].
  const InspectorFlatButton({
    required this.identifier,
    required this.label,
    required this.onPressed,
    required this.builder,
    this.checked,
    this.radius = 0,
    this.enabled = true,
    super.key,
  });

  /// Whether it takes clicks and keys; disabled it shows dimmed.
  final bool enabled;

  /// The node's identifier.
  final String identifier;

  /// What VoiceOver reads.
  final String label;

  /// Runs on activation.
  final VoidCallback onPressed;

  /// Paints the button in a state.
  final InspectorFlatButtonBuilder builder;

  /// A checkbox role with this value; null for a button.
  final bool? checked;

  /// The focus ring's corner radius.
  final double radius;

  @override
  Widget build(BuildContext context) => ZsControlCore(
    identifier: identifier,
    onActivate: onPressed,
    enabled: enabled,
    activateOnReturn: checked == null,
    ring: ZsRingPlacement.inside,
    ringRadius: radius,
    semantics: SemanticsProperties(button: checked == null, checked: checked, label: label),
    builder: (context, status) => builder(status),
  );
}
