// SPDX-License-Identifier: MIT

import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_control_text.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';

/// A segmented control for 2–4 exclusive options (DS components/forms/Segmented.{d.ts,jsx,prompt.md};
/// forms.css:5-22).
///
/// | variant | outer | track padding | segment | padding | radius (track · segment) | type |
/// |---|---|---|---|---|---|---|
/// | standard | 26 | 2 | 22 | 0 9 | `--radius-md` · `--radius-sm` | `--fs-md` |
/// | tabs | 36 | 3 | 30 | 0 14 | `--radius-card` · `--radius-chip` | `--fs-control` |
/// | inset | 30 | 2 | 26 | 0 10 | `--radius-md` · `--radius-sm` | `--fs-md` |
/// | sm | 22 | 2 | 18 | 0 7 | `--radius-md` · `--radius-sm` | `--fs-xs` |
///
/// The track is `--fl-hover` (inset: `--seg-inset-bg`); a `--fl-on` thumb lies under the chosen segment and slides
/// there — X and width — on `--dur-toggle` / `--ease-glide` (simply there under reduce motion, and on the first
/// layout). Hover brightens only the label (`--text-muted` → `--text`); a pressed segment that is not chosen shows
/// `--fl-hover` under it. Under increased contrast the track and the thumb add a 1 px `--border-strong` edge (DS
/// tokens/contrast.css:23, :25). The focus ring sits inside the segment (a flush segment).
///
/// One Tab stop, the chosen segment — the first enabled one when the chosen one is disabled (r4out a11y KVS-11); ←/→
/// (and ↑/↓) choose, skipping disabled segments, and wrap. VoiceOver: a radio group named [label] of radios (tabs: a
/// tab bar named [label] of tabs with their selected state).
// WHY: Flutter needs a State as the vsync of the thumb's AnimationController and for the segments' FocusNodes.
// ignore: extra_lints/avoid_stateful_widget
class ZsSegmented<T> extends StatefulWidget implements ZsControl {
  /// A segmented control over [segments] showing [value].
  const ZsSegmented({
    required this.segments,
    required this.value,
    required this.onChanged,
    this.label,
    this.variant = ZsSegmentedVariant.standard,
    this.size = ZsSegmentedSize.md,
    this.statesControllers,
    this.identifier,
    super.key,
  });

  /// The segments, in order.
  final List<ZsSegment<T>> segments;

  /// The chosen value.
  final T value;

  /// Called with the chosen value; null disables the control.
  final ValueChanged<T>? onChanged;

  /// The group's accessible name.
  final String? label;

  /// The variant.
  final ZsSegmentedVariant variant;

  /// md or sm.
  final ZsSegmentedSize size;

  /// One states controller per segment, in order; the catalogue forces states through them.
  final List<WidgetStatesController>? statesControllers;

  @override
  final String? identifier;

  @override
  State<ZsSegmented<T>> createState() => _ZsSegmentedState<T>();
}

/// One segment of a [ZsSegmented].
@immutable
class ZsSegment<T> {
  /// A segment for [value].
  const ZsSegment({required this.value, this.label, this.icon, this.leading, this.tooltip, this.disabledReason})
    : assert(label != null || icon != null || leading != null, 'A segment shows a label, an icon or a leading widget.');

  /// The value it chooses.
  final T value;

  /// The text; an icon-only segment takes [tooltip] as its name.
  final String? label;

  /// A `ZI` glyph before the label.
  final String? icon;

  /// A widget before the label in place of [icon] (e.g. a brand mark); it keeps its own colours.
  final Widget? leading;

  /// The name of an icon-only segment.
  final String? tooltip;

  /// Why it cannot be chosen; it stays visible at .4, keeps its hover for the reason and is skipped by the arrows.
  final String? disabledReason;
}

/// A segmented control's variant (DS components/forms/Segmented.d.ts; forms.css:16-22).
enum ZsSegmentedVariant {
  /// 26 (View options).
  standard,

  /// 36: the Settings window's scope tabs; VoiceOver reads tabs.
  tabs,

  /// 30: inside a settings row, on the darker `--seg-inset-bg` track.
  inset,
}

/// A segmented control's size (DS components/forms/Segmented.d.ts).
enum ZsSegmentedSize {
  /// The variant's own height.
  md,

  /// 22: icon toggles in a diff toolbar.
  sm,
}

class _ZsSegmentedState<T> extends State<ZsSegmented<T>> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(vsync: this, value: 1);
  late final _glide = CurvedAnimation(parent: _slide, curve: ZsMotion.full.easeGlide);
  final _segments = _SegmentedController();

  @override
  void initState() {
    super.initState();
    _segments.syncNodes(widget.segments.length);
  }

  @override
  void didUpdateWidget(ZsSegmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _segments.syncNodes(widget.segments.length);
    if (oldWidget.value != widget.value) {
      _slide
        ..duration = ZsMotion.of(context).durToggle
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    _slide.dispose();
    _segments.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ZsColors colors = ZsColors.of(context);
    final tabs = widget.variant == ZsSegmentedVariant.tabs;
    // The track's padding `2px` (tabs `3px`) and the segment heights `calc(--control-* − 4px)` (tabs `− 6px`) (DS
    // components/forms/forms.css:7, :9, :17, :19, :21-22).
    final double pad = tabs ? 3 : 2;
    final double height = _segmentHeight(metrics, widget.variant, small: widget.size == ZsSegmentedSize.sm);
    final double trackRadius = tabs ? metrics.radiusCard : metrics.radiusMd;
    final double segmentRadius = tabs ? metrics.radiusChip : metrics.radiusSm;
    final ZsSegmented<T> control = widget;
    final int selected = _selectedOf(control);
    final bool contrast = ZsAppearance.of(context).increasedContrast;
    return Semantics(
      container: true,
      identifier: widget.identifier,
      label: widget.label,
      role: tabs ? SemanticsRole.tabBar : null,
      explicitChildNodes: true,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: (node, event) => _segments.handleKey(event, control),
        child: _SegmentTrack(
          padding: pad,
          gap: 2,
          selected: selected,
          slide: _glide,
          trackColor: widget.variant == ZsSegmentedVariant.inset ? colors.segInsetBg : colors.flHover,
          thumbColor: colors.flOn,
          edgeColor: contrast ? colors.borderStrong : null,
          trackRadius: trackRadius,
          thumbRadius: segmentRadius,
          children: <Widget>[
            for (var i = 0; i < widget.segments.length; i++)
              ExcludeFocus(
                excluding: _segments.excludes(i, control),
                child: _Segment<T>(
                  control: control,
                  focusNode: _segments.node(i),
                  index: i,
                  height: height,
                  radius: segmentRadius,
                  selected: i == selected,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the segmented control keeps beside its widget: one focus node per segment, and the arrow keys' focus move.
class _SegmentedController {
  final _nodes = <FocusNode>[];

  // An arrow key's focus move runs after the frame.
  var _disposed = false;

  /// Segment [index]'s focus node.
  FocusNode node(int index) => _nodes[index];

  /// Whether segment [index] of [control] takes no focus: every enabled one but the Tab stop. A disabled one is left
  /// to its core, which keeps a focus it has (also while the app is inactive) and is otherwise no Tab stop.
  bool excludes<T>(int index, ZsSegmented<T> control) =>
      index != _tabStopOf(control) && _segmentEnabled(control, index);

  /// Keeps one focus node per segment of [count].
  void syncNodes(int count) {
    while (_nodes.length < count) {
      _nodes.add(FocusNode(debugLabel: 'ZsSegment ${_nodes.length}'));
    }
    while (_nodes.length > count) {
      _nodes.removeLast().dispose();
    }
  }

  void dispose() {
    _disposed = true;
    for (final FocusNode node in _nodes) {
      node.dispose();
    }
  }

  /// ←/→ (and ↑/↓) choose the next enabled segment of [control], wrapping, and move focus to it after the frame.
  KeyEventResult handleKey<T>(KeyEvent event, ZsSegmented<T> control) {
    if (event is KeyUpEvent || !_nodes.any((node) => node.hasPrimaryFocus)) {
      return KeyEventResult.ignored;
    }
    final int step = _arrowStep(event.logicalKey);
    if (step == 0) {
      return KeyEventResult.ignored;
    }
    final int count = control.segments.length;
    final int from = _nodes.indexWhere((node) => node.hasPrimaryFocus);
    for (var k = 1; k <= count; k++) {
      final int j = (from + step * k + count * 2) % count;
      if (_segmentEnabled(control, j)) {
        _choose(control, j);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_disposed && j < _nodes.length) {
            _nodes[j].requestFocus();
          }
        });
        break;
      }
    }
    return KeyEventResult.handled;
  }
}

/// A segment's height for [variant]: `calc(--control-* − 4px)`, tabs `− 6px` (DS components/forms/forms.css:9, :17,
/// :19, :21-22).
double _segmentHeight(ZsMetrics metrics, ZsSegmentedVariant variant, {required bool small}) {
  final look = (variant, small);
  return switch (look) {
    (_, true) => metrics.controlXs - 4,
    (ZsSegmentedVariant.tabs, false) => metrics.controlLg - 6,
    (ZsSegmentedVariant.inset, false) => metrics.controlMd - 4,
    (ZsSegmentedVariant.standard, false) => metrics.controlSm - 4,
  };
}

/// The focus step of an arrow [key]: 1 for → and ↓, −1 for ← and ↑, 0 for another key.
int _arrowStep(LogicalKeyboardKey key) => key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.arrowDown
    ? 1
    : (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowUp ? -1 : 0);

int _selectedOf<T>(ZsSegmented<T> control) => control.segments.indexWhere((segment) => segment.value == control.value);

/// The one Tab stop: the chosen segment, else the first enabled one.
int _tabStopOf<T>(ZsSegmented<T> control) {
  final int selected = _selectedOf(control);
  if (selected >= 0 && _segmentEnabled(control, selected)) {
    return selected;
  }
  return List<int>.generate(
    control.segments.length,
    (i) => i,
  ).firstWhere((i) => _segmentEnabled(control, i), orElse: () => -1);
}

bool _segmentEnabled<T>(ZsSegmented<T> control, int index) =>
    control.onChanged != null && control.segments[index].disabledReason == null;

void _choose<T>(ZsSegmented<T> control, int index) {
  if (_segmentEnabled(control, index) && control.segments[index].value != control.value) {
    control.onChanged?.call(control.segments[index].value);
  }
}

/// Segment [index] of [control].
class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.control,
    required this.focusNode,
    required this.index,
    required this.height,
    required this.radius,
    required this.selected,
  });

  final ZsSegmented<T> control;
  final FocusNode focusNode;
  final int index;
  final double height;
  final double radius;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ZsSegmented<T> widget = control;
    final ZsSegment<T> segment = widget.segments[index];
    final tabs = widget.variant == ZsSegmentedVariant.tabs;
    final List<WidgetStatesController>? controllers = widget.statesControllers;
    return ZsControlCore(
      focusNode: focusNode,
      statesController: controllers != null && index < controllers.length ? controllers[index] : null,
      onActivate: () => _choose(control, index),
      enabled: widget.onChanged != null,
      disabledReason: segment.disabledReason,
      selected: selected,
      semantics: SemanticsProperties(
        label: segment.label ?? segment.tooltip,
        inMutuallyExclusiveGroup: tabs ? null : true,
        checked: tabs ? null : selected,
        selected: tabs ? selected : null,
        role: tabs ? SemanticsRole.tab : null,
      ),
      ring: ZsRingPlacement.inside,
      ringRadius: radius,
      builder: (context, status) =>
          _SegmentFace(segment: segment, control: control, status: status, height: height, radius: radius),
    );
  }
}

/// A segment's fill and content as [status] shows them.
class _SegmentFace<T> extends StatelessWidget {
  const _SegmentFace({
    required this.segment,
    required this.control,
    required this.status,
    required this.height,
    required this.radius,
  });

  final ZsSegment<T> segment;
  final ZsSegmented<T> control;
  final ZsControlStatus status;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool lit = status.selected || status.hovered || status.pressed;
    final Color fill = status.pressed && !status.selected ? colors.flHover : const Color(0x00000000);
    return ZsLerpBuilder<(Color, Color)>(
      value: (fill, lit ? colors.text : colors.textMuted),
      lerp: (a, b, t) => (Color.lerp(a.$1, b.$1, t)!, Color.lerp(a.$2, b.$2, t)!),
      duration: status.pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, look, _) => DecoratedBox(
        decoration: BoxDecoration(color: look.$1, borderRadius: BorderRadius.circular(radius)),
        child: SizedBox(
          height: height,
          child: _SegmentContent(
            variant: control.variant,
            small: control.size == ZsSegmentedSize.sm,
            icon: segment.icon,
            leading: segment.leading,
            label: segment.label,
            ink: look.$2,
          ),
        ),
      ),
    );
  }
}

/// A segment's leading widget or icon and its label in [ink], padded for [variant].
class _SegmentContent extends StatelessWidget {
  const _SegmentContent({
    required this.variant,
    required this.small,
    required this.icon,
    required this.leading,
    required this.label,
    required this.ink,
  });

  final ZsSegmentedVariant variant;
  final bool small;
  final String? icon;
  final Widget? leading;
  final String? label;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final tabs = variant == ZsSegmentedVariant.tabs;
    final double fontSize = small ? ZsType.fsXs : (tabs ? ZsType.fsControl : ZsType.fsMd);
    // `padding:0 9px` · tabs `0 14px` · inset `0 10px` · sm `0 7px` (DS components/forms/forms.css:9, :19, :21-22).
    final double padX = small ? 7 : (tabs ? 14 : (variant == ZsSegmentedVariant.inset ? 10 : 9));
    final String? glyph = icon;
    final Widget? lead = leading;
    final String? text = label;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: padX),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: tabs ? 7 : 5,
        children: <Widget>[
          if (lead != null)
            lead
          else if (glyph != null)
            ZanshinIcon(glyph, size: tabs ? ZsIconSize.md : ZsIconSize.sm, color: ink),
          if (text != null) Text(text, style: zsSans(fontSize).copyWith(color: ink), softWrap: false),
        ],
      ),
    );
  }
}

/// Lays the segments out in a row and paints the track and the sliding thumb under them.
class _SegmentTrack extends MultiChildRenderObjectWidget {
  const _SegmentTrack({
    required this.padding,
    required this.gap,
    required this.selected,
    required this.slide,
    required this.trackColor,
    required this.thumbColor,
    required this.edgeColor,
    required this.trackRadius,
    required this.thumbRadius,
    required super.children,
  });

  final double padding;
  final double gap;
  final int selected;
  final Animation<double> slide;
  final Color trackColor;
  final Color thumbColor;
  final Color? edgeColor;
  final double trackRadius;
  final double thumbRadius;

  @override
  _RenderSegmentTrack createRenderObject(BuildContext context) => _RenderSegmentTrack(
    padding: padding,
    gap: gap,
    selected: selected,
    slide: slide,
    trackColor: trackColor,
    thumbColor: thumbColor,
    edgeColor: edgeColor,
    trackRadius: trackRadius,
    thumbRadius: thumbRadius,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderSegmentTrack renderObject) {
    renderObject
      ..padding = padding
      ..gap = gap
      ..selected = selected
      ..slide = slide
      ..trackColor = trackColor
      ..thumbColor = thumbColor
      ..edgeColor = edgeColor
      ..trackRadius = trackRadius
      ..thumbRadius = thumbRadius;
  }
}

class _SegmentParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSegmentTrack extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SegmentParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SegmentParentData> {
  _RenderSegmentTrack({
    required this._padding,
    required this._gap,
    required this._selected,
    required this._slide,
    required this._trackColor,
    required this._thumbColor,
    required this._edgeColor,
    required this._trackRadius,
    required this._thumbRadius,
  });

  double _padding;

  double _gap;

  int _selected;

  Animation<double> _slide;

  Color _trackColor;

  Color _thumbColor;

  Color? _edgeColor;

  double _trackRadius;

  double _thumbRadius;

  /// Where the thumb was when the choice changed; null on the first layout.
  Rect? _from;

  /// Where the thumb was last painted.
  Rect? _painted;
  double get padding => _padding;
  set padding(double value) {
    if (value != _padding) {
      _padding = value;
      markNeedsLayout();
    }
  }

  double get gap => _gap;
  set gap(double value) {
    if (value != _gap) {
      _gap = value;
      markNeedsLayout();
    }
  }

  int get selected => _selected;
  set selected(int value) {
    if (value != _selected) {
      // The thumb slides from where it is painted now, even mid-slide.
      _from = _painted;
      _selected = value;
      markNeedsPaint();
    }
  }

  Animation<double> get slide => _slide;
  set slide(Animation<double> value) {
    if (value != _slide) {
      if (attached) {
        _slide.removeListener(markNeedsPaint);
        value.addListener(markNeedsPaint);
      }
      _slide = value;
      markNeedsPaint();
    }
  }

  Color get trackColor => _trackColor;
  set trackColor(Color value) {
    if (value != _trackColor) {
      _trackColor = value;
      markNeedsPaint();
    }
  }

  Color get thumbColor => _thumbColor;
  set thumbColor(Color value) {
    if (value != _thumbColor) {
      _thumbColor = value;
      markNeedsPaint();
    }
  }

  Color? get edgeColor => _edgeColor;
  set edgeColor(Color? value) {
    if (value != _edgeColor) {
      _edgeColor = value;
      markNeedsPaint();
    }
  }

  double get trackRadius => _trackRadius;
  set trackRadius(double value) {
    if (value != _trackRadius) {
      _trackRadius = value;
      markNeedsPaint();
    }
  }

  double get thumbRadius => _thumbRadius;
  set thumbRadius(double value) {
    if (value != _thumbRadius) {
      _thumbRadius = value;
      markNeedsPaint();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _slide.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _slide.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SegmentParentData) {
      child.parentData = _SegmentParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    double width = _padding * 2;
    var height = 0.0;
    var count = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      final Size size = child.getDryLayout(const BoxConstraints());
      width += size.width;
      height = height < size.height ? size.height : height;
      count++;
    }
    width += _gap * (count > 0 ? count - 1 : 0);
    return constraints.constrain(Size(width, height + _padding * 2));
  }

  @override
  void performLayout() {
    double x = _padding;
    var height = 0.0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      child.layout(const BoxConstraints(), parentUsesSize: true);
      (child.parentData! as _SegmentParentData).offset = Offset(x, _padding);
      final Size childSize = child.size;
      x += childSize.width + _gap;
      height = height < childSize.height ? childSize.height : height;
    }
    final double width = childCount > 0 ? x - _gap + _padding : _padding * 2;
    size = constraints.constrain(Size(width, height + _padding * 2));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final Canvas canvas = context.canvas;
    final track = RRect.fromRectAndRadius(offset & size, Radius.circular(_trackRadius));
    canvas.drawRRect(track, Paint()..color = _trackColor);
    final Color? edge = _edgeColor;
    if (edge != null) {
      canvas.drawDRRect(track, track.deflate(1), Paint()..color = edge);
    }
    final Rect? target = _segmentRect(_selected);
    if (target != null) {
      final Rect? from = _from;
      final double t = _slide.value;
      final Rect rect = from == null || t >= 1
          ? target
          : Rect.fromLTWH(
              lerpDouble(from.left, target.left, t)!,
              target.top,
              lerpDouble(from.width, target.width, t)!,
              target.height,
            );
      _painted = rect;
      final thumb = RRect.fromRectAndRadius(rect.shift(offset), Radius.circular(_thumbRadius));
      canvas.drawRRect(thumb, Paint()..color = _thumbColor);
      if (edge != null) {
        canvas.drawDRRect(thumb, thumb.deflate(1), Paint()..color = edge);
      }
    } else {
      _painted = null;
    }
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  Rect? _segmentRect(int index) {
    var i = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      if (i == index) {
        return (child.parentData! as _SegmentParentData).offset & child.size;
      }
      i++;
    }
    return null;
  }
}
