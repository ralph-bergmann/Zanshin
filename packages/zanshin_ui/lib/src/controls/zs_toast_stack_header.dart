// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';

import '../../l10n/zs_localizations.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_type.dart';
import '../materials/zs_glass.dart';
import '../zs_strings.dart';
import 'zs_control_core.dart';
import 'zs_focus_ring.dart';

/// The pills above the toasts that stay (DS components/overlays/Toast.prompt.md:20; overlays.css:17-19): "N more"
/// while [more] toasts are hidden and [onMore] is set, and "Dismiss all" while [onDismissAll] is set, gap 6. Each pill
/// is 24 high glass — `ZsGlass(fill: strong, blur: regular, radius: radiusPill)` — padding 0 10, `--fs-sm` 500 in
/// `--text-dim`, hover `--text`.
///
/// Look only: the host decides when it shows. [actionFocusSkip] keeps the pills out of Tab, as `ZsToast` does its
/// buttons.
// WHY: Flutter needs a State for the pills' FocusNodes it owns.
// ignore: extra_lints/avoid_stateful_widget
class ZsToastStackHeader extends StatefulWidget {
  /// The header with [more] hidden toasts.
  const ZsToastStackHeader({
    this.more = 0,
    this.onMore,
    this.onDismissAll,
    this.actionFocusSkip = false,
    super.key,
  });

  /// How many toasts are hidden; no "N more" pill at 0.
  final int more;

  /// "N more" was pressed: show them all; no such pill without it.
  final VoidCallback? onMore;

  /// "Dismiss all" was pressed; no such pill without it.
  final VoidCallback? onDismissAll;

  /// Whether Tab skips the pills.
  final bool actionFocusSkip;

  @override
  State<ZsToastStackHeader> createState() => _ZsToastStackHeaderState();
}

class _ZsToastStackHeaderState extends State<ZsToastStackHeader> {
  final _more = FocusNode(debugLabel: 'ZsToastStackHeader more');
  final _dismissAll = FocusNode(debugLabel: 'ZsToastStackHeader dismiss all');

  @override
  void dispose() {
    _more.dispose();
    _dismissAll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool skip = widget.actionFocusSkip;
    final ZsLocalizations strings = zsStrings(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: <Widget>[
        if (widget.onMore case final VoidCallback more when widget.more > 0)
          _HeaderPill(
            label: strings.toastMore(widget.more),
            identifier: 'toast-more',
            onPressed: more,
            focusNode: _more..skipTraversal = skip,
          ),
        if (widget.onDismissAll case final VoidCallback dismissAll)
          _HeaderPill(
            label: strings.toastDismissAll,
            identifier: 'toast-dismiss-all',
            onPressed: dismissAll,
            focusNode: _dismissAll..skipTraversal = skip,
          ),
      ],
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.label, required this.identifier, required this.onPressed, required this.focusNode});

  final String label;
  final String identifier;
  final VoidCallback? onPressed;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return ZsControlCore(
      identifier: identifier,
      focusNode: focusNode,
      onActivate: onPressed,
      semantics: SemanticsProperties(button: true, label: label),
      ring: ZsRingPlacement.outside,
      ringRadius: 12,
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        return SizedBox(
          height: 24,
          child: ZsGlass(
            fill: ZsGlassFill.strong,
            radius: metrics.radiusPill,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: ZsType.control.copyWith(
                  fontSize: ZsType.fsSm,
                  color: status.hovered || status.pressed ? colors.text : colors.textDim,
                ),
                softWrap: false,
              ),
            ),
          ),
        );
      },
    );
  }
}
