// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show RevsetCount;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/hatch_swatch.dart';
import '../graph/immutable_reasons.dart' show builtinImmutableHeads, immutableBuiltins;
import 'immutable_heads.dart';
import 'settings_group.dart';
import 'settings_page.dart';
import 'settings_project_tab.dart' show immutableCountText;
import 'settings_row.dart';
import 'settings_text_field.dart';
import 'settings_view_model.dart';

part 'settings_immutable_page.factory.dart';

/// Settings › Project › Immutable commits (Story 11.7; DS components/settings/ImmutablePage.*): the effective
/// `revset-aliases."immutable_heads()"` as switches, bookmark chips and a custom revset, the TOML as written, the
/// immutable count, and Reset to jj's default. Every change writes at repo scope at once.
class SettingsImmutablePage extends StatelessWidget {
  /// The page over [vm], back to [project] through [onBack].
  @assistedInject
  const SettingsImmutablePage({
    @assisted required this.vm,
    @assisted required this.project,
    @assisted required this.onBack,
    @assisted super.key,
  });

  /// The view model.
  final SettingsViewModel vm;

  /// The project's name, the back button's.
  final String project;

  /// Back to the Project tab.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final ImmutableHeads heads = vm.immutableHeads;
    final List<String> bookmarks = heads.bookmarks;
    void write(ImmutableHeads next) => unawaited(vm.writeImmutable(next));

    // A built-in's matches as its hint names them, or null while unread.
    String? names(int index) => switch (vm.builtinMatches[immutableBuiltins[index]]) {
      null => null,
      [] => s.settingsImmutableNoneHere,
      final List<String> found => nameList(found, 5, s.settingsImmutableMore).join(', '),
    };
    final String? headsLine = switch (vm.immutableHeadLabels) {
      null || [] => null,
      final List<String> labels => nameList(labels, 8, s.settingsImmutableMore).join(' · '),
    };
    final String trunk = vm.stringValue(trunkKey, project: true) ?? s.settingsTrunkDefault;
    final String? tagNames = names(1);
    final String? remoteBookmarkNames = names(2);
    final choices = <String>[
      for (final String name in vm.bookmarks)
        if (!bookmarks.contains(name)) name,
    ];
    final String expr = heads.compose();
    final RevsetCount? count = vm.immutableCount;
    final TextStyle toml = ZsType.command.copyWith(height: 1.6, color: colors.textMuted);
    return SettingsPage(
      back: project,
      onBack: onBack,
      title: s.settingsImmutableTitle,
      intro: s.settingsImmutableIntro,
      children: <Widget>[
        SettingsGroup(
          title: s.settingsImmutableBuiltIn,
          meta: builtinImmutableHeads,
          children: <Widget>[
            _BuiltinRow(
              heads: heads,
              write: write,
              index: 0,
              label: s.settingsImmutableTrunk,
              hint: s.settingsImmutableTrunkHint(trunk),
              id: 'settings-immutable-trunk',
            ),
            _BuiltinRow(
              heads: heads,
              write: write,
              index: 1,
              label: s.settingsImmutableTags,
              hint: tagNames == null ? s.settingsImmutableTagsHint : s.settingsImmutableTagsNamed(tagNames),
              id: 'settings-immutable-tags',
            ),
            _BuiltinRow(
              heads: heads,
              write: write,
              index: 2,
              label: s.settingsImmutableRemoteBookmarks,
              hint: remoteBookmarkNames == null
                  ? s.settingsImmutableRemoteBookmarksHint
                  : s.settingsImmutableRemoteBookmarksNamed(remoteBookmarkNames),
              id: 'settings-immutable-remote-bookmarks',
            ),
            _BuiltinRow(
              heads: heads,
              write: write,
              index: 3,
              label: s.settingsImmutableRemoteTags,
              hint: switch (vm.builtinMatches[immutableBuiltins[3]]) {
                null => s.settingsImmutableRemoteTagsHint,
                [] => s.settingsImmutableRemoteTagsNone,
                _ => s.settingsImmutableRemoteTagsNamed(names(3)!),
              },
              id: 'settings-immutable-remote-tags',
            ),
          ],
        ),
        SettingsGroup(
          title: s.settingsImmutableAlso,
          children: <Widget>[
            SettingsRow(
              label: s.settingsImmutableOthers,
              hint: s.settingsImmutableOthersHint,
              configKey: 'trunk().. & ~mine()', // l10n-ignore: jj's revset
              child: ZsSwitch(
                label: s.settingsImmutableOthers,
                identifier: 'settings-immutable-others',
                value: heads.others,
                onChanged: (on) => write(heads.copyWith(others: on)),
              ),
            ),
            SettingsRow(
              label: s.settingsImmutableBookmarks,
              hint: s.settingsImmutableBookmarksHint,
              stack: true,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  for (final String name in bookmarks)
                    ZsChip(
                      label: name,
                      kind: ZsChipKind.filter,
                      mono: true,
                      identifier: 'settings-immutable-chip-$name',
                      onRemove: () => write(heads.copyWith(bookmarks: <String>[...bookmarks.where((b) => b != name)])),
                    ),
                  ZsMenuAnchor(
                    controller: vm.immutableAddMenu,
                    identifier: 'settings-immutable-add-menu',
                    semanticLabel: s.settingsImmutableAddBookmark,
                    entries: <ZsMenuEntry>[
                      for (final String name in choices)
                        ZsMenuItem(
                          label: name,
                          mono: true,
                          identifier: 'settings-immutable-add-$name',
                          onSelected: () => write(heads.copyWith(bookmarks: <String>[...bookmarks, name])),
                        ),
                    ],
                    builder: (context, controller) => ZsChip(
                      label: s.settingsImmutableAddBookmark,
                      kind: ZsChipKind.add,
                      identifier: 'settings-immutable-add',
                      onPressed: choices.isEmpty ? null : controller.open,
                    ),
                  ),
                ],
              ),
            ),
            SettingsRow(
              label: s.settingsImmutableCustom,
              hint: s.settingsImmutableCustomHint,
              stack: true,
              child: SettingsTextField(
                value: heads.custom,
                label: s.settingsImmutableCustom,
                mono: true,
                placeholder: 'description(glob:"hotfix:*")', // l10n-ignore: jj's revset
                identifier: 'settings-immutable-custom',
                error: vm.errors[immutableHeadsKey],
                register: vm.registerFlush,
                unregister: vm.unregisterFlush,
                validate: (text) async => text.trim().isEmpty ? null : vm.revsetError(text.trim()),
                onCommit: (text) => vm.writeImmutable(heads.copyWith(custom: text.trim())),
              ),
            ),
          ],
        ),
        SettingsGroup(
          title: s.settingsImmutableResult,
          bare: true,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.codeBg,
                border: Border.all(color: colors.flBorder),
                borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusWell),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: <Widget>[
                    Text.rich(
                      key: const ValueKey<String>('settings-immutable-toml'),
                      TextSpan(
                        style: toml,
                        children: <InlineSpan>[
                          const TextSpan(text: '[revset-aliases]\n'), // l10n-ignore: TOML
                          TextSpan(
                            text: '"immutable_heads()"', // l10n-ignore: jj's config key
                            style: toml.copyWith(color: colors.text),
                          ),
                          TextSpan(text: ' = ${tomlString(expr)}'),
                        ],
                      ),
                    ),
                    if (count != null)
                      Row(
                        spacing: 6,
                        children: <Widget>[
                          const HatchSwatch(),
                          Flexible(
                            child: Text.rich(
                              key: const ValueKey<String>('settings-immutable-result-count'),
                              TextSpan(
                                style: ZsType.secondary.copyWith(color: colors.textDim),
                                children: <InlineSpan>[
                                  TextSpan(
                                    text: immutableCountText(s, count),
                                    style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
                                  ),
                                  TextSpan(text: ' ${s.settingsImmutableCountSuffix(count.n)}'),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (count != null && headsLine != null)
                      Text(
                        headsLine,
                        key: const ValueKey<String>('settings-immutable-heads'),
                        style: ZsType.id.copyWith(color: colors.textMuted),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Row(
                spacing: 12,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      s.settingsImmutableRootNote('root()', '--ignore-immutable'), // l10n-ignore: jj's words
                      style: ZsType.meta.copyWith(fontSize: ZsType.fsId, height: 1.45, color: colors.textDim),
                    ),
                  ),
                  // `jj config unset --repo` only reaches an alias in the repo config.
                  if (!heads.isDefault && vm.hasRepoValue(immutableHeadsKey))
                    ZsButton(
                      label: s.settingsImmutableReset,
                      size: ZsButtonSize.md,
                      identifier: 'settings-immutable-reset',
                      onPressed: () => unawaited(vm.resetImmutable()),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A built-in term's row: its switch adds `immutableBuiltins[index]` to [heads] or takes it out, through [write].
class _BuiltinRow extends StatelessWidget {
  const _BuiltinRow({
    required this.heads,
    required this.write,
    required this.index,
    required this.label,
    required this.hint,
    required this.id,
  });

  final ImmutableHeads heads;
  final ValueChanged<ImmutableHeads> write;
  final int index;
  final String label;
  final String hint;
  final String id;

  @override
  Widget build(BuildContext context) {
    final String term = immutableBuiltins[index];
    final Set<String> builtins = heads.builtins;
    return SettingsRow(
      label: label,
      hint: hint,
      configKey: term,
      child: ZsSwitch(
        label: label,
        identifier: id,
        value: builtins.contains(term),
        onChanged: (on) => write(heads.copyWith(builtins: <String>{...builtins.where((t) => t != term), if (on) term})),
      ),
    );
  }
}
