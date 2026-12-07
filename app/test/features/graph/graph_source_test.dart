// SPDX-License-Identifier: MIT

// graph_source.dart's mappings, which need no worker; repo_graph_source_test.dart runs the sources against a real one.

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin_core/zanshin_core.dart';

void main() {
  test("a broken layout-input rule is the model's ffi.unknown, the rule first", () {
    final ZanshinFfiException error = layoutContractFailure(const LayoutContractException('V3', 'node 4 repeats 7'));
    expect(error.code, 'ffi.unknown');
    expect(error.context, 'V3: node 4 repeats 7');
  });

  test("a CRLF description's subject drops the \\r, as jj's first_line() does", () {
    const content = CommitContent(
      commitId: 'ab',
      authorName: 'A',
      authorEmail: 'a@x',
      committerTimestampMillis: 1,
      committerTzOffsetMinutes: 0,
      description: 'Windows line\r\nbody\r\n',
      conflict: false,
      empty: null,
    );
    final GraphCommitContent c = graphCommitContentOf(content);
    expect(c.subject, 'Windows line');
    expect(c.description, 'Windows line\r\nbody\r\n');
    expect(c.empty, isFalse, reason: 'undecidable reads as not empty');
  });
}
