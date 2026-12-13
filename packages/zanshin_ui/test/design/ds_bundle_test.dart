// SPDX-License-Identifier: MIT

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'css_token_reader.dart';

void main() {
  group('DS bundle', () {
    test('every component and UI kit source has its hash and its block, and no other has one', () {
      final List<String> mismatches = _mismatches(File('$dsRoot/_ds_bundle.js').readAsStringSync(), _readSources());
      expect(
        mismatches,
        isEmpty,
        // WHY: the matcher prints at most 25 items of the list, so the reason names every file.
        reason:
            'The design system\'s _ds_bundle.js is out of date. Bring it in step as '
            '.claude/skills/design-artifacts/SKILL.md says in section "E. Changing a component\'s code":\n'
            '${mismatches.join('\n')}',
      );
    });

    test('a changed, a new and a removed source are named together', () {
      const bundle = '''
/* @ds-bundle: {"sourceHashes":{"components/a/Same.jsx":"e3b0c44298fc","components/a/Changed.jsx":"a27d14275f5c","components/a/HashOnly.jsx":"e3b0c44298fc","ui_kits/desktop/gone.js":"d79d9d36cef1"}} */

// components/a/Same.jsx
try { (() => {
})(); } catch (e) {}

// components/a/Changed.jsx
try { (() => {
})(); } catch (e) {}

// components/a/GoneBlock.jsx
try { (() => {
})(); } catch (e) {}
''';
      // e3b0c44298fc starts the sha256 of an empty file.
      const sources = <String, List<int>>{
        'components/a/Same.jsx': <int>[],
        'components/a/Changed.jsx': <int>[],
        'components/a/HashOnly.jsx': <int>[],
        'ui_kits/desktop/new.js': <int>[],
      };
      expect(_mismatches(bundle, sources), <String>[
        'components/a/Changed.jsx: the header says a27d14275f5c, the source is e3b0c44298fc',
        'components/a/HashOnly.jsx: no block in the bundle',
        'ui_kits/desktop/new.js: no hash in the header',
        'ui_kits/desktop/new.js: no block in the bundle',
        'ui_kits/desktop/gone.js: in the bundle, but its source is gone',
        'components/a/GoneBlock.jsx: in the bundle, but its source is gone',
      ]);
    });
  });
}

/// The scripts the bundle is compiled from, by their path below [dsRoot].
Map<String, List<int>> _readSources() => <String, List<int>>{
  for (final folder in const <String>['components', 'ui_kits'])
    for (final FileSystemEntity entity in Directory('$dsRoot/$folder').listSync(recursive: true))
      if (entity is File && (entity.path.endsWith('.jsx') || entity.path.endsWith('.js')))
        entity.path.substring(dsRoot.length + 1): entity.readAsBytesSync(),
};

/// The hash the bundle's header keeps of a source.
String _hash(List<int> source) => sha256.convert(source).toString().substring(0, 12);

/// Every source whose hash or compiled block is missing in [bundle] or out of date, and every one that is gone.
List<String> _mismatches(String bundle, Map<String, List<int>> sources) {
  final String header = bundle.substring(0, bundle.indexOf('\n'));
  final json = jsonDecode(header.substring(header.indexOf('{'), header.lastIndexOf('}') + 1)) as Map<String, Object?>;
  final Map<String, String> hashes = (json['sourceHashes']! as Map<String, Object?>).cast<String, String>();
  final blocks = <String>{
    for (final RegExpMatch block in RegExp(
      r'^// ((?:components|ui_kits)/\S+)\ntry \{ ',
      multiLine: true,
    ).allMatches(bundle))
      block.group(1)!,
  };
  return <String>[
    for (final MapEntry<String, List<int>>(key: path, value: source) in sources.entries) ...<String>[
      if (!hashes.containsKey(path))
        '$path: no hash in the header'
      else if (hashes[path] != _hash(source))
        '$path: the header says ${hashes[path]}, the source is ${_hash(source)}',
      if (!blocks.contains(path)) '$path: no block in the bundle',
    ],
    for (final String path in <String>{...hashes.keys, ...blocks})
      if (!sources.containsKey(path)) '$path: in the bundle, but its source is gone',
  ];
}
