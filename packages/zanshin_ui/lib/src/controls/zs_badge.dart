// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import 'zs_control.dart';
import 'zs_control_text.dart';

/// A count badge on an icon button or at the end of a navigation row (DS components/controls/Badge.{d.ts,jsx,
/// prompt.md}; controls.css:9-17): a 15 px pill (`min-width` 15, padding 0 4), `--fs-2xs` 700 mono with tabular
/// figures. Accent: `--accent` with `--accent-ink`, an inset 1 px `--accent-line` edge that carries the 3:1 where the
/// fill is light (DS readme.md:269), cut out of its island by a 2 px `--fl-bg-solid` ring; neutral: `--fl-on` with
/// `--text-muted`, no ring; warn and error: `--warn` / `--rem` with `--fl-bg-solid`, the ring but no edge. In an
/// inactive window the accent tokens are neutral already, so the badge goes neutral with the role (DS
/// tokens/inactive.css:11).
///
/// [count] is a number, a text, or `true` for an 8 px dot; null, 0 and false hide it. Above [max] it shows "max+".
/// It scales in from .6 with a fade (`--dur-pop`, glide); a changed number rises 5 px into place (`--dur-pop`,
/// glide); hiding shrinks it out (`--dur-exit`, exit). Every scale and rise is × `--motion`, so under reduce motion
/// it only fades. It takes no pointer and is not focusable; its count belongs in its button's label, so it is
/// hidden from VoiceOver.
// WHY: Flutter needs a State as the vsync of the enter/leave and roll AnimationControllers.
// ignore: extra_lints/avoid_stateful_widget
class ZsBadge extends StatefulWidget implements ZsControl {
  /// A badge showing [count].
  const ZsBadge({this.count, this.max = 99, this.tone = ZsBadgeTone.accent, this.identifier, super.key});

  /// The pill's height and smallest width (DS components/controls/controls.css:10).
  static const double _side = 15;

  /// The dot's side (DS components/controls/controls.css:12).
  static const double _dot = 8;

  /// The horizontal padding (DS components/controls/controls.css:10).
  static const double _padX = 4;

  /// The cut-out ring around every badge but a neutral one (DS components/controls/controls.css:10).
  static const double _cutOut = 2;

  /// How far a new number rises into place (DS components/controls/controls.css:16).
  static const double _roll = 5;

  /// The scale a badge enters from and leaves to: 1 − .4 (DS components/controls/controls.css:15, :17).
  static const _shrink = .4;

  /// A number, a text, or `true` for a dot; null, 0 and false hide the badge.
  final Object? count;

  /// Above this a number shows as "max+".
  final int max;

  /// The tone.
  final ZsBadgeTone tone;

  @override
  final String? identifier;

  @override
  State<ZsBadge> createState() => _ZsBadgeState();
}

/// A badge's tone (DS components/controls/Badge.d.ts).
enum ZsBadgeTone {
  /// Something to act on (incoming changes): `--accent` with `--accent-ink`.
  accent,

  /// A plain count: `--fl-on` with `--text-muted`.
  neutral,

  /// Unseen warnings: `--warn` with `--fl-bg-solid`.
  warn,

  /// Unseen messages, a failure among them: `--rem` with `--fl-bg-solid`.
  error,
}

class _ZsBadgeState extends State<ZsBadge> with TickerProviderStateMixin {
  late final _badge = _BadgeMotion(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _badge.start(widget.count, widget.tone, ZsMotion.of(context));
  }

  @override
  void didUpdateWidget(ZsBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _badge.follow(count: widget.count, tone: widget.tone, max: widget.max, motion: ZsMotion.of(context));
  }

  @override
  void dispose() {
    _badge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _badge,
    builder: (context, _) => _BadgePill(badge: _badge, max: widget.max, identifier: widget.identifier),
  );
}

/// Whether [count] shows a badge: null, 0 and false hide it.
bool _visible(Object? count) => count != null && count != false && count != 0;

/// What a badge with [count] reads: nothing for a dot, "max+" above [max].
String _badgeText(Object? count, int max) {
  if (count == true) {
    return '';
  }
  if (count is int && count > max) {
    return '$max+';
  }
  return '$count';
}

/// What the badge owns beside its count: the enter/leave and roll animations, the value shown and whether it leaves.
/// It notifies where the badge used to rebuild: when a leave ends.
class _BadgeMotion extends ChangeNotifier {
  _BadgeMotion({required TickerProvider vsync})
    : _presence = AnimationController(vsync: vsync),
      _roll = AnimationController(vsync: vsync, value: 1);

  final AnimationController _presence;
  final AnimationController _roll;
  late final _in = CurvedAnimation(parent: _presence, curve: ZsMotion.full.easeGlide);
  late final _out = CurvedAnimation(parent: _presence, curve: ZsMotion.full.easeExit.flipped);

  /// The roll a new number rises on.
  late final rollIn = CurvedAnimation(parent: _roll, curve: ZsMotion.full.easeGlide);

  /// The value shown, kept while the badge leaves.
  Object? shown;

  /// The tone shown, kept while the badge leaves.
  ZsBadgeTone tone = ZsBadgeTone.accent;

  /// Whether the badge leaves.
  var leaving = false;

  var _started = false;

  // A leave that ends with the dispose still calls back.
  var _disposed = false;

  /// The enter or the leave, whichever plays.
  Animation<double> get presence => leaving ? _out : _in;

  /// Shows [count] in [tone] the first time the badge sees its dependencies.
  void start(Object? count, ZsBadgeTone tone, ZsMotion motion) {
    if (!_started) {
      _started = true;
      if (_visible(count)) {
        this.tone = tone;
        shown = count;
        _enter(motion.durPop);
      }
    }
  }

  /// Rolls in a changed number, enters a badge that was gone, or leaves when [count] hides it.
  void follow({required Object? count, required ZsBadgeTone tone, required int max, required ZsMotion motion}) {
    final bool show = _visible(count);
    if (show) {
      this.tone = tone;
      final bool wasGone = shown == null || leaving;
      if (!wasGone && _badgeText(count, max) != _badgeText(shown, max)) {
        _roll
          ..duration = motion.durPop
          ..forward(from: 0);
      }
      shown = count;
      if (wasGone) {
        _enter(motion.durPop);
      }
    } else if (shown != null && !leaving) {
      leaving = true;
      _presence
        ..reverseDuration = motion.durExit
        ..reverse(from: 1).whenCompleteOrCancel(_gone);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _in.dispose();
    _out.dispose();
    rollIn.dispose();
    _presence.dispose();
    _roll.dispose();
    super.dispose();
  }

  void _enter(Duration durPop) {
    leaving = false;
    _presence
      ..duration = durPop
      ..forward(from: 0);
  }

  void _gone() {
    if (!_disposed && leaving) {
      shown = null;
      leaving = false;
      notifyListeners();
    }
  }
}

/// The badge's pill as [badge] shows it.
class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.badge, required this.max, required this.identifier});

  final _BadgeMotion badge;
  final int max;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final Object? shown = badge.shown;
    if (shown == null) {
      return const SizedBox.shrink();
    }
    final ZsColors colors = ZsColors.of(context);
    final double m = ZsMotion.of(context).motion;
    final dot = shown == true;
    final ZsBadgeTone tone = badge.tone;
    final (Color fill, Color ink) = switch (tone) {
      ZsBadgeTone.accent => (colors.accent, colors.accentInk),
      ZsBadgeTone.neutral => (colors.flOn, colors.textMuted),
      ZsBadgeTone.warn => (colors.warn, colors.flBgSolid),
      ZsBadgeTone.error => (colors.rem, colors.flBgSolid),
    };
    final Animation<double> presence = badge.presence;
    final CurvedAnimation rollIn = badge.rollIn;
    Widget pill = CustomPaint(
      painter: _BadgePainter(
        fill: fill,
        edge: tone == ZsBadgeTone.accent ? colors.accentLine : null,
        cutOut: tone == ZsBadgeTone.neutral ? null : colors.flBgSolid,
      ),
      child: dot
          ? const SizedBox.square(dimension: ZsBadge._dot)
          : _BadgeCount(rollIn: rollIn, text: _badgeText(shown, max), ink: ink, m: m),
    );
    pill = AnimatedBuilder(
      animation: presence,
      builder: (context, child) => Opacity(
        opacity: presence.value,
        child: Transform.scale(scale: 1 - ZsBadge._shrink * m * (1 - presence.value), child: child),
      ),
      child: pill,
    );
    // The identifier sits inside the exclusion: the count is read by the control the badge sits on.
    return IgnorePointer(
      child: ExcludeSemantics(
        child: identifier == null ? pill : Semantics(identifier: identifier, child: pill),
      ),
    );
  }
}

/// The pill's number, rising into place on [rollIn].
class _BadgeCount extends StatelessWidget {
  const _BadgeCount({required this.rollIn, required this.text, required this.ink, required this.m});

  final Animation<double> rollIn;
  final String text;
  final Color ink;

  /// The `--motion` factor the rise is scaled by.
  final double m;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: ZsBadge._side, minHeight: ZsBadge._side, maxHeight: ZsBadge._side),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: ZsBadge._padX),
      child: ClipRect(
        child: Center(
          widthFactor: 1,
          child: AnimatedBuilder(
            animation: rollIn,
            builder: (context, child) => Opacity(
              opacity: rollIn.value,
              child: Transform.translate(offset: Offset(0, ZsBadge._roll * m * (1 - rollIn.value)), child: child),
            ),
            child: Text(
              text,
              style: zsMono(ZsType.fs2xs, weight: FontWeight.w700).copyWith(color: ink),
              softWrap: false,
            ),
          ),
        ),
      ),
    ),
  );
}

class _BadgePainter extends CustomPainter {
  _BadgePainter({required this.fill, required this.edge, required this.cutOut});

  final Color fill;
  final Color? edge;
  final Color? cutOut;

  @override
  void paint(Canvas canvas, Size size) {
    final pill = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    final Color? cut = cutOut;
    if (cut != null) {
      // `0 0 0 2px var(--fl-bg-solid)`: a ring outside the pill.
      canvas.drawDRRect(pill.inflate(ZsBadge._cutOut), pill, Paint()..color = cut);
    }
    canvas.drawRRect(pill, Paint()..color = fill);
    final Color? line = edge;
    if (line != null) {
      // `inset 0 0 0 1px var(--accent-line)`.
      canvas.drawDRRect(pill, pill.deflate(1), Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_BadgePainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.edge != edge || oldDelegate.cutOut != cutOut;
}
