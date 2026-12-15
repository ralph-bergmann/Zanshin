// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show RevsetCount;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_layout.dart' show jjRevsetSymbol;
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
    final ImmutableHeads heads = vm.immutableHeads;
    void write(ImmutableHeads next) => unawaited(vm.writeImmutable(next));
    return SettingsPage(
      back: project,
      onBack: onBack,
      title: s.settingsImmutableTitle,
      intro: TextSpan(text: s.settingsImmutableIntro),
      children: <Widget>[
        _BuiltinGroup(vm: vm, heads: heads, write: write),
        _AlsoGroup(vm: vm, heads: heads, write: write),
        _ResultGroup(vm: vm, heads: heads),
      ],
    );
  }
}

/// A built-in's matches as its hint names them, or null while unread.
String? _builtinNames(AppLocalizations s, SettingsViewModel vm, int index) =>
    switch (vm.builtinMatches[immutableBuiltins[index]]) {
      null => null,
      [] => s.settingsImmutableNoneHere,
      final List<String> found => nameList(found, 5, s.settingsImmutableMore).join(', '),
    };

/// The Built-in group: a switch for each of jj's four built-in terms, each hint naming its matches once read.
class _BuiltinGroup extends StatelessWidget {
  const _BuiltinGroup({required this.vm, required this.heads, required this.write});

  final SettingsViewModel vm;
  final ImmutableHeads heads;
  final ValueChanged<ImmutableHeads> write;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String trunk = vm.stringValue(trunkKey, project: true) ?? s.settingsTrunkDefault;
    final String? tagNames = _builtinNames(s, vm, 1);
    final String? remoteBookmarkNames = _builtinNames(s, vm, 2);
    return SettingsGroup(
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
            _ => s.settingsImmutableRemoteTagsNamed(_builtinNames(s, vm, 3)!),
          },
          id: 'settings-immutable-remote-tags',
        ),
      ],
    );
  }
}

/// The Also immutable group: "Other people's changes", the bookmark chips and the custom revset.
class _AlsoGroup extends StatelessWidget {
  const _AlsoGroup({required this.vm, required this.heads, required this.write});

  final SettingsViewModel vm;
  final ImmutableHeads heads;
  final ValueChanged<ImmutableHeads> write;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return SettingsGroup(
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
        _BookmarksRow(vm: vm, heads: heads, write: write),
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
            validate: (text) => _customError(vm, heads, text),
            onCommit: (text) => vm.writeImmutable(heads.copyWith(custom: text.trim())),
          ),
        ),
      ],
    );
  }
}

/// The error of the alias as [heads] would be written with the custom revset [text]: a term can parse alone and still
/// not within it. A term that fails alone too has that error, because its column counts in the field's text.
Future<String?> _customError(SettingsViewModel vm, ImmutableHeads heads, String text) async {
  final String term = text.trim();
  final String? error = term.isEmpty ? null : await vm.revsetError(heads.copyWith(custom: term).compose());
  return error == null ? null : await vm.revsetError(text) ?? error;
}

/// The Bookmarks row: a removable chip per bookmark, then Add bookmark with the local bookmarks not yet chosen.
class _BookmarksRow extends StatelessWidget {
  const _BookmarksRow({required this.vm, required this.heads, required this.write});

  final SettingsViewModel vm;
  final ImmutableHeads heads;
  final ValueChanged<ImmutableHeads> write;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final List<String> bookmarks = heads.bookmarks;
    final List<String> tags = vm.builtinMatches['tags()'] ?? const <String>[]; // l10n-ignore: jj's revset
    final choices = <String>[
      for (final String name in vm.bookmarks)
        if (!bookmarks.contains(name)) name,
    ];
    return SettingsRow(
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
              // jj resolves a symbol to a tag before a bookmark, so `present(name)` locks the tag.
              warning: tags.contains(name) ? s.settingsImmutableChipTag(name, jjRevsetSymbol(name)) : null,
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
    );
  }
}

/// The Result group: the TOML as written with the immutable count and heads, then the root note and Reset.
class _ResultGroup extends StatelessWidget {
  const _ResultGroup({required this.vm, required this.heads});

  final SettingsViewModel vm;
  final ImmutableHeads heads;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return SettingsGroup(
      title: s.settingsImmutableResult,
      bare: true,
      children: <Widget>[
        _ResultWell(vm: vm, heads: heads),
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
    );
  }
}

/// The Result well: the TOML [heads] writes, then the immutable count and the heads line once counted.
class _ResultWell extends StatelessWidget {
  const _ResultWell({required this.vm, required this.heads});

  final SettingsViewModel vm;
  final ImmutableHeads heads;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final List<HeadLabel> labels = vm.immutableHeadLabels ?? const <HeadLabel>[];
    final String expr = heads.compose();
    final RevsetCount? count = vm.immutableCount;
    final TextStyle toml = ZsType.command.copyWith(height: 1.6, color: colors.textMuted);
    return DecoratedBox(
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
            if (count != null) _ResultCount(count: count),
            if (count != null && labels.isNotEmpty) _HeadsLine(labels),
          ],
        ),
      ),
    );
  }
}

/// The heads of `immutable_heads()`, at most [_cap] of them, then the count of the rest.
class _HeadsLine extends StatelessWidget {
  const _HeadsLine(this.labels);

  static const _cap = 8;

  final List<HeadLabel> labels;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle style = ZsType.id.copyWith(color: colors.textMuted);
    final int rest = labels.length - _cap;
    return Text.rich(
      key: const ValueKey<String>('settings-immutable-heads'),
      TextSpan(
        style: style,
        children: <InlineSpan>[
          for (final (int i, HeadLabel label) in labels.take(_cap).indexed) ...<InlineSpan>[
            if (i > 0) const TextSpan(text: ' · '),
            label.changeId?.span(style, strong: colors.text) ?? TextSpan(text: label.name),
          ],
          if (rest > 0) TextSpan(text: ' · ${context.l10n.settingsImmutableMore(rest)}'),
        ],
      ),
    );
  }
}

/// The immutable [count] beside the hatch swatch.
class _ResultCount extends StatelessWidget {
  const _ResultCount({required this.count});

  final RevsetCount count;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Row(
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
