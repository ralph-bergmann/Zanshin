// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/diff_change_row_selection.dart';

void main() {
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
