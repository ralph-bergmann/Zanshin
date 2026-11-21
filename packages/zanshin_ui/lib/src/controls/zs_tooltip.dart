// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/zs_motion.dart';
import 'zs_control.dart';
import 'zs_tooltip_bubble.dart';

/// The Zs tooltip, "verbs first, jj underneath": [message] (with [shortcut] beside it) over the exact jj [cmd]
/// (DS components/controls/Tooltip.{d.ts,jsx,prompt.md}; controls.css:36-50), on `RawTooltip`.
///
/// **Timing.** It shows after `--delay-tooltip` of rest over [child], and at once within `--dur-tooltip-warm` of any
/// Zs tooltip closing (one shared warm window) or while another is still open. Keyboard focus inside [child] shows it
/// after the same delay and leaving it hides it; pressing the control hides it; Esc hides it. It fades in with a 2 px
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
/// text, `--fs-sm` mono in `--text`, its lines and spaces kept (DS `.zs-tip.is-mono`). It takes no pointer.
///
/// **Semantics.** The bubble is not in the semantics tree; the text joins the control's own node: a Zs control below
/// reads it through [semanticsOf] (the description VoiceOver gets, DS Tooltip.prompt.md:14; r4out a11y KVS-9).
// WHY: the timer that shows the tooltip after keyboard focus arrives must be cancelled when the element goes (a timer
// kept anywhere else outlives it), and the tooltip reports its bubble's closing to the warm window from its own State.
// ignore: inject_lints/avoid_stateful_widget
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
  static bool get isWarm => _warm.value;

  /// The text of the nearest enclosing tooltip — what a Zs control puts in its own semantics node; null outside one.
  static String? semanticsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ZsTooltipScope>()?.description;

  /// Starts the warm window: the next tooltip within [warmFor] (`--dur-tooltip-warm`) shows at once. A layer that
  /// shows a [ZsTooltipBubble] itself calls it when the bubble starts to leave.
  static void markClosed(Duration warmFor) {
    _warm.value = true;
    _cool?.cancel();
    _cool = Timer(warmFor, () => _warm.value = false);
  }

  /// Ends the warm window at once, so one test does not warm the next.
  @visibleForTesting
  static void resetWarmWindow() {
    _cool?.cancel();
    _cool = null;
    _warm.value = false;
  }

  /// The label: the action's name or a disabled control's reason.
  final String message;

  /// The [message] is jj's own text, shown verbatim in mono so its column layout (a `Caused by:` caret diagram)
  /// lines up (DS Tooltip `mono`).
  final bool mono;

  /// The exact jj command, shown in mono on the second line.
  final String? cmd;

  /// A plain-text shortcut right of the label ("⌘N").
  final String? shortcut;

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

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    final String description = <String>[widget.message, ?widget.cmd].join('\n');
    return ValueListenableBuilder<bool>(
      valueListenable: ZsTooltip._warm,
      builder: (context, warm, child) => RawTooltip(
        key: _focus.tooltip,
        semanticsTooltip: null,
        hoverDelay: warm ? Duration.zero : motion.delayTooltip,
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
          animation: _focus.watch(animation, motion.durTooltipWarm),
          message: widget.message,
          cmd: widget.cmd,
          shortcut: widget.shortcut,
          placement: widget.placement,
          mono: widget.mono,
          identifier: widget.identifier,
        ),
        child: child!,
      ),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (focused) =>
            _focus.handleFocusChange(focused, ZsTooltip._warm.value ? Duration.zero : motion.delayTooltip),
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
/// arrives, whether focus showed it, and the listener that reports the bubble's closing to the warm window.
class _TooltipFocus {
  /// The key of the tooltip's `RawTooltip`.
  final tooltip = GlobalKey<RawTooltipState>();

  Timer? _focusTimer;
  var _shownByFocus = false;

  /// The bubble's animation the closing listener is on, and the warm window it starts, as last handed in.
  Animation<double>? _watched;
  Duration _warmFor = Duration.zero;

  void dispose() {
    _focusTimer?.cancel();
    _watched?.removeStatusListener(_onStatus);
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

  /// Listens to the bubble's [animation], so its reverse starts the warm window of [warmFor]; returns [animation].
  Animation<double> watch(Animation<double> animation, Duration warmFor) {
    _warmFor = warmFor;
    if (animation != _watched) {
      _watched?.removeStatusListener(_onStatus);
      _watched = animation..addStatusListener(_onStatus);
    }
    return animation;
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      ZsTooltip.markClosed(_warmFor);
    }
  }
}

class _ZsTooltipScope extends InheritedWidget {
  const _ZsTooltipScope({required this.description, required super.child});

  final String description;

  @override
  bool updateShouldNotify(_ZsTooltipScope oldWidget) => description != oldWidget.description;
}
