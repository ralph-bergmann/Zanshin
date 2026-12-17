// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import 'push_early_rows.dart' show PushLine, PushLineTarget;
import 'push_sheet_model.dart' show PushRowKey;
import 'remote_sync.dart';

/// One `jj git push` of a click: what it runs, the remotes it goes to, and the refs it is to send to each of them.
typedef PushRun = ({PushRequest request, List<String> remotes, Map<String, List<PushRef>> planned});

/// The planned [ref] as a push that did not run leaves it; [name] names the change's bookmark as the user did.
PushRef unsentRef(PushRef ref, {String? name}) => PushRef(
  kind: ref.kind,
  name: name ?? ref.name,
  path: PushPath.push,
  status: PushRefStatus.notReached,
  before: ref.before,
  after: ref.after,
  beforeChangeId: ref.beforeChangeId,
  beforeChangePrefixLen: ref.beforeChangePrefixLen,
  beforeChangeOffset: ref.beforeChangeOffset,
  afterChangeId: ref.afterChangeId,
  afterChangePrefixLen: ref.afterChangePrefixLen,
  afterChangeOffset: ref.afterChangeOffset,
  action: ref.action,
  actionKind: ref.actionKind,
);

/// [unsentRef] of [key] from the preview's [line], while the remote's dry run is still out.
PushRef unsentLine(PushRowKey key, PushLine line) {
  final (:PushActionKind? kind, :PushLineTarget? from, :PushLineTarget? to) = line;
  final ZsChangeId? was = from?.change;
  final ZsChangeId? becomes = to?.change;
  return PushRef(
    kind: key.kind,
    name: key.name,
    path: PushPath.push,
    status: PushRefStatus.notReached,
    before: from?.commit,
    after: to?.commit,
    beforeChangeId: was?.id,
    beforeChangePrefixLen: was?.prefix ?? 0,
    beforeChangeOffset: was?.offset,
    afterChangeId: becomes?.id,
    afterChangePrefixLen: becomes?.prefix ?? 0,
    afterChangeOffset: becomes?.offset,
    actionKind: kind,
  );
}

/// jj's text of a push's [failure]: its message, then its hint. jj keeps the line breaks at the end of git's text, which
/// would show as an empty line before whatever follows.
String pushFailureText(PushFailure failure) => <String>[failure.message.trimRight(), ?failure.hint].join('\n');

/// How the pushes of one click ended when one of them did not succeed in full: the window shows them as one push.
@immutable
class PushOutcome {
  const PushOutcome._({
    required this.remotes,
    required this.failure,
    required this.ran,
    required this.pushes,
    required this.failed,
  });

  /// A click of the single push [result].
  PushOutcome.single(GitPushResult result)
    : this._(
        remotes: result.remotes,
        failure: result.failure,
        ran: <GitPushResult>[result],
        pushes: 1,
        failed: result,
      );

  /// A click of [runs], whose first ones answered [ran]. The last of these failed, or, with a [refusal], the push after
  /// them did not start.
  factory PushOutcome.several(List<PushRun> runs, List<GitPushResult> ran, {PushFailure? refusal}) => PushOutcome._(
    remotes: <PushRemote>[
      for (final String name in <String>{for (final PushRun run in runs) ...run.remotes})
        PushRemote(
          name: name,
          refs: <PushRef>[
            for (final GitPushResult result in ran)
              for (final PushRemote remote in result.remotes)
                if (remote.name == name) ...remote.refs,
            for (final PushRun run in runs.skip(ran.length)) ...?run.planned[name],
          ],
          alreadyMatches: const <PushRefName>[],
          finished: ran.any((result) => result.remotes.any((remote) => remote.name == name && remote.finished)),
        ),
    ],
    failure: refusal ?? ran.last.failure,
    ran: ran,
    pushes: runs.length,
    failed: refusal == null ? ran.last : null,
  );

  /// Each remote with every ref of the click that went there or was to go there.
  final List<PushRemote> remotes;

  /// Why the click did not succeed in full.
  final PushFailure? failure;

  /// What the pushes that ran answered, in order.
  final List<GitPushResult> ran;

  /// How many pushes the click had.
  final int pushes;

  /// The answer of the push that did not succeed in full; null when it did not start.
  final GitPushResult? failed;

  /// Whether an earlier push of the click sent something before the one that did not go through.
  bool get later => ran.any((result) => result.failure == null && !result.nothingChanged);

  /// How many of the pushes jj was asked for: those that ran, and the one it refused before the network.
  int get started => failed == null && failure?.kind != PushFailureKind.cancelled ? ran.length + 1 : ran.length;

  /// How many of the pushes jj recorded.
  int get recorded => ran.where((result) => result.recorded).length;
}
