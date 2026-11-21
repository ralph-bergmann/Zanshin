// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import 'zs_control.dart';

/// A popover's hairline (DS components/surfaces/surfaces.css:11): 1 px `--fl-border`, margin 6 4 2.
class ZsPopoverSeparator extends StatelessWidget implements ZsControl {
  /// A separator.
  const ZsPopoverSeparator({this.identifier, super.key});

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Semantics(
      identifier: identifier,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
        child: SizedBox(height: 1, child: ColoredBox(color: ZsColors.of(context).flBorder)),
      ),
    ),
  );
}
