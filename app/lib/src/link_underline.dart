// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// The underline of a name that links to its commit (DS components/graph/graph.css, `.zs-cid.is-link`): dotted and faint
/// at rest, solid accent while [lit].
TextStyle linkUnderline(ZsColors colors, {required bool lit}) {
  final Color faint = colors.textFaint;
  return TextStyle(
    decoration: TextDecoration.underline,
    decorationStyle: lit ? TextDecorationStyle.solid : TextDecorationStyle.dotted,
    decorationColor: lit ? colors.accent : faint.withValues(alpha: faint.a * .7),
    // Dots of the font's own thickness are too fine to be seen on macOS.
    decorationThickness: lit ? null : 2,
  );
}
