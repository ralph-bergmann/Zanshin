// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/jj_message.dart';

const _pest = ' --> 1:6\n  |\n1 | gone(\n  |      ^---\n  |\n  = expected <argument>';

/// An error inside an alias, as jj prints it: one diagram for the use, one for the definition.
const _alias =
    'Failed to parse revset: In alias `bad`\nCaused by:\n1:  --> 1:5\n  |\n1 | x | bad\n  |     ^-^\n  |\n'
    '  = In alias `bad`\n2:  --> 1:4\n  |\n1 | y &\n  |    ^---\n  |\n'
    '  = expected `::`, `..`, `|`, or <primary>';

void main() {
  test('jjMarkerOffset moves a wide diagram so the marker shows with 16 px free beside it', () {
    for (final (String what, double left, double right, double width, double offset)
        in <
          (
            String,
            double,
            double,
            double,
            double,
          )
        >[
          ('a diagram narrower than the view stays', 50, 92, 200, 0),
          ('a marker at the far left keeps the diagram at its start', 4, 46, 1000, 0),
          ('a marker at the far right moves the diagram to its end', 950, 992, 1000, 700),
          ('a marker in the middle keeps 16 px free on its right', 500, 542, 1000, 542 + 16 - 300),
          ('a marker wider than the view shows its start', 100, 500, 1000, 100),
        ]) {
      expect(
        jjMarkerOffset(left: left, right: right, width: width, view: 300),
        offset,
        reason: what,
      );
    }
  });

  test('the spoken text: the words of a diagram without its drawing, each reason once', () {
    for (final (String text, String spoken) in <(String, String)>[
      (
        'Failed to parse revset: Syntax error\nCaused by: $_pest',
        'Failed to parse revset: Syntax error. Expected <argument>.',
      ),
      (_pest, 'Expected <argument>.'),
      (
        'Configuration cannot be parsed as TOML document\nCaused by: TOML parse error at line 1, column 6\n  |\n'
            '1 | [user\n  |      ^\nunclosed table, expected `]`',
        'Configuration cannot be parsed as TOML document. Caused by: TOML parse error at line 1, column 6. '
            'Unclosed table, expected `]`.',
      ),
      (
        'Failed to parse name pattern: Invalid string pattern\nCaused by:\n1:  --> 1:1\n  |\n1 | bogus:x\n  | ^-----^\n'
            '  |\n  = Invalid string pattern\n2: Invalid string pattern kind `bogus:`',
        'Failed to parse name pattern: Invalid string pattern. Invalid string pattern kind `bogus:`.',
      ),
      (_alias, 'Failed to parse revset: In alias `bad`. Expected `::`, `..`, `|`, or <primary>.'),
      // The graph gets the causes on one line: a reason and the next diagram's position share it.
      (
        ' --> 1:5\n  |\n1 | x | bad\n  |     ^-^\n  |\n  = In alias `bad`:  --> 1:4\n  |\n1 | y &\n  |    ^---\n  |\n'
            '  = expected <primary>',
        'In alias `bad`: Expected <primary>.',
      ),
      (
        'Failed to load `revset-aliases.bad(`:  --> 1:5\n  |\n1 | bad(\n  |     ^---\n  |\n'
            '  = expected <strict_identifier>',
        'Failed to load `revset-aliases.bad(`: Expected <strict_identifier>.',
      ),
    ]) {
      expect(JjMessage(text).spoken, spoken);
    }
  });

  test('the reason: the words below the last diagram, without any the spoken words', () {
    for (final (String text, String reason) in <(String, String)>[
      ('The tags could not be read: Failed to parse revset: Syntax error\nCaused by: $_pest', 'Expected <argument>.'),
      (_alias, 'Expected `::`, `..`, `|`, or <primary>.'),
      ('Broken\n  |\n1 | [user\n  |      ^\nunclosed table, expected `]`', 'Unclosed table, expected `]`.'),
      ('Broken value\n  |\n1 | a = =\n  |     ^', 'Broken value.'),
      ('Broken value\n  |\n1 | a = =\n  |     ^\n', 'Broken value.'),
      ('Several lines\nCaused by: one', 'Several lines\nCaused by: one'),
    ]) {
      expect(JjMessage(text).reason, reason);
    }
  });

  test('a message without a diagram is spoken as it is and is one part', () {
    for (final text in <String>[
      "Revision `gone` doesn't exist",
      'Several lines\nCaused by:\n1: one\n2: two',
      // Gutter lines without a marker under them draw nothing that must line up.
      'a table\n  | x\n1 | y',
      '',
    ]) {
      final message = JjMessage(text);
      expect(message.spoken, text);
      expect(message.parts.map((part) => (part.textIn(text), part.marker)), <(String, Object?)>[(text, null)]);
    }
  });

  test('only the gutter lines around a marker are drawn; the position and the reason stay words', () {
    const text = 'Failed to parse revset: Syntax error\nCaused by: $_pest';
    expect(
      <String>[for (final JjMessagePart part in JjMessage(text).parts) part.textIn(text)],
      <String>[
        'Failed to parse revset: Syntax error\nCaused by:  --> 1:6',
        '  |\n1 | gone(\n  |      ^---\n  |',
        '  = expected <argument>',
      ],
    );
  });

  test("each diagram has its own marker, in every shape of pest's and toml's", () {
    expect(_diagrams(_alias), <(String, String)>[
      ('  |\n1 | x | bad\n  |     ^-^\n  |', '^-^'),
      ('  |\n1 | y &\n  |    ^---\n  |', '^---'),
    ]);
    for (final (String drawn, String marker) in <(String, String)>[
      // Two source lines, with and without a gap, and a wider gutter.
      ('   |\n 9 | a(\n10 | b\n   | ^^\n   |', '^^'),
      ('   |\n 8 | a(\n   | ...\n10 | b\n   | ^\n   |', '^'),
      // pest keeps a tab in the marker's line.
      ('  |\n1 | \ta ^ b\n  | \t  ^\n  |', '^'),
      ('  |\n1 | key = = 1\n  |       ^^^', '^^^'),
      // A source line that looks like a marker has a number.
      ('  |\n1 | ^---\n  |   ^\n  |', '^'),
    ]) {
      expect(_diagrams('before\n$drawn\nafter'), <(String, String)>[(drawn, marker)]);
    }
  });
}

/// Each diagram of [text]: its drawn lines, and the marker cut out of them.
List<(String, String)> _diagrams(String text) => <(String, String)>[
  for (final JjMessagePart part in JjMessage(text).parts)
    if (part.marker case final marker?) (part.textIn(text), marker.textInside(part.textIn(text))),
];
