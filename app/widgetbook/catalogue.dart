// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, Theme, ThemeMode;
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show AccentSource;
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'appearance_addon.dart';
import 'folders/bookmarks.dart';
import 'folders/controls.dart';
import 'folders/graph.dart';
import 'folders/icons.dart';
import 'folders/materials.dart';
import 'folders/projects.dart';
import 'folders/shell.dart';
import 'folders/sync.dart';
import 'folders/undo_timeline.dart';
import 'folders/windows.dart';

final _log = Logger('zanshin.catalogue');

/// The catalogue's tree: Controls, Materials, Shell (Story 11.3), Projects (Story 11.5), Bookmarks (Story 10.14), Sync
/// (Story 11.8), Undo Timeline (Story 11.9), Windows, Icons and Graph (Story 10.1).
final catalogueDirectories = <WidgetbookNode>[
  controlsFolder,
  materialsFolder,
  shellFolder,
  projectsFolder,
  bookmarksFolder,
  syncFolder,
  undoTimelineFolder,
  windowsFolder,
  iconsFolder,
  graphFolder,
];

/// Every use case's path (`controls/switch/state-matrix`: the names joined by `/`, spaces as `-`, lower case).
Set<String> get catalogueUseCasePaths => WidgetbookRoot(
  children: catalogueDirectories,
).leaves.whereType<WidgetbookUseCase>().map((useCase) => useCase.path).toSet();

/// The review catalogue's window content (decision 16.29): a strip of `--window-hd-h` the window is dragged by (the
/// traffic lights sit there) over Widgetbook 3.25.0, which shows the use cases at the [model]'s route, and after each
/// [ZanshinCatalogueModel.open] at the route given.
///
/// The live shell theme (`ZanshinShell.getTheme` / `onThemeChanged`) reaches every use case through [ZsShellScope]
/// and [catalogueAppBuilder].
class ZanshinCatalogue extends StatelessWidget {
  /// The catalogue over [model], which its caller creates and disposes.
  const ZanshinCatalogue({required this.model, super.key});

  /// The route shown, the open count and the shell theme.
  final ZanshinCatalogueModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final ShellTheme? shell = model.shell;
      return Directionality(
        textDirection: TextDirection.ltr,
        child: ZsShellScope(
          shellTheme: shell,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ZsRoot(
                appearance: _appearance(shell),
                child: Builder(
                  builder: (context) => ZsWindowFill(
                    child: WindowDragArea(child: SizedBox(height: ZsMetrics.of(context).windowHdH)),
                  ),
                ),
              ),
              Expanded(
                child: Widgetbook(
                  key: ValueKey<(int, String)>((model.opened, model.route)),
                  initialRoute: model.route,
                  directories: catalogueDirectories,
                  addons: catalogueAddons(),
                  appBuilder: catalogueAppBuilder,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The catalogue's state: the route, the open count and the shell theme, which it follows from its creation to
/// [dispose]; [open] is what the Marionette extension `zanshinCatalogue.open` calls.
class ZanshinCatalogueModel extends ChangeNotifier {
  /// The catalogue's state, first at [initialRoute] (`/?path=controls/switch/state-matrix&appearance={theme:paper}`).
  ZanshinCatalogueModel({String initialRoute = '/'}) : _route = initialRoute {
    _changes = ZanshinShell.onThemeChanged.listen(_apply);
    unawaited(
      ZanshinShell.getTheme().then(_apply).catchError((Object error, StackTrace stackTrace) {
        _log.warning('The shell theme could not be read for the catalogue', error, stackTrace);
      }),
    );
  }

  String _route;

  /// Counts the opens, so opening the route already shown starts afresh too (after a reviewer moved on in it).
  var _opened = 0;
  ShellTheme? _shell;
  StreamSubscription<ShellTheme>? _changes;
  var _disposed = false;

  /// The route Widgetbook was last opened at.
  String get route => _route;

  /// How often [open] ran.
  int get opened => _opened;

  /// The shell theme, once read.
  ShellTheme? get shell => _shell;

  @override
  void dispose() {
    _disposed = true;
    unawaited(_changes?.cancel());
    super.dispose();
  }

  /// Shows [route] — a fresh Widgetbook, so its path and query groups are read again (Widgetbook 3 changes routes
  /// only through internal API).
  void open(String route) {
    _route = route;
    _opened++;
    notifyListeners();
  }

  void _apply(ShellTheme theme) {
    if (!_disposed && theme != _shell) {
      _shell = theme;
      notifyListeners();
    }
  }
}

/// The catalogue's addons: the Zanshin appearance first, then Widgetbook's own.
List<WidgetbookAddon> catalogueAddons() => <WidgetbookAddon>[
  AppearanceAddon(),
  TextScaleAddon(),
  InspectorAddon(),
  // GridAddon(),
  ZoomAddon(),
  AlignmentAddon(),
  // WHY: the semantics debugger is how a reviewer reads a control's VoiceOver tree in the catalogue; the addon is
  // marked experimental in Widgetbook 3.25.0 (story 11.11, decision 16.29).
  // ignore: experimental_member_use
  SemanticsAddon(),
  // WHY: slows every animation down, the review tool for the motion tokens; experimental in Widgetbook 3.25.0.
  // ignore: experimental_member_use
  TimeDilationAddon(),
];

/// What the app's windows show — the token theme for both modes, the shell's mode, the accent family following
/// macOS — around [child]: a use case (wrapped by the addons) or a catalogue window's content.
///
/// A catalogue window passes its [chrome] report (Story 11.4), from which this builder's `ZsRoot` takes full screen
/// and the traffic-light block, as the app's window root does, and whether it is [inactive] (Story 11.12); the
/// previews pass neither, keep the DS reference geometry and follow the Appearance addon only.
///
/// A window sized to its content passes [sizeToContent]: a navigator's overlay takes the largest size its constraints
/// allow, so the child then sits in an `Overlay.wrap(alwaysSizeToContent: true)` instead of a navigator, and the
/// window takes the child's size (Claude's proposal, Story 11.12).
Widget catalogueAppBuilder(
  BuildContext context,
  Widget child, {
  WindowChrome? chrome,
  bool inactive = false,
  bool sizeToContent = false,
}) {
  final ShellTheme? shell = ZsShellScope.maybeOf(context);
  final ZsAppearance appearance = _appearance(shell);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ZsAppTheme.build(appearance.copyWith(theme: ZsTheme.paper)),
    darkTheme: ZsAppTheme.build(appearance.copyWith(theme: ZsTheme.night)),
    // A catalogue window's override (the opening use case's theme) wins over macOS's appearance.
    themeMode: switch (ZsAppearanceOverride.maybeOf(context)?.theme?.brightness ?? shell?.brightness) {
      null => ThemeMode.system,
      Brightness.dark => ThemeMode.dark,
      Brightness.light => ThemeMode.light,
    },
    builder: (context, home) => ZsRoot(
      appearance: appearance.copyWith(
        theme: ZsTheme.of(Theme.of(context).brightness),
        fullScreen: chrome?.fullScreen,
        trafficLights: chrome?.trafficLights,
        inactive: inactive,
      ),
      shellTheme: shell,
      child: sizeToContent ? Overlay.wrap(alwaysSizeToContent: true, child: child) : home ?? const SizedBox.shrink(),
    ),
    home: sizeToContent ? null : child,
  );
}

ZsAppearance _appearance(ShellTheme? shell) => ZsAppearance.fromShell(
  theme: shell?.brightness == Brightness.light ? ZsTheme.paper : ZsTheme.night,
  accentSource: AccentSource.followMacOS,
  shell: shell,
);
