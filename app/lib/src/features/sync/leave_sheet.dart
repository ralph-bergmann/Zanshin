// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../projects/projects_work.dart';
import '../shell/shell_toasts.dart' show toastListText;
import '../window/app_windows.dart';
import '../window/leave_operation.dart';
import 'leave_sheet_model.dart';
import 'sync_model.dart';

/// The leave sheet's look (DS components/controls/ConfirmDialog, its leave states): while it asks or waits, what runs
/// and Cancel · Stop and Close (only when every operation can stop) · Wait and Close (the default); once an operation
/// failed, its reason and Keep Open (the default) · Retry · Close Anyway. The verbs follow [kind].
class LeaveSheet extends StatelessWidget {
  /// The sheet about [operations] in [phase] before the [kind] of leave.
  const LeaveSheet({
    required this.kind,
    required this.phase,
    required this.operations,
    required this.onCancel,
    required this.onStop,
    required this.onWait,
    required this.onRetry,
    required this.onLeaveAnyway,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// The leave it asks about.
  final LeaveKind kind;

  /// Whether it asks, waits or shows a failure.
  final LeavePhase phase;

  /// The operations it asks or waits about; the failed ones in [LeavePhase.failed].
  final List<LeaveOperation> operations;

  /// Cancel, Keep Open and Esc.
  final VoidCallback onCancel;

  /// Stop and Close.
  final VoidCallback onStop;

  /// Wait and Close.
  final VoidCallback onWait;

  /// Retry.
  final VoidCallback onRetry;

  /// Close Anyway.
  final VoidCallback onLeaveAnyway;

  /// Whether the sheet leaves.
  final bool closing;

  /// Runs once the exit ends.
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String verb = kind.name;
    final String operation = _kindName(operations.firstOrNull);
    final int count = operations.length;
    if (phase == LeavePhase.failed) {
      return ZsConfirmDialog(
        title: strings.leaveFailedTitle(verb, operation, count),
        identifier: 'leave-sheet',
        cancelLabel: strings.leaveKeepOpen,
        secondaryLabel: strings.leaveRetry,
        confirmLabel: strings.leaveAnyway(verb),
        closing: closing,
        onClosed: onClosed,
        onCancel: onCancel,
        onSecondary: onRetry,
        onConfirm: onLeaveAnyway,
        body: _Failures(operations: operations),
      );
    }
    final bool canStop = operations.every((operation) => operation.canStop);
    return ZsConfirmDialog(
      title: strings.leaveTitle(verb, operation, count),
      identifier: 'leave-sheet',
      tone: ZsConfirmTone.standard,
      cancelLabel: strings.leaveCancel,
      secondaryLabel: canStop ? strings.leaveStop(verb) : null,
      confirmLabel: strings.leaveWait(verb),
      closing: closing,
      onClosed: onClosed,
      onCancel: onCancel,
      onSecondary: canStop ? onStop : null,
      onConfirm: onWait,
      body: phase == LeavePhase.waiting ? _Waiting(operations: operations) : _Running(operations: operations),
    );
  }
}

/// The ICU name of [operation]'s kind: push, fetch, clone or creation.
String _kindName(LeaveOperation? operation) => switch (operation) {
  SyncOperation(:final SyncOperationKind kind) => kind.name,
  ProjectsOperation(:final ProjectsOperationKind kind) => kind.name,
  _ => SyncOperationKind.push.name,
};

/// One line per running operation, pushes first, then the fetch, then the clone or creation, whose URL and folder are
/// in mono.
class _Running extends StatelessWidget {
  const _Running({required this.operations});

  final List<LeaveOperation> operations;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: <Widget>[
        for (final LeaveOperation operation in operations)
          switch (operation) {
            SyncOperation(kind: SyncOperationKind.push, :final List<String> remotes) => Text(
              strings.leavePushing(toastListText(strings, remotes), remotes.length),
            ),
            SyncOperation(kind: SyncOperationKind.fetch, :final List<String> remotes) => Text(
              strings.leaveFetching(toastListText(strings, remotes)),
            ),
            ProjectsOperation(:final String folder, :final String url) => Text.rich(
              TextSpan(
                children: slotSpans(strings.projectsCloseCloneBody(slot(0), slot(1)), <InlineSpan>[
                  TextSpan(text: url, style: ZsType.id),
                  TextSpan(text: folder, style: ZsType.id),
                ]),
              ),
            ),
            ProjectsOperation(:final String folder) => Text(folder, style: ZsType.id),
            _ => const SizedBox.shrink(),
          },
      ],
    );
  }
}

/// What the sheet waits for, over the progress of the one operation (indeterminate for several or while unknown).
class _Waiting extends StatelessWidget {
  const _Waiting({required this.operations});

  final List<LeaveOperation> operations;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final LeaveOperation? single = operations.length == 1 ? operations.single : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        Text(switch (single) {
          ProjectsOperation(:final ProjectsOperationKind kind, :final String folder) => strings.leaveWaitingWork(
            kind.name,
            folder,
          ),
          _ => strings.leaveWaiting(
            _kindName(single),
            toastListText(strings, single is SyncOperation ? single.remotes : const <String>[]),
            operations.length,
          ),
        }),
        LayoutBuilder(
          builder: (context, constraints) => ZsProgressBar(
            value: single?.progress,
            width: constraints.maxWidth,
            label: strings.leaveProgress,
            identifier: 'leave-progress',
          ),
        ),
      ],
    );
  }
}

/// Each failed operation's reason in mono, then, for a push or fetch, whether jj recorded nothing.
class _Failures extends StatelessWidget {
  const _Failures({required this.operations});

  final List<LeaveOperation> operations;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        for (final LeaveOperation operation in operations)
          if (operation.failure case final SyncFailure failure) ...<Widget>[
            Text(failure.reason, style: ZsType.id.copyWith(color: ZsColors.of(context).textMuted)),
            if (operation is SyncOperation && !failure.recorded) Text(strings.leaveNothingRecorded),
          ],
      ],
    );
  }
}
