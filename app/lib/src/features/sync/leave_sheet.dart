// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_toasts.dart' show toastListText;
import '../window/app_windows.dart';
import 'leave_sheet_model.dart';
import 'sync_model.dart';

/// The leave sheet's look (DS components/controls/ConfirmDialog, its leave states): while it asks or waits, what runs
/// and Cancel · Stop and Close · Wait and Close (the default); once an operation failed, git's reason and Keep Open
/// (the default) · Retry · Close Anyway. The verbs follow [kind].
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
  final List<SyncOperation> operations;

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
    final String operation = operations.firstOrNull?.kind.name ?? SyncOperationKind.push.name;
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
    return ZsConfirmDialog(
      title: strings.leaveTitle(verb, operation, count),
      identifier: 'leave-sheet',
      tone: ZsConfirmTone.standard,
      cancelLabel: strings.leaveCancel,
      secondaryLabel: strings.leaveStop(verb),
      confirmLabel: strings.leaveWait(verb),
      closing: closing,
      onClosed: onClosed,
      onCancel: onCancel,
      onSecondary: onStop,
      onConfirm: onWait,
      body: phase == LeavePhase.waiting ? _Waiting(operations: operations) : _Running(operations: operations),
    );
  }
}

/// One line per running operation, pushes first.
class _Running extends StatelessWidget {
  const _Running({required this.operations});

  final List<SyncOperation> operations;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: <Widget>[
        for (final SyncOperation operation in operations)
          Text(switch (operation.kind) {
            SyncOperationKind.push => strings.leavePushing(
              toastListText(strings, operation.remotes),
              operation.remotes.length,
            ),
            SyncOperationKind.fetch => strings.leaveFetching(toastListText(strings, operation.remotes)),
          }),
      ],
    );
  }
}

/// What the sheet waits for, over the progress of the one operation (indeterminate for several or while unknown).
class _Waiting extends StatelessWidget {
  const _Waiting({required this.operations});

  final List<SyncOperation> operations;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final SyncOperation? single = operations.length == 1 ? operations.single : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        Text(
          strings.leaveWaiting(
            single?.kind.name ?? SyncOperationKind.push.name,
            toastListText(strings, single?.remotes ?? const <String>[]),
            operations.length,
          ),
        ),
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

/// Each failed operation's reason in mono, then whether jj recorded nothing.
class _Failures extends StatelessWidget {
  const _Failures({required this.operations});

  final List<SyncOperation> operations;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        for (final SyncOperation operation in operations)
          if (operation.failure case final SyncFailure failure) ...<Widget>[
            Text(failure.reason, style: ZsType.id.copyWith(color: ZsColors.of(context).textMuted)),
            if (!failure.recorded) Text(strings.leaveNothingRecorded),
          ],
      ],
    );
  }
}
