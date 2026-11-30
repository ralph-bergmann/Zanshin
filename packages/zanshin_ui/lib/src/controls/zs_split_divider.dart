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
// WHY: the divider forgets the value it last reported whenever the parent passes a new widget, which only
// didUpdateWidget sees (a controller the caller owned would keep a value the parent ignored), and a drag cut short by
// the divider's removal must hide the window-wide cursor portal together with the element.
// ignore: extra_lints/avoid_stateful_widget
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
  final _drag = _SplitDrag();

  @override
  void initState() {
    super.initState();
    _drag.attach(value: widget.value, min: widget.min, max: widget.max);
  }

  @override
  void didUpdateWidget(ZsSplitDivider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _drag.follow(value: widget.value, min: widget.min, max: widget.max);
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

/// [value] as VoiceOver reads it: the leading pane's share of [total].
String _share(ZsLocalizations strings, double value, double total) =>
    strings.splitShare(total > 0 ? (value / total).clamp(0, 1) : 0);

/// What the divider owns beside its widget: the window-wide cursor's portal, the drag and the value it last reported.
/// It keeps the value and limits it was last handed, takes the divider's callbacks with each call, and notifies where
/// the divider used to rebuild: when a drag starts and ends.
class _SplitDrag extends ChangeNotifier {
  /// Holds the cursor for the whole window while dragging.
  final portal = OverlayPortalController(debugLabel: 'ZsSplitDivider');

  /// Whether a drag runs.
  var dragging = false;

  Offset _dragStart = Offset.zero;
  var _dragValue = 0.0;

  /// Whether this drag reported a move; its end is then reported even back at the start, so the host's drag state
  /// ends with it.
  var _moved = false;

  /// The leading pane's length and its limits as last handed in.
  var _value = 0.0;
  var _min = 0.0;
  var _max = 0.0;

  /// The last value this divider reported, which the parent may not have passed back yet.
  double? _reported;

  /// The leading pane's length as last reported, else as the widget has it.
  double get value => _reported ?? _value;

  /// Takes the widget's first [value] and its limits.
  void attach({required double value, required double min, required double max}) {
    _value = value;
    _min = min;
    _max = max;
  }

  /// Takes the new widget's [value] and limits and forgets the reported value.
  void follow({required double value, required double min, required double max}) {
    attach(value: value, min: min, max: max);
    _reported = null;
  }

  @override
  void dispose() {
    if (portal.isShowing) {
      portal.hide();
    }
    super.dispose();
  }

  // The minimum loses when both cannot hold: the host passes the other pane's minimum through the maximum.
  double clamp(double value) => math.max(0, math.min(_max, math.max(_min, value)));

  /// Moves the divider by [delta] and ends the change there.
  void by(double delta, ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) =>
      _settle(value + delta, onChanged, onChangeEnd);

  // A reset to where it already is reports nothing, so the host writes nothing.
  void reset(double defaultValue, ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) =>
      _settle(defaultValue, onChanged, onChangeEnd);

  /// A drag starts; the cursor holds for the whole window when there is an overlay ([hasOverlay]).
  void start(DragStartDetails details, {required bool hasOverlay}) {
    _dragStart = details.globalPosition;
    _dragValue = value;
    _moved = false;
    if (hasOverlay) {
      portal.show();
    }
    dragging = true;
    notifyListeners();
  }

  /// The pointer moved over the divider's [box].
  void update(
    DragUpdateDetails details, {
    required RenderBox box,
    required bool sideBySide,
    required ValueChanged<double> onChanged,
  }) {
    if (!dragging) {
      return;
    }
    // Both points through the current transform, so the divider's own movement cancels out.
    final Offset travel = box.globalToLocal(details.globalPosition) - box.globalToLocal(_dragStart);
    final double next = clamp((_dragValue + (sideBySide ? travel.dx : travel.dy)).roundToDouble());
    _moved = _moved || next != value;
    _report(next, onChanged);
  }

  void end(ValueChanged<double>? onChangeEnd) {
    if (!dragging) {
      return;
    }
    if (portal.isShowing) {
      portal.hide();
    }
    dragging = false;
    notifyListeners();
    if (_moved) {
      onChangeEnd?.call(value);
    }
  }

  void _report(double value, ValueChanged<double> onChanged) {
    if (value != this.value) {
      _reported = value;
      onChanged(value);
    }
  }

  void _settle(double value, ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) {
    final double next = clamp(value);
    if (next == this.value) {
      return;
    }
    _report(next, onChanged);
    onChangeEnd?.call(next);
  }
}

/// The band as [drag] shows it.
class _SplitBand extends StatelessWidget {
  const _SplitBand({required this.divider, required this.drag});

  final ZsSplitDivider divider;
  final _SplitDrag drag;

  @override
  Widget build(BuildContext context) {
    final sideBySide = divider.axis == Axis.horizontal;
    final hasOverlay = Overlay.maybeOf(context) != null;
    // The box is this band's own, found from this context.
    void update(DragUpdateDetails details) => drag.update(
      details,
      box: context.findRenderObject()! as RenderBox,
      sideBySide: sideBySide,
      onChanged: divider.onChanged,
    );
    final MouseCursor cursor = sideBySide ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow;
    Widget band = _BandControl(
      divider: divider,
      drag: drag,
      sideBySide: sideBySide,
      hasOverlay: hasOverlay,
      cursor: cursor,
      onUpdate: update,
    );
    final String? tooltip = divider.tooltip;
    if (tooltip != null) {
      band = ZsTooltip(message: tooltip, child: band);
    }
    if (hasOverlay) {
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

/// The band as a control: its keys, focus ring and slider semantics.
class _BandControl extends StatelessWidget {
  const _BandControl({
    required this.divider,
    required this.drag,
    required this.sideBySide,
    required this.hasOverlay,
    required this.cursor,
    required this.onUpdate,
  });

  final ZsSplitDivider divider;
  final _SplitDrag drag;
  final bool sideBySide;
  final bool hasOverlay;
  final MouseCursor cursor;
  final GestureDragUpdateCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<double> onChanged = divider.onChanged;
    final ValueChanged<double>? onChangeEnd = divider.onChangeEnd;
    void reset() => drag.reset(divider.defaultValue, onChanged, onChangeEnd);
    final LogicalKeyboardKey less = sideBySide ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowUp;
    final LogicalKeyboardKey more = sideBySide ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowDown;
    final shortcuts = <ShortcutActivator, Intent>{
      SingleActivator(less): VoidCallbackIntent(() => drag.by(-ZsSplitDivider._step, onChanged, onChangeEnd)),
      SingleActivator(more): VoidCallbackIntent(() => drag.by(ZsSplitDivider._step, onChanged, onChangeEnd)),
      SingleActivator(less, shift: true): VoidCallbackIntent(
        () => drag.by(-ZsSplitDivider._bigStep, onChanged, onChangeEnd),
      ),
      SingleActivator(more, shift: true): VoidCallbackIntent(
        () => drag.by(ZsSplitDivider._bigStep, onChanged, onChangeEnd),
      ),
      const SingleActivator(LogicalKeyboardKey.enter): VoidCallbackIntent(reset),
      const SingleActivator(LogicalKeyboardKey.numpadEnter): VoidCallbackIntent(reset),
    };
    return ZsControlCore(
      identifier: divider.identifier,
      statesController: divider.statesController,
      activateOnKeys: false,
      activateOnTap: false,
      shortcuts: shortcuts,
      actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
      cursor: cursor,
      ring: ZsRingPlacement.inside,
      ringRadius: 4,
      semantics: _bandSemantics(zsStrings(context), divider, drag),
      builder: (inner, status) => _BandGrip(
        divider: divider,
        drag: drag,
        status: status,
        sideBySide: sideBySide,
        hasOverlay: hasOverlay,
        onUpdate: onUpdate,
        onReset: reset,
      ),
    );
  }
}

/// The band's slider semantics: its share of [divider]'s total, stepped by the arrow keys' step.
SemanticsProperties _bandSemantics(ZsLocalizations strings, ZsSplitDivider divider, _SplitDrag drag) {
  final double value = drag.value;
  final double total = divider.total;
  final ValueChanged<double> onChanged = divider.onChanged;
  final ValueChanged<double>? onChangeEnd = divider.onChangeEnd;
  return SemanticsProperties(
    slider: true,
    label: divider.label,
    value: _share(strings, value, total),
    increasedValue: _share(strings, drag.clamp(value + ZsSplitDivider._step), total),
    decreasedValue: _share(strings, drag.clamp(value - ZsSplitDivider._step), total),
    onIncrease: () => drag.by(ZsSplitDivider._step, onChanged, onChangeEnd),
    onDecrease: () => drag.by(-ZsSplitDivider._step, onChanged, onChangeEnd),
  );
}

/// The band's drag and double-click gestures over its grip in [status].
class _BandGrip extends StatelessWidget {
  const _BandGrip({
    required this.divider,
    required this.drag,
    required this.status,
    required this.sideBySide,
    required this.hasOverlay,
    required this.onUpdate,
    required this.onReset,
  });

  final ZsSplitDivider divider;
  final _SplitDrag drag;
  final ZsControlStatus status;
  final bool sideBySide;
  final bool hasOverlay;
  final GestureDragUpdateCallback onUpdate;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final bool active = drag.dragging || status.hovered || status.pressed;
    void start(DragStartDetails details) => drag.start(details, hasOverlay: hasOverlay);
    void end([Object? _]) => drag.end(divider.onChangeEnd);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: sideBySide ? start : null,
      onHorizontalDragUpdate: sideBySide ? onUpdate : null,
      onHorizontalDragEnd: sideBySide ? end : null,
      onHorizontalDragCancel: sideBySide ? end : null,
      onVerticalDragStart: sideBySide ? null : start,
      onVerticalDragUpdate: sideBySide ? null : onUpdate,
      onVerticalDragEnd: sideBySide ? null : end,
      onVerticalDragCancel: sideBySide ? null : end,
      onDoubleTap: onReset,
      child: CustomPaint(
        size: sideBySide ? const Size.fromWidth(ZsSplitDivider.band) : const Size.fromHeight(ZsSplitDivider.band),
        painter: _DividerPainter(sideBySide: sideBySide, active: active, grip: colors.flBorder, line: colors.accent),
      ),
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
