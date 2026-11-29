// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'inspector_check_reveal.dart';

/// Forces every [InspectorCheckReveal] below revealed — for the catalogue, where Marionette cannot hover.
class InspectorChecksShown extends InheritedWidget {
  /// Shows every pick box in [child].
  const InspectorChecksShown({required super.child, super.key});

  /// Whether one sits above [context].
  // WHY: a lookup read by other libraries (inspector_check_reveal.dart).
  // ignore: extra_lints/prefer_widget_private_members
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InspectorChecksShown>() != null;

  @override
  bool updateShouldNotify(InspectorChecksShown oldWidget) => false;
}
