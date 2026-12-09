// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_motion.dart';
import 'zs_change_id.dart';
import 'zs_control.dart';
import 'zs_tooltip_bubble.dart';

/// The Zs tooltip, "verbs first, jj underneath": [message] (with [shortcut] beside it) over the exact jj [cmd]
/// (DS components/controls/Tooltip.{d.ts,jsx,prompt.md}; controls.css:36-50), on `RawTooltip`.
///
/// **Timing.** It shows after the delay of [ZsAppearance.tooltips] (Settings' "Show tooltips after", default
/// `--delay-tooltip`) of rest over [child], and at once within `--dur-tooltip-warm` of any Zs tooltip closing (one
/// shared warm window) or while another is still open. Keyboard focus inside [child] shows it after the same delay and
/// leaving it hides it; pressing the control hides it; Esc hides it. Once shown it hides by itself after the hide time
/// of [ZsAppearance.tooltips] (Settings' "Hide tooltips after", default 5 s, null for Never), even while the pointer
/// stays, and shows again only after the pointer or focus left and came back (Story 11.32). It fades in with a 2 px
/// drift × `--motion` on `--dur-hover` / `--ease-glide` and fades out on `--dur-exit` / `--ease-exit`.
///
/// **Placement.** 8 px from the control on the [placement] side; if that side would leave the window it flips to
/// the opposite side, then it shifts along its axis to stay 8 px inside the window; it never covers its control.
/// Claude's proposal (Story 11.11): when neither side has room it keeps the preferred side, and the drift follows
/// the preferred side.
///
/// **Bubble.** `--tooltip-bg`, a 1 px `--tooltip-border`, `--shadow-tooltip`, radius `--radius-chip`, padding 5 8 6,
/// at most 300 wide; the label 500 `--fs-id` in `--text`, the shortcut in `--text-faint`, which reads as dim on the
/// tooltip (DS components/base.css:50), the command `--fs-sm` mono in `--text-dim`. With [mono] the label is jj's own
/// text, `--fs-sm` mono in `--text`, its lines and spaces kept (DS `.zs-tip.is-mono`); with jj's diagram in it the
/// bubble is as wide as the widest diagram line, 300 to 640 and at most the window (the overlay the bubble is laid out
/// in) less 8 px on each side, the diagram lines never wrap and one wider than the bubble is cut with jj's marker in
/// view ([ZsTooltipBubble]). It takes no pointer.
///
/// **Semantics.** The bubble is not in the semantics tree; the text joins the control's own node: a Zs control below
/// reads it through [semanticsOf] (the description VoiceOver gets, DS Tooltip.prompt.md:14; r4out a11y KVS-9).
// WHY: the timer that shows the tooltip after keyboard focus arrives must be cancelled when the element goes (a timer
// kept anywhere else outlives it), and the tooltip reports its bubble's closing to the warm window from its own State.
// ignore: extra_lints/avoid_stateful_widget
class ZsTooltip extends StatefulWidget implements ZsControl {
  /// Shows [message] for [child].
  const ZsTooltip({
    required this.message,
    required this.child,
    this.cmd,
    this.shortcut,
    this.placement = ZsTooltipPlacement.below,
    this.mono = false,
    this.identifier,
    this.changeId,
    super.key,
  });

  /// The gap between the control and the bubble, and the bubble's margin to the window edge (DS
  /// components/controls/controls.css:36; Tooltip.jsx:35).
  static const double _gap = 8;

  /// Whether a Zs tooltip closed within `--dur-tooltip-warm`.
  static final _warm = ValueNotifier<bool>(false);
  static Timer? _cool;

  /// Whether the warm window runs, so a test can check that a bubble's host started it.
  @visibleForTesting
  // WHY: public API of the control, the test seam the tests in other libraries read.
  // ignore: extra_lints/prefer_widget_private_members
  static bool get isWarm => _warm.value;

  /// The text of the nearest enclosing tooltip — what a Zs control puts in its own semantics node; null outside one.
  // WHY: a lookup read by other libraries (every Zs control's semantics).
  // ignore: extra_lints/prefer_widget_private_members
  static String? semanticsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ZsTooltipScope>()?.description;

  /// Starts the warm window: the next tooltip within [warmFor] (`--dur-tooltip-warm`) shows at once. A layer that
  /// shows a [ZsTooltipBubble] itself calls it when the bubble starts to leave.
  // WHY: public API of the control, called by a layer in another library that shows a bubble itself.
  // ignore: extra_lints/prefer_widget_private_members
  static void markClosed(Duration warmFor) {
    _warm.value = true;
    _cool?.cancel();
    _cool = Timer(warmFor, () => _warm.value = false);
  }

  /// Ends the warm window at once, so one test does not warm the next.
  @visibleForTesting
  // WHY: public API of the control, the test seam the tests in other libraries call.
  // ignore: extra_lints/prefer_widget_private_members
  static void resetWarmWindow() {
    _cool?.cancel();
    _cool = null;
    _warm.value = false;
  }

  /// The first line: on a control that runs a jj command, one plain sentence about what happens to the user's
  /// work, or a disabled control's reason (DS Tooltip, "What it says"). Never the command: that goes in [cmd].
  final String message;

  /// The [message] is jj's own text, shown verbatim in mono so its column layout (a `Caused by:` caret diagram)
  /// lines up (DS Tooltip `mono`).
  final bool mono;

  /// The exact jj command the control runs, shown in mono under [message].
  final String? cmd;

  /// A plain-text shortcut right of the label ("⌘N").
  final String? shortcut;

  /// A change id that [message] names as [ZsChangeId.short]; the bubble shows it with its bold parts.
  final ZsChangeId? changeId;

  /// The preferred side.
  final ZsTooltipPlacement placement;

  /// The control.
  final Widget child;

  /// The bubble's identifier, while it shows (it is hidden from VoiceOver; the message is the control's tooltip).
  @override
  final String? identifier;

  @override
  State<ZsTooltip> createState() => _ZsTooltipState();
}

/// The side a [ZsTooltip] prefers (DS components/controls/Tooltip.d.ts).
enum ZsTooltipPlacement {
  /// Below the control: the top bar's controls.
  below,

  /// Above the control: near the window's bottom edge.
  above,

  /// Right of the control: the rail.
  right,

  /// Left of the control.
  left,
}

class _ZsTooltipState extends State<ZsTooltip> {
  final _focus = _TooltipFocus();

  /// The scroll position of the list the control sits in, if any.
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ScrollPosition? scroll = Scrollable.maybeOf(context)?.position;
    if (!identical(scroll, _scroll)) {
      _scroll?.removeListener(_focus.scrolled);
      _scroll = scroll?..addListener(_focus.scrolled);
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_focus.scrolled);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    final ZsTooltipTiming timing = ZsAppearance.of(context).tooltips;
    final String description = <String>[widget.message, ?widget.cmd].join('\n');
    return ValueListenableBuilder<bool>(
      valueListenable: ZsTooltip._warm,
      builder: (context, warm, child) => RawTooltip(
        key: _focus.tooltip,
        semanticsTooltip: null,
        hoverDelay: warm ? Duration.zero : timing.delay,
        dismissDelay: Duration.zero,
        triggerMode: TooltipTriggerMode.manual,
        enableFeedback: false,
        ignorePointer: true,
        animationStyle: AnimationStyle(
          duration: motion.durHover,
          reverseDuration: motion.durExit,
          curve: motion.easeGlide,
          reverseCurve: motion.easeExit.flipped,
        ),
        positionDelegate: (layout) => _position(layout, widget.placement),
        tooltipBuilder: (context, animation) => ZsTooltipBubble(
          animation: _focus.watch(animation, motion.durTooltipWarm, timing.hide),
          message: widget.message,
          cmd: widget.cmd,
          shortcut: widget.shortcut,
          placement: widget.placement,
          mono: widget.mono,
          identifier: widget.identifier,
          changeId: widget.changeId,
        ),
        child: child!,
      ),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (focused) =>
            _focus.handleFocusChange(focused, ZsTooltip._warm.value ? Duration.zero : timing.delay),
        child: _ZsTooltipScope(description: description, child: widget.child),
      ),
    );
  }
}

/// Where a bubble on the preferred [placement] goes: on that side, flipped and shifted to stay inside the window.
Offset _position(TooltipPositionContext layout, ZsTooltipPlacement placement) {
  const double gap = ZsTooltip._gap;
  const double margin = ZsTooltip._gap;
  final Size tip = layout.tooltipSize;
  final Size window = layout.overlaySize;
  final Size target = layout.targetSize;
  final Offset centre = layout.target;
  double clampX(double x) => math.max(margin, math.min(x, window.width - margin - tip.width));
  double clampY(double y) => math.max(margin, math.min(y, window.height - margin - tip.height));
  final double below = centre.dy + target.height / 2 + gap;
  final double above = centre.dy - target.height / 2 - gap - tip.height;
  final double right = centre.dx + target.width / 2 + gap;
  final double left = centre.dx - target.width / 2 - gap - tip.width;
  final bool fitsBelow = below + tip.height <= window.height - margin;
  final bool fitsAbove = above >= margin;
  final bool fitsRight = right + tip.width <= window.width - margin;
  final bool fitsLeft = left >= margin;
  return switch (placement) {
    ZsTooltipPlacement.below => Offset(clampX(centre.dx - tip.width / 2), !fitsBelow && fitsAbove ? above : below),
    ZsTooltipPlacement.above => Offset(clampX(centre.dx - tip.width / 2), !fitsAbove && fitsBelow ? below : above),
    ZsTooltipPlacement.right => Offset(!fitsRight && fitsLeft ? left : right, clampY(centre.dy - tip.height / 2)),
    ZsTooltipPlacement.left => Offset(!fitsLeft && fitsRight ? right : left, clampY(centre.dy - tip.height / 2)),
  };
}

/// What the tooltip owns beside its widget: the key of its `RawTooltip`, the timer that shows it after keyboard focus
/// arrives, whether focus showed it, the timer that hides a shown bubble by itself, and the listener that starts that
/// timer and reports the bubble's closing to the warm window.
class _TooltipFocus {
  /// The key of the tooltip's `RawTooltip`.
  final tooltip = GlobalKey<RawTooltipState>();

  Timer? _focusTimer;
  var _shownByFocus = false;
  Timer? _hideTimer;

  /// The bubble's animation the status listener is on, the warm window it starts and the hide time, as last handed in.
  Animation<double>? _watched;
  Duration _warmFor = Duration.zero;
  Duration? _hideAfter;

  /// Whether the bubble shows or is coming in.
  bool get _showing => _watched?.isForwardOrCompleted ?? false;

  void dispose() {
    _focusTimer?.cancel();
    _hideTimer?.cancel();
    _watched?.removeStatusListener(_onStatus);
  }

  /// The list under a shown bubble scrolled: the bubble hides at once rather than slide with its control over the
  /// list's edge, and the warm window ends, so the rows passing under the pointer wait the full delay.
  void scrolled() {
    if (_showing) {
      _hideNow();
      ZsTooltip._cool?.cancel();
      ZsTooltip._warm.value = false;
    }
  }

  /// Shows the tooltip after [delay] when focus arrives inside the control, and hides it when focus leaves.
  void handleFocusChange(bool focused, Duration delay) {
    _focusTimer?.cancel();
    _focusTimer = null;
    if (focused) {
      _focusTimer = Timer(delay, () {
        _focusTimer = null;
        _shownByFocus = tooltip.currentState?.ensureTooltipVisible() ?? false;
      });
    } else if (_shownByFocus) {
      _shownByFocus = false;
      RawTooltip.dismissAllToolTips();
    }
  }

  /// Listens to the bubble's [animation], so showing starts the timer that hides it after [hide] (null: never) and
  /// its reverse starts the warm window of [warmFor]; returns [animation].
  Animation<double> watch(Animation<double> animation, Duration warmFor, Duration? hide) {
    _warmFor = warmFor;
    _hideAfter = hide;
    if (animation != _watched) {
      _watched?.removeStatusListener(_onStatus);
      _watched = animation..addStatusListener(_onStatus);
      // The overlay builds the bubble only after the first `forward`, so this listener missed it.
      if (animation.isForwardOrCompleted) {
        _startHideTimer();
      }
    }
    return animation;
  }

  /// Hides the bubble without its fade. A fading bubble still counts as open to `RawTooltip`, which then shows the
  /// next hovered tooltip without its delay; RawTooltip has no such call, so the bubble's controller (the parent of
  /// its curved animation) is set to 0, which ends the tooltip as dismissed.
  void _hideNow() {
    _hideTimer?.cancel();
    _shownByFocus = false;
    final Animation<double>? watched = _watched;
    if (watched is CurvedAnimation && watched.parent is AnimationController) {
      (watched.parent as AnimationController).value = 0;
    } else {
      RawTooltip.dismissAllToolTips();
    }
  }

  void _onStatus(AnimationStatus status) {
    switch (status) {
      case AnimationStatus.forward:
        _startHideTimer();
      case AnimationStatus.reverse:
        _hideTimer?.cancel();
        ZsTooltip.markClosed(_warmFor);
      case AnimationStatus.dismissed:
        _hideTimer?.cancel();
      case AnimationStatus.completed:
        break;
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    final Duration? hide = _hideAfter;
    _hideTimer = hide == null
        ? null
        : Timer(hide, () {
            _hideTimer = null;
            _shownByFocus = false;
            // RawTooltip has no per-tooltip dismiss; only one hovered tooltip shows at a time. It shows again only on
            // a new mouse enter or a new focus, so the pointer resting on the control keeps it hidden.
            RawTooltip.dismissAllToolTips();
          });
  }
}

class _ZsTooltipScope extends InheritedWidget {
  const _ZsTooltipScope({required this.description, required super.child});

  final String description;

  @override
  bool updateShouldNotify(_ZsTooltipScope oldWidget) => description != oldWidget.description;
}
