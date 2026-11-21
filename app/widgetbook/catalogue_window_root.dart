// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin/src/features/window/active_window_tracker.dart';
import 'package:zanshin/src/features/window/window_chrome_builder.dart';
import 'package:zanshin_shell/zanshin_shell.dart' show ShellTheme;
import 'package:zanshin_ui/zanshin_ui.dart';

import 'catalogue_view_model.dart';
import 'zanshin_catalogue.dart' show catalogueAppBuilder;

/// The root of every window the catalogue opens: [catalogueAppBuilder] over [child] with the window's chrome report
/// (Story 11.4) and its key status from [tracker] (Story 11.12), so its root takes the measured traffic-light block,
/// full screen and the inactive look as the app's window root does; the subtree is keyed `window:<windowKey>` for
/// Marionette's `ancestor_keys`. [sizeToContent] for a window without a size.
///
/// One [WindowChromeBuilder] per window; the new window is no descendant of the catalogue's, so it takes the
/// [shellTheme] and the [tracker] it was opened with.
class CatalogueWindowRoot extends StatelessWidget {
  /// The root of the catalogue window [windowKey] showing [child].
  @assistedInject
  const CatalogueWindowRoot({
    @assisted required this.windowKey,
    @assisted required this.tracker,
    @assisted required this.shellTheme,
    @assisted required this.child,
    @assisted this.theme,
    @assisted this.sizeToContent = false,
    @assisted super.key,
  });

  /// The window's key.
  final String windowKey;

  /// The theme of the use case that opened the window (the Appearance addon's), or null to follow macOS.
  final ZsTheme? theme;

  /// Which window is key.
  final ActiveWindowTracker tracker;

  /// The shell theme as the catalogue had it when the window opened.
  final ShellTheme? shellTheme;

  /// Whether the window is sized to its content.
  final bool sizeToContent;

  /// The window's content.
  final Widget child;

  @override
  Widget build(BuildContext context) => ZsAppearanceOverride(
    theme: theme,
    child: ZsShellScope(
      shellTheme: shellTheme,
      // The window's chrome watch lives and ends with this root.
      child: catalogueViewModelFactory(WindowChromeWatch.new)(
        builder: (context, watch, _) => WindowChromeBuilder(
          watch: watch,
          builder: (context, chrome) => ListenableBuilder(
            listenable: tracker,
            builder: (context, _) => catalogueAppBuilder(
              context,
              KeyedSubtree(key: ValueKey<String>('window:$windowKey'), child: child),
              chrome: chrome,
              inactive: !tracker.isActive(View.of(context).viewId),
              sizeToContent: sizeToContent,
            ),
          ),
        ),
      ),
    ),
  );
}
