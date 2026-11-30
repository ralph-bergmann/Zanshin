// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'zs_appearance.dart';

/// Overrides parts of the appearance a window root resolves, for tests and the catalogue's Appearance addon (11.11);
/// the app itself never offers an in-app switch for the system settings. Place it above a `ZsRoot`.
class ZsAppearanceOverride extends InheritedWidget {
  /// Overrides every non-null value for the window roots below.
  const ZsAppearanceOverride({
    required super.child,
    this.theme,
    this.family,
    this.increasedContrast,
    this.reduceMotion,
    this.reduceTransparency,
    this.inactive,
    this.fullScreen,
    super.key,
  });

  /// The nearest override, or null.
  static ZsAppearanceOverride? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZsAppearanceOverride>();

  /// Replaces [ZsAppearance.theme] when set.
  final ZsTheme? theme;

  /// Replaces [ZsAppearance.family] when set.
  final ZsAccentFamily? family;

  /// Replaces [ZsAppearance.increasedContrast] when set.
  final bool? increasedContrast;

  /// Replaces [ZsAppearance.reduceMotion] when set.
  final bool? reduceMotion;

  /// Replaces [ZsAppearance.reduceTransparency] when set.
  final bool? reduceTransparency;

  /// Replaces [ZsAppearance.inactive] when set.
  final bool? inactive;

  /// Replaces [ZsAppearance.fullScreen] when set.
  final bool? fullScreen;

  @override
  bool updateShouldNotify(ZsAppearanceOverride oldWidget) =>
      theme != oldWidget.theme ||
      family != oldWidget.family ||
      increasedContrast != oldWidget.increasedContrast ||
      reduceMotion != oldWidget.reduceMotion ||
      reduceTransparency != oldWidget.reduceTransparency ||
      inactive != oldWidget.inactive ||
      fullScreen != oldWidget.fullScreen;
}
