// SPDX-License-Identifier: MIT

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

part 'appearance_settings.freezed.dart';
part 'appearance_settings.g.dart';

/// Look-and-feel settings.
@freezed
abstract class AppearanceSettings with _$AppearanceSettings {
  /// Creates appearance settings; an omitted [themeMode] follows the OS, an omitted [accentSource] the macOS accent,
  /// an omitted [density] is compact.
  const factory AppearanceSettings({
    /// The user's day/night choice; `system` follows the OS.
    @Default(ThemeMode.system) ThemeMode themeMode,

    /// Where the accent colour comes from; [AccentSource.followMacOS] by default.
    @Default(AccentSource.followMacOS) AccentSource accentSource,

    /// The density; [DensitySetting.compact] by default, and for a value this version does not know.
    @JsonKey(unknownEnumValue: DensitySetting.compact) @Default(DensitySetting.compact) DensitySetting density,

    /// The app-wide zoom in percent (90 · 100 · 110 · 125 · 150); 100 by default. The app snaps a value off
    /// those steps to the nearest one where it uses it.
    @Default(100) int zoom,

    /// How long the pointer (or keyboard focus) rests on a control before its tooltip shows, in milliseconds
    /// (0.3 · 0.5 · 0.7 · 1 · 1.5 · 2 s in Settings); 700 by default, `--delay-tooltip`. An off-list value is used
    /// as is.
    @Default(700) int tooltipShowMs,

    /// How long a shown tooltip stays before it hides by itself, in milliseconds (3 · 5 · 10 · 30 s in Settings);
    /// 5000 by default. 0 or less is Never: the tooltip stays until the pointer leaves.
    // WHY: Never is 0, not null: a nullable `@Default` field reads an explicit null back as the default.
    @Default(5000) int tooltipHideMs,
  }) = _AppearanceSettings;

  /// Decodes from JSON; throws [CheckedFromJsonException] on a malformed document.
  factory AppearanceSettings.fromJson(Map<String, Object?> json) => _$AppearanceSettingsFromJson(json);
}

/// Where the accent role (selection, focus, controls) takes its colour from: Settings › General's
/// "Accent colour: Follow macOS · Zanshin" (decision 16.2; Story 11.7 builds the row).
///
/// Claude's proposal for the names (Story 11.1).
enum AccentSource {
  /// The macOS accent picks the accent family; Multicolor shows Zanshin's own moon.
  followMacOS,

  /// Always Zanshin's own moon, whatever macOS reports.
  zanshin,
}

/// How much air the app's rows and cards get: Settings › General's "Density: Compact · Balanced · Comfy"
/// (Story 11.7; spacing tokens since Story 11.20).
enum DensitySetting {
  /// The DS spacing as it is (the default).
  compact,

  /// One step more space.
  balanced,

  /// Two steps more space.
  comfy,
}
