// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// The island an empty slot shows until its story lands: 44 × 44 (`--chrome-h`) bar glass with nothing on it
/// (Claude's proposal); VoiceOver skips it.
class ShellEmptyIsland extends StatelessWidget {
  /// An empty island.
  const ShellEmptyIsland({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: ZsMetrics.of(context).chromeH,
      child: const ZsIsland(child: SizedBox.shrink()),
    ),
  );
}
