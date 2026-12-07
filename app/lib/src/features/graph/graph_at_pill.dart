// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'at_pill.dart';
import 'graph_view_model.dart';

/// The shell's `atPill` slot for [model]: an [AtPill] while [GraphViewModel.workingCopyDirection] is set and no failed
/// load stands — in with a fade and a 10 px rise (× `--motion`) on `--dur-slide` / glide, out with a fade on
/// `--dur-exit`, keeping its last direction — that reveals @ and leaves the selection alone. While leaving it is no Tab
/// stop.
class GraphAtPill extends StatelessWidget {
  /// The pill of [model].
  const GraphAtPill({required this.model, super.key});

  /// The graph's view model.
  final GraphViewModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[model, model.workingCopyDirection]),
    builder: (context, _) {
      // Behind a failed load's card the old graph takes no input, and the pill scrolls it.
      final GraphDirection? direction = model.error == null ? model.workingCopyDirection.value : null;
      return ZsPresence(
        open: direction != null,
        exit: ZsMotion.of(context).durExit,
        builder: (context, closing) =>
            _PillMotion(closing: closing, direction: direction, onPressed: model.scrollToWorkingCopy),
      );
    },
  );
}

/// The pill's in and out; it is mounted only while the pill is open or leaving, so it keeps the last [direction].
// WHY: Flutter needs a State for the pill's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _PillMotion extends StatefulWidget {
  const _PillMotion({required this.closing, required this.direction, required this.onPressed});

  final bool closing;

  /// Where @ lies; null while the pill leaves.
  final GraphDirection? direction;

  final VoidCallback onPressed;

  @override
  State<_PillMotion> createState() => _PillMotionState();
}

class _PillMotionState extends State<_PillMotion> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  var _started = false;

  // The pill keeps its last direction while it fades out; it mounts only while @ has a direction.
  late GraphDirection _last = widget.direction!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _controller
      ..duration = motion.durSlide
      ..reverseDuration = motion.durExit;
    if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(_PillMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.direction case final GraphDirection direction) {
      _last = direction;
    }
    if (widget.closing != oldWidget.closing) {
      if (widget.closing) {
        _controller.reverse();
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double v = _controller.value;
        final double eased = widget.closing ? motion.easeExit.flipped.transform(v) : motion.easeGlide.transform(v);
        return Transform.translate(
          offset: Offset(0, widget.closing ? 0 : 10 * motion.motion * (1 - eased)),
          child: ZsFade(opacity: eased.clamp(0, 1), child: child!),
        );
      },
      child: ExcludeFocus(
        excluding: widget.closing,
        child: AtPill(direction: _last, onPressed: widget.onPressed),
      ),
    );
  }
}
