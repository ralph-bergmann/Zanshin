// SPDX-License-Identifier: MIT

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the tooltip rule (Story 11.35; DS Tooltip, "What it says"): a tooltip's first line is a sentence, and the jj
/// command goes in `cmd`. Literal tooltip text is already banned (`hard_coded_strings_test.dart`), so the ARB is where a
/// command could slip in; jj's own text (an error, a path) reaches a tooltip at run time and is not checked.
void main() {
  test('the scanner tells a command from a sentence that starts with jj', () {
    expect(looksLikeCommand('jj undo'), isTrue);
    expect(looksLikeCommand('jj git push --bookmark {name}'), isTrue);
    expect(looksLikeCommand('jj won’t push a commit without a description.'), isFalse);
    expect(looksLikeCommand('Takes back the last operation.'), isFalse);
  });

  test('no tooltip string in the ARB is a jj command', () {
    final arb = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, Object?>;
    final found = <String>[
      for (final MapEntry<String, Object?>(:key, :value) in arb.entries)
        if (!key.startsWith('@') && value is String && _isTooltip(key, arb['@$key']) && looksLikeCommand(value))
          '$key: $value',
    ];
    expect(found, isEmpty, reason: 'a tooltip says what happens in a sentence; pass the command as cmd');
  });
}

/// Whether [text] reads as a jj command line: it starts with `jj ` and does not end like a sentence.
bool looksLikeCommand(String text) => text.startsWith('jj ') && !RegExp(r'[.?!…:]$').hasMatch(text.trimRight());

bool _isTooltip(String key, Object? meta) =>
    key.startsWith('tip') ||
    key.endsWith('Tooltip') ||
    (meta is Map<String, Object?> && (meta['description'] as String? ?? '').toLowerCase().contains('tooltip'));
