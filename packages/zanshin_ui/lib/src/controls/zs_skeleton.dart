// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import 'zs_control.dart';

/// A pending placeholder whose shape is known while jj answers (DS components/controls/Skeleton.{d.ts,jsx,prompt.md};
/// controls.css:68-75): `--skeleton` bars with a `--skeleton-hi` sweep every `--dur-shimmer`, linear; the card on
/// `--card-solid` with a 1 px `--border-strong`, radius `--radius-card`.
///
/// It paints nothing until `--delay-skeleton` has passed, so a load that ends sooner never flashes it; where the caller
/// waits itself ([waits] false), it paints at once. Under reduce motion the highlight stays off the bars and they pulse
/// instead (opacity 1 → .55 → 1; DS components/controls/controls.css:74-75). Hidden from VoiceOver; the region it stands
/// in is the busy one.
// WHY: Flutter needs a State as the vsync of the sweep's AnimationController.
// ignore: extra_lints/avoid_stateful_widget
class ZsSkeleton extends StatefulWidget implements ZsControl {
  /// A placeholder of [kind].
  const ZsSkeleton({
    this.kind = ZsSkeletonKind.bar,
    this.width,
    this.height = 10,
    this.radius,
    this.waits = true,
    this.identifier,
    super.key,
  });

  /// The card's geometry (DS components/controls/controls.css:70; Skeleton.jsx:5-10).
  static const _card = Size(240, 62);

  /// The lowest opacity of the reduce-motion pulse (DS components/controls/controls.css:75).
  static const _pulse = .55;

  /// Bar, card or row.
  final ZsSkeletonKind kind;

  /// A bar's width (null: as wide as it may be); a row's longest middle bar.
  final double? width;

  /// A bar's height.
  final double height;

  /// A bar's radius; `--radius-xs` when null.
  final double? radius;

  /// Whether it waits `--delay-skeleton` before it paints; false where the caller waits itself.
  final bool waits;

  @override
  final String? identifier;

  @override
  State<ZsSkeleton> createState() => _ZsSkeletonState();
}

/// A skeleton's shape (DS components/controls/Skeleton.d.ts).
enum ZsSkeletonKind {
  /// A bar.
  bar,

  /// A 240 × 62 change card on the real card's material.
  card,

  /// A 30 px file or project row.
  row,
}

class _ZsSkeletonState extends State<ZsSkeleton> with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(vsync: this);
  Timer? _wait;
  var _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _sweep.duration = motion.durShimmer;
    if (_shown || _wait != null) {
      return;
    }
    if (!widget.waits) {
      _shown = true;
      _sweep.repeat();
      return;
    }
    _wait = Timer(motion.delaySkeleton, () {
      if (mounted) {
        setState(() => _shown = true);
        _sweep.repeat();
      }
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) {
      return const SizedBox.shrink();
    }
    final Widget shape = switch (widget.kind) {
      ZsSkeletonKind.bar => SizedBox(
        width: widget.width ?? double.infinity,
        height: widget.height,
        child: _SkeletonBar(sweep: _sweep, width: widget.width, height: widget.height, radius: widget.radius),
      ),
      ZsSkeletonKind.card => _SkeletonCard(sweep: _sweep),
      ZsSkeletonKind.row => _SkeletonRow(sweep: _sweep, width: widget.width),
    };
    return ExcludeSemantics(
      child: widget.identifier == null ? shape : Semantics(identifier: widget.identifier, child: shape),
    );
  }
}

/// A change card's outline on the card material: a short and a long bar over a shorter one.
class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({required this.sweep});

  final Animation<double> sweep;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.cardSolid,
        border: Border.all(color: colors.borderStrong),
        borderRadius: BorderRadius.circular(metrics.radiusCard),
      ),
      child: SizedBox.fromSize(
        size: ZsSkeleton._card,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: LayoutBuilder(
            builder: (context, box) => Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 9,
              children: <Widget>[
                Row(
                  spacing: 8,
                  children: <Widget>[
                    _SkeletonBar(sweep: sweep, width: 38, height: 9),
                    _SkeletonBar(sweep: sweep, width: box.maxWidth * .58, height: 9),
                  ],
                ),
                _SkeletonBar(sweep: sweep, width: box.maxWidth * .36, height: 7),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A file or project row's outline: an icon, a name at most [width] wide and a short tail.
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.sweep, required this.width});

  final Animation<double> sweep;
  final double? width;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 30 + ZsMetrics.of(context).rowStep,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        spacing: 8,
        children: <Widget>[
          _SkeletonBar(sweep: sweep, width: 14, height: 14, radius: 3),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width ?? double.infinity),
              child: SizedBox(
                width: double.infinity,
                height: 8,
                child: _SkeletonBar(sweep: sweep, height: 8),
              ),
            ),
          ),
          _SkeletonBar(sweep: sweep, width: 34, height: 8),
        ],
      ),
    ),
  );
}

/// One `--skeleton` bar with the [sweep]'s band; [radius] defaults to `--radius-xs`.
class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({required this.sweep, required this.height, this.width, this.radius});

  final Animation<double> sweep;
  final double height;
  final double? width;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return CustomPaint(
      size: Size(width ?? 0, height),
      painter: _SkeletonPainter(
        sweep: sweep,
        base: colors.skeleton,
        high: colors.skeletonHi,
        radius: radius ?? ZsMetrics.of(context).radiusXs,
        motion: ZsMotion.of(context).motion,
      ),
    );
  }
}

/// The sweep's band at [t] of one sweep over a bar of [size]: twice the bar's width (`background-size:200%`), its
/// centre running from one bar width left of the bar to one bar width right of it, so the band enters and leaves
/// the bar whole; under reduce motion ([motion] 0) it stays off the bar.
///
/// The DS's `background-position:200%` → `-100%` (components/controls/controls.css:69, :75) draws the same sweep;
/// its earlier 150 % → −50 % left half the band on the bar at both ends, so every loop jumped from the right edge to
/// the left one (Ralph, 2026-10-18, in the catalogue; the DS followed with design sync #38).
@visibleForTesting
Rect zsSkeletonBand(Size size, double t, double motion) {
  final double band = size.width * 2;
  final double centre = size.width * (-1 + 3 * t * motion);
  return Rect.fromLTWH(centre - band / 2, 0, band, size.height);
}

/// Paints one skeleton bar into [rect] at [t] of a sweep: `--skeleton` ([base]) with radius [radius] and the
/// [high] (`--skeleton-hi`) band of [zsSkeletonBand]; under reduce motion ([motion] 0) no band, the bar pulses. The
/// one skeleton look, shared by [ZsSkeleton] and painters that draw a bar in a text slot (the graph card, Story 10.11).
void paintZsSkeletonBar(
  Canvas canvas,
  Rect rect, {
  required double t,
  required Color base,
  required Color high,
  required double radius,
  required double motion,
}) {
  // The pulse: opacity `1 − .45 × (1 − --motion)` halfway (DS components/controls/controls.css:75).
  final double opacity = 1 - (1 - ZsSkeleton._pulse) * (1 - motion) * (1 - (2 * t - 1).abs());
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
  canvas
    ..save()
    ..clipRRect(rrect)
    ..drawRRect(rrect, Paint()..color = base.withValues(alpha: base.a * opacity));
  if (motion > 0) {
    final Color clear = high.withValues(alpha: 0);
    final Shader shader = LinearGradient(
      colors: <Color>[clear, high, clear],
    ).createShader(zsSkeletonBand(rect.size, t, motion).shift(rect.topLeft));
    canvas.drawRect(rect, Paint()..shader = shader);
  }
  canvas.restore();
}

class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter({
    required this.sweep,
    required this.base,
    required this.high,
    required this.radius,
    required this.motion,
  }) : super(repaint: sweep);

  final Animation<double> sweep;
  final Color base;
  final Color high;
  final double radius;
  final double motion;

  @override
  void paint(Canvas canvas, Size size) => paintZsSkeletonBar(
    canvas,
    Offset.zero & size,
    t: sweep.value,
    base: base,
    high: high,
    radius: radius,
    motion: motion,
  );

  @override
  bool shouldRepaint(_SkeletonPainter oldDelegate) =>
      oldDelegate.sweep != sweep ||
      oldDelegate.base != base ||
      oldDelegate.high != high ||
      oldDelegate.radius != radius ||
      oldDelegate.motion != motion;
}
