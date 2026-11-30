// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_elevation.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_shadow.dart';
import '../design/zs_type.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_control_text.dart';
import 'zs_lerp_builder.dart';

typedef _SliderLook = ({Color groove, Color edge, Color readout, ZsShadowStack shadow});

_SliderLook _lerpSlider(_SliderLook a, _SliderLook b, double t) => (
  groove: Color.lerp(a.groove, b.groove, t)!,
  edge: Color.lerp(a.edge, b.edge, t)!,
  readout: Color.lerp(a.readout, b.readout, t)!,
  shadow: ZsShadowStack.lerp(a.shadow, b.shadow, t),
);

/// A slider for continuous view settings (DS components/forms/Slider.{d.ts,jsx,prompt.md}; forms.css:37-56), its
/// track a render box: a 4 px groove in an 18 px track, filled in `--accent-line` up to the value and `--track` after
/// it (hover `--track-hover`), with a 1 px `--track-edge` around it (hover `--track-edge-hover`); a 14 px `--thumb`
/// knob with a 1 px `--thumb-edge` and `--thumb-shadow` (hover `--thumb-shadow-hover`); while dragged a 5 px
/// `--accent-ring` halo appears at once. Ticks (1 × 3 `--tick`) mark every step when there are at most 21, or the
/// given values. The readout is `--fs-sm` mono, tabular, `--text-dim`, at least 38 wide, turning `--text` while
/// dragging.
///
/// Focus is the one rule drawn around the thumb: a `--focus-offset` gap, then a `--focus-w` ring in `--focus-ring`.
/// The gap stays transparent rather than `--card-solid` (DS components/forms/forms.css:49-50), because the slider
/// also sits on glass and in the Settings window (r4out a11y KVS-13; Claude's proposal, Story 11.11).
///
/// The value never tweens: a drag follows the pointer, a press on the track jumps there and continues as a drag, and
/// keys land at once — ← ↓ one step down, → ↑ one up, Page Down / Page Up ten steps (at most to the ends), Home / End
/// the ends (DS readme.md:282). VoiceOver: a slider named [label] whose value reads with [unit] ("240 px").
class ZsSlider extends StatelessWidget implements ZsControl {
  /// A slider showing [value].
  const ZsSlider({
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.step = 1,
    this.width = 120,
    this.unit = '',
    this.label,
    this.showValue = true,
    this.ticks = false,
    this.tickValues,
    this.disabledReason,
    this.focusNode,
    this.statesController,
    this.identifier,
    super.key,
  }) : assert(max > min, 'The range must not be empty.'),
       assert(step > 0, 'The step must be positive.');

  /// The track box's height and the knob (DS components/forms/forms.css:40, :43).
  static const double _trackHeight = 18;
  static const double _thumb = 14;

  /// The gap between the track and the readout, and the readout's smallest width (DS components/forms/forms.css:39,
  /// :53).
  static const double _readoutGap = 10;
  static const double _readoutWidth = 38;

  /// Page Up / Page Down move ten steps (DS components/forms/Slider.jsx:24).
  static const _page = 10;

  /// Ticks show for at most this many intervals (21 values; DS components/forms/Slider.jsx:17).
  static const _maxTickIntervals = 20;

  /// The value, between [min] and [max].
  final double value;

  /// Called with each new value; null disables the slider.
  final ValueChanged<double>? onChanged;

  /// The smallest value.
  final double min;

  /// The largest value.
  final double max;

  /// The step the value snaps to.
  final double step;

  /// The track's width.
  final double width;

  /// Appended to the readout and the value VoiceOver reads ("px").
  final String unit;

  /// The accessible name.
  final String? label;

  /// Whether the readout shows.
  final bool showValue;

  /// Whether every step carries a tick (only with at most 21 steps).
  final bool ticks;

  /// The values to mark, instead of every step.
  final List<double>? tickValues;

  /// Why the slider is disabled.
  final String? disabledReason;

  /// The slider's focus node.
  final FocusNode? focusNode;

  /// A states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  bool get _enabled => onChanged != null && disabledReason == null;

  List<double> get _marks {
    final List<double>? values = tickValues;
    if (values != null) {
      return values;
    }
    if (!ticks) {
      return const <double>[];
    }
    final int n = ((max - min) / step).round();
    return n > ZsSlider._maxTickIntervals ? const <double>[] : <double>[for (var i = 0; i <= n; i++) min + i * step];
  }

  @override
  Widget build(BuildContext context) {
    void by(double delta) => _setValue(this, value + delta);
    final shortcuts = <ShortcutActivator, Intent>{
      const SingleActivator(LogicalKeyboardKey.arrowLeft): VoidCallbackIntent(() => by(-step)),
      const SingleActivator(LogicalKeyboardKey.arrowDown): VoidCallbackIntent(() => by(-step)),
      const SingleActivator(LogicalKeyboardKey.arrowRight): VoidCallbackIntent(() => by(step)),
      const SingleActivator(LogicalKeyboardKey.arrowUp): VoidCallbackIntent(() => by(step)),
      const SingleActivator(LogicalKeyboardKey.pageUp): VoidCallbackIntent(() => by(step * ZsSlider._page)),
      const SingleActivator(LogicalKeyboardKey.pageDown): VoidCallbackIntent(() => by(-step * ZsSlider._page)),
      const SingleActivator(LogicalKeyboardKey.home): VoidCallbackIntent(() => _setValue(this, min)),
      const SingleActivator(LogicalKeyboardKey.end): VoidCallbackIntent(() => _setValue(this, max)),
    };
    return ZsControlCore(
      identifier: identifier,
      focusNode: focusNode,
      statesController: statesController,
      enabled: onChanged != null,
      disabledReason: disabledReason,
      activateOnKeys: false,
      shortcuts: shortcuts,
      actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
      semantics: SemanticsProperties(
        slider: true,
        label: label,
        value: _format(this, value),
        increasedValue: _format(this, _snap(this, value + step)),
        decreasedValue: _format(this, _snap(this, value - step)),
        onIncrease: () => by(step),
        onDecrease: () => by(-step),
      ),
      builder: (context, status) => _SliderFace(slider: this, status: status),
    );
  }
}

/// The slider in [status]: its look eased between states.
class _SliderFace extends StatelessWidget {
  const _SliderFace({required this.slider, required this.status});

  final ZsSlider slider;
  final ZsControlStatus status;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsElevation elevation = ZsElevation.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final _SliderLook target = (
      groove: status.hovered ? colors.trackHover : colors.track,
      edge: status.hovered ? colors.trackEdgeHover : colors.trackEdge,
      readout: status.pressed ? colors.text : colors.textDim,
      shadow: status.hovered ? elevation.thumbShadowHover : elevation.thumbShadow,
    );
    return ZsLerpBuilder<_SliderLook>(
      value: target,
      lerp: _lerpSlider,
      duration: motion.durHover,
      curve: motion.easeState,
      builder: (context, look, _) => _SliderBody(slider: slider, status: status, look: look),
    );
  }
}

/// The track, and the readout beside it when the slider shows one, in [look].
class _SliderBody extends StatelessWidget {
  const _SliderBody({required this.slider, required this.status, required this.look});

  final ZsSlider slider;
  final ZsControlStatus status;
  final _SliderLook look;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsSlider s = slider;
    final Widget track = _TrackListener(
      slider: s,
      child: _SliderTrack(
        width: s.width,
        fraction: (s.value - s.min) / (s.max - s.min),
        marks: <double>[for (final double m in s._marks) (m - s.min) / (s.max - s.min)],
        fill: colors.accentLine,
        groove: look.groove,
        edge: look.edge,
        tick: colors.tick,
        thumb: colors.thumb,
        thumbEdge: colors.thumbEdge,
        shadow: look.shadow,
        halo: status.pressed ? colors.accentRing : null,
        ring: status.focusVisible ? colors.focusRing : null,
        ringGap: metrics.focusOffset,
        ringWidth: metrics.focusW,
      ),
    );
    if (!s.showValue) {
      return track;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: ZsSlider._readoutGap,
      children: <Widget>[
        track,
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: ZsSlider._readoutWidth),
          child: Text(
            _format(s, s.value),
            style: zsMono(ZsType.fsSm, height: 1.35).copyWith(color: look.readout),
          ),
        ),
      ],
    );
  }
}

/// [value] clamped to [slider]'s range and snapped to its steps.
double _snap(ZsSlider slider, double value) {
  final double clamped = value.clamp(slider.min, slider.max);
  final double snapped = slider.min + ((clamped - slider.min) / slider.step).roundToDouble() * slider.step;
  return snapped.clamp(slider.min, slider.max);
}

/// Reports [value], snapped, to [slider] when it differs from the one it shows.
void _setValue(ZsSlider slider, double value) {
  final double next = _snap(slider, value);
  if (next != slider.value) {
    slider.onChanged?.call(next);
  }
}

String _format(ZsSlider slider, double value) {
  final number = value == value.roundToDouble() ? value.toInt().toString() : value.toString();
  return '$number${slider.unit}';
}

/// A press or a drag at [event] sets [slider]'s value from the pointer's place on the [track] element's box.
void _drag(ZsSlider slider, PointerEvent event, BuildContext track) {
  if (!slider._enabled || event.buttons & kPrimaryButton == 0) {
    return;
  }
  // The pointer's hit path outlives a track removed mid-drag.
  final RenderBox? box = track.mounted ? track.findRenderObject() as RenderBox? : null;
  if (box == null) {
    return;
  }
  final double x = box.globalToLocal(event.position).dx;
  final double travel = box.size.width - ZsSlider._thumb;
  final double p = ((x - ZsSlider._thumb / 2) / travel).clamp(0, 1);
  _setValue(slider, slider.min + p * (slider.max - slider.min));
}

/// Sends presses and drags on [child], the track, to [slider]'s value. Its render object is the listener's box, which
/// has the track's size and origin because the listener sizes itself to its child.
class _TrackListener extends StatelessWidget {
  const _TrackListener({required this.slider, required this.child});

  final ZsSlider slider;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _drag(slider, event, context),
    onPointerMove: (event) => _drag(slider, event, context),
    child: child,
  );
}

class _SliderTrack extends LeafRenderObjectWidget {
  const _SliderTrack({
    required this.width,
    required this.fraction,
    required this.marks,
    required this.fill,
    required this.groove,
    required this.edge,
    required this.tick,
    required this.thumb,
    required this.thumbEdge,
    required this.shadow,
    required this.halo,
    required this.ring,
    required this.ringGap,
    required this.ringWidth,
  });

  final double width;
  final double fraction;
  final List<double> marks;
  final Color fill;
  final Color groove;
  final Color edge;
  final Color tick;
  final Color thumb;
  final Color thumbEdge;
  final ZsShadowStack shadow;
  final Color? halo;
  final Color? ring;
  final double ringGap;
  final double ringWidth;

  @override
  _RenderSliderTrack createRenderObject(BuildContext context) => _RenderSliderTrack(this);

  @override
  void updateRenderObject(BuildContext context, _RenderSliderTrack renderObject) => renderObject.config = this;
}

/// Paints the groove, the ticks and the knob, with its halo and focus ring, on a `width × 18` box.
class _RenderSliderTrack extends RenderBox {
  _RenderSliderTrack(this._config);

  /// The groove's height (DS components/forms/forms.css:41).
  static const double _groove = 4;

  /// The ticks: 1 × 3 at 13 px from the top of the track, inset 7 px at both ends (DS components/forms/forms.css:51-52).
  static const double _tickTop = 13;
  static const double _tickHeight = 3;

  /// The drag halo's spread (DS components/forms/forms.css:47).
  static const double _halo = 5;

  _SliderTrack _config;

  // WHY: the widget is the render object's configuration, read as data; the setter needs this getter.
  // ignore: extra_lints/avoid_returning_widgets
  _SliderTrack get config => _config;
  set config(_SliderTrack value) {
    if (value == _config) {
      return;
    }
    if (value.width != _config.width) {
      _config = value;
      markNeedsLayout();
      return;
    }
    _config = value;
    markNeedsPaint();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(_config.width, ZsSlider._trackHeight));

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final Canvas canvas = context.canvas;
    final _SliderTrack c = _config;
    final double midY = offset.dy + size.height / 2;
    final double fraction = c.fraction.clamp(0, 1);
    _paintGroove(canvas, offset, midY, fraction);
    final double travel = size.width - ZsSlider._thumb;
    for (final double mark in c.marks) {
      final double x = offset.dx + ZsSlider._thumb / 2 + travel * mark.clamp(0, 1);
      canvas.drawRect(Rect.fromLTWH(x, offset.dy + _tickTop, 1, _tickHeight), Paint()..color = c.tick);
    }
    _paintKnob(canvas, Offset(offset.dx + ZsSlider._thumb / 2 + travel * fraction, midY));
  }

  @override
  double computeMinIntrinsicWidth(double height) => _config.width;

  @override
  double computeMaxIntrinsicWidth(double height) => _config.width;

  @override
  double computeMinIntrinsicHeight(double width) => ZsSlider._trackHeight;

  @override
  double computeMaxIntrinsicHeight(double width) => ZsSlider._trackHeight;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DoubleProperty('fraction', _config.fraction));
  }

  /// The groove centred on [midY], its edge ring, and the accent fill up to [fraction].
  void _paintGroove(Canvas canvas, Offset offset, double midY, double fraction) {
    final _SliderTrack c = _config;
    final groove = RRect.fromRectAndRadius(
      Rect.fromLTWH(offset.dx, midY - _groove / 2, size.width, _groove),
      const Radius.circular(_groove / 2),
    );
    // `box-shadow:0 0 0 1px var(--track-edge)`: a ring just outside the groove.
    canvas
      ..drawDRRect(groove.inflate(1), groove, Paint()..color = c.edge)
      ..drawRRect(groove, Paint()..color = c.groove)
      ..save()
      ..clipRect(Rect.fromLTWH(offset.dx, groove.top, size.width * fraction, _groove))
      ..drawRRect(groove, Paint()..color = c.fill)
      ..restore();
  }

  /// The knob at [centre] with its focus ring, drag halo and shadow.
  void _paintKnob(Canvas canvas, Offset centre) {
    final _SliderTrack c = _config;
    const double r = ZsSlider._thumb / 2;
    final Color? ring = c.ring;
    if (ring != null && ring.a > 0) {
      // `0 0 0 1px edge, 0 0 0 (1 + offset) gap, 0 0 0 (1 + offset + w) ring`: the gap stays transparent.
      final double inner = r + 1 + c.ringGap;
      canvas.drawCircle(
        centre,
        inner + c.ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = c.ringWidth
          ..color = ring,
      );
    }
    final Color? halo = c.halo;
    if (halo != null) {
      canvas.drawCircle(centre, r + _halo, Paint()..color = halo);
    }
    final knob = Rect.fromCircle(center: centre, radius: r);
    for (final BoxShadow shadow in c.shadow.boxShadows.reversed) {
      canvas.drawCircle(
        centre + shadow.offset,
        r + shadow.spreadRadius,
        Paint()
          ..color = shadow.color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.blurSigma),
      );
    }
    canvas
      ..drawCircle(centre, r + 1, Paint()..color = c.thumbEdge)
      ..drawOval(knob, Paint()..color = c.thumb);
  }
}
