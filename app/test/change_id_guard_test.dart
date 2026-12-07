// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards that only the shared renderer (`ZsChangeId` in `zanshin_ui`) cuts a change id for display: a second cutter
/// shows the same commit differently (no `/n`, another length, another weight).
///
/// It scans every Dart file in `app/lib` and `packages/zanshin_ui/lib` but the renderer's own. No text scan can tell a
/// change id from other text by the receiver's name, so it names file:line for EVERY cut that keeps the start of a
/// text. A cut of something else says so, on its line or the line above:
///
///     // change-id-ignore: a commit id
///
/// Dropping up to nine characters from the end needs no marker, since it cannot shorten an id for display. Known limit:
/// a cut that starts at a variable (`substring(from, to)`) is not seen; a renderer has one that starts at 0 too.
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
      expect(_cuts('id.substring(0, 8); // change-id-ignore: a commit id'), isEmpty);
      expect(_cuts('// change-id-ignore: a commit id\nid.substring(0, 8);'), isEmpty);
      expect(_cuts('id.substring(0, 8); // change-id-ignore:'), <int>[1], reason: 'no reason');
      expect(_cuts('// change-id-ignore: a commit id\n\nid.substring(0, 8);'), <int>[3]);
      expect(
        _cuts('a.substring(0, 8); // change-id-ignore: a path\nid.substring(0, 8);'),
        <int>[2],
        reason: 'the marker of the line above belongs to the cut on that line',
      );
    });

    test('leaves out a trimmed end, a cut off the start and comments', () {
      expect(_cuts('line.substring(0, line.length - 1);'), isEmpty);
      expect(_cuts('url.substring(0, url.length - 4);'), isEmpty);
      expect(_cuts('id.substring(0, id.length - 24);'), <int>[1]);
      expect(_cuts('path.substring(slash + 1);'), isEmpty);
      expect(_cuts('  // id.substring(0, 8)\n/// id.substring(0, 8)'), isEmpty);
    });
  });

  test('only ZsChangeId cuts a change id', () {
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
          'show a change id through ZsChangeId, or mark the cut `// change-id-ignore: <what it cuts>`:\n'
          '${found.join('\n')}',
    );
  });
}

const _renderer = 'zs_change_id.dart';

final _cut = RegExp(
  r'\.\s*substring\s*\(\s*0\s*,'
  r'|\.\s*characters\s*\.\s*(?:take|getRange)\s*\('
  r'|\.\s*replaceRange\s*\('
  r'''|\.\s*split\s*\(\s*(?:''|"")\s*\)''',
);

/// What follows a `substring(0,` that only drops up to nine characters from the end.
final _trimmedEnd = RegExp(r'^\s*[\w.!]+\.length\s*-\s*\d\s*,?\s*\)');

final _marker = RegExp(r'//\s*change-id-ignore:\s*\S');

/// The lines of [source] that keep the start of a text without a marker, in source order.
List<int> _cuts(String source) {
  final List<String> lines = source.split('\n');
  // A comment line is blanked, not dropped, so the line numbers stay those of [source].
  final String code = <String>[
    for (final String line in lines)
      if (line.trimLeft().startsWith('//')) '' else line,
  ].join('\n');
  bool marked(int line) =>
      _marker.hasMatch(lines[line - 1]) ||
      (line > 1 && lines[line - 2].trimLeft().startsWith('//') && _marker.hasMatch(lines[line - 2]));
  return <int>[
    for (final RegExpMatch match in _cut.allMatches(code))
      if (!_trimmedEnd.hasMatch(code.substring(match.end)))
        if ('\n'.allMatches(code.substring(0, match.start)).length + 1 case final int line when !marked(line)) line,
  ];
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
