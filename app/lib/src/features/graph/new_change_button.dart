// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_actions.dart';
import 'graph_card.dart' show graphRunKey;
import 'graph_inspector.dart' show graphShortId;
import 'graph_layout.dart';
import 'graph_view_model.dart';

/// The window width at or below which New change shows only its icon (DS kit.css:211).
const double newChangeIconOnlyWidth = 920;

/// New change, the top bar's one primary action (Story 10.7; DS chrome.jsx:105, kit.css:211): `jj new` on @ through
/// [GraphViewModel.run] (the model moves a selected @ to the born change and reveals it). Disabled while an action
/// runs or the working copy is stale, without [GraphActions], or without @ in the layout. At a window width of at most
/// [newChangeIconOnlyWidth] it shows only its icon.
class NewChangeButton extends StatelessWidget {
  /// New change for [model].
  const NewChangeButton({required this.model, super.key});

  /// The view model.
  final GraphViewModel model;

  @override
  Widget build(BuildContext context) {
    final bool iconOnly = MediaQuery.sizeOf(context).width <= newChangeIconOnlyWidth;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final GraphLayout? layout = model.layout;
        final int? at = layout?.workingCopyIndex;
        // A divergent @ runs as `@`: jj resolves it after the pre-verb snapshot.
        final String? parent = at == null ? null : graphRunKey(layout!, layout.keyOf(at));
        final bool enabled = parent != null && model.hasActions && model.actionsEnabled;
        final AppLocalizations strings = context.l10n;
        return ZsTooltip(
          message: strings.newChangeTooltip,
          cmd: at == null
              ? 'jj new' // l10n-ignore: jj command
              : GraphNew(
                  parents: <String>[if (parent == layout!.keyOf(at)) graphShortId(layout, at) else parent!],
                ).command,
          child: ZsButton(
            label: strings.newChange,
            variant: ZsButtonVariant.primary,
            size: ZsButtonSize.lg,
            icon: ZI.plus,
            iconOnly: iconOnly,
            onPressed: enabled ? () => unawaited(model.run(GraphNew(parents: <String>[parent]))) : null,
            identifier: 'graph-new-change',
          ),
        );
      },
    );
  }
}
