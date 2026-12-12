// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'unsaved_drafts_question.dart';

/// Shows [question] over the project window, in the root overlay, while it asks, and lets it leave with its exit.
class UnsavedDraftsQuestionHost extends StatelessWidget {
  /// The host of [question] around [child].
  const UnsavedDraftsQuestionHost({required this.question, required this.child, super.key});

  /// The open project's question.
  final UnsavedDraftsQuestion question;

  /// The subtree.
  final Widget child;

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: question.portal,
    overlayLocation: OverlayChildLocation.rootOverlay,
    overlayChildBuilder: (context) {
      final AppLocalizations s = context.l10n;
      return ListenableBuilder(
        listenable: question,
        // The sheet covers the window: a tap in it is inside the tap group above the host.
        builder: (context, _) => Positioned.fill(
          child: ZsOverlayTapRegion(
            child: ZsConfirmDialog(
              title: s.inspectorDraftsDiscardTitle(question.count),
              body: Text(s.inspectorDraftsDiscardBody(question.count)),
              confirmLabel: s.inspectorDraftsDiscardConfirm(question.count),
              closing: question.closing,
              onConfirm: () => question.answer(discard: true),
              onCancel: () => question.answer(discard: false),
              onClosed: question.closed,
              identifier: 'inspector-drafts-discard',
            ),
          ),
        ),
      );
    },
    child: child,
  );
}
