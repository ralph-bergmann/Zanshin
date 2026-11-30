// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_drag.dart';

/// The drop menu's width (DS components/menus/menus.css:6, the menu's 250–320; the commands carry two short ids).
const double graphDropMenuWidth = 320;

/// The gap between the menu and its card (Story 10.10).
const double graphDropMenuGap = 12;

const double _pad = 5;
const double _rowH = 28;
const double _rowGap = 1;
const double _sepH = 9;
const double _footerH = 30;

/// The drop menu's geometry for [rows] (Story 10.10): its size, each row's rect and the footer's, top-down; [above]
/// runs the list bottom-up (the default row nearest the card below it); the footer sits on the card's side, under the
/// list above the card and over it below the card (DS components/menus/DropMenu.jsx). Each row gains the density's
/// [rowStep] (`ZsMetrics.rowStep`, DS density.css .zs-drop-item).
({Size size, List<Rect> rows, Rect footer}) graphDropMenuGeometry(
  List<GraphDropRow> rows, {
  required bool above,
  required double rowStep,
}) {
  const double inner = graphDropMenuWidth - 2 * _pad;
  final double rowH = _rowH + rowStep;
  // Top-down in list order: each row's height and whether a hairline comes before it.
  final order = List<int>.generate(rows.length, (k) => above ? rows.length - 1 - k : k);
  final rects = List<Rect>.filled(rows.length, Rect.zero);
  double y = _pad;
  Rect footer = Rect.zero;
  if (!above) {
    footer = Rect.fromLTWH(_pad, y, inner, _footerH);
    y += _footerH;
  }
  for (var k = 0; k < order.length; k++) {
    final int i = order[k];
    if (k > 0 && rows[order[k - 1]].group != rows[i].group) {
      y += _sepH;
    } else if (k > 0) {
      y += _rowGap;
    }
    rects[i] = Rect.fromLTWH(_pad, y, inner, rowH);
    y += rowH;
  }
  if (above) {
    footer = Rect.fromLTWH(_pad, y, inner, _footerH);
    y += _footerH;
  }
  return (size: Size(graphDropMenuWidth, y + _pad), rows: rects, footer: footer);
}

/// Where the drop menu goes for [card] (viewport coordinates) inside [area] (the unobscured part): 12 px above the
/// card when it fits under the area's top, else 12 px below (its top clamped so it stays inside the area's bottom, never
/// above its top); centred on the card and clamped into the area.
({Offset topLeft, bool above}) graphDropMenuPlacement(Rect card, Size menu, Rect area) {
  final bool above = card.top - graphDropMenuGap - menu.height >= area.top;
  final double below = card.bottom + graphDropMenuGap;
  final double top = above
      ? card.top - graphDropMenuGap - menu.height
      : clampDouble(below, area.top, math.max(area.top, area.bottom - menu.height));
  final double maxLeft = math.max(area.left, area.right - menu.width);
  final double left = clampDouble(card.center.dx - menu.width / 2, area.left, maxLeft);
  return (topLeft: Offset(left, top), above: above);
}

/// The drop menu (Story 10.10; DS components/menus/DropMenu.prompt.md): on the menu material, each row its glyph, its
/// label and its short verb in mono, hairlines between groups, the highlighted row's full command in the footer. The
/// highlight is solid `--accent` with `--accent-ink`. The pointer is the drag's, so the canvas highlights by geometry.
/// It fades in (its scale × `--motion`).
// WHY: Flutter needs a State for the fade's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class GraphDropMenu extends StatefulWidget {
  /// A menu of [rows].
  const GraphDropMenu({
    required this.rows,
    required this.highlight,
    required this.above,
    super.key,
  });

  /// The Available rows.
  final List<GraphDropRow> rows;

  /// The highlighted row.
  final int highlight;

  /// Whether it opens above the card (the list runs bottom-up).
  final bool above;

  @override
  State<GraphDropMenu> createState() => _GraphDropMenuState();
}

class _GraphDropMenuState extends State<GraphDropMenu> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _fade.duration = motion.durMenu;
    if (!_fade.isAnimating && _fade.value == 0) {
      _fade.forward();
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsMotion motion = ZsMotion.of(context);
    final metrics = ZsMetrics.of(context);
    final List<GraphDropRow> rows = widget.rows;
    final ({Size size, List<Rect> rows, Rect footer}) geometry = graphDropMenuGeometry(
      rows,
      above: widget.above,
      rowStep: metrics.rowStep,
    );
    final int hi = widget.highlight.clamp(0, math.max(0, rows.length - 1));
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      children.add(
        Positioned.fromRect(
          rect: geometry.rows[i],
          child: _DropRowCell(row: rows[i], on: i == hi),
        ),
      );
    }
    final GraphDropRow? shown = rows.isEmpty ? null : rows[hi];
    final Rect footer = geometry.footer;
    children.add(
      Positioned.fromRect(
        rect: footer,
        child: _DropFooter(command: shown?.command ?? '', above: widget.above),
      ),
    );
    return Semantics(
      identifier: 'graph-drop-menu',
      label: strings.dropMenuLabel,
      liveRegion: true,
      container: true,
      child: _DropMenuFade(
        fade: _fade,
        motion: motion,
        above: widget.above,
        child: SizedBox.fromSize(
          size: geometry.size,
          child: ZsMenuMaterial(child: Stack(children: children)),
        ),
      ),
    );
  }
}

/// [child] fading and growing in with [fade], from the side that faces the card.
class _DropMenuFade extends StatelessWidget {
  const _DropMenuFade({required this.fade, required this.motion, required this.above, required this.child});

  final Animation<double> fade;
  final ZsMotion motion;
  final bool above;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: fade,
    builder: (context, child) {
      final double t = motion.easeGlide.transform(fade.value);
      // Through ZsFade, not an Opacity: the glass keeps its blur while it fades.
      return ZsFade(
        opacity: t.clamp(0, 1),
        child: Transform.scale(
          scale: 1 - .03 * motion.motion * (1 - t),
          alignment: above ? Alignment.bottomCenter : Alignment.topCenter,
          child: child,
        ),
      );
    },
    child: child,
  );
}

/// One drop row: its glyph, its label and its short verb in mono, solid `--accent` while [on].
class _DropRowCell extends StatelessWidget {
  const _DropRowCell({required this.row, required this.on});

  final GraphDropRow row;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final Color ink = on ? colors.accentInk : colors.text;
    final Color side = on ? colors.accentInk : colors.textDim;
    return Semantics(
      identifier: 'graph-drop-${row.kind.name}',
      selected: on,
      button: true,
      label: row.label(strings),
      hint: row.command,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: on ? colors.accent : const Color(0x00000000),
          borderRadius: BorderRadius.circular(metrics.radiusMd),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            spacing: 10,
            children: <Widget>[
              ZanshinIcon(row.glyph, size: ZsIconSize.md, color: on ? colors.accentInk : colors.textMuted),
              Expanded(
                child: Text(
                  row.label(strings),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ZsType.control.copyWith(color: ink),
                ),
              ),
              Text(
                row.short,
                style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: side),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The footer with the highlighted row's full [command], ruled off on the list's side.
class _DropFooter extends StatelessWidget {
  const _DropFooter({required this.command, required this.above});

  final String command;
  final bool above;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: above
            ? Border(top: BorderSide(color: colors.border))
            : Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            command,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textMuted),
          ),
        ),
      ),
    );
  }
}
