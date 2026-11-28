// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextStyle;
import 'package:inject_annotation/inject_annotation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'installed_code_fonts.dart';
import 'window_chrome_builder.dart';
import 'window_zoom_box.dart';

/// Theme state for a window root: the persisted [ThemeMode] and accent choice
/// plus the live macOS shell theme, resolved into the mode `MaterialApp` should
/// use and the [ZsAppearance] its windows show. It follows the settings store;
/// the native window chrome follows the theme through `WindowAppearanceSync`.
@inject
class ZanshinAppViewModel extends ChangeNotifier {
  ZanshinAppViewModel(this._settings, this._codeFonts) {
    // Changes from anywhere (another window, another widget) reach this VM.
    _settings.addListener(notifyListeners);
    _codeFonts.addListener(notifyListeners);
  }

  /// The token layer's density for the Settings [density].
  static ZsDensity zsDensityOf(DensitySetting density) => switch (density) {
    DensitySetting.compact => ZsDensity.compact,
    DensitySetting.balanced => ZsDensity.balanced,
    DensitySetting.comfy => ZsDensity.comfy,
  };

  static bool get _onMacOS => !kIsWeb && Platform.isMacOS;

  /// The window's chrome report, for its `WindowChromeBuilder`.
  final chromeWatch = WindowChromeWatch();

  final SettingsStore _settings;
  final InstalledCodeFonts _codeFonts;
  ShellTheme? _shellTheme;
  StreamSubscription<ShellTheme>? _subscription;
  var _disposed = false;

  /// Last theme reported by the macOS shell; null until the platform answered.
  ShellTheme? get shellTheme => _shellTheme;

  /// The user's persisted choice (may be `system`).
  ThemeMode get selectedMode => _settings.value.appearance.themeMode;

  /// The Settings density, which [appearance] carries to the token layer (rows, cards and gaps; Story 11.20).
  DensitySetting get density => _settings.value.appearance.density;

  /// The Settings zoom in percent, snapped to its step (Story 11.20).
  int get zoom => zoomStepOf(_settings.value.appearance.zoom);

  /// The zoom as a scale factor: 1.25 for 125 %.
  double get zoomScale => zoomScaleOf(_settings.value.appearance.zoom);

  /// The style of code in diffs and the config file editor, from the Settings code font and size.
  TextStyle get codeStyle => codeTextStyle(_settings.value.general, _codeFonts.families);

  /// The mode `MaterialApp` should use.
  ///
  /// A forced mode wins outright; in system mode the shell channel is
  /// authoritative for day/night on macOS. The channel keeps reporting the
  /// SYSTEM value even while the window appearance is overridden (the
  /// override is per-window), so switching back to system stays correct.
  ThemeMode get effectiveMode {
    final ShellTheme? shellTheme = _shellTheme;
    return switch (selectedMode) {
      ThemeMode.system when shellTheme != null =>
        shellTheme.brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      _ => selectedMode,
    };
  }

  /// What the app's windows show: the theme from [effectiveMode] (night until the shell resolves `system`; the window
  /// root follows the `MaterialApp`'s resolved brightness either way), the accent family from the Settings choice
  /// and the shell's report (decision 16.2; [ZsAccentFamily.resolve]), the shell's accessibility flags, the
  /// Settings density and the Settings tooltip timing (a hide time of 0 or less is Never).
  ///
  /// Full screen, the traffic-light block and the key status are per window: the window root (`ZanshinWindowRoot`)
  /// copies them in from its chrome report (Story 11.4) and from the active-window tracker (Story 11.12).
  ZsAppearance get appearance {
    final AppearanceSettings settings = _settings.value.appearance;
    return ZsAppearance.fromShell(
      theme: effectiveMode == ThemeMode.light ? ZsTheme.paper : ZsTheme.night,
      accentSource: settings.accentSource,
      shell: _shellTheme,
    ).copyWith(
      density: zsDensityOf(density),
      tooltips: ZsTooltipTiming(
        delay: Duration(milliseconds: settings.tooltipShowMs),
        hide: settings.tooltipHideMs <= 0 ? null : Duration(milliseconds: settings.tooltipHideMs),
      ),
    );
  }

  /// Persists the zoom [percent]; every window follows through the store.
  Future<void> setZoom(int percent) => _settings.update((s) => s.copyWith.appearance(zoom: zoomStepOf(percent)));

  /// One-shot setup for `ViewModelBuilder`'s `init`.
  ///
  /// On macOS: start the shell-theme query and subscription (both unawaited,
  /// so the first frame renders immediately with Flutter's own brightness).
  void init() {
    if (!_onMacOS) {
      return;
    }
    unawaited(ZanshinShell.getTheme().then(_applyShellTheme));
    _subscription = ZanshinShell.onThemeChanged.listen(_applyShellTheme);
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.removeListener(notifyListeners);
    _codeFonts.removeListener(notifyListeners);
    unawaited(_subscription?.cancel());
    chromeWatch.dispose();
    super.dispose();
  }

  void _applyShellTheme(ShellTheme theme) {
    // A late getTheme() answer after dispose must not notify a disposed notifier;
    // an unchanged report (the plugin emits on several notifications) rebuilds nothing.
    if (_disposed || theme == _shellTheme) {
      return;
    }
    _shellTheme = theme;
    notifyListeners();
  }
}
