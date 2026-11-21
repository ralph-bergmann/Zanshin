// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_type.dart';
import 'zs_control.dart';

/// A popover's caps heading (DS components/surfaces/surfaces.css:10): `--type-caps` in `--text-dim`, padding 10 8 4.
class ZsPopoverHeader extends StatelessWidget implements ZsControl {
  /// A heading reading [label].
  const ZsPopoverHeader(this.label, {this.identifier, super.key});

  /// The heading.
  final String label;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    identifier: identifier,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
      child: Text(ZsType.caps(label), style: ZsType.capsLabel.copyWith(color: ZsColors.of(context).textDim)),
    ),
  );
}
