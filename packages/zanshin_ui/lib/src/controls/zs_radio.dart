// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_motion.dart';
import 'zs_control.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';

typedef _RadioLook = ({Color fill, Color edge, Color veil, Color dot});

_RadioLook _lerpRadio(_RadioLook a, _RadioLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  edge: Color.lerp(a.edge, b.edge, t)!,
  veil: Color.lerp(a.veil, b.veil, t)!,
  dot: Color.lerp(a.dot, b.dot, t)!,
);

/// The 15 px radio circle (DS components/controls/Radio.{d.ts,jsx,prompt.md}; controls.css:19-34), on `RawRadio`
/// inside the nearest [RadioGroup] of [T]: a 1.5 px `--text-faint` edge; hover `--text-muted`; pressed `--fl-on`;
/// on `--accent` with an `--accent-line` edge and a 6 px `--accent-ink` dot that grows 0 → 1 on `--dur-toggle` /
/// `--ease-glide` (simply there under reduce motion); on + hover and on + pressed veil the fill with
/// `--fill-on-hover` / `--fill-on-press`. The focus ring sits outside; colours fade on `--dur-hover`.
///
/// `RawRadio` gives the group's keys (arrows move, wrap and skip disabled options; Tab reaches the chosen one) and the
/// radio semantics (checked, in a mutually exclusive group); `ZsRadioGroup` puts the label beside it.
// WHY: Flutter needs a State for the radio's FocusNode.
// ignore: inject_lints/avoid_stateful_widget
class ZsRadio<T> extends StatefulWidget implements ZsControl {
  /// A radio for [value].
  const ZsRadio({
    required this.value,
    this.enabled = true,
    this.rowHovered = false,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// The circle's side, its edge and the dot (DS components/controls/controls.css:25, :31).
  static const double _side = 15;
  static const _edge = 1.5;
  static const double _dot = 6;

  /// The value this radio chooses.
  final T value;

  /// Whether it can be chosen.
  final bool enabled;

  /// Whether the pointer is over the radio's row, which hovers the radio too (DS
  /// components/controls/controls.css:26).
  final bool rowHovered;

  /// A states controller whose states are shown on top of the radio's own; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  State<ZsRadio<T>> createState() => _ZsRadioState<T>();
}

class _ZsRadioState<T> extends State<ZsRadio<T>> {
  final _radio = _RadioController();

  @override
  void initState() {
    super.initState();
    _radio.follow(widget.statesController);
  }

  @override
  void didUpdateWidget(ZsRadio<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _radio.follow(widget.statesController);
  }

  @override
  void dispose() {
    _radio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _radio,
    builder: (context, _) => _RadioBody<T>(radio: widget, focus: _radio.focus),
  );
}

/// What the radio keeps beside its widget: its focus node, and the forced states it follows. It notifies where the
/// radio used to rebuild.
class _RadioController extends ChangeNotifier {
  final focus = FocusNode(debugLabel: 'ZsRadio');
  WidgetStatesController? _states;

  /// Follows [states] when it is another one than the one it follows.
  void follow(WidgetStatesController? states) {
    if (states != _states) {
      _states?.removeListener(notifyListeners);
      _states = states;
      states?.addListener(notifyListeners);
    }
  }

  @override
  void dispose() {
    _states?.removeListener(notifyListeners);
    focus.dispose();
    super.dispose();
  }
}

/// The tree of [radio] for its current state.
class _RadioBody<T> extends StatelessWidget {
  const _RadioBody({required this.radio, required this.focus});

  final ZsRadio<T> radio;
  final FocusNode focus;

  @override
  Widget build(BuildContext context) {
    final ZsRadio<T> widget = radio;
    final Widget result = RawRadio<T>(
      value: widget.value,
      mouseCursor: const WidgetStatePropertyAll<MouseCursor>(SystemMouseCursors.basic),
      toggleable: false,
      focusNode: focus,
      autofocus: false,
      groupRegistry: RadioGroup.maybeOf<T>(context),
      enabled: widget.enabled,
      builder: (context, state) {
        final states = <WidgetState>{...state.states, ...?widget.statesController?.value};
        final bool inactive = ZsAppearance.of(context).inactive;
        final bool enabled = !states.contains(WidgetState.disabled);
        final bool on = state.value ?? false;
        final bool hover = enabled && !inactive && (states.contains(WidgetState.hovered) || widget.rowHovered);
        final bool press = enabled && (state.downPosition != null || states.contains(WidgetState.pressed));
        final ZsMotion motion = ZsMotion.of(context);
        return ZsFocusRing(
          visible: states.contains(WidgetState.focused),
          radius: ZsRadio._side / 2,
          child: ZsLerpBuilder<double>(
            value: on ? 1 : 0,
            lerp: (a, b, t) => a + (b - a) * t,
            duration: motion.durToggle,
            curve: motion.easeGlide,
            builder: (context, dot, _) => ZsLerpBuilder<_RadioLook>(
              value: _radioLook(ZsColors.of(context), on: on, hover: hover, press: press),
              lerp: _lerpRadio,
              duration: press ? motion.durInstant : motion.durHover,
              curve: motion.easeState,
              builder: (context, look, _) => CustomPaint(
                size: const Size.square(ZsRadio._side),
                painter: _RadioPainter(look: look, dot: dot),
              ),
            ),
          ),
        );
      },
    );
    return widget.identifier == null ? result : Semantics(identifier: widget.identifier, child: result);
  }
}

_RadioLook _radioLook(ZsColors c, {required bool on, required bool hover, required bool press}) {
  const clear = Color(0x00000000);
  if (on) {
    return (
      fill: c.accent,
      edge: c.accentLine,
      veil: press ? c.fillOnPress : (hover ? c.fillOnHover : clear),
      dot: c.accentInk,
    );
  }
  return (
    fill: press ? c.flOn : clear,
    edge: hover || press ? c.textMuted : c.textFaint,
    veil: clear,
    dot: c.accentInk,
  );
}

class _RadioPainter extends CustomPainter {
  _RadioPainter({required this.look, required this.dot});

  final _RadioLook look;
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset centre = size.center(Offset.zero);
    final double r = size.shortestSide / 2;
    canvas.drawCircle(centre, r, Paint()..color = look.fill);
    if (look.veil.a > 0) {
      canvas.drawCircle(centre, r - ZsRadio._edge, Paint()..color = look.veil);
    }
    canvas.drawCircle(
      centre,
      r - ZsRadio._edge / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ZsRadio._edge
        ..color = look.edge,
    );
    if (dot > 0) {
      canvas.drawCircle(centre, ZsRadio._dot / 2 * dot, Paint()..color = look.dot);
    }
  }

  @override
  bool shouldRepaint(_RadioPainter oldDelegate) => oldDelegate.look != look || oldDelegate.dot != dot;
}
