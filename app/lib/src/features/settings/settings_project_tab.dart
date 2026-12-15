// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:zanshin_core/zanshin_core.dart' show ConfigEntry, ConfigScope, ConfigValueSource, RevsetCount;
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_actions.dart' show exactNamePattern;
import '../graph/graph_layout.dart' show shownRevset;
import '../graph/hatch_swatch.dart';
import '../graph/immutable_reasons.dart' show immutableBuiltins;
import 'immutable_heads.dart';
import 'settings_author_fact.dart';
import 'settings_general_tab.dart';
import 'settings_group.dart';
import 'settings_remotes_group.dart';
import 'settings_row.dart';
import 'settings_text_field.dart';
import 'settings_view_model.dart';

part 'settings_project_tab.factory.dart';

/// [count] as the Immutable commits rows show it: "10,000+" when capped.
String immutableCountText(AppLocalizations s, RevsetCount count) {
  final String n = NumberFormat.decimalPattern(s.localeName).format(count.n);
  return count.capped ? '$n+' : n;
}

/// The Immutable commits row's summary of [heads] in words (DS ImmutablePage.jsx `zsImmSummary`).
String immutableSummary(AppLocalizations s, ImmutableHeads heads) {
  final Set<String> builtins = heads.builtins;
  final bool all = immutableBuiltins.every(builtins.contains);
  final names = <String>[
    if (all) s.settingsImmutableSummaryDefault else ..._builtinSummaryNames(s, builtins),
    if (heads.others) s.settingsImmutableSummaryOthers,
    ...heads.bookmarks,
    if (heads.custom.trim().isNotEmpty) s.settingsImmutableSummaryCustom,
  ];
  if (names.isEmpty) {
    return s.settingsImmutableSummaryNone;
  }
  final String text = names.join(', ');
  // Only a localized label is capitalized, never a bookmark name (nor jj's default, which starts with "jj").
  final bool labelFirst = !all && (builtins.isNotEmpty || heads.others || heads.bookmarks.isEmpty);
  return labelFirst ? text[0].toUpperCase() + text.substring(1) : text;
}

/// The summary's names of the [builtins] that are on, in jj's order.
List<String> _builtinSummaryNames(AppLocalizations s, Set<String> builtins) => <String>[
  if (builtins.contains(immutableBuiltins.first)) s.settingsImmutableSummaryTrunk,
  if (builtins.contains(immutableBuiltins[1])) s.settingsImmutableSummaryTags,
  if (builtins.contains(immutableBuiltins[2])) s.settingsImmutableSummaryRemoteBookmarks,
  if (builtins.contains(immutableBuiltins[3])) s.settingsImmutableSummaryRemoteTags,
];

/// `HatchSwatch` and the immutable count, the Immutable commits row's value.
class _ImmutableCount extends StatelessWidget {
  /// The count of [count], nothing without one.
  const _ImmutableCount({required this.count});

  /// The count, or null.
  final RevsetCount? count;

  @override
  Widget build(BuildContext context) {
    final RevsetCount? count = this.count;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: <Widget>[
        const HatchSwatch(),
        if (count != null)
          Text(
            immutableCountText(context.l10n, count),
            key: const ValueKey<String>('settings-immutable-count'),
            style: ZsType.command.copyWith(color: ZsColors.of(context).textMuted),
          ),
      ],
    );
  }
}

/// Settings › Project: Remotes (the remote list with its verbs; Fetch from `git.fetch`, Push to `git.push`, Check for
/// remote changes), History (Trunk `revset-aliases."trunk()"`, Immutable commits ›), Identity (a repo-scope
/// `user.email`) and View state (Reset view state). The Custom… trunk field shows once Custom… was chosen
/// ([SettingsViewModel.trunkCustom]), until the page starts over.
class SettingsProjectTab extends StatelessWidget {
  /// The tab over [vm]; [onImmutableCommits] opens the page.
  @assistedInject
  const SettingsProjectTab({
    @assisted required this.vm,
    @assisted required this.onImmutableCommits,
    required this.remotesGroups,
    required this.authorFacts,
    @assisted super.key,
  });

  /// The view model.
  final SettingsViewModel vm;

  /// Opens the Immutable commits page.
  final VoidCallback onImmutableCommits;

  /// Creates the Remotes group.
  final SettingsRemotesGroupFactory remotesGroups;

  /// Creates `@`'s author fact under Identity.
  final SettingsAuthorFactFactory authorFacts;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: <Widget>[
        remotesGroups.create(
          vm: vm,
          children: <Widget>[
            _RemoteDefaultRow(
              vm: vm,
              label: s.settingsFetchFrom,
              configKey: SettingsKeys.gitFetch,
              resolved: vm.fetchDefault,
              identifier: 'settings-git-fetch',
            ),
            _RemoteDefaultRow(
              vm: vm,
              label: s.settingsPushTo,
              configKey: SettingsKeys.gitPush,
              resolved: vm.pushDefault,
              identifier: 'settings-git-push',
            ),
            _RemotePollRow(vm: vm),
          ],
        ),
        _HistoryGroup(vm: vm, onImmutableCommits: onImmutableCommits),
        _ProjectIdentityGroup(vm: vm),
        // Not a child while it shows nothing: the Column would put its spacing around an empty box.
        if (vm.workingCopyAuthor != null) authorFacts.create(vm: vm),
        SettingsGroup(
          title: s.settingsViewState,
          children: <Widget>[
            SettingsRow(
              label: s.settingsResetViewState,
              hint: s.settingsResetViewStateHint,
              child: ZsButton(
                label: s.settingsResetViewStateButton,
                onPressed: vm.resetViewState,
                identifier: 'settings-reset-view-state',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The "Check for remote changes automatically" row: off, every 5 or every 15 minutes.
class _RemotePollRow extends StatelessWidget {
  const _RemotePollRow({required this.vm});

  final SettingsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsRow(
      label: s.settingsRemotePoll,
      child: ZsSegmented<RemotePollSetting>(
        variant: ZsSegmentedVariant.inset,
        label: s.settingsRemotePoll,
        identifier: 'settings-remote-poll',
        segments: <ZsSegment<RemotePollSetting>>[
          ZsSegment<RemotePollSetting>(value: RemotePollSetting.off, label: s.settingsRemotePollOff),
          ZsSegment<RemotePollSetting>(value: RemotePollSetting.fiveMinutes, label: s.settingsRemotePoll5),
          ZsSegment<RemotePollSetting>(value: RemotePollSetting.fifteenMinutes, label: s.settingsRemotePoll15),
        ],
        value: vm.remotePoll,
        onChanged: vm.setRemotePoll,
      ),
    );
  }
}

/// Settings › Project › History: Trunk, its Custom… field once chosen, and the Immutable commits row.
class _HistoryGroup extends StatelessWidget {
  const _HistoryGroup({required this.vm, required this.onImmutableCommits});

  final SettingsViewModel vm;
  final VoidCallback onImmutableCommits;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsGroup(
      title: s.settingsHistory,
      children: <Widget>[
        _TrunkRow(vm: vm, value: vm.effective(trunkKey, project: true)),
        if (vm.trunkCustom)
          SettingsRow(
            label: s.settingsTrunkCustom,
            stack: true,
            child: SettingsTextField(
              value: vm.stringValue(trunkKey, project: true),
              label: s.settingsTrunkCustom,
              mono: true,
              identifier: 'settings-trunk-custom',
              register: vm.registerFlush,
              unregister: vm.unregisterFlush,
              validate: (text) async => text.trim().isEmpty ? null : vm.revsetError(text),
              // An empty field removes the repo's own trunk; without one there is nothing to remove (jj refuses).
              onCommit: (text) => text.trim().isNotEmpty
                  ? vm.setString(ConfigScope.repo, trunkKey, text.trim())
                  : vm.hasRepoValue(trunkKey)
                  ? vm.unsetConfig(ConfigScope.repo, trunkKey)
                  : Future<bool>.value(true),
            ),
          ),
        SettingsRow(
          label: s.settingsImmutableTitle,
          hint: immutableSummary(s, vm.immutableHeads),
          configKey: immutableHeadsKey,
          identifier: 'settings-immutable-commits',
          onOpen: onImmutableCommits,
          child: _ImmutableCount(count: vm.immutableCount),
        ),
      ],
    );
  }
}

/// Settings › Project › Identity: the switch for a repo-scope `user.email` and, while on, its field.
class _ProjectIdentityGroup extends StatelessWidget {
  const _ProjectIdentityGroup({required this.vm});

  final SettingsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final bool ownEmail = vm.hasRepoValue(SettingsKeys.userEmail);
    return SettingsGroup(
      title: s.settingsIdentity,
      children: <Widget>[
        SettingsRow(
          label: s.settingsOwnEmail,
          hint: s.settingsOwnEmailHint,
          error: vm.errors[SettingsKeys.userEmail],
          child: ZsSwitch(
            label: s.settingsOwnEmailSwitch,
            identifier: 'settings-own-email',
            value: ownEmail,
            onChanged: (on) => unawaited(
              on
                  ? vm.setString(
                      ConfigScope.repo,
                      SettingsKeys.userEmail,
                      vm.stringValue(SettingsKeys.userEmail, project: true) ?? '',
                    )
                  : vm.unsetConfig(ConfigScope.repo, SettingsKeys.userEmail),
            ),
          ),
        ),
        if (ownEmail)
          SettingsRow(
            label: s.settingsEmail,
            configKey: SettingsKeys.userEmail,
            child: SizedBox(
              width: 240,
              child: SettingsTextField(
                value: vm.stringValue(SettingsKeys.userEmail, project: true),
                label: s.settingsProjectEmail,
                identifier: 'settings-project-email',
                register: vm.registerFlush,
                unregister: vm.unregisterFlush,
                onCommit: (text) => vm.setString(ConfigScope.repo, SettingsKeys.userEmail, text),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fetch from / Push to: a select of the remotes while the value is one remote name or unset (unset shows the CLI's
/// [resolved] default, "—" without one), else the value read-only as its TOML text. With nothing to choose it says
/// whether there is no remote or jj refused to read them, and nothing before the first answer.
class _RemoteDefaultRow extends StatelessWidget {
  const _RemoteDefaultRow({
    required this.vm,
    required this.label,
    required this.configKey,
    required this.resolved,
    required this.identifier,
  });

  final SettingsViewModel vm;
  final String label;
  final String configKey;
  final List<String> resolved;
  final String identifier;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String key = configKey;
    final ConfigEntry? value = vm.effective(key, project: true);
    final List<String> remotes = vm.remotes;
    final String? name = _remoteOf(tomlStringValue(value?.value), remotes);
    final bool single = value == null || name != null;
    final String? shown = value == null ? resolved.firstOrNull : name;
    final options = <String>[...remotes, if (shown != null && !remotes.contains(shown)) shown];
    final ZsColors colors = ZsColors.of(context);
    return SettingsRow(
      label: label,
      configKey: key,
      hint: settingsSourceHint(s, value, ConfigValueSource.repo),
      error: vm.errors[key],
      child: !single
          ? Text(
              value.value,
              key: ValueKey<String>('$identifier-text'),
              style: ZsType.command.copyWith(color: colors.textMuted),
            )
          : options.isEmpty
          ? Text(
              switch (vm.remotesRead) {
                null => '',
                true => s.settingsNoRemotes,
                false => s.remotesUnreadable,
              },
              style: ZsType.secondary.copyWith(color: colors.textDim),
            )
          : _RemoteSelect(
              vm: vm,
              label: label,
              identifier: identifier,
              configKey: key,
              // No option has this name, so the select shows "—".
              shown: shown ?? '',
              options: options,
            ),
    );
  }
}

/// The remote row's select: [options], [shown] chosen; a name that is not among the remotes jj read is marked.
class _RemoteSelect extends StatelessWidget {
  const _RemoteSelect({
    required this.vm,
    required this.label,
    required this.identifier,
    required this.configKey,
    required this.shown,
    required this.options,
  });

  /// The view model the choice is written through.
  final SettingsViewModel vm;

  /// The select's label.
  final String label;

  /// The select's semantics identifier.
  final String identifier;

  /// The jj config key the choice is written to.
  final String configKey;

  /// The remote shown as chosen; empty for none.
  final String shown;

  /// The remotes to choose from.
  final List<String> options;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final List<String> remotes = vm.remotes;
    return ZsSelect<String>(
      label: label,
      mono: true,
      identifier: identifier,
      options: <ZsSelectEntry<String>>[
        for (final String remote in options)
          ZsSelectOption<String>(
            value: remote,
            // jj doesn't rewrite git.fetch / git.push when the remote goes.
            label: vm.remotesRead != true || remotes.contains(remote) ? remote : s.settingsNotARemote(remote),
            mono: true,
          ),
      ],
      value: shown,
      onChanged: (remote) => _setRemote(vm, configKey, shown, remote),
    );
  }
}

/// The one remote that [pattern], the text of `git.fetch` or `git.push`, names: one of [remotes], or a plain name that is
/// not among them. Null for another pattern.
String? _remoteOf(String? pattern, List<String> remotes) => pattern == null
    ? null
    : <String>[...remotes, pattern].where((name) => exactNamePattern(name) == pattern).firstOrNull;

/// Writes [remote] to [key] unless the row shows it already; jj reads the text as a name pattern.
void _setRemote(SettingsViewModel vm, String key, String shown, String remote) {
  if (remote != shown) {
    unawaited(vm.setString(ConfigScope.repo, key, exactNamePattern(remote)));
  }
}

/// Trunk: a select of the default fetch remote's bookmarks as [shownRevset] shows them, jj's default while unset, and
/// Custom… for a mono field ([SettingsViewModel.chooseTrunkCustom]).
class _TrunkRow extends StatelessWidget {
  const _TrunkRow({required this.vm, required this.value});

  final SettingsViewModel vm;
  final ConfigEntry? value;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ConfigEntry? value = this.value;
    final String? trunk = tomlStringValue(value?.value);
    final String shown = trunk ?? '';
    final choices = <String>[...vm.trunkChoices, if (trunk != null && !vm.trunkChoices.contains(trunk)) trunk];
    return SettingsRow(
      label: s.settingsTrunk,
      configKey: trunkKey,
      hint: settingsSourceHint(s, value, ConfigValueSource.repo),
      error: vm.errors[trunkKey],
      child: ZsSelect<String>(
        label: s.settingsTrunk,
        mono: true,
        identifier: 'settings-trunk',
        options: <ZsSelectEntry<String>>[
          if (trunk == null) ZsSelectOption<String>(value: '', label: s.settingsTrunkDefault),
          for (final String choice in choices)
            ZsSelectOption<String>(value: choice, label: shownRevset(choice), mono: true),
          const ZsSelectSeparator<String>(),
          ZsSelectCustom<String>(label: s.settingsTrunkCustomEllipsis),
        ],
        value: shown,
        onCustom: vm.chooseTrunkCustom,
        onChanged: (choice) => _setTrunk(vm, shown, choice),
      ),
    );
  }
}

/// Writes a picked [choice] to `trunk()` unless the row shows it already.
void _setTrunk(SettingsViewModel vm, String shown, String choice) {
  if (choice != shown && choice.isNotEmpty) {
    unawaited(vm.setString(ConfigScope.repo, trunkKey, choice));
  }
}
