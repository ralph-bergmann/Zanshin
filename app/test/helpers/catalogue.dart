// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/window/active_window_tracker.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../widgetbook/folders/windows.dart';
import '../../widgetbook/zanshin_catalogue.dart';
import 'icon_registry.dart';

/// The catalogue window's content at [route], as `widgetbook/main.dart` builds it (no window is opened), over
/// [model] (by default a fresh one at [route], disposed with the test), [windows] (by default ones that never exit the
/// process) and [tracker] (by default a fresh one, disposed with the test).
Widget catalogueAt(String route, {ZanshinCatalogueModel? model, AppWindows? windows, ActiveWindowTracker? tracker}) =>
    IconRegistryScope(
      registry: testIconRegistry,
      child: CatalogueWindows(
        windows: windows ?? AppWindows(exitProcess: () async {}),
        tracker: tracker ?? _tracker(),
        child: ZanshinCatalogue(model: model ?? catalogueModel(route)),
      ),
    );

/// A catalogue model at [route], disposed with the test.
ZanshinCatalogueModel catalogueModel(String route) {
  final model = ZanshinCatalogueModel(initialRoute: route);
  addTearDown(model.dispose);
  return model;
}

/// The catalogue window's size.
void useCatalogueWindow(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1440, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Whether the Appearance addon's canvas in [theme] is on screen.
Finder canvasOf(ZsTheme theme) {
  final Color canvas = ZsColors.resolve(ZsAppearance(theme: theme)).canvasBase;
  return find.byWidgetPredicate((widget) => widget is ColoredBox && widget.color == canvas);
}

ActiveWindowTracker _tracker() {
  final tracker = ActiveWindowTracker();
  addTearDown(tracker.dispose);
  return tracker;
}
