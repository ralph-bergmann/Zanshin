// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Loads Inter and JetBrains Mono, for a limit that the test font, every glyph as wide as its size, cannot show. They
/// stay loaded for the rest of the test file.
Future<void> loadAppFonts(WidgetTester tester) => tester.runAsync(() async {
  for (final (String family, String asset) in <(String, String)>[
    (ZsType.sansFamily, 'packages/zanshin_ui/assets/fonts/Inter/Inter-VariableFont_opsz,wght.ttf'),
    (ZsType.monoFamily, 'packages/zanshin_ui/assets/fonts/JetBrains_Mono/JetBrainsMono-VariableFont_wght.ttf'),
  ]) {
    await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
  }
});
