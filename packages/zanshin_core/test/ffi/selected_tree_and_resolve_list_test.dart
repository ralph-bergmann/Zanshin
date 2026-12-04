// SPDX-License-Identifier: MIT

// Decode-contract tests for the `SelectedTree` and `ResolveList` decoders, using
// synthetic FlatBuffers buffers built via the generated `*ObjectBuilder`s. No
// real cdylib required.

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/envelope_zanshin.ffi_generated.dart' as fbs;
import 'package:zanshin_core/src/ffi/resolve_list.dart';
import 'package:zanshin_core/src/ffi/selected_tree.dart';

import 'plain_list.dart';

void main() {
  test('a SelectedTree decodes its tree ids and labels into plain lists', () {
    final SelectedTree tree = decodeSelectedTreeEnvelope(
      fbs.EnvelopeObjectBuilder(
        ok: true,
        dataType: fbs.PayloadTypeId.SelectedTree,
        data: fbs.SelectedTreeObjectBuilder(treeIds: const ['t1', 't2'], labels: const ['ours', 'theirs']),
      ).toBytes(),
    );
    expect(tree.treeIds, ['t1', 't2']);
    expect(tree.labels, ['ours', 'theirs']);
    expect(tree.treeIds, isPlainList);
    expect(tree.labels, isPlainList);
  });

  test("a ResolveList decodes each file's labels into a plain list", () {
    final ResolveList list = decodeResolveListEnvelope(
      fbs.EnvelopeObjectBuilder(
        ok: true,
        dataType: fbs.PayloadTypeId.ResolveList,
        data: fbs.ResolveListObjectBuilder(
          files: [
            fbs.ConflictedFileObjectBuilder(path: 'f', numSides: 2, labels: const ['ours', 'base', 'theirs']),
          ],
        ),
      ).toBytes(),
    );
    expect(list.files.single.labels, ['ours', 'base', 'theirs']);
    expect(list.files.single.labels, isPlainList);
  });
}
