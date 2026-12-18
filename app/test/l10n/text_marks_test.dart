// SPDX-License-Identifier: MIT

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the marks and words of the app's texts (design system `readme.md`, "CONTENT FUNDAMENTALS"): it reads every
/// text of both ARB files. A text that repeats or follows jj's words keeps jj's marks and stands in [_exceptions].
void main() {
  group('the check', () {
    for (final (String text, TextRule rule) in const <(String, TextRule)>[
      ('Commits of "main"', TextRule.quote),
      ("jj can't read it", TextRule.apostrophe),
      ('Loading...', TextRule.ellipsis),
      ('Done!', TextRule.exclamation),
      ('Please wait', TextRule.word),
      ('Here we go', TextRule.word),
      ('Tell us more', TextRule.word),
      ('One of our settings', TextRule.word),
      ('Pick 2 hunks', TextRule.hunk),
      ('Pushed ✅', TextRule.emoji),
      ('Made with ❤\u{FE0F}', TextRule.emoji),
    ]) {
      test('names the key, the text and the rule of: $text', () {
        expect(textFaults(_text(text), const <TextException>[]), <String>['k: "$text" breaks the rule: ${rule.says}']);
      });
    }

    test('accepts curly marks, symbols of keys and buttons, and words that only contain a forbidden one', () {
      for (final text in const <String>[
        '✕ in the search field',
        '↩ opens it',
        '↗',
        'west',
        'house',
        'focus',
        'your',
        'can’t',
        '“main”',
        '…',
      ]) {
        expect(textFaults(_text(text), const <TextException>[]), isEmpty, reason: text);
      }
    });

    test('an exception covers only its rule', () {
      expect(
        textFaults(_text("It doesn't exist!"), const <TextException>[
          (key: 'k', rule: TextRule.apostrophe, reason: 'jj'),
        ]),
        <String>['k: "It doesn\'t exist!" breaks the rule: ${TextRule.exclamation.says}'],
      );
    });

    test('an exception needs a reason', () {
      for (final reason in const <String>['', '  ']) {
        expect(
          textFaults(_text("It doesn't exist"), <TextException>[
            (key: 'k', rule: TextRule.apostrophe, reason: reason),
          ]),
          <String>['k: the exception from the rule "${TextRule.apostrophe.says}" has no reason'],
        );
      }
    });

    test('an exception that no text needs is a fault', () {
      const unused = <TextException>[(key: 'k', rule: TextRule.apostrophe, reason: 'jj')];
      final expected = <String>['k: no text needs the exception from the rule "${TextRule.apostrophe.says}"'];
      expect(textFaults(_text('It doesn’t exist'), unused), expected, reason: 'the text keeps the rule');
      expect(
        textFaults(const <MapEntry<String, String>>[MapEntry<String, String>('other', "It doesn't exist")], unused),
        <String>['other: "It doesn\'t exist" breaks the rule: ${TextRule.apostrophe.says}', ...expected],
        reason: 'no text has the key',
      );
    });
  });

  test('every text of the app and its controls keeps the rules', () {
    final texts = <MapEntry<String, String>>[
      ..._arbTexts('lib/l10n/app_en.arb'),
      ..._arbTexts('../packages/zanshin_ui/lib/l10n/zs_en.arb'),
    ];
    final List<String> faults = textFaults(texts, _exceptions);
    // The matcher cuts a long list off.
    expect(faults, isEmpty, reason: faults.join('\n'));
  });
}

/// Texts that repeat or follow jj's words.
const _exceptions = <TextException>[
  (key: 'toastRevisionNotFound', rule: TextRule.apostrophe, reason: 'jj says it so (lib/src/revset.rs)'),
  (
    key: 'toastPushSkippedNotReady',
    rule: TextRule.apostrophe,
    reason: 'sums up jj\'s warnings "Won\'t push …" in its words (cli/src/commands/git/push.rs)',
  ),
];

/// What no text may hold.
enum TextRule {
  quote('"', 'quotes are curly, “…”'),
  apostrophe("'", 'apostrophes are curly, ’'),
  ellipsis(r'\.\.\.', 'an ellipsis is the one character …'),
  exclamation('!', 'no exclamation mark'),
  word(r'\b(please|we|us|our)\b', 'no "please", "we", "us" or "our"'),
  hunk(r'\bhunks?\b', 'a piece of a diff is a "part", not a "hunk"'),
  // `\p{Emoji}` would also match ↩, ↗ and digits. So a symbol that Unicode shows as text, such as a bare ⚠, passes.
  emoji(r'\p{Emoji_Presentation}|\u{FE0F}', 'no emoji');

  const TextRule(this.pattern, this.says);

  final String pattern;

  /// The rule in words, for the message of a fault.
  final String says;

  bool isBrokenBy(String text) => RegExp(pattern, caseSensitive: false, unicode: true).hasMatch(text);
}

/// The text `key` may break `rule`, because of `reason`.
typedef TextException = ({String key, TextRule rule, String reason});

/// What is wrong with [texts] and [exceptions], one line per fault. [texts] are entries, not a map, so a key that both
/// ARB files use hides no text.
List<String> textFaults(List<MapEntry<String, String>> texts, List<TextException> exceptions) => <String>[
  for (final MapEntry<String, String>(:key, value: text) in texts)
    for (final TextRule rule in TextRule.values)
      if (rule.isBrokenBy(text) && !exceptions.any((exception) => exception.key == key && exception.rule == rule))
        '$key: "$text" breaks the rule: ${rule.says}',
  for (final (:key, :rule, :reason) in exceptions) ...<String>[
    if (reason.trim().isEmpty) '$key: the exception from the rule "${rule.says}" has no reason',
    if (!texts.any((text) => text.key == key && rule.isBrokenBy(text.value)))
      '$key: no text needs the exception from the rule "${rule.says}"',
  ],
];

List<MapEntry<String, String>> _text(String text) => <MapEntry<String, String>>[MapEntry<String, String>('k', text)];

List<MapEntry<String, String>> _arbTexts(String path) => <MapEntry<String, String>>[
  for (final MapEntry<String, Object?>(:key, :value)
      in (jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>).entries)
    if (!key.startsWith('@') && value is String) MapEntry<String, String>(key, value),
];
