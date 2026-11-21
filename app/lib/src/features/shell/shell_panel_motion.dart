// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// The panel's entrance and exit (DS ui_kits/desktop/kit.css:82-83; decision 16.40): in, a fade over `--dur-panel`
/// and a slide from −8 px × `--motion` on `--ease-glide`; out while [closing], a fade and a drift to −8 px ×
/// `--motion` over `--dur-exit-lg` on `--ease-exit`. The glass fades through [ZsFade]; under reduce motion only the
/// slide goes. It takes no pointer and no focus while it leaves. The inspector (Story 10.8) uses it with a [drift] of
/// +12 px from the right.
// WHY: Flutter needs a State for the AnimationController (vsync).
// ignore: inject_lints/avoid_stateful_widget
class ShellPanelMotion extends StatefulWidget {
  /// Animates [child] in, and out while [closing].
  const ShellPanelMotion({required this.closing, required this.child, this.drift = panelDrift, super.key});

  /// The panel's drift (DS ui_kits/desktop/kit.css:83, `translateX(calc(-8px * var(--motion)))`).
  static const double panelDrift = -8;

  /// The horizontal offset the island slides in from and drifts out to, before × `--motion`.
  final double drift;

  /// Whether the panel is leaving.
  final bool closing;

  /// The panel.
  final Widget child;

  @override
  State<ShellPanelMotion> createState() => _ShellPanelMotionState();
}

class _ShellPanelMotionState extends State<ShellPanelMotion> with SingleTickerProviderStateMixin {
  late final _motion = ShellEnterExit(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.start(ZsMotion.of(context), closing: widget.closing);
  }

  @override
  void didUpdateWidget(ShellPanelMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing != oldWidget.closing) {
      _motion.run(ZsMotion.of(context), closing: widget.closing);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    final bool closing = widget.closing;
    final AnimationController controller = _motion.controller;
    // The exit runs the controller back from 1; flipping its curve keeps the value the remaining opacity.
    final Curve curve = closing ? motion.easeExit.flipped : motion.easeGlide;
    return IgnorePointer(
      ignoring: closing,
      child: ExcludeFocus(
        excluding: closing,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, child) {
            final double shown = curve.transform(controller.value);
            return ZsFade(
              opacity: shown.clamp(0, 1),
              child: Transform.translate(
                offset: Offset(widget.drift * motion.motion * (1 - shown), 0),
                child: child,
              ),
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// The animation behind [ShellPanelMotion] and the stale notice's fade: in over `--dur-panel` from 0, out over
/// `--dur-exit-lg` back from 1. Its owner is the vsync and disposes it.
class ShellEnterExit {
  /// An animation ticking on [vsync].
  ShellEnterExit({required TickerProvider vsync}) : controller = AnimationController(vsync: vsync);

  /// The value, 0 hidden to 1 shown.
  final AnimationController controller;

  var _started = false;

  /// Runs the first time only: in, or out while [closing].
  void start(ZsMotion tokens, {required bool closing}) {
    if (!_started) {
      _started = true;
      run(tokens, closing: closing);
    }
  }

  /// In, or out while [closing].
  void run(ZsMotion tokens, {required bool closing}) {
    if (closing) {
      controller
        ..reverseDuration = tokens.durExitLg
        ..reverse(from: 1);
    } else {
      controller
        ..duration = tokens.durPanel
        ..forward(from: 0);
    }
  }

  /// Disposes the animation.
  void dispose() => controller.dispose();
}
