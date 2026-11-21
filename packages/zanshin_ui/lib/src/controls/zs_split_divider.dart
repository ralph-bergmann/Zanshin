// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/zs_localizations.dart';
import '../design/zs_colors.dart';
import '../zs_strings.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_focus_ring.dart';
import 'zs_tooltip.dart';

/// The band between two panes of a split that sets how much room the leading pane gets (DS
/// components/surfaces/SplitDivider.{jsx,prompt.md}; design `Inspector Study.html`, DESIGN-SYSTEM-SYNC #25): the
/// inspector's divider between its file list and its diff (Story 10.38).
///
/// **Geometry.** [band] (12) thick across [axis], as long as its parent makes it. [axis] is the axis the panes lie
/// along: [Axis.horizontal] puts them side by side (a vertical band), [Axis.vertical] one above the other.
///
/// **Look.** A 4 px grip in `--fl-border`, centred, 10 % of the band's length. On hover and while dragging, a 2 px
/// `--accent` line the band's full length instead.
///
/// **Cursor.** `resizeColumn` (side by side) or `resizeRow` (stacked); while dragging it holds for the whole window
/// through an `OverlayPortal` (skipped without an `Overlay`), as `ZsResizeEdge` does.
///
/// **Drag.** [value] (the leading pane's length) follows the pointer, rounded to whole points and clamped to [min] …
/// [max]; [onChanged] runs per move and [onChangeEnd] once on release when the drag moved it (also when it ends back
/// at its start). A double-click resets to
/// [defaultValue] at once.
///
/// **Keys** (a Tab stop with the focus ring inside the band): ← → (side by side) or ↑ ↓ (stacked) by 10, with ⇧ by
/// 50; ↩ resets. Each step that changes the value runs [onChanged] and [onChangeEnd].
///
/// **VoiceOver** (Claude's proposal, mirroring `ZsResizeEdge`): an adjustable `slider` named [label], its value the
/// leading pane's share of [total] in percent; increase = 10 more for the leading pane.
// WHY: the cursor's OverlayPortalController, the drag and the value last reported must live and end with this
// widget's element, and its parent hands nothing that could hold them; no accepted reason, for Ralph.
// ignore: inject_lints/avoid_stateful_widget
class ZsSplitDivider extends StatefulWidget implements ZsControl {
  /// A divider for a split along [axis] whose leading pane is [value] long.
  const ZsSplitDivider({
    required this.axis,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.total,
    required this.label,
    required this.onChanged,
    this.onChangeEnd,
    this.tooltip,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// The band's thickness (`flex:0 0 12px`, design inspector-study.css:78).
  static const double band = 12;

  /// A key step and the step with ⇧.
  static const double _step = 10;
  static const double _bigStep = 50;

  /// The axis the two panes lie along.
  final Axis axis;

  /// The leading pane's length.
  final double value;

  /// The leading pane's smallest length.
  final double min;

  /// The leading pane's largest length.
  final double max;

  /// The length a double-click and ↩ go back to.
  final double defaultValue;

  /// The length both panes share (the band left out); VoiceOver reads [value] as a share of it.
  final double total;

  /// The accessible name ("Files and diff").
  final String label;

  /// Runs with each new length.
  final ValueChanged<double> onChanged;

  /// Runs with the length a drag, a reset or a key step ends at.
  final ValueChanged<double>? onChangeEnd;

  /// The tooltip ("Drag to resize · double-click to reset"), or null for none.
  final String? tooltip;

  /// A states controller; the catalogue's state matrix forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  State<ZsSplitDivider> createState() => _ZsSplitDividerState();
}

class _ZsSplitDividerState extends State<ZsSplitDivider> {
  late final _drag = _SplitDrag(this);

  @override
  void didUpdateWidget(ZsSplitDivider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _drag.follow();
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _drag,
    builder: (context, _) => _SplitBand(divider: widget, drag: _drag),
  );
}

/// What the divider owns beside its widget: the window-wide cursor's portal, the drag and the value it last reported.
/// It reads the divider's widget and context through the [_ZsSplitDividerState] it lives and dies with, and notifies
/// where the divider used to rebuild: when a drag starts and ends.
class _SplitDrag extends ChangeNotifier {
  _SplitDrag(this._state);

  final _ZsSplitDividerState _state;

  /// Holds the cursor for the whole window while dragging.
  final portal = OverlayPortalController(debugLabel: 'ZsSplitDivider');

  /// Whether a drag runs.
  var dragging = false;

  Offset _dragStart = Offset.zero;
  var _dragValue = 0.0;

  /// Whether this drag reported a move; its end is then reported even back at the start, so the host's drag state
  /// ends with it.
  var _moved = false;

  /// The last value this divider reported, which the parent may not have passed back yet.
  double? _reported;

  ZsSplitDivider get _widget => _state.widget;

  /// The leading pane's length as last reported, else as the widget has it.
  double get value => _reported ?? _widget.value;

  /// Whether the panes lie side by side.
  bool get sideBySide => _widget.axis == Axis.horizontal;

  /// Forgets the reported value once the parent passes a new widget.
  void follow() => _reported = null;

  @override
  void dispose() {
    if (portal.isShowing) {
      portal.hide();
    }
    super.dispose();
  }

  // The minimum loses when both cannot hold: the host passes the other pane's minimum through [max].
  double clamp(double value) => math.max(0, math.min(_widget.max, math.max(_widget.min, value)));

  /// [value] as VoiceOver reads it: the leading pane's share of the total.
  String share(ZsLocalizations strings, double value) =>
      strings.splitShare(_widget.total > 0 ? (value / _widget.total).clamp(0, 1) : 0);

  /// Moves the divider by [delta] and ends the change there.
  void by(double delta) => _settle(value + delta);

  // A reset to where it already is reports nothing, so the host writes nothing.
  void reset() => _settle(_widget.defaultValue);

  void start(DragStartDetails details) {
    _dragStart = details.globalPosition;
    _dragValue = value;
    _moved = false;
    if (Overlay.maybeOf(_state.context) != null) {
      portal.show();
    }
    dragging = true;
    notifyListeners();
  }

  void update(DragUpdateDetails details) {
    if (!dragging) {
      return;
    }
    // Both points through the current transform, so the divider's own movement cancels out.
    final box = _state.context.findRenderObject()! as RenderBox;
    final Offset travel = box.globalToLocal(details.globalPosition) - box.globalToLocal(_dragStart);
    final double next = clamp((_dragValue + (sideBySide ? travel.dx : travel.dy)).roundToDouble());
    _moved = _moved || next != value;
    _report(next);
  }

  void end([Object? _]) {
    if (!dragging) {
      return;
    }
    if (portal.isShowing) {
      portal.hide();
    }
    dragging = false;
    notifyListeners();
    if (_moved) {
      _widget.onChangeEnd?.call(value);
    }
  }

  void _report(double value) {
    if (value != this.value) {
      _reported = value;
      _widget.onChanged(value);
    }
  }

  void _settle(double value) {
    final double next = clamp(value);
    if (next == this.value) {
      return;
    }
    _report(next);
    _widget.onChangeEnd?.call(next);
  }
}

/// The band as [drag] shows it.
class _SplitBand extends StatelessWidget {
  const _SplitBand({required this.divider, required this.drag});

  final ZsSplitDivider divider;
  final _SplitDrag drag;

  @override
  Widget build(BuildContext context) {
    final ZsLocalizations strings = zsStrings(context);
    final double value = drag.value;
    final bool sideBySide = drag.sideBySide;
    final LogicalKeyboardKey less = sideBySide ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowUp;
    final LogicalKeyboardKey more = sideBySide ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowDown;
    final shortcuts = <ShortcutActivator, Intent>{
      SingleActivator(less): VoidCallbackIntent(() => drag.by(-ZsSplitDivider._step)),
      SingleActivator(more): VoidCallbackIntent(() => drag.by(ZsSplitDivider._step)),
      SingleActivator(less, shift: true): VoidCallbackIntent(() => drag.by(-ZsSplitDivider._bigStep)),
      SingleActivator(more, shift: true): VoidCallbackIntent(() => drag.by(ZsSplitDivider._bigStep)),
      const SingleActivator(LogicalKeyboardKey.enter): VoidCallbackIntent(drag.reset),
      const SingleActivator(LogicalKeyboardKey.numpadEnter): VoidCallbackIntent(drag.reset),
    };
    final MouseCursor cursor = sideBySide ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow;
    Widget band = ZsControlCore(
      identifier: divider.identifier,
      statesController: divider.statesController,
      activateOnKeys: false,
      activateOnTap: false,
      shortcuts: shortcuts,
      actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
      cursor: cursor,
      ring: ZsRingPlacement.inside,
      ringRadius: 4,
      semantics: SemanticsProperties(
        slider: true,
        label: divider.label,
        value: drag.share(strings, value),
        increasedValue: drag.share(strings, drag.clamp(value + ZsSplitDivider._step)),
        decreasedValue: drag.share(strings, drag.clamp(value - ZsSplitDivider._step)),
        onIncrease: () => drag.by(ZsSplitDivider._step),
        onDecrease: () => drag.by(-ZsSplitDivider._step),
      ),
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        final bool active = drag.dragging || status.hovered || status.pressed;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: sideBySide ? drag.start : null,
          onHorizontalDragUpdate: sideBySide ? drag.update : null,
          onHorizontalDragEnd: sideBySide ? drag.end : null,
          onHorizontalDragCancel: sideBySide ? drag.end : null,
          onVerticalDragStart: sideBySide ? null : drag.start,
          onVerticalDragUpdate: sideBySide ? null : drag.update,
          onVerticalDragEnd: sideBySide ? null : drag.end,
          onVerticalDragCancel: sideBySide ? null : drag.end,
          onDoubleTap: drag.reset,
          child: CustomPaint(
            size: sideBySide ? const Size.fromWidth(ZsSplitDivider.band) : const Size.fromHeight(ZsSplitDivider.band),
            painter: _DividerPainter(
              sideBySide: sideBySide,
              active: active,
              grip: colors.flBorder,
              line: colors.accent,
            ),
          ),
        );
      },
    );
    final String? tooltip = divider.tooltip;
    if (tooltip != null) {
      band = ZsTooltip(message: tooltip, child: band);
    }
    if (Overlay.maybeOf(context) != null) {
      band = OverlayPortal(
        controller: drag.portal,
        overlayChildBuilder: (context) => Positioned.fill(child: MouseRegion(cursor: cursor)),
        child: band,
      );
    }
    return SizedBox(
      width: sideBySide ? ZsSplitDivider.band : null,
      height: sideBySide ? null : ZsSplitDivider.band,
      child: band,
    );
  }
}

/// The grip (4 px, 10 % of the length, `--fl-border`) or, while active, the full-length 2 px accent line (design
/// inspector-study.css:80-85).
class _DividerPainter extends CustomPainter {
  const _DividerPainter({required this.sideBySide, required this.active, required this.grip, required this.line});

  final bool sideBySide;
  final bool active;
  final Color grip;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final double length = sideBySide ? size.height : size.width;
    final double across = sideBySide ? size.width : size.height;
    final double thick = active ? 2 : 4;
    final double long = active ? length : length * .1;
    final double start = (length - long) / 2;
    final double inset = (across - thick) / 2;
    final rect = sideBySide ? Rect.fromLTWH(inset, start, thick, long) : Rect.fromLTWH(start, inset, long, thick);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(thick / 2)),
      Paint()..color = active ? line : grip,
    );
  }

  @override
  bool shouldRepaint(_DividerPainter oldDelegate) =>
      oldDelegate.sideBySide != sideBySide ||
      oldDelegate.active != active ||
      oldDelegate.grip != grip ||
      oldDelegate.line != line;
}
