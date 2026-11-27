// SPDX-License-Identifier: MIT

import 'package:freezed_annotation/freezed_annotation.dart';

part 'layout_settings.freezed.dart';
part 'layout_settings.g.dart';

/// The project window's remembered island widths (decisions 16.22, 16.42 (l); Story 11.3): the widths the user
/// dragged at the inspector's and the pinned panels' resize edges, one for the inspector and one shared by every
/// left panel, app-wide. They are written when a drag ends (and after key steps), never for the narrower width a
/// small window allows, so a temporarily narrow window leaves them as they are.
///
/// It also remembers the size of the inspector's file list beside its diff (Stories 10.38, 10.52): in points, one per
/// layout, written when a divider drag ends or on reset, never per move. The diff takes the rest, so resizing the
/// inspector keeps the list's size.
@freezed
abstract class LayoutSettings with _$LayoutSettings {
  /// Creates layout settings; omitted widths take the DS defaults (DS tokens/spacing.css:42).
  const factory LayoutSettings({
    /// The inspector's remembered width, `--inspector-w` 460 by default (at least 380, no maximum).
    @Default(460) double inspectorWidth,

    /// The left panels' remembered width, `--panel-w` 300 by default (at least 240, no maximum).
    @Default(300) double panelWidth,

    /// The file list's width while the files sit beside the diff, in points, 250 by default.
    @Default(250) double inspectorFilesWidth,

    /// The file list's height while the files sit above the diff, in points, 160 by default.
    @Default(160) double inspectorFilesHeight,
  }) = _LayoutSettings;

  /// Decodes from JSON; throws [CheckedFromJsonException] on a malformed document.
  factory LayoutSettings.fromJson(Map<String, Object?> json) => _$LayoutSettingsFromJson(json);
}
