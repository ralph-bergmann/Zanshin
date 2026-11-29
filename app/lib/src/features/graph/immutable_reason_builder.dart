// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'immutable_reasons.dart';

/// Builds with the [reason] a change is immutable; null while there is none.
typedef ImmutableReasonWidgetBuilder = Widget Function(BuildContext context, String? reason);

/// Builds with the reason [commitId] is immutable at [operationId] — null without a scope, before the answer and
/// when none is known.
class ImmutableReasonBuilder extends StatelessWidget {
  /// The reason of [commitId] at [operationId], handed to [builder].
  const ImmutableReasonBuilder({required this.operationId, required this.commitId, required this.builder, super.key});

  /// The operation the change is shown at.
  final String? operationId;

  /// The change's commit id.
  final String? commitId;

  /// Builds with the reason.
  final ImmutableReasonWidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final ImmutableReasons? reasons = ImmutableReasonScope.maybeOf(context);
    final String? operation = operationId;
    final String? commit = commitId;
    if (reasons == null || operation == null || commit == null) {
      return builder(context, null);
    }
    return FutureBuilder<String?>(
      future: reasons.reasonOf(operation, commit),
      builder: (context, snapshot) => builder(context, snapshot.data),
    );
  }
}
