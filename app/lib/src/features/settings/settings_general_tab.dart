// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:zanshin_core/zanshin_core.dart' show ConfigEntry, ConfigScope, ConfigValueSource;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/inspector_diff_view.dart' show diffContextChoices, diffWhitespaceLabel;
import '../graph/project_files.dart' show DetectEditors, detectedEditors, editorLaunchers;
import '../window/installed_code_fonts.dart' show codeFontMissing, codeSizeChoices, codeSizeMax, codeSizeMin;
import '../window/window_zoom_box.dart';
import 'settings_author_fact.dart';
import 'settings_group.dart';
import 'settings_row.dart';
import 'settings_text_field.dart';
import 'settings_view_model.dart';

part 'settings_general_tab.factory.dart';

/// "From ‹scope› config" when [entry] comes from another layer than [own], else null (Story 11.7).
String? settingsSourceHint(AppLocalizations s, ConfigEntry? entry, ConfigValueSource own) {
  if (entry == null || entry.source == own) {
    return null;
  }
  return s.settingsFromScope(switch (entry.source) {
    ConfigValueSource.defaults => 'default', // l10n-ignore: jj's layer name
    ConfigValueSource.system => 'system', // l10n-ignore: jj's layer name
    ConfigValueSource.envBase || ConfigValueSource.envOverrides => 'environment', // l10n-ignore: jj's layer name
    ConfigValueSource.user => 'user', // l10n-ignore: jj's layer name
    ConfigValueSource.repo => 'repo', // l10n-ignore: jj's layer name
    ConfigValueSource.workspace => 'workspace', // l10n-ignore: jj's layer name
  });
}

/// The "Show tooltips after" choices in milliseconds (DS Settings card, Story 11.32).
const _tooltipShowChoices = <int>[300, 500, 700, 1000, 1500, 2000];

/// The stored "Hide tooltips after" value for Never.
const _tooltipHideNever = 0;

/// The "Hide tooltips after" choices in milliseconds, the last one Never.
const _tooltipHideChoices = <int>[3000, 5000, 10000, 30000, _tooltipHideNever];

/// "0.7 s", or "0.7 s · default" for the default choice.
String _secondsLabel(AppLocalizations s, int ms, {required bool isDefault}) =>
    isDefault ? s.settingsSecondsDefault(ms / 1000) : s.settingsSeconds(ms / 1000);

/// Settings › General (Story 11.7): Appearance (Theme, Density, Zoom, Accent colour, and since Story 11.32 Show
/// tooltips after and Hide tooltips after), While you scroll (Hide controls),
/// Diffs (Layout, the Changed words switch, jj's `diff.color-words.max-inline-alternation` and `.context` at user
/// scope, and the inspector's File list, Story 10.39), Editor (Story 10.39) and Identity (`user.name`, `user.email` at
/// user scope).
class SettingsGeneralTab extends StatelessWidget {
  /// The tab over [vm]; [editors] answers the launchers on the login shell's `PATH`.
  ///
  /// A null `editors` means [detectedEditors]: the generated factory drops parameter defaults, so the default is here.
  @assistedInject
  const SettingsGeneralTab({
    @assisted required this.vm,
    required this.authorFacts,
    @assisted DetectEditors? editors,
    @assisted super.key,
  }) : editors = editors ?? detectedEditors;

  /// The view model.
  final SettingsViewModel vm;

  /// Creates `@`'s author fact under Identity.
  final SettingsAuthorFactFactory authorFacts;

  /// The editor launchers found on the login shell's `PATH` ([detectedEditors] in the app).
  final DetectEditors editors;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final AppSettings prefs = vm.preferences;
    final GeneralSettings general = prefs.general;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: <Widget>[
        _AppearanceGroup(vm: vm, appearance: prefs.appearance),
        SettingsGroup(
          title: s.settingsWhileScrolling,
          children: <Widget>[
            SettingsRow(
              label: s.settingsHideControls,
              hint: s.settingsHideControlsHint,
              child: ZsSwitch(
                label: s.settingsHideControlsSwitch,
                identifier: 'settings-hide-controls',
                value: general.hideControls,
                onChanged: (hide) => vm.updatePreferences((settings) => settings.copyWith.general(hideControls: hide)),
              ),
            ),
          ],
        ),
        _DiffsGroup(vm: vm, general: general),
        _EditorGroup(vm: vm, editor: general.editor, detect: editors),
        _IdentityGroup(vm: vm),
        // Not a child while it shows nothing: the Column would put its spacing before an empty box.
        if (vm.workingCopyAuthor != null) authorFacts.create(vm: vm),
      ],
    );
  }
}

/// Settings › General › Appearance: Theme, Density, Zoom, Accent colour and the two tooltip delays.
class _AppearanceGroup extends StatelessWidget {
  const _AppearanceGroup({required this.vm, required this.appearance});

  final SettingsViewModel vm;
  final AppearanceSettings appearance;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsGroup(
      title: s.settingsAppearance,
      children: <Widget>[
        SettingsRow(
          label: s.settingsTheme,
          child: ZsSegmented<ThemeMode>(
            variant: ZsSegmentedVariant.inset,
            label: s.settingsTheme,
            identifier: 'settings-theme',
            segments: <ZsSegment<ThemeMode>>[
              ZsSegment<ThemeMode>(value: ThemeMode.light, label: s.settingsThemePaper, icon: ZI.sun),
              ZsSegment<ThemeMode>(value: ThemeMode.dark, label: s.settingsThemeNight, icon: ZI.moon),
              ZsSegment<ThemeMode>(value: ThemeMode.system, label: s.settingsThemeAuto, icon: ZI.auto),
            ],
            value: appearance.themeMode,
            onChanged: vm.setThemeMode,
          ),
        ),
        _DensityRow(vm: vm, chosen: appearance.density),
        _ZoomRow(vm: vm, chosen: appearance.zoom),
        _AccentRow(vm: vm, chosen: appearance.accentSource),
        _TooltipShowRow(vm: vm, chosen: appearance.tooltipShowMs),
        _TooltipHideRow(vm: vm, chosen: appearance.tooltipHideMs),
      ],
    );
  }
}

/// The Density row: compact, balanced or comfy.
class _DensityRow extends StatelessWidget {
  const _DensityRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final DensitySetting chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsDensity,
      hint: s.settingsDensityHint,
      child: ZsSegmented<DensitySetting>(
        variant: ZsSegmentedVariant.inset,
        label: s.settingsDensity,
        identifier: 'settings-density',
        segments: <ZsSegment<DensitySetting>>[
          ZsSegment<DensitySetting>(value: DensitySetting.compact, label: s.settingsDensityCompact),
          ZsSegment<DensitySetting>(value: DensitySetting.balanced, label: s.settingsDensityBalanced),
          ZsSegment<DensitySetting>(value: DensitySetting.comfy, label: s.settingsDensityComfy),
        ],
        value: chosen,
        onChanged: (density) => vm.updatePreferences((settings) => settings.copyWith.appearance(density: density)),
      ),
    );
  }
}

/// The Zoom row: the zoom steps, actual size among them.
class _ZoomRow extends StatelessWidget {
  const _ZoomRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final int chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsZoom,
      hint: s.settingsZoomHint,
      child: ZsSelect<int>(
        label: s.settingsZoom,
        identifier: 'settings-zoom',
        options: <ZsSelectEntry<int>>[
          for (final int step in zoomSteps)
            ZsSelectOption<int>(
              value: step,
              label: step == zoomActualSize ? s.settingsZoomActualSize : s.settingsZoomStep(step),
            ),
        ],
        value: zoomStepOf(chosen),
        onChanged: (zoom) => vm.updatePreferences((settings) => settings.copyWith.appearance(zoom: zoom)),
      ),
    );
  }
}

/// The Accent colour row: macOS's accent or Zanshin's.
class _AccentRow extends StatelessWidget {
  const _AccentRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final AccentSource chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsAccent,
      hint: s.settingsAccentHint,
      child: ZsSegmented<AccentSource>(
        variant: ZsSegmentedVariant.inset,
        label: s.settingsAccent,
        identifier: 'settings-accent',
        segments: <ZsSegment<AccentSource>>[
          ZsSegment<AccentSource>(value: AccentSource.followMacOS, label: s.settingsAccentMacOS),
          ZsSegment<AccentSource>(value: AccentSource.zanshin, label: s.settingsAccentZanshin),
        ],
        value: chosen,
        onChanged: (source) => vm.updatePreferences((settings) => settings.copyWith.appearance(accentSource: source)),
      ),
    );
  }
}

/// The "Show tooltips after" row, [chosen] selected.
class _TooltipShowRow extends StatelessWidget {
  const _TooltipShowRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final int chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsTooltipShow,
      hint: s.settingsTooltipShowHint,
      child: ZsSelect<int>(
        label: s.settingsTooltipShow,
        identifier: 'settings-tooltip-show',
        options: <ZsSelectEntry<int>>[
          for (final int ms in _tooltipShowChoices)
            ZsSelectOption<int>(
              value: ms,
              label: _secondsLabel(s, ms, isDefault: ms == const AppearanceSettings().tooltipShowMs),
            ),
        ],
        value: chosen,
        onChanged: (ms) => vm.updatePreferences((settings) => settings.copyWith.appearance(tooltipShowMs: ms)),
      ),
    );
  }
}

/// The "Hide tooltips after" row, [chosen] selected.
class _TooltipHideRow extends StatelessWidget {
  const _TooltipHideRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final int chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsTooltipHide,
      hint: s.settingsTooltipHideHint,
      child: ZsSelect<int>(
        label: s.settingsTooltipHide,
        identifier: 'settings-tooltip-hide',
        options: <ZsSelectEntry<int>>[
          for (final int ms in _tooltipHideChoices)
            ZsSelectOption<int>(
              value: ms,
              label: ms == _tooltipHideNever
                  ? s.settingsTooltipHideNever
                  : _secondsLabel(s, ms, isDefault: ms == const AppearanceSettings().tooltipHideMs),
            ),
        ],
        // Any value of 0 or less is Never (0).
        value: math.max(_tooltipHideNever, chosen),
        onChanged: (ms) => vm.updatePreferences((settings) => settings.copyWith.appearance(tooltipHideMs: ms)),
      ),
    );
  }
}

/// Settings › General › Diffs: Layout, Scroll sides together, Code font and size, Whitespace, Changed words, jj's two
/// `diff.color-words.*` numbers and the File list.
class _DiffsGroup extends StatelessWidget {
  const _DiffsGroup({required this.vm, required this.general});

  final SettingsViewModel vm;
  final GeneralSettings general;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsGroup(
      title: s.settingsDiffs,
      children: <Widget>[
        _DiffLayoutRow(vm: vm, chosen: general.diffLayout),
        _DiffScrollTogetherRow(vm: vm, on: general.diffScrollTogether),
        _CodeFontRow(vm: vm, saved: general.codeFont),
        _CodeSizeRow(vm: vm, saved: general.codeSize),
        _DiffWhitespaceRow(vm: vm, chosen: general.diffWhitespace),
        SettingsRow(
          label: s.settingsDiffWordMarks,
          hint: s.settingsDiffWordMarksHint,
          child: ZsSwitch(
            label: s.settingsDiffWordMarksSwitch,
            identifier: 'settings-diff-marks',
            value: general.diffWordMarks,
            onChanged: (on) => vm.updatePreferences((settings) => settings.copyWith.general(diffWordMarks: on)),
          ),
        ),
        _DiffNumberRow(
          vm: vm,
          configKey: SettingsKeys.diffInline,
          label: s.settingsDiffInline,
          hint: s.settingsDiffInlineHint,
          identifier: 'settings-diff-inline',
          fallback: 3,
          min: -1,
          fixed: const <int>[0, 1, 2, 3, 5],
        ),
        _DiffNumberRow(
          vm: vm,
          configKey: SettingsKeys.diffContext,
          label: s.settingsDiffContext,
          hint: s.settingsDiffContextHint,
          identifier: 'settings-diff-context',
          fallback: 3,
          min: 0,
          fixed: diffContextChoices,
        ),
        _DiffFileListRow(vm: vm, chosen: general.diffFileList),
      ],
    );
  }
}

/// The Scroll sides together row: whether one horizontal scroll moves both sides of a side-by-side diff.
class _DiffScrollTogetherRow extends StatelessWidget {
  const _DiffScrollTogetherRow({required this.vm, required this.on});

  final SettingsViewModel vm;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsDiffScrollTogether,
      hint: s.settingsDiffScrollTogetherHint,
      child: ZsSwitch(
        label: s.settingsDiffScrollTogetherSwitch,
        identifier: 'settings-diff-scroll-together',
        value: on,
        onChanged: (on) => vm.updatePreferences((settings) => settings.copyWith.general(diffScrollTogether: on)),
      ),
    );
  }
}

/// The diff Layout row: unified or side by side.
class _DiffLayoutRow extends StatelessWidget {
  const _DiffLayoutRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final DiffLayoutSetting chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsDiffLayout,
      child: ZsSegmented<DiffLayoutSetting>(
        variant: ZsSegmentedVariant.inset,
        label: s.settingsDiffLayoutLabel,
        identifier: 'settings-diff-layout',
        segments: <ZsSegment<DiffLayoutSetting>>[
          ZsSegment<DiffLayoutSetting>(value: DiffLayoutSetting.unified, label: s.settingsDiffUnified),
          ZsSegment<DiffLayoutSetting>(value: DiffLayoutSetting.sideBySide, label: s.settingsDiffSideBySide),
        ],
        value: chosen,
        onChanged: (layout) => vm.updatePreferences((settings) => settings.copyWith.general(diffLayout: layout)),
      ),
    );
  }
}

/// The diff Whitespace row.
class _DiffWhitespaceRow extends StatelessWidget {
  const _DiffWhitespaceRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final DiffWhitespaceSetting chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsDiffWhitespace,
      child: ZsSelect<DiffWhitespaceSetting>(
        label: s.settingsDiffWhitespace,
        identifier: 'settings-diff-whitespace',
        options: <ZsSelectEntry<DiffWhitespaceSetting>>[
          for (final DiffWhitespaceSetting setting in DiffWhitespaceSetting.values)
            ZsSelectOption<DiffWhitespaceSetting>(value: setting, label: diffWhitespaceLabel(s, setting)),
        ],
        value: chosen,
        onChanged: (whitespace) =>
            vm.updatePreferences((settings) => settings.copyWith.general(diffWhitespace: whitespace)),
      ),
    );
  }
}

/// The inspector's File list row: flat or tree.
class _DiffFileListRow extends StatelessWidget {
  const _DiffFileListRow({required this.vm, required this.chosen});

  final SettingsViewModel vm;
  final DiffFileListSetting chosen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsDiffFileList,
      child: ZsSegmented<DiffFileListSetting>(
        variant: ZsSegmentedVariant.inset,
        label: s.settingsDiffFileList,
        identifier: 'settings-diff-file-list',
        segments: <ZsSegment<DiffFileListSetting>>[
          ZsSegment<DiffFileListSetting>(value: DiffFileListSetting.flat, label: s.settingsDiffFileListFlat),
          ZsSegment<DiffFileListSetting>(value: DiffFileListSetting.tree, label: s.settingsDiffFileListTree),
        ],
        value: chosen,
        onChanged: (list) => vm.updatePreferences((settings) => settings.copyWith.general(diffFileList: list)),
      ),
    );
  }
}

/// Settings › General › Identity: `user.name` and `user.email` at user scope.
class _IdentityGroup extends StatelessWidget {
  const _IdentityGroup({required this.vm});

  final SettingsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsGroup(
      title: s.settingsIdentity,
      children: <Widget>[
        for (final (String key, String label, String id) in <(String, String, String)>[
          (SettingsKeys.userName, s.settingsName, 'settings-user-name'),
          (SettingsKeys.userEmail, s.settingsEmail, 'settings-user-email'),
        ])
          SettingsRow(
            label: label,
            hint: settingsSourceHint(s, vm.effective(key, project: false), ConfigValueSource.user),
            configKey: key,
            child: SizedBox(
              width: 240,
              child: SettingsTextField(
                value: vm.stringValue(key, project: false),
                label: label,
                identifier: id,
                error: vm.errors[key],
                register: vm.registerFlush,
                unregister: vm.unregisterFlush,
                onCommit: (text) => vm.setString(ConfigScope.user, key, text),
              ),
            ),
          ),
      ],
    );
  }
}

/// The Code font row: the built-in font first, then the installed fixed-pitch families with the [saved] one added in
/// order when it is not among them (marked missing once the list is known; nothing is written).
class _CodeFontRow extends StatelessWidget {
  const _CodeFontRow({required this.vm, required this.saved});

  final SettingsViewModel vm;
  final String? saved;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String? saved = this.saved;
    const builtIn = 'JetBrains Mono'; // l10n-ignore: the built-in font's name
    final List<String>? installed = vm.codeFonts.families;
    final bool missing = codeFontMissing(saved, installed);
    // An installed JetBrains Mono would repeat the built-in entry; it shows only when it is the saved family.
    final List<String> families = <String>{
      for (final String family in installed ?? const <String>[])
        if (family != builtIn) family,
      ?saved,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return SettingsRow(
      label: s.settingsCodeFont,
      // The choice field is too narrow for the explanation, so the hint carries it.
      hint: missing && saved != null ? s.settingsCodeFontMissingHint(saved, builtIn) : s.settingsCodeFontHint,
      // A long family name ellipsizes in the trigger; the list shows it whole.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: ZsSelect<String?>(
          label: s.settingsCodeFont,
          identifier: 'settings-code-font',
          options: <ZsSelectEntry<String?>>[
            ZsSelectOption<String?>(value: null, label: s.settingsCodeFontBuiltIn(builtIn)),
            for (final String family in families)
              ZsSelectOption<String?>(
                value: family,
                label: missing && family == saved ? s.settingsCodeFontMissing(family) : family,
              ),
          ],
          value: saved,
          onChanged: (family) => vm.updatePreferences((settings) => settings.copyWith.general(codeFont: family)),
        ),
      ),
    );
  }
}

/// The Code size row: the design's sizes in points, a hand-edited [saved] size added in order as it draws (clamped).
class _CodeSizeRow extends StatelessWidget {
  const _CodeSizeRow({required this.vm, required this.saved});

  final SettingsViewModel vm;
  final int saved;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final int size = saved.clamp(codeSizeMin, codeSizeMax);
    final List<int> sizes = <int>{...codeSizeChoices, size}.toList()..sort();
    return SettingsRow(
      label: s.settingsCodeSize,
      hint: s.settingsCodeSizeHint,
      child: ZsSelect<int>(
        label: s.settingsCodeSize,
        identifier: 'settings-code-size',
        options: <ZsSelectEntry<int>>[
          for (final int n in sizes)
            ZsSelectOption<int>(
              value: n,
              label: n == const GeneralSettings().codeSize ? s.settingsCodeSizeDefault(n) : s.settingsCodeSizePoints(n),
            ),
        ],
        value: size,
        onChanged: (n) => vm.updatePreferences((settings) => settings.copyWith.general(codeSize: n)),
      ),
    );
  }
}

/// [base] plus the source note (none for jj's defaults or the user config) and the open project's override note.
String? _diffHint(AppLocalizations s, SettingsViewModel vm, String key, String? base) {
  final ConfigEntry? entry = vm.effective(key, project: false);
  final String? source = entry?.source == ConfigValueSource.defaults
      ? null
      : settingsSourceHint(s, entry, ConfigValueSource.user);
  final String? project = vm.projectSetsOwn(key) ? s.settingsProjectSetsOwn : null;
  final String hint = <String?>[base, source, project].nonNulls.join(' ');
  return hint.isEmpty ? null : hint;
}

/// A write error, else "jj can't read …" while the raw value is unreadable.
String? _diffError(AppLocalizations s, SettingsViewModel vm, String key, {required bool unreadable}) =>
    vm.errors[key] ?? (unreadable ? s.settingsJjCantRead(vm.effective(key, project: false)?.value ?? '') : null);

/// The label of choice [n] in the row of [key]: Never, Always and "Up to n" for Inline changes, the number for
/// Context lines.
String _diffOptionLabel(AppLocalizations s, String key, int n) => key == SettingsKeys.diffInline
    ? switch (n) {
        0 => s.settingsDiffInlineNever,
        -1 => s.settingsDiffInlineAlways,
        _ => s.settingsDiffInlineUpTo(n),
      }
    : '$n';

/// A `diff.color-words.*` integer row: [fixed] choices (with −1 last when [min] is −1), the effective value added in
/// order when off the list; no entry is jj's [fallback], a value jj can't read chooses nothing.
class _DiffNumberRow extends StatelessWidget {
  const _DiffNumberRow({
    required this.vm,
    required this.configKey,
    required this.label,
    required this.hint,
    required this.identifier,
    required this.fallback,
    required this.min,
    required this.fixed,
  });

  final SettingsViewModel vm;
  final String configKey;
  final String label;
  final String hint;
  final String identifier;
  final int fallback;
  final int min;
  final List<int> fixed;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String key = configKey;
    final String? raw = vm.effective(key, project: false)?.value;
    // [fallback] mirrors jj-cli's built-in default at v0.47.0 and applies only when no layer lists the key.
    final int? parsed = raw == null ? fallback : int.tryParse(raw.trim());
    final int? value = parsed != null && parsed >= min ? parsed : null;
    final List<int> finite = <int>{...fixed, if (value != null && value >= 0) value}.toList()..sort();
    final choices = <int>[...finite, if (min < 0) -1];
    return SettingsRow(
      label: label,
      hint: _diffHint(s, vm, key, hint),
      error: _diffError(s, vm, key, unreadable: value == null),
      configKey: key,
      child: ZsSelect<int?>(
        label: label,
        identifier: identifier,
        options: <ZsSelectEntry<int?>>[
          for (final int n in choices) ZsSelectOption<int?>(value: n, label: _diffOptionLabel(s, key, n)),
        ],
        value: value,
        onChanged: (n) => unawaited(vm.setConfig(ConfigScope.user, key, '$n')),
      ),
    );
  }
}

/// Settings › General › Editor (Story 10.39; Claude's proposal in the style of the rows): "Open files in" chooses
/// None, a launcher found on the login shell's `PATH` (the stored one even when not found) or "Custom command"; with
/// Custom a "Command" row takes the command line, refused without `{file}`. Choosing Custom writes nothing until a
/// command is committed. The Custom choice and the launchers [detect] finds live in [vm] and start over with the page.
class _EditorGroup extends StatelessWidget {
  const _EditorGroup({required this.vm, required this.editor, required this.detect});

  final SettingsViewModel vm;
  final String? editor;
  final DetectEditors detect;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String? editor = this.editor;
    final bool launcher = editorLaunchers.contains(editor);
    final bool custom = vm.editorCustom || (editor != null && !launcher);
    final List<String> found = vm.editorsFound(detect);
    final launchers = <String>[
      for (final String each in editorLaunchers)
        if (found.contains(each) || each == editor) each,
    ];
    return SettingsGroup(
      title: s.settingsEditor,
      children: <Widget>[
        SettingsRow(
          label: s.settingsEditorOpenIn,
          child: ZsSelect<String>(
            label: s.settingsEditorOpenIn,
            identifier: 'settings-editor',
            options: <ZsSelectEntry<String>>[
              ZsSelectOption<String>(value: _none, label: s.settingsEditorNone),
              for (final String each in launchers)
                ZsSelectOption<String>(value: each, label: s.settingsEditorLauncher(_appOf(each), each)),
              ZsSelectOption<String>(value: _customChoice, label: s.settingsEditorCustom),
            ],
            value: custom ? _customChoice : (editor ?? _none),
            onChanged: (choice) => _chooseEditor(vm, choice),
          ),
        ),
        if (custom)
          SettingsRow(
            label: s.settingsEditorCommand,
            hint: s.settingsEditorCommandHint(_file, _line),
            child: SizedBox(
              width: 240,
              child: SettingsTextField(
                value: launcher ? '' : editor,
                label: s.settingsEditorCommand,
                identifier: 'settings-editor-command',
                mono: true,
                register: vm.registerFlush,
                unregister: vm.unregisterFlush,
                validate: (text) async => text.contains(_file) ? null : s.settingsEditorCommandNoFile(_file),
                onCommit: (text) => _commitEditor(vm, text),
              ),
            ),
          ),
      ],
    );
  }
}

const _none = 'none';
const _customChoice = 'custom';
const _file = '{file}'; // l10n-ignore: the marker a command holds
const _line = '{line}'; // l10n-ignore: the marker a command holds

String _appOf(String launcher) => switch (launcher) {
  'idea' => 'IntelliJ IDEA', // l10n-ignore: a product name
  'code' => 'VS Code', // l10n-ignore: a product name
  _ => 'Zed', // l10n-ignore: a product name
};

/// "Open files in" chose [choice] in [vm]'s Editor group.
void _chooseEditor(SettingsViewModel vm, String choice) {
  vm.chooseEditorCustom(custom: choice == _customChoice);
  // Custom writes once its command is committed; until then the stored editor stays.
  if (choice != _customChoice) {
    _writeEditor(vm, choice == _none ? null : choice);
  }
}

/// The Command field committed [text].
Future<bool> _commitEditor(SettingsViewModel vm, String text) async {
  _writeEditor(vm, text);
  return true;
}

void _writeEditor(SettingsViewModel vm, String? editor) =>
    vm.updatePreferences((settings) => settings.copyWith.general(editor: editor));
