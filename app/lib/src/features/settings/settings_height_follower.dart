// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../window/app_windows.dart' show DialogMove, settingsWindowMinimum, settingsWindowSpec;

/// The Settings window's tallest content height while its height follows the tab (DS readme.md:189).
final double settingsWindowMaxHeight = settingsWindowSpec.constraints.maxHeight;

/// Keeps the Settings window's content height on the shown tab's until the user resizes it (Story 11.19).
///
/// The engine sizes a resizable content-sized window on its first frame only; afterwards the content reports its
/// natural height ([contentHeight], from [NaturalHeight]) and the follower asks for that content size, clamped to
/// [minimum] and [maxHeight]. The window reports every size it takes ([windowSized]): the first one is its first
/// frame — the follower then sets the [minimum] (a content-sized window takes none at creation) — and any later size
/// it did not ask for is the user's resize or zoom: it stops following for good and notifies, so the body fills the
/// window from then on.
///
/// A size the window takes while the follower's own call runs is its answer to that call, not the user's: the runner
/// limits the height on a display too low for it. The window is [limited] then, and the follower goes on following. The
/// same holds for a size it takes while the runner moves it to another display ([windowMove]).
///
/// Pure: [setSize] and [setConstraints] are the window controller's.
///
/// Zoom (Story 11.20): the window's content is drawn [zoom] times larger, so the minimum, the follow cap and the
/// content height are scaled by it, and while following the width too; the content reports its height in zoomed
/// units. A window that no longer follows keeps its frame on a zoom change and only grows to a larger minimum.
class SettingsHeightFollower extends ChangeNotifier {
  /// A follower driving a window through [setSize] and [setConstraints], called inside [run] when given, which may run
  /// them later.
  SettingsHeightFollower({
    required this.setSize,
    required this.setConstraints,
    this.run,
    this.minimum = settingsWindowMinimum,
    double? maxHeight,
    this._zoom = 1,
  }) : maxHeight = maxHeight ?? settingsWindowMaxHeight;

  /// A window size within a pixel of another is the same size (AppKit rounds to its backing pixels).
  static const double _tolerance = 1;

  static bool _near(Size a, Size b) =>
      (a.width - b.width).abs() < _tolerance && (a.height - b.height).abs() < _tolerance;

  /// Asks the window for a content size.
  final ValueChanged<Size> setSize;

  /// Sets the window's content constraints.
  final ValueChanged<BoxConstraints> setConstraints;

  /// Runs the window calls, now or later, in order; null: at once.
  final ValueSetter<VoidCallback>? run;

  /// The smallest content size at Actual Size.
  final Size minimum;

  /// The tallest content height while following, at Actual Size.
  final double maxHeight;

  Size? _asked;
  double? _content;
  var _following = true;

  /// The window's width at Actual Size while following, from its first frame.
  late double _width;

  /// The last size the window took.
  Size? _last;

  /// While the window calls run: the sizes they cause are the window's answer, not the user's.
  var _applying = false;

  /// While the runner moves the window to another display: the sizes it takes are the runner's answer, not the user's.
  var _moving = false;
  var _limited = false;
  double _zoom;

  /// Whether the window's first frame is up.
  bool get ready => _asked != null;

  /// Whether the window's height still follows the content (the user has not resized it).
  bool get following => _following;

  /// Whether the window is lower than asked, its display too low for the content, while following.
  bool get limited => _limited;

  /// The zoom factor the window's content is drawn at.
  double get zoom => _zoom;
  set zoom(double value) {
    if (value == _zoom) {
      return;
    }
    _zoom = value;
    final Size? last = _last;
    if (_asked == null || last == null) {
      return;
    }
    if (_following) {
      final double? content = _content;
      final Size target = _clamp(Size(_width * value, content == null ? last.height : content * value));
      _asked = target;
      _apply(() {
        setConstraints(_minimumConstraints);
        setSize(target);
      });
      return;
    }
    final grown = Size(
      last.width < minimum.width * value ? minimum.width * value : last.width,
      last.height < minimum.height * value ? minimum.height * value : last.height,
    );
    _apply(() {
      setConstraints(_minimumConstraints);
      if (!_near(grown, last)) {
        setSize(grown);
      }
    });
  }

  BoxConstraints get _minimumConstraints =>
      BoxConstraints(minWidth: minimum.width * _zoom, minHeight: minimum.height * _zoom);

  /// The window was called again and the runner moves it to the project window's display, step by step. Once it moved, a
  /// limited window asks for the height of its content again: only the follower knows it, and the new display may have
  /// room for it. One that stayed does not ask: the runner would pull a window the user dragged partly below the screen
  /// back up.
  void windowMove(DialogMove move) {
    _moving = move == DialogMove.started;
    if (_moving) {
      return;
    }
    _checkLimited();
    final Size? asked = _asked;
    if (move == DialogMove.moved && _limited && asked != null) {
      _apply(() => setSize(asked));
    }
  }

  /// The window took [size] (its content size): its first frame, or a resize.
  void windowSized(Size size) {
    final Size? last = _last;
    // Before the first frame was read a move changes nothing: the first size sets the minimum.
    if (_applying || (_moving && ready)) {
      _last = size;
      return;
    }
    if (last != null && _near(size, last)) {
      // No resize: the window notified for another reason (it became key), maybe before a call asked for has run. The
      // last size stays as it is, so a slow resize in steps below a pixel still adds up.
      return;
    }
    _last = size;
    final Size? asked = _asked;
    if (asked == null) {
      // Recorded before the calls: the engine reports the resize they cause synchronously.
      final Size clamped = _clamp(size);
      _asked = clamped;
      _width = clamped.width / _zoom;
      _apply(() {
        // Size before minimum: a minimum above the window's size resizes it through a path the engine can commit late,
        // after the follower's next size, shrinking the window back to the minimum.
        if (!_near(clamped, size)) {
          setSize(clamped);
        }
        setConstraints(_minimumConstraints);
      });
      _follow();
      return;
    }
    if (_following && !_near(size, asked)) {
      _following = false;
      _limited = false;
      notifyListeners();
      return;
    }
    _checkLimited();
  }

  /// The shown content's natural height, in the content's (zoomed) units.
  void contentHeight(double height) {
    _content = height;
    _follow();
  }

  /// Runs [calls] through [run] and then reads the size the window took.
  void _apply(VoidCallback calls) {
    void applied() {
      // A native resize runs frames inside the call, whose own calls may run inside this one.
      final bool inside = _applying;
      _applying = true;
      try {
        calls();
      } finally {
        _applying = inside;
      }
      if (!inside) {
        _checkLimited();
      }
    }

    final ValueSetter<VoidCallback>? run = this.run;
    run == null ? applied() : run(applied);
  }

  void _checkLimited() {
    final Size? asked = _asked;
    final Size? last = _last;
    final bool limited = _following && asked != null && last != null && asked.height - last.height >= _tolerance;
    if (limited != _limited) {
      _limited = limited;
      notifyListeners();
    }
  }

  void _follow() {
    final Size? asked = _asked;
    final double? content = _content;
    if (!_following || asked == null || content == null) {
      return;
    }
    final Size target = _clamp(Size(asked.width, content * _zoom));
    if (_near(target, asked)) {
      return;
    }
    _asked = target;
    _apply(() => setSize(target));
  }

  Size _clamp(Size size) {
    final double minWidth = minimum.width * _zoom;
    final double minHeight = minimum.height * _zoom;
    final double cap = maxHeight * _zoom;
    return Size(
      size.width < minWidth ? minWidth : size.width,
      size.height.clamp(minHeight, cap < minHeight ? minHeight : cap),
    );
  }
}

/// Measures its child's natural height — laid out under the incoming width and at most `maxHeight` high — and reports
/// it to [onHeight] after the frame whenever it changed (Story 11.19). While [measuring] the child keeps that layout
/// (the box itself takes the incoming size, cutting an overflow until the window caught up): laid out again to the
/// window's tight constraints it would become a relayout boundary, and its later changes of height would never
/// reach the measure. Without [measuring] it is a plain proxy.
///
/// While [limited] the window will not catch up: a child higher than it is then laid out a second time, within the
/// window's height, so its footer shows and its body scrolls. The scroll positions inside stay where they are.
class NaturalHeight extends SingleChildRenderObjectWidget {
  /// Reports [child]'s natural height to [onHeight].
  const NaturalHeight({
    required this.onHeight,
    this.measuring = true,
    this.limited = false,
    this._maxHeight,
    super.child,
    super.key,
  });

  /// Receives the natural height after the frame it changed in.
  final ValueChanged<double> onHeight;

  /// Whether the child is measured.
  final bool measuring;

  /// Whether the window stays lower than the child's natural height.
  final bool limited;

  final double? _maxHeight;

  /// The tallest natural height measured.
  double get _tallest => _maxHeight ?? settingsWindowMaxHeight;

  @override
  SingleChildRenderObjectElement createElement() => _NaturalHeightElement(this);

  @override
  RenderNaturalHeight createRenderObject(BuildContext context) =>
      RenderNaturalHeight(onHeight: onHeight, measuring: measuring, limited: limited, maxHeight: _tallest);

  @override
  void updateRenderObject(BuildContext context, RenderNaturalHeight renderObject) => renderObject
    ..onHeight = onHeight
    ..measuring = measuring
    ..limited = limited
    ..maxHeight = _tallest;
}

/// Tells the render box which scrollables are inside: each one reports its metrics after its first layout.
class _NaturalHeightElement extends SingleChildRenderObjectElement with NotifiableElementMixin {
  _NaturalHeightElement(NaturalHeight super.widget);

  @override
  bool onNotification(Notification notification) {
    if (notification is ScrollMetricsNotification) {
      final ScrollableState? scrollable = notification.context.findAncestorStateOfType<ScrollableState>();
      if (scrollable != null) {
        (renderObject as RenderNaturalHeight)._scrollables
          ..removeWhere((known) => !known.mounted)
          ..add(scrollable);
      }
    }
    return false;
  }
}

/// [NaturalHeight]'s render box.
class RenderNaturalHeight extends RenderProxyBox {
  /// A box reporting its child's natural height to [onHeight].
  RenderNaturalHeight({
    required this.onHeight,
    required this._measuring,
    required this._limited,
    required this._maxHeight,
  });

  final _clip = LayerHandle<ClipRectLayer>();

  /// The scrollables inside the child.
  final _scrollables = <ScrollableState>{};

  /// Receives the natural height.
  ValueChanged<double> onHeight;
  bool _measuring;
  bool _limited;
  double _maxHeight;

  double? _reported;

  /// Whether the child is measured.
  bool get measuring => _measuring;
  set measuring(bool value) {
    if (value != _measuring) {
      _measuring = value;
      _reported = null;
      markNeedsLayout();
    }
  }

  /// Whether the window stays lower than the child's natural height.
  bool get limited => _limited;
  set limited(bool value) {
    if (value != _limited) {
      _limited = value;
      markNeedsLayout();
    }
  }

  /// The tallest natural height measured.
  double get maxHeight => _maxHeight;
  set maxHeight(double value) {
    if (value != _maxHeight) {
      _maxHeight = value;
      markNeedsLayout();
    }
  }

  @override
  void performLayout() {
    final RenderBox? child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    if (!_measuring || !constraints.hasBoundedWidth) {
      child.layout(constraints, parentUsesSize: true);
      size = constraints.constrain(child.size);
      return;
    }
    final double height = _limited ? _layoutLimited(child) : _layoutUpTo(_maxHeight, child);
    size = constraints.constrain(child.size);
    if (height != _reported) {
      _reported = height;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (attached && _reported == height) {
          onHeight(height);
        }
      });
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final RenderBox? child = this.child;
    // Until the window has grown to the content, the content's overflow is cut at the window's edge.
    if (child != null && child.size.height > size.height) {
      _clip.layer = context.pushClipRect(
        needsCompositing,
        offset,
        Offset.zero & size,
        super.paint,
        oldLayer: _clip.layer,
      );
    } else {
      _clip.layer = null;
      super.paint(context, offset);
    }
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  /// Lays [child] out at most [maxHeight] high and returns its height. Loose: tight constraints would make the child a
  /// relayout boundary, and a tab's change of height would no longer reach this box.
  double _layoutUpTo(double maxHeight, RenderBox child) {
    final double width = constraints.maxWidth;
    child.layout(BoxConstraints(minWidth: width, maxWidth: width, maxHeight: maxHeight), parentUsesSize: true);
    return child.size.height;
  }

  /// Lays [child] out within the window's height and returns its natural height.
  double _layoutLimited(RenderBox child) {
    final offsets = <(ScrollPosition, double)>[
      for (final ScrollableState scrollable in _scrollables)
        if (scrollable.mounted)
          if (scrollable.position case final position when position.hasPixels) (position, position.pixels),
    ];
    final double height = _layoutUpTo(_maxHeight, child);
    if (height > constraints.maxHeight) {
      // The higher layout above has less to scroll and pulled a position near the end back.
      for (final (ScrollPosition position, double pixels) in offsets) {
        position.correctPixels(pixels);
      }
      _layoutUpTo(constraints.maxHeight, child);
    }
    return height;
  }
}
