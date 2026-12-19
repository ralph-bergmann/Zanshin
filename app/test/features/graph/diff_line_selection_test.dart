// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/diff_line_selection.dart';

void main() {
  group('diffLineAfter', () {
    /// Where each line of [before] stands in [now]; a letter is a line.
    List<int?> places(String before, String now) => <int?>[
      for (var line = 0; line < before.length; line++) diffLineAfter(before.split(''), line, now.split('')),
    ];

    test('without a change, every line keeps its place, also lines with the same text', () {
      expect(places('abaa', 'abaa'), <int>[0, 1, 2, 3]);
    });

    test('a line above the change keeps its place, one below it its distance from the end', () {
      expect(places('abc', 'abxc'), <int>[0, 1, 3]);
      expect(places('abcd', 'acd'), <int?>[0, null, 1, 2]);
      expect(places('abc', 'axyc'), <int?>[0, null, 3]);
    });

    test('between lines with the same text, a line above or below the change stays the same one', () {
      expect(places('aaa', 'xaaa'), <int>[1, 2, 3]);
      expect(places('aba', 'abaxa').take(2), <int>[0, 1]);
      expect(places('aaba', 'aab'), <int?>[0, 1, 2, null]);
    });

    test('between two changes, a line is the only one with its text; with several before or after there is none', () {
      expect(places('abc', 'xaybzc'), <int>[1, 3, 5]);
      expect(places('abcb', 'xcby'), <int?>[null, null, 1, null]);
      expect(places('abc', 'xbbz'), <int?>[null, null, null]);
    });

    test('without lines before or after a change, a line is gone', () {
      expect(diffLineAfter(<String>['a'], 0, <String>[]), isNull);
      expect(diffLineAfter(<String>['a'], 0, <String>['b']), isNull);
    });
  });

  group('diffRowsText', () {
    // The rows of one block of [count] rows; each row is (old side, new side).
    List<DiffRowContent> rowsOf(List<(String, String)> sides, {int? count}) {
      final block = DiffRowBlock()..count = count ?? sides.length;
      return <DiffRowContent>[
        for (final (String old, String now) in sides)
          DiffRowContent(plainText: '', block: block, oldSide: old, newSide: now, whole: true),
      ];
    }

    test('a whole block gives its old lines, then its new lines; a line split over rows joins again', () {
      expect(
        diffRowsText(rowsOf(<(String, String)>[('a', 'a{\n'), ('', 'x\n'), ('b\n', 'b\n')])),
        'ab\na{\nx\nb',
      );
    });

    test('a part of a block gives each row\'s old, then new lines', () {
      expect(diffRowsText(rowsOf(<(String, String)>[('', 'x\n'), ('b\n', 'b\n')], count: 3)), 'x\nb\nb');
      expect(diffRowsText(rowsOf(<(String, String)>[('a', 'a{\n'), ('', 'x\n')], count: 3)), 'a\na{\nx');
    });

    test('line breaks: CRLF and a last line without one; an empty side gives no line, a lone break one empty line', () {
      expect(diffRowsText(rowsOf(<(String, String)>[('a\r\nb\r\n', 'c\r\n')])), 'a\nb\nc');
      expect(diffRowsText(rowsOf(<(String, String)>[('a', 'b')])), 'a\nb');
      expect(diffRowsText(rowsOf(<(String, String)>[('\n', '')])), '');
      expect(diffRowsText(rowsOf(<(String, String)>[('\n', ''), ('', 'x\n')])), '\nx');
    });
  });
}
