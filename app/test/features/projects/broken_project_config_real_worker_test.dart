// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_core/zanshin_core.dart' show ConfigScope;

import '../../helpers/broken_config_repair.dart';
import '../../helpers/icon_registry.dart';

void main() {
  setUpIconRegistry();

  testWidgets(
    'a project whose own config file is no TOML opens once that file is repaired from the message',
    (tester) => repairBrokenConfigFile(tester, ConfigScope.repo),
  );
}
