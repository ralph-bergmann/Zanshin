// SPDX-License-Identifier: MIT

import 'package:zanshin_core/zanshin_core.dart';

final _zeros = RegExp(r'^0+$');

const _moreInformation =
    'For more information, see:\n'
    '      - https://docs.jj-vcs.dev/latest/config/#set-of-immutable-commits\n'
    '      - `jj help -k config`, "Set of immutable commits"';

/// jj's refusal to rewrite the immutable commit [commitId] as the worker sends it in a preview: the CLI's sentence as
/// the context, then its hints with the commit's `templates.commit_summary` ([summary]) and how many immutable commits
/// the verb would rewrite ([rewrites]). The root commit, whose id is all zeros, has no hints.
/// `test/conformance/immutable_refusal_conformance_test.dart` compares it with the real worker's.
ActionRefusal immutableRefusal({
  String commitId = '1234567890abcdef1234567890abcdef12345678',
  String summary = 'vruxwmqv 12345678 main | Release 1.0',
  int rewrites = 1,
}) {
  final String short = commitId.substring(0, 12);
  if (_zeros.hasMatch(commitId)) {
    return ActionRefusal('jj.immutable', 'The root commit $short is immutable');
  }
  return ActionRefusal('jj.immutable', 'Commit $short is immutable', <String>[
    'Could not modify commit: $summary',
    'Immutable commits are used to protect shared history.',
    _moreInformation,
    'This operation would rewrite $rewrites immutable commits.',
  ]);
}

/// [refusal] (the default [immutableRefusal] without one) as the verb's own call throws it, with the call's [warnings].
ZanshinFfiException immutableError({
  ActionRefusal? refusal,
  List<ZanshinWarning> warnings = const <ZanshinWarning>[],
}) {
  final ActionRefusal(:String code, :String? context, :List<String> hints) = refusal ?? immutableRefusal();
  return ZanshinFfiException.withReport(code, context, precondition: null, warnings: warnings, hints: hints);
}
