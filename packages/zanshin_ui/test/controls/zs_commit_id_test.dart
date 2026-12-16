// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_change_id.dart';
import 'package:zanshin_ui/src/controls/zs_commit_id.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_type.dart';

import '../helpers/bold_marks.dart';

const _id = '0123456789abcdef0123456789abcdef01234567';

void main() {
  test('the unique prefix is bold, the rest up to 8 characters is not', () {
    expect(_marks(const ZsCommitId(_id, prefix: 3)), '*012*34567');
    expect(const ZsCommitId(_id, prefix: 3).short(), '01234567');
  });

  test('a prefix longer than 8 shows whole, all of it bold', () {
    expect(_marks(const ZsCommitId(_id, prefix: 9)), '*012345678*');
    expect(const ZsCommitId(_id, prefix: 9).short(), '012345678');
  });

  test('an unknown prefix makes nothing bold', () {
    expect(_marks(const ZsCommitId(_id)), '01234567');
    expect(const ZsCommitId(_id).short(), '01234567');
  });

  test('an id shorter than 8 shows whole', () {
    expect(_marks(const ZsCommitId('0123', prefix: 2)), '*01*23');
    expect(const ZsCommitId('0123').short(), '0123');
  });

  test('its span is the one a change id of the same characters has', () {
    final Color strong = ZsColors.night.text;
    expect(
      const ZsCommitId(_id, prefix: 3).span(ZsType.id, strong: strong),
      const ZsChangeId(_id, prefix: 3).span(ZsType.id, strong: strong),
    );
  });

  test('ids are equal by value', () {
    final int prefix = int.parse('3');
    expect(const ZsCommitId(_id, prefix: 3), ZsCommitId(_id, prefix: prefix));
    expect(const ZsCommitId(_id, prefix: 3).hashCode, ZsCommitId(_id, prefix: prefix).hashCode);
    expect(const ZsCommitId(_id, prefix: 3), isNot(const ZsCommitId(_id)));
  });
}

String _marks(ZsCommitId id) => boldMarks(id.span(ZsType.id, strong: ZsColors.night.text));
