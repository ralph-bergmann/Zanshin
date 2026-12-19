// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_gaps.dart';
import 'graph_layout.dart';
import 'graph_search_controller.dart';
import 'graph_view_model.dart';

/// The gap legend (Story 10.19; design/graph-gaps.jsx:195-216, graph.css:327-334) in the VIEW island after the
/// search field: a small dashed glyph and "N gaps" ("1 gap") in 11 px mono `--text-faint`, a button named "N gaps"
/// for VoiceOver; nothing while the layout has no gap. N counts one per Indirect edge (a hidden merge once) and one
/// per Missing edge.
///
/// Its popover on the one menu material opens `--delay-callout` after hover or focus and stays `--delay-callout-out`
/// after both the chip and the popover are left, fading in on `--dur-pop` and out on `--dur-exit`: the title, the
/// rows Solid / Dashed (· N×) / End (· M×), the line about stacks, and "Show `all()`" — [GraphSearchController.showAll]
/// (else the model's revset switch), which re-centres on @.
// WHY: Flutter needs a State for the popover's fade AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class GraphGapLegend extends StatefulWidget {
  /// The legend of [model]'s layout.
  const GraphGapLegend({required this.model, this.search, super.key});

  /// The view model.
  final GraphViewModel model;

  /// The graph search its "Show `all()`" switches.
  final GraphSearchController? search;

  @override
  State<GraphGapLegend> createState() => _GraphGapLegendState();
}

/// The legend popover's width (design/graph.css `.gtb-gaps-inner`).
const double graphGapLegendWidth = 320;

/// The gap counts per layout: computed once per layout, not per model notification.
final _counts = Expando<({int dashed, int ends})>('gap counts');

class _GraphGapLegendState extends State<GraphGapLegend> with SingleTickerProviderStateMixin {
  late final _legend = _LegendControl(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _legend.start(ZsMotion.of(context));
  }

  @override
  void dispose() {
    _legend.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _legend,
    builder: (context, _) => ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) => _LegendChip(control: _legend, model: widget.model, search: widget.search),
    ),
  );
}

/// What the legend owns beside its model: the popover's portal, anchor and fade, its open and close delays, and the
/// chip's hover and focus. It notifies where the legend used to rebuild.
class _LegendControl extends ChangeNotifier {
  _LegendControl({required TickerProvider vsync}) : fade = AnimationController(vsync: vsync) {
    fade.addStatusListener(_fadeStatus);
  }

  /// Shows the popover.
  final portal = OverlayPortalController();

  /// Ties the popover to the chip.
  final link = LayerLink();

  /// The popover's fade.
  final AnimationController fade;

  /// Whether the pointer is over the chip.
  var hover = false;

  /// Whether focus is on the chip.
  var focused = false;

  ZsMotion _motion = ZsMotion.full;
  Timer? _timer;
  var _hovered = 0;
  var _disposed = false;

  bool get _wanted => _hovered > 0 || focused;

  /// Takes the durations of [motion].
  void start(ZsMotion motion) {
    _motion = motion;
    fade
      ..duration = motion.durPop
      ..reverseDuration = motion.durExit;
  }

  /// The layout lost its gaps: nothing may open or stay open (the chip and its regions are gone).
  void gone() {
    if (_timer != null || portal.isShowing || _hovered > 0 || focused) {
      _reset();
    }
  }

  /// The chip's focus changed.
  void focusChanged(bool value) {
    focused = value;
    notifyListeners();
    _sync();
  }

  /// The pointer entered the chip.
  void chipEntered(PointerEnterEvent _) {
    hover = true;
    notifyListeners();
    _enter();
  }

  /// The pointer left the chip.
  void chipExited(PointerExitEvent _) {
    hover = false;
    notifyListeners();
    _leave();
  }

  /// The pointer entered the popover.
  void popoverEntered(PointerEnterEvent _) => _enter();

  /// The pointer left the popover.
  void popoverExited(PointerExitEvent _) => _leave();

  /// The chip's activation (VoiceOver, Enter, Space): opens the popover at once, or closes an open one.
  void activate() {
    _timer?.cancel();
    _timer = null;
    if (portal.isShowing && fade.status != AnimationStatus.reverse) {
      fade.reverse();
    } else {
      portal.show();
      fade.forward();
    }
  }

  /// Enter, numpad Enter and Space activate the chip; with ⌃ held they pass on.
  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    // AppKit turns an unhandled ⌃↩ into its context-menu command.
    if (event is KeyDownEvent &&
        !HardwareKeyboard.instance.isControlPressed &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      activate();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// "Show `all()`" through [search], else through [model]'s revset.
  void showAll({required GraphSearchController? search, required GraphViewModel model}) {
    _timer?.cancel();
    // The popover goes at once; the pointer left it with it.
    _hovered = 0;
    fade.reverse(from: 0);
    if (search != null) {
      search.showAll();
    } else {
      model.setRevset('all()'); // l10n-ignore: jj revset
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    fade.dispose();
    super.dispose();
  }

  void _fadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && portal.isShowing) {
      portal.hide();
    }
  }

  void _sync() {
    _timer?.cancel();
    if (_wanted) {
      if (!portal.isShowing || fade.status == AnimationStatus.reverse) {
        _timer = Timer(_motion.delayCallout, () {
          if (!_disposed && _wanted) {
            portal.show();
            fade.forward();
          }
        });
      }
    } else if (portal.isShowing) {
      _timer = Timer(_motion.delayCalloutOut, () {
        if (!_disposed && !_wanted) {
          fade.reverse();
        }
      });
    }
  }

  void _enter() {
    _hovered++;
    _sync();
  }

  void _leave() {
    _hovered = _hovered > 0 ? _hovered - 1 : 0;
    _sync();
  }

  void _reset() {
    _timer?.cancel();
    _timer = null;
    _hovered = 0;
    hover = false;
    // The chip's Focus is unmounted with it and reports no focus loss.
    focused = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && portal.isShowing) {
        fade.value = 0;
        portal.hide();
      }
    });
  }
}

/// The chip and its popover for the gaps of [model]'s layout; nothing while it has none.
class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.control, required this.model, required this.search});

  final _LegendControl control;
  final GraphViewModel model;
  final GraphSearchController? search;

  @override
  Widget build(BuildContext context) {
    final GraphLayout? layout = model.layout;
    final ({int dashed, int ends}) counts = layout == null
        ? (dashed: 0, ends: 0)
        : (_counts[layout] ??= graphGapCounts(layout));
    final int n = counts.dashed + counts.ends;
    if (n == 0) {
      control.gone();
      return const SizedBox.shrink();
    }
    final ZsColors colors = ZsColors.of(context);
    final String label = context.l10n.gapCount(n);
    final Color ink = control.hover || control.focused ? colors.textMuted : colors.textFaint;
    return OverlayPortal(
      controller: control.portal,
      overlayChildBuilder: (overlay) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: control.link,
          targetAnchor: Alignment.bottomLeft,
          offset: Offset(_shift(context, overlay), 6),
          child: MouseRegion(
            onEnter: control.popoverEntered,
            onExit: control.popoverExited,
            child: FadeTransition(
              opacity: control.fade,
              child: _LegendPopover(
                counts: counts,
                onShowAll: () => control.showAll(search: search, model: model),
              ),
            ),
          ),
        ),
      ),
      child: _LegendTarget(control: control, label: label, ink: ink),
    );
  }
}

/// The chip itself: the popover's anchor, focusable and hoverable, its glyph and [label] in [ink].
class _LegendTarget extends StatelessWidget {
  const _LegendTarget({required this.control, required this.label, required this.ink});

  final _LegendControl control;
  final String label;
  final Color ink;

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: control.link,
    child: Focus(
      onKeyEvent: control.onKey,
      onFocusChange: control.focusChanged,
      child: MouseRegion(
        onEnter: control.chipEntered,
        onExit: control.chipExited,
        child: Semantics(
          button: true,
          label: label,
          identifier: 'graph-gap-legend',
          onTap: control.activate,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(7, 0, 9, 0),
            child: SizedBox(
              height: 28,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: <Widget>[
                  CustomPaint(
                    size: const Size(12, 18),
                    painter: _LegendGlyph(_LegendKind.dashed, line: ZsColors.of(context).edge, cut: ink),
                  ),
                  Text(
                    label,
                    style: ZsType.code.copyWith(fontSize: ZsType.fsSm, height: 1, color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The popover's shift left of the [chip]'s left edge that keeps it 8 inside the window's right edge, like View
/// options (the left and bottom edges cannot be reached: the chip is not built at or below 1040 px).
double _shift(BuildContext chip, BuildContext overlay) {
  final RenderObject? box = chip.findRenderObject();
  if (box is! RenderBox || !box.hasSize) {
    return 0;
  }
  // In the overlay's units, as its width is (a zoomed window scales global positions).
  final double right = box.localToGlobal(Offset.zero, ancestor: overlay.findRenderObject()).dx + graphGapLegendWidth;
  return math.min(0, MediaQuery.sizeOf(overlay).width - 8 - right);
}

class _LegendPopover extends StatelessWidget {
  const _LegendPopover({required this.counts, required this.onShowAll});

  final ({int dashed, int ends}) counts;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final TextStyle text = ZsType.meta.copyWith(fontSize: ZsType.fsMd, color: colors.textDim);
    final TextStyle name = text.copyWith(
      color: colors.text,
      fontWeight: FontWeight.w500,
      fontVariations: const <FontVariation>[FontVariation.weight(500)],
    );
    return SizedBox(
      width: graphGapLegendWidth,
      child: ZsMenuMaterial(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: <Widget>[
            const _LegendTitle(),
            _LegendRow(
              kind: _LegendKind.solid,
              title: strings.gapLegendSolid,
              what: strings.gapLegendSolidText,
              times: null,
              text: text,
              name: name,
            ),
            _LegendRow(
              kind: _LegendKind.dashed,
              title: strings.gapLegendDashed,
              what: strings.gapLegendDashedText,
              times: counts.dashed,
              text: text,
              name: name,
            ),
            _LegendRow(
              kind: _LegendKind.end,
              title: strings.gapLegendEnd,
              what: strings.gapLegendEndText,
              times: counts.ends,
              text: text,
              name: name,
            ),
            Text(strings.gapLegendNote, style: text),
            _LegendShowAll(onShowAll: onShowAll),
          ],
        ),
      ),
    );
  }
}

/// The legend's "Show in `all()`".
class _LegendShowAll extends StatelessWidget {
  const _LegendShowAll({required this.onShowAll});

  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ZsButton(
        label: strings.gapLegendShow('all()'), // l10n-ignore: jj revset
        onPressed: onShowAll,
        identifier: 'graph-gap-legend-show-all',
      ),
    );
  }
}

/// The legend popover's title.
class _LegendTitle extends StatelessWidget {
  const _LegendTitle();

  @override
  Widget build(BuildContext context) => Text(
    context.l10n.gapLegendTitle,
    style: ZsType.cardSubject.copyWith(
      fontSize: ZsType.fsBase,
      fontWeight: FontWeight.w600,
      fontVariations: const <FontVariation>[FontVariation.weight(600)],
      color: ZsColors.of(context).text,
    ),
  );
}

/// One legend row: [kind]'s glyph, then [title] — [what], and how many [times] the graph shows it when it does.
class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.kind,
    required this.title,
    required this.what,
    required this.times,
    required this.text,
    required this.name,
  });

  final _LegendKind kind;
  final String title;
  final String what;
  final int? times;
  final TextStyle text;
  final TextStyle name;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final int? times = this.times;
    return Row(
      spacing: 10,
      children: <Widget>[
        CustomPaint(
          size: const Size(22, 22),
          painter: _LegendGlyph(kind, line: colors.edge, cut: colors.textFaint),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: text,
              children: <InlineSpan>[
                TextSpan(text: title, style: name),
                TextSpan(text: ' — $what'), // l10n-ignore: a separator
                if (times != null && times > 0)
                  TextSpan(
                    text: ' · ${context.l10n.gapLegendTimes(times)}', // l10n-ignore: a separator
                    style: text.copyWith(fontSize: ZsType.fsSm),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _LegendKind { solid, dashed, end }

/// The legend's glyphs (design/graph-gaps.jsx:131-142), scaled to their box: a solid line; a dashed line with the
/// `//`; an end stub.
class _LegendGlyph extends CustomPainter {
  _LegendGlyph(this.kind, {required this.line, required this.cut});

  final _LegendKind kind;
  final Color line;
  final Color cut;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = line;
    final double x = size.width / 2;
    final double h = size.height;
    switch (kind) {
      case _LegendKind.solid:
        canvas.drawLine(Offset(x, 1), Offset(x, h - 1), paint);
      case _LegendKind.dashed:
        for (var y = 1.0; y < h / 2 - 5; y += 8) {
          canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
        }
        for (double y = h / 2 + 5; y < h - 1; y += 8) {
          canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
        }
        graphPaintGapCuts(canvas, Offset(x, h / 2), cut);
      case _LegendKind.end:
        canvas
          ..drawLine(Offset(x, 2), Offset(x, 5), paint)
          ..drawLine(Offset(x, 10), Offset(x, 11), paint);
        graphPaintGapCuts(canvas, Offset(x, 15), cut);
    }
  }

  @override
  bool shouldRepaint(_LegendGlyph oldDelegate) =>
      kind != oldDelegate.kind || line != oldDelegate.line || cut != oldDelegate.cut;
}
