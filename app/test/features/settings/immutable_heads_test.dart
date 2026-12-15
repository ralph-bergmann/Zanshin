// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart';
import 'package:zanshin/src/features/settings/settings_project_tab.dart';
import 'package:zanshin/src/features/settings/settings_window_state.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart' show TopologyRef, TopologyRefKind;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

void main() {
  group('ImmutableHeads', () {
    test('compose: all four built-ins write builtin_immutable_heads()', () {
      expect(const ImmutableHeads().compose(), 'builtin_immutable_heads()');
      expect(const ImmutableHeads().isDefault, isTrue);
    });

    test('compose: tags off writes the other three in the CLI order', () {
      const heads = ImmutableHeads(
        builtins: <String>{'untracked_remote_tags()', 'trunk()', 'untracked_remote_bookmarks()'},
      );
      expect(heads.compose(), 'trunk() | untracked_remote_bookmarks() | untracked_remote_tags()');
    });

    test('compose: built-ins, chips as present(<name>), other people, custom; none() when empty', () {
      const heads = ImmutableHeads(bookmarks: <String>['develop', 'my branch'], others: true, custom: ' heads(foo) ');
      expect(
        heads.compose(),
        'builtin_immutable_heads() | present(develop) | present("my branch") | (trunk().. & ~mine()) | heads(foo)',
      );
      expect(const ImmutableHeads(builtins: <String>{}).compose(), 'none()');
    });

    test("compose quotes a chip that is no revset identifier, as jj's format_symbol does", () {
      const heads = ImmutableHeads(bookmarks: <String>['c++20', 'foo-', 'a@b', 'main', 'feature/x-1.2+b']);
      expect(
        heads.compose(),
        'builtin_immutable_heads() | present("c++20") | present("foo-") | present("a@b") | present(main) '
        '| present(feature/x-1.2+b)',
      );
    });

    test("parse: a chip only in the page's own spelling; everything else stays custom", () {
      expect(
        ImmutableHeads.parse('present(main) | present("c++20") | present("a\\"b\\\\c")'),
        const ImmutableHeads(builtins: <String>{}, bookmarks: <String>['main', 'c++20', 'a"b\\c']),
      );
      for (final term in <String>[
        'present("main"@"origin")',
        'present(main@origin)',
        'present(c++20)',
        'present( "x"  )',
        'present( main )',
        "present('c++20')",
        'present("main")',
        'present("")',
        'present("a\\x")',
      ]) {
        expect(
          ImmutableHeads.parse(term),
          ImmutableHeads(builtins: const <String>{}, custom: term),
          reason: term,
        );
      }
      expect(
        ImmutableHeads.parse('c++20 | main', bookmarks: const <String>['c++20', 'main']),
        const ImmutableHeads(builtins: <String>{}, bookmarks: <String>['main'], custom: 'c++20'),
        reason: 'a bare known name that is no identifier is no chip',
      );
    });

    test('an alias the page wrote parses and composes back to the same text', () {
      for (final heads in const <ImmutableHeads>[
        ImmutableHeads(bookmarks: <String>['c++20', 'foo-', 'a@b', 'main', 'q"b\\s\t\u0001']),
        ImmutableHeads(builtins: <String>{'trunk()'}, bookmarks: <String>['my branch'], others: true, custom: 'x'),
      ]) {
        final String alias = heads.compose();
        expect(ImmutableHeads.parse(alias), heads, reason: alias);
        expect(ImmutableHeads.parse(alias).compose(), alias);
      }
    });

    test('parse maps the terms onto the controls; unset is the default', () {
      expect(
        ImmutableHeads.parse('builtin_immutable_heads() | present(develop) | heads(foo)'),
        const ImmutableHeads(bookmarks: <String>['develop'], custom: 'heads(foo)'),
      );
      expect(ImmutableHeads.parse(null), const ImmutableHeads());
      expect(
        ImmutableHeads.parse(
          'trunk() | release | trunk()..&~mine() | none() | a & b | heads(c)',
          bookmarks: const <String>['release'],
        ),
        const ImmutableHeads(
          builtins: <String>{'trunk()'},
          bookmarks: <String>['release'],
          others: true,
          custom: 'a & b | heads(c)',
        ),
      );
    });

    test('a parsed alias composes back to itself', () {
      const alias = 'trunk() | tags() | present(develop) | (trunk().. & ~mine()) | heads(foo)';
      expect(ImmutableHeads.parse(alias).compose(), alias);
    });

    test('a bare symbol is a chip only when it is a known local bookmark; anything else stays custom', () {
      expect(
        ImmutableHeads.parse('@- | main@origin | develop | v1.0', bookmarks: const <String>['develop']),
        const ImmutableHeads(builtins: <String>{}, bookmarks: <String>['develop'], custom: '@- | main@origin | v1.0'),
      );
    });
  });

  test('tomlStringValue reads multi-line strings; the newline after the opening delimiter goes', () {
    expect(tomlStringValue("'''\ntrunk() | tags()'''"), 'trunk() | tags()');
    expect(tomlStringValue('"""\ntrunk() |\\n tags()"""'), 'trunk() |\n tags()');
    expect(tomlStringValue('"""a "b" c"""'), 'a "b" c');
  });

  test("tomlString escapes a basic string when the text holds both ' and \"", () {
    expect(tomlString('main'), '"main"');
    expect(tomlString('description("x")'), '\'description("x")\'');
    expect(
      tomlString('a\'b"c\\d'),
      r'"a'
      "'"
      r'b\"c\\d"',
    );
  });

  test('tomlString: a backslash or a tab is a literal string, another control an escaped basic string', () {
    expect(tomlString(r'a\b'), r"'a\b'");
    expect(tomlString('a\tb'), "'a\tb'");
    expect(tomlString('Jane Doe [C]'), '"Jane Doe [C]"');
    expect(tomlString('"my trunk"'), '\'"my trunk"\'');
    expect(
      tomlString("it's\\"),
      r'"it'
      "'"
      r's\\"',
    );
    expect(tomlString('a\nb\r\u0000\u007f\b\f'), r'"a\nb\r\u0000\u007F\b\f"');
  });

  test('tomlStringValue reads back what tomlString writes', () {
    for (final text in <String>[
      '',
      'main',
      'Jane Doe [C]',
      '"my trunk"',
      r'a\b',
      'a\tb',
      'a\'b"c\\d',
      "it's\\",
      'line\nbreak\r\u0000\u001f\u007f\b\f\t\'"\\é😀',
    ]) {
      expect(tomlStringValue(tomlString(text)), text, reason: tomlString(text));
    }
  });

  test('tomlStringValue reads basic and literal strings; anything else is null', () {
    expect(tomlStringValue('"main@origin"'), 'main@origin');
    expect(tomlStringValue(r'"a \"b\" é"'), 'a "b" é');
    expect(tomlStringValue("'x|y'"), 'x|y');
    expect(tomlStringValue('["origin", "upstream"]'), isNull);
    expect(tomlStringValue('42'), isNull);
    expect(tomlStringValue(null), isNull);
    expect(
      tomlStringValue(
        r'"caf\u'
        '00e9"',
      ),
      'café',
    );
    expect(tomlStringValue(r'"\U0001F600"'), '😀');
    expect(tomlStringValue(r'"\U0010FFFF"'), String.fromCharCode(0x10FFFF));
  });

  test('tomlStringValue keeps an invalid, signed, too big or short unicode escape as written', () {
    for (final escape in <String>[r'\uZZZZ', r'\u-001', r'\u+0041', r'\UFFFFFFFF', r'\U00110000', r'\U-0000041']) {
      expect(tomlStringValue('"a$escape b"'), 'a$escape b', reason: escape);
    }
    expect(tomlStringValue(r'"\u00"'), r'\u00');
  });

  group('immutableSummary', () {
    final s = AppLocalizationsEn();
    String summary(ImmutableHeads heads) => immutableSummary(s, heads);

    test("all four built-ins are jj's default, not capitalized, even before a bookmark", () {
      expect(summary(const ImmutableHeads()), s.settingsImmutableSummaryDefault);
      expect(
        summary(const ImmutableHeads(bookmarks: <String>['develop'])),
        '${s.settingsImmutableSummaryDefault}, develop',
      );
    });

    test("some built-ins name them in jj's order, then other people's changes and a custom revset", () {
      expect(
        summary(const ImmutableHeads(builtins: <String>{'tags()', 'trunk()'})),
        'Trunk, tags',
      );
      expect(
        summary(
          const ImmutableHeads(
            builtins: <String>{'trunk()', 'untracked_remote_bookmarks()', 'untracked_remote_tags()'},
          ),
        ),
        'Trunk, untracked remote bookmarks, untracked remote tags',
      );
      expect(
        summary(const ImmutableHeads(builtins: <String>{'untracked_remote_tags()'}, others: true, custom: 'x')),
        'Untracked remote tags, other people’s changes, a custom revset',
      );
    });

    test('nothing on, a blank custom revset included, is only root()', () {
      expect(summary(const ImmutableHeads(builtins: <String>{}, custom: ' ')), s.settingsImmutableSummaryNone);
    });

    test('a bookmark first stays as written; a label first is capitalized', () {
      expect(
        summary(const ImmutableHeads(builtins: <String>{}, bookmarks: <String>['develop', 'release'], custom: 'x')),
        'develop, release, ${s.settingsImmutableSummaryCustom}',
      );
      expect(
        summary(const ImmutableHeads(builtins: <String>{}, custom: 'x')),
        'A custom revset',
      );
      expect(
        summary(const ImmutableHeads(builtins: <String>{}, bookmarks: <String>['develop'], others: true)),
        'Other people’s changes, develop',
      );
    });
  });

  group('SettingsWindowState', () {
    test('Project only while a project is open; a project closing shows General; the page belongs to Project', () {
      final state = SettingsWindowState();
      addTearDown(state.dispose);
      state.selectTab(SettingsTab.project);
      expect(state.tab, SettingsTab.general, reason: 'no project');

      state
        ..projectOpen = true
        ..show(SettingsTarget.immutableCommits);
      expect((state.tab, state.page), (SettingsTab.project, SettingsPage.immutableCommits));
      state.selectTab(SettingsTab.general);
      expect(state.page, isNull, reason: 'General hides the page');
      state.selectTab(SettingsTab.project);
      expect(state.page, SettingsPage.immutableCommits, reason: 'Project shows it again');

      state.windowClosed();
      expect((state.tab, state.page), (SettingsTab.project, null), reason: 'the tab survives a close, the page not');

      state.projectOpen = false;
      expect(state.tab, SettingsTab.general);
      state.show(SettingsTarget.project);
      expect(state.tab, SettingsTab.general, reason: 'no project: General');
    });
  });

  group('revset members', () {
    TopologyRef ref(
      String name, {
      TopologyRefKind kind = TopologyRefKind.bookmark,
      String? remote,
      bool synced = false,
      bool tracked = false,
    }) => TopologyRef(
      node: 0,
      kind: kind,
      name: name,
      remote: remote,
      synced: synced,
      conflicted: false,
      tracked: tracked,
    );

    test('tags() names the local tags, deduplicated, in order', () {
      final TopologyRef v100 = ref('v1.0.0', kind: TopologyRefKind.tag);
      final members = <RevsetMember>[
        RevsetMember(
          refs: <TopologyRef>[
            ref('main'),
            v100,
          ],
        ),
        RevsetMember(
          refs: <TopologyRef>[
            ref('v1.4.2', kind: TopologyRefKind.tag),
            ref('v1.4.2', kind: TopologyRefKind.tag, remote: 'origin'),
            v100,
          ],
        ),
      ];
      expect(matchNames(members, 'tags()'), <String>['v1.0.0', 'v1.4.2']);
    });

    test('the untracked terms name remote refs of their kind, neither tracked nor on git', () {
      final members = <RevsetMember>[
        RevsetMember(
          refs: <TopologyRef>[
            ref('main', remote: 'origin', synced: true, tracked: true),
            // Tracked but moved away from its local target: still not untracked.
            ref('unsynced', remote: 'origin', tracked: true),
            ref('t0', kind: TopologyRefKind.tag, remote: 'origin', tracked: true),
            ref('release', remote: 'origin'),
            ref('fix/#123', remote: 'origin'),
            ref('foo--bar', remote: 'origin'),
            ref('x', remote: 'git'),
            ref('t1', kind: TopologyRefKind.tag, remote: 'upstream'),
          ],
        ),
      ];
      expect(matchNames(members, 'untracked_remote_bookmarks()'), <String>[
        'release@origin',
        'fix/#123@origin',
        'foo--bar@origin',
      ]);
      expect(matchNames(members, 'untracked_remote_tags()'), <String>['t1@upstream']);
    });

    test('heads: local names, else remote, else root(), else the change id; two divergent commits stay two', () {
      const newer = ZsChangeId('kxyzlmnopqrs', prefix: 2, offset: 0);
      const older = ZsChangeId('kxyzlmnopqrs', prefix: 2, offset: 1);
      final TopologyRef main = ref('main');
      final members = <RevsetMember>[
        RevsetMember(
          refs: <TopologyRef>[
            main,
            ref('main', remote: 'origin', synced: true),
          ],
        ),
        RevsetMember(refs: <TopologyRef>[ref('v1.0.0', kind: TopologyRefKind.tag)]),
        RevsetMember(
          refs: <TopologyRef>[
            ref('x', remote: 'git'),
            ref('feat', remote: 'origin'),
            ref('fix/#123', remote: 'origin'),
          ],
        ),
        const RevsetMember(changeId: ZsChangeId('zzzzzzzzzzzz', prefix: 1), isRoot: true),
        const RevsetMember(changeId: newer),
        const RevsetMember(changeId: older),
        RevsetMember(refs: <TopologyRef>[main]),
      ];
      expect(headLabels(members), <HeadLabel>[
        (name: 'main', changeId: null),
        (name: 'v1.0.0', changeId: null),
        (name: 'feat@origin', changeId: null),
        (name: 'fix/#123@origin', changeId: null),
        (name: 'root()', changeId: null),
        (name: 'kxyzlmno/0', changeId: newer),
        (name: 'kxyzlmno/1', changeId: older),
      ]);
    });

    test('nameList caps and counts the rest', () {
      final names = <String>['a', 'b', 'c', 'd', 'e', 'f', 'g'];
      expect(nameList(names, 5, (n) => '$n more'), <String>['a', 'b', 'c', 'd', 'e', '2 more']);
      expect(nameList(names.take(5).toList(), 5, (n) => '$n more'), <String>['a', 'b', 'c', 'd', 'e']);
    });
  });
}
