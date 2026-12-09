// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'leave_sheet.dart';
import 'leave_sheet_model.dart';

/// Shows [model]'s leave sheet over the project window, in the root overlay, while it asks, waits or shows a failure,
/// and lets it leave with its exit.
// WHY: the overlay's controller and the model it follows live as long as the host, which is not keyed per project and
// follows the next project's model.
// ignore: extra_lints/avoid_stateful_widget
class LeaveSheetHost extends StatefulWidget {
  /// The host of [model]'s sheet around [child].
  const LeaveSheetHost({required this.model, required this.child, super.key});

  /// The open project's leave sheet.
  final LeaveSheetModel model;

  /// The subtree.
  final Widget child;

  @override
  State<LeaveSheetHost> createState() => _LeaveSheetHostState();
}

class _LeaveSheetHostState extends State<LeaveSheetHost> {
  late final _portal = _LeavePortal(widget.model);

  @override
  void didUpdateWidget(LeaveSheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _portal.follow(widget.model);
  }

  @override
  void dispose() {
    _portal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal.controller,
    overlayLocation: OverlayChildLocation.rootOverlay,
    overlayChildBuilder: (context) => ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final LeaveSheetModel model = widget.model;
        if (!model.shown) {
          return const SizedBox.shrink();
        }
        // The sheet covers the window: a tap in it is inside the tap group above the host.
        return Positioned.fill(
          child: ZsOverlayTapRegion(
            child: LeaveSheet(
              kind: model.kind,
              phase: model.phase,
              operations: model.operations,
              closing: model.closing,
              onClosed: model.closed,
              onCancel: model.cancel,
              onStop: model.stop,
              onWait: model.wait,
              onRetry: model.retry,
              onLeaveAnyway: model.leaveAnyway,
            ),
          ),
        );
      },
    ),
    child: widget.child,
  );
}

/// Follows a leave sheet model: shows the overlay at the top of the root overlay each time the sheet opens, above a
/// menu or popover opened before, and hides it once the exit ended.
class _LeavePortal {
  _LeavePortal(this._model) {
    _model.addListener(_changed);
    // A host that mounts while the sheet already shows; the overlay may not show during the build that mounts it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
  }

  /// The overlay that shows the sheet.
  final controller = OverlayPortalController();

  LeaveSheetModel _model;
  var _shown = false;

  // The post-frame catch-up may run after the host is gone.
  var _disposed = false;

  /// Follows [next] instead, when the host gets another project's model.
  void follow(LeaveSheetModel next) {
    if (identical(next, _model)) {
      return;
    }
    _model.removeListener(_changed);
    _model = next..addListener(_changed);
    // The overlay may not show or hide during the build that hands the next model over.
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
  }

  void dispose() {
    _disposed = true;
    _model.removeListener(_changed);
  }

  void _changed() {
    if (_disposed) {
      return;
    }
    final bool shown = _model.shown;
    if (shown && !_shown) {
      controller.show();
    } else if (!shown && _shown) {
      controller.hide();
    }
    _shown = shown;
  }
}
