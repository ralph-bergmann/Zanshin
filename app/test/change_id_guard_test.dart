// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards that only the shared renderer (`ZsChangeId` in `zanshin_ui`) cuts a change id for display, and a commit id to
/// 8 characters (`ZsCommitId`, which draws through it): a second cutter shows the same commit differently (no `/n`,
/// another length, another weight).
///
/// It scans every Dart file in `app/lib` and `packages/zanshin_ui/lib` but the renderer's own. No text scan can tell a
/// change id from other text by the receiver's name, so it names file:line for EVERY cut that keeps the start of a
/// text. A cut of something else says so, on its line or the line above:
///
///     // change-id-ignore: an operation id
///
/// A cut of a commit id (the marker's reason says so, or the receiver's name holds `commit`) passes only with a marker
/// and at 12 characters, jj's `commit_id.short()`.
///
/// Dropping up to nine characters from the end needs no marker, since it cannot shorten an id for display. Known limits:
/// - A cut that starts at a variable (`substring(from, to)`) is not seen; a renderer has one that starts at 0 too.
/// - A marked cut of a commit id passes at any length when neither the reason nor the receiver's name gives it away.
/// - Other text in a variable named `commit…` counts as a commit id; give the variable another name.
void main() {
  group('the matcher', () {
    test('flags a cut whatever the receiver is called', () {
      for (final receiver in <String>['id', 'target', 'key', 'full', 'change!', 'parents[i]', 'match[0]!', 'of(i)']) {
        expect(_cuts('final x = $receiver.substring(0, 8);'), <int>[1], reason: receiver);
      }
      expect(_cuts('a\nb(id?.substring(0, math.min(8, id.length)));'), <int>[2]);
    });

    test('flags a cut over several lines, inside an interpolation and by other means', () {
      expect(_cuts('a = id\n    .substring(\n      0,\n      math.max(prefix, 8),\n    );'), <int>[2]);
      expect(_cuts(r"Text('on ${id.substring(0, 8)}');"), <int>[1]);
      expect(_cuts('id.characters.take(8);'), <int>[1]);
      expect(_cuts("id.replaceRange(8, null, '');"), <int>[1]);
      expect(_cuts("id.split('').take(8).join();"), <int>[1]);
    });

    test('accepts a marker with a reason on the line or the line above, and only there', () {
      expect(_cuts('id.substring(0, 8); // change-id-ignore: an operation id'), isEmpty);
      expect(_cuts('// change-id-ignore: an operation id\nid.substring(0, 8);'), isEmpty);
      expect(_cuts('id.substring(0, 8); // change-id-ignore:'), <int>[1], reason: 'no reason');
      expect(_cuts('// change-id-ignore: an operation id\n\nid.substring(0, 8);'), <int>[3]);
      expect(
        _cuts('a.substring(0, 8); // change-id-ignore: a path\nid.substring(0, 8);'),
        <int>[2],
        reason: 'the marker of the line above belongs to the cut on that line',
      );
    });

    test('flags a cut of a commit id to another length than 12, marker or not', () {
      for (final reason in <String>['', ' // change-id-ignore: a commit id', ' // change-id-ignore: an id']) {
        for (final cut in <String>[
          'commitId.substring(0, 8)',
          'commit.substring(0, math.min(8, commit.length))',
          'layout.commitIdOf(layout.indexOf(key)!).substring(0, 8)',
          'ids.commits[i]!.substring(0, math.max(prefix, 8))',
          'commitId.substring(0, shown)',
          'commitId.characters.take(8)',
          "commitId.split('').take(8).join()",
          "commitId.replaceRange(8, null, '')",
          'shortCommit\n    .substring(0, 10)',
        ]) {
          expect(_cuts('$cut;$reason'), hasLength(1), reason: '$cut;$reason');
        }
      }
      for (final reason in <String>['a commit id.', "the commit's id", 'a commit hash', 'the short hash']) {
        expect(_cuts('// change-id-ignore: $reason\nid.substring(0, math.min(8, id.length));'), <int>[
          2,
        ], reason: '"$reason" names it, whatever the receiver is called');
      }
    });

    test('accepts a cut of a commit id to 12 characters with a marker, and only with one', () {
      for (final cut in <String>[
        'commitId.substring(0, math.min(12, commitId.length))',
        'id.substring(0, 12)',
        'id.characters.getRange(0, 12)',
        "id.split('').take(12).join()",
      ]) {
        expect(_cuts('$cut; // change-id-ignore: a commit id'), isEmpty, reason: cut);
        expect(_cuts('f($cut, 8); // change-id-ignore: a commit id'), isEmpty, reason: 'f($cut, 8)');
        expect(_cuts('$cut;'), <int>[1], reason: cut);
      }
    });

    test('leaves out a trimmed end, a cut off the start and comments', () {
      expect(_cuts('line.substring(0, line.length - 1);'), isEmpty);
      expect(_cuts('url.substring(0, url.length - 4);'), isEmpty);
      expect(_cuts('id.substring(0, id.length - 24);'), <int>[1]);
      expect(_cuts('path.substring(slash + 1);'), isEmpty);
      expect(_cuts('  // id.substring(0, 8)\n/// id.substring(0, 8)'), isEmpty);
    });
  });

  test('only ZsChangeId cuts a change id, and a commit id to another length than 12', () {
    final String root = _repoRoot().path;
    final found = <String>[];
    var scanned = 0;
    for (final tree in <String>['app/lib', 'packages/zanshin_ui/lib']) {
      final List<File> files =
          Directory('$root/$tree')
              .listSync(recursive: true)
              .whereType<File>()
              .where((file) => file.path.endsWith('.dart') && !file.path.endsWith('/$_renderer'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      scanned += files.length;
      for (final file in files) {
        final String relative = file.path.substring(root.length + 1);
        found.addAll(<String>[for (final int line in _cuts(file.readAsStringSync())) '$relative:$line']);
      }
    }
    expect(File('$root/packages/zanshin_ui/lib/src/controls/$_renderer').existsSync(), isTrue);
    expect(scanned, greaterThan(100), reason: 'the scan found too few Dart files under $root');
    expect(
      found,
      isEmpty,
      reason:
          'show a change id through ZsChangeId and a commit id through ZsCommitId. Mark a cut of something else\n'
          '`// change-id-ignore: <what it cuts>`; a marked cut of a commit id passes only at $_commitLength characters:\n'
          '${found.join('\n')}',
    );
  });
}

const _renderer = 'zs_change_id.dart';

final _cut = RegExp(
  r'\.\s*substring\s*\(\s*0\s*,'
  r'|\.\s*characters\s*\.\s*(?:take|getRange)\s*\('
  r'|\.\s*replaceRange\s*\('
  // With the call that takes the length, so that the match ends at the length argument as the others do.
  r'''|\.\s*split\s*\(\s*(?:''|"")\s*\)(?:\s*\.\s*\w+\s*\()?''',
);

/// What follows a `substring(0,` that only drops up to nine characters from the end.
final _trimmedEnd = RegExp(r'^\s*[\w.!]+\.length\s*-\s*\d\s*,?\s*\)');

/// A marker with its reason.
final _marker = RegExp(r'//\s*change-id-ignore:\s*(\S.*)');

/// A marker's reason that names a commit id.
final _commitReason = RegExp(r"\bcommit(?:'s)?\s+id|\bhash\b", caseSensitive: false);

/// The name right before a cut: a variable, a member or a call, with the index or the arguments after it.
final _receiver = RegExp(r'(\w+)[!?]?(?:\((?:[^()]|\([^()]*\))*\)|\[[^\[\]]*\])?[!?]?\s*$');

/// The number of characters jj's `commit_id.short()` keeps: the only length a commit id may be cut to by hand.
const _commitLength = 12;

/// The lines of [source] with a cut that keeps the start of a text and has no marker, or that cuts a commit id to
/// another length than [_commitLength], in source order.
List<int> _cuts(String source) {
  final List<String> lines = source.split('\n');
  // A comment line is blanked, not dropped, so the line numbers stay those of [source].
  final String code = <String>[
    for (final String line in lines)
      if (line.trimLeft().startsWith('//')) '' else line,
  ].join('\n');
  return <int>[
    for (final RegExpMatch match in _cut.allMatches(code))
      if (!_trimmedEnd.hasMatch(code.substring(match.end)))
        if ('\n'.allMatches(code.substring(0, match.start)).length + 1 case final int line
            when !_passes(code, match, _reasonAt(lines, line)))
          line,
  ];
}

/// The reason of the marker on [line] (from 1) of [lines], or on a comment line above it.
String? _reasonAt(List<String> lines, int line) {
  final String above = line > 1 && lines[line - 2].trimLeft().startsWith('//') ? lines[line - 2] : '';
  return (_marker.firstMatch(lines[line - 1]) ?? _marker.firstMatch(above))?[1];
}

/// Whether [cut] in [code] may stay with the [reason] of its marker.
bool _passes(String code, RegExpMatch cut, String? reason) {
  if (reason == null) {
    return false;
  }
  final String receiver = _receiver.firstMatch(code.substring(0, cut.start))?[1] ?? '';
  return !_commitReason.hasMatch(reason) && !receiver.toLowerCase().contains('commit') ||
      _cutsToCommitLength(code, cut.end);
}

/// Whether the length argument that starts at [from] in [code] names [_commitLength] and no other number but 0:
/// `math.min(12, id.length)` does.
bool _cutsToCommitLength(String code, int from) {
  var end = from;
  for (var depth = 1; end < code.length && depth > 0; end++) {
    depth += switch (code[end]) {
      '(' => 1,
      ')' => -1,
      _ => 0,
    };
  }
  final numbers = <int>{
    for (final RegExpMatch number in RegExp(r'\b\d+\b').allMatches(code.substring(from, end))) int.parse(number[0]!),
  }..remove(0);
  return numbers.length == 1 && numbers.single == _commitLength;
}

/// The directory holding `Cargo.toml` and `app/`, walking up from the current one.
Directory _repoRoot() {
  Directory dir = Directory.current.absolute;
  while (!File('${dir.path}/Cargo.toml').existsSync() || !Directory('${dir.path}/app').existsSync()) {
    if (dir.parent.path == dir.path) {
      throw StateError('no repository root above ${Directory.current.path}');
    }
    dir = dir.parent;
  }
  return dir;
}
