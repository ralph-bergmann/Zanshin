// SPDX-License-Identifier: MIT

// The C-string and list adapters refuse an interior NUL before the native call —
// the backstop for a direct caller of the adapter (the worker guards on the
// calling side). A C string would end at the NUL and the call would act on what
// comes before it. The handle is never read: the guard fires first.

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/change.dart' show zanshinChange;
import 'package:zanshin_core/src/ffi/mutation_result.dart' show zanshinAbandon;
import 'package:zanshin_core/src/ffi/repo.dart' show zanshinRepoConvert, zanshinRepoDetect, zanshinRepoOpen;

const _nul = 'a\u0000b';

final Matcher _nulRefused = throwsA(isA<ArgumentError>().having((e) => e.invalidValue, 'invalidValue', _nul));

void main() {
  test('the path adapters refuse an interior NUL', () {
    expect(() => zanshinRepoOpen(_nul), _nulRefused);
    expect(() => zanshinRepoDetect(_nul), _nulRefused);
    expect(() => zanshinRepoConvert(_nul), _nulRefused);
  });

  test('the change-id adapters refuse an interior NUL', () {
    expect(() => zanshinChange(0, _nul), _nulRefused);
    expect(() => zanshinAbandon(0, const ['ok', _nul]), _nulRefused);
  });
}
