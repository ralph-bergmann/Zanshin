// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart' show PointerExitEvent;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_card.dart';
import 'graph_content.dart';
import 'graph_layout.dart';
import 'graph_peek.dart';

/// A stack list row's height (Claude's proposal for the design's open point on large stacks).
const double graphStackRowHeight = 28;

/// The stack list shows at most this many rows; beyond, it scrolls.
const graphStackMaxRows = 8;

/// How long a row rests under the pointer before its member's callout opens.
const graphStackRowRest = Duration(milliseconds: 180);

// The gap between the card and the list, and the list's padding (DS ui_kits/desktop/kit.css:21-25).
const double _gap = 12;
const double _pad = 5;

/// The stack list (Story 10.17 item 2; DS ui_kits/desktop/kit.css:20-25) of the stack node [node], laid out over the
/// whole canvas: below [card] with a 12 px gap, above it when it does not fit above [area]'s bottom; clamp(card width,
/// 280, 380) wide, its x clamped into [area]; on the one menu material. Its rows, newest first, show each member's id
/// (jj's prefix bold, max(prefix, 8)), subject and relative date; then the hint "Click to expand N changes". At most
/// [graphStackMaxRows] rows show; beyond, the list scrolls and builds only the visible rows. A row resting
/// [graphStackRowRest] opens its member's [GraphPeek] beside it ([graphPeekPosition], flipping left).
///
/// Moving card → list → callout keeps the hover ([GraphCardController.holdHover]); leaving them starts the card's
/// leave. It enters with a fade on `--dur-pop` and leaves ([closing]) with a fade and a 4 px drift back toward the card
/// × `--motion` on `--dur-exit-lg` / `--ease-exit`. Not announced, as the peek.
// WHY: Flutter needs a State for the list's AnimationController (vsync) and its ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class GraphStackPopover extends StatefulWidget {
  /// The list of [node] in [layout], at [card] (viewport coordinates) inside [area].
  const GraphStackPopover({
    required this.layout,
    required this.node,
    required this.card,
    required this.area,
    required this.controller,
    required this.closing,
    this.content,
    super.key,
  });

  /// The layout [node] belongs to.
  final GraphLayout layout;

  /// The stack node.
  final int node;

  /// The stack card's rect.
  final Rect card;

  /// The unobscured area.
  final Rect area;

  /// The graph's card controller.
  final GraphCardController controller;

  /// Whether it is leaving.
  final bool closing;

  /// The content cache; null shows the layout's own content.
  final GraphContent? content;

  @override
  State<GraphStackPopover> createState() => _GraphStackPopoverState();
}

class _GraphStackPopoverState extends State<GraphStackPopover> with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this);
  final _scroll = ScrollController();
  late final _rows = _RowRest(closing: widget.closing);
  ZsMotion _tokens = ZsMotion.full;
  var _started = false;

  /// The list's fade. Made anew on every dependency change (which may bring new tokens) and when the direction changes,
  /// so its curve follows the direction the motion turns to at once (a kept curve would finish the old direction first).
  CurvedAnimation? _fade;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tokens = ZsMotion.of(context);
    _motion
      ..duration = _tokens.durPop
      ..reverseDuration = _tokens.durExitLg;
    if (!_started) {
      _started = true;
      _motion.forward();
    }
    _fade?.dispose();
    _fade = CurvedAnimation(parent: _motion, curve: _tokens.easeGlide, reverseCurve: _tokens.easeExit.flipped);
  }

  @override
  void didUpdateWidget(GraphStackPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    _rows.closing = widget.closing;
    if (widget.closing != oldWidget.closing) {
      if (widget.closing) {
        _rows.cancel();
        _motion.reverse();
      } else {
        _motion.forward();
      }
      _fade?.dispose();
      _fade = CurvedAnimation(parent: _motion, curve: _tokens.easeGlide, reverseCurve: _tokens.easeExit.flipped);
    }
  }

  @override
  void dispose() {
    _fade?.dispose();
    _rows.dispose();
    _motion.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _rows,
    builder: (context, _) =>
        _PopoverBody(popover: widget, rows: _rows, scroll: _scroll, motion: _motion, fade: _fade!, tokens: _tokens),
  );
}

/// The row under the pointer that opens its member's callout once it has rested [graphStackRowRest]; it notifies
/// when the callout's row changes.
class _RowRest extends ChangeNotifier {
  _RowRest({required this.closing});

  /// Whether the list is leaving: no callout opens then.
  bool closing;

  /// The row whose member's callout shows.
  int? callout;

  Timer? _timer;
  var _disposed = false;

  /// The pointer entered [row].
  void enter(int row) {
    _timer?.cancel();
    _timer = Timer(graphStackRowRest, () {
      if (!_disposed && !closing) {
        callout = row;
        notifyListeners();
      }
    });
  }

  /// The pointer left a row.
  void exit(PointerExitEvent _) => cancel();

  /// Stops a rest still running.
  void cancel() => _timer?.cancel();

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// The list and its member's callout, laid out by [_PopoverLayout].
class _PopoverBody extends StatelessWidget {
  const _PopoverBody({
    required this.popover,
    required this.rows,
    required this.scroll,
    required this.motion,
    required this.fade,
    required this.tokens,
  });

  final GraphStackPopover popover;
  final _RowRest rows;
  final ScrollController scroll;
  final AnimationController motion;
  final Animation<double> fade;
  final ZsMotion tokens;

  @override
  Widget build(BuildContext context) {
    final GraphLayout layout = popover.layout;
    final List<int> members = layout.runMembersOf(layout.runOf(popover.node)!);
    // A row at the density (DS components/density.css: a fixed height gains the step).
    final double rowHeight = graphStackRowHeight + ZsMetrics.of(context).rowStep;
    final int? callout = rows.callout;
    final int? calloutMember = callout != null && callout < members.length
        ? members[members.length - 1 - callout]
        : null;
    return ExcludeSemantics(
      child: IgnorePointer(
        ignoring: popover.closing,
        // Clips a member peek parked past the corner when no side fits.
        child: ClipRect(
          child: CustomMultiChildLayout(
            delegate: _PopoverLayout(
              card: popover.card,
              area: popover.area,
              row: callout,
              rowHeight: rowHeight,
              scroll: scroll,
              motion: motion,
              closing: popover.closing,
              factor: tokens.motion,
            ),
            children: <Widget>[
              LayoutId(
                id: _Part.list,
                child: FadeTransition(
                  opacity: fade,
                  child: _StackList(
                    popover: popover,
                    rows: rows,
                    scroll: scroll,
                    members: members,
                    rowHeight: rowHeight,
                  ),
                ),
              ),
              if (calloutMember != null)
                LayoutId(
                  id: _Part.callout,
                  child: _StackCallout(popover: popover, member: calloutMember, motion: motion),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The member list, newest on top, with its hint line.
class _StackList extends StatelessWidget {
  const _StackList({
    required this.popover,
    required this.rows,
    required this.scroll,
    required this.members,
    required this.rowHeight,
  });

  final GraphStackPopover popover;
  final _RowRest rows;
  final ScrollController scroll;
  final List<int> members;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final GraphLayout layout = popover.layout;
    final GraphCardController cards = popover.controller;
    final ValueNotifier<int> now = cards.now;
    final String key = layout.keyOf(popover.node);
    return MouseRegion(
      onEnter: (_) => cards.holdHover(),
      onExit: (_) => cards.leave(key),
      child: ZsMenuMaterial(
        padding: const EdgeInsets.all(_pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: math.min(members.length, graphStackMaxRows) * rowHeight,
              child: ListView.builder(
                controller: scroll,
                padding: EdgeInsets.zero,
                itemExtent: rowHeight,
                itemCount: members.length,
                itemBuilder: (context, row) {
                  final int member = members[members.length - 1 - row];
                  return MouseRegion(
                    key: ValueKey<String>('graph-stack-row-${layout.keyOf(member)}'),
                    onEnter: (_) => rows.enter(row),
                    onExit: rows.exit,
                    child: _StackRow(
                      data: GraphCardData.of(layout, member, content: popover.content),
                      nowMs: now.value,
                    ),
                  );
                },
              ),
            ),
            _StackHint(count: members.length),
          ],
        ),
      ),
    );
  }
}

/// The peek of the member the pointer rests on, fading in with [motion].
class _StackCallout extends StatelessWidget {
  const _StackCallout({required this.popover, required this.member, required this.motion});

  final GraphStackPopover popover;
  final int member;
  final Animation<double> motion;

  @override
  Widget build(BuildContext context) {
    final GraphLayout layout = popover.layout;
    final GraphCardController cards = popover.controller;
    final String key = layout.keyOf(popover.node);
    return FadeTransition(
      opacity: motion,
      child: MouseRegion(
        onEnter: (_) => cards.holdHover(),
        onExit: (_) => cards.leave(key),
        child: GraphPeek(
          key: ValueKey<String>('graph-stack-callout-${layout.keyOf(member)}'),
          data: GraphCardData.of(layout, member, content: popover.content),
          nowMs: cards.now.value,
          operationId: layout.operationId,
        ),
      ),
    );
  }
}

enum _Part { list, callout }

class _PopoverLayout extends MultiChildLayoutDelegate {
  _PopoverLayout({
    required this.card,
    required this.area,
    required this.row,
    required this.rowHeight,
    required this.scroll,
    required this.motion,
    required this.closing,
    required this.factor,
  }) : super(relayout: Listenable.merge(<Listenable>[motion, scroll]));

  final Rect card;
  final Rect area;
  final int? row;
  final double rowHeight;
  final ScrollController scroll;
  final Animation<double> motion;
  final bool closing;
  final double factor;

  @override
  void performLayout(Size size) {
    final double width = clampDouble(card.width, 280, 380);
    final Size list = layoutChild(_Part.list, BoxConstraints(minWidth: width, maxWidth: width, maxHeight: size.height));
    final bool below = card.bottom + _gap + list.height <= area.bottom;
    // Fitting neither side, it stays at the area's top.
    final double y = below ? card.bottom + _gap : math.max(area.top, card.top - _gap - list.height);
    final double x = clampDouble(card.left, area.left, math.max(area.left, area.right - width));
    // The drift on leaving points back at the card.
    final double drift = closing ? (below ? -4 : 4) * factor * (1 - motion.value) : 0;
    positionChild(_Part.list, Offset(x, y + drift));
    final int? row = this.row;
    if (row != null && hasChild(_Part.callout)) {
      final double offset = scroll.hasClients ? scroll.offset : 0;
      final rowRect = Rect.fromLTWH(x, y + _pad + 1 + row * rowHeight - offset, width, rowHeight);
      final Size peek = layoutChild(_Part.callout, BoxConstraints.loose(size));
      // No side fits: past the layout's corner, where the ClipRect around it hides it and nothing hit-tests it.
      positionChild(_Part.callout, graphPeekPosition(rowRect, peek, area) ?? Offset(size.width, size.height));
    }
  }

  @override
  bool shouldRelayout(_PopoverLayout oldDelegate) =>
      card != oldDelegate.card ||
      area != oldDelegate.area ||
      row != oldDelegate.row ||
      rowHeight != oldDelegate.rowHeight ||
      closing != oldDelegate.closing ||
      factor != oldDelegate.factor;
}

/// One member row (kit.css:22-24): id, subject, relative date.
class _StackRow extends StatelessWidget {
  const _StackRow({required this.data, required this.nowMs});

  final GraphCardData data;
  final int nowMs;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String changeId = data.changeId;
    final int idLength = changeId.length;
    final int prefix = data.prefixLength.clamp(0, idLength);
    final int shown = math.max(prefix, 8).clamp(0, idLength);
    final GraphCommitContent? content = data.content;
    final bool noDescription = content != null && content.subject.isEmpty;
    final TextStyle text = ZsType.control.copyWith(fontSize: ZsType.fsMd, color: colors.text);
    final int? ts = data.timestampMs;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        spacing: 10,
        children: <Widget>[
          _StackRowId(data: data, prefix: prefix, shown: shown),
          Expanded(
            child: content == null
                ? const SizedBox.shrink()
                : Text(
                    noDescription ? '(no description set)' : content.subject, // l10n-ignore: jj's text
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: noDescription ? text.copyWith(fontStyle: FontStyle.italic, color: colors.textDim) : text,
                  ),
          ),
          if (ts != null)
            Text(
              graphRelativeDate(strings, ts, nowMs: nowMs, utcOffsetMinutes: data.utcOffsetMinutes),
              style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textFaint),
            ),
        ],
      ),
    );
  }
}

/// A member row's change id: the bold unique prefix, the rest up to [shown] and the offset.
class _StackRowId extends StatelessWidget {
  const _StackRowId({required this.data, required this.prefix, required this.shown});

  final GraphCardData data;
  final int prefix;
  final int shown;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String changeId = data.changeId;
    return Text.rich(
      TextSpan(
        style: ZsType.id.copyWith(color: colors.textFaint),
        children: <InlineSpan>[
          TextSpan(
            text: changeId.substring(0, prefix),
            style: ZsType.id.copyWith(
              fontWeight: FontWeight.w700,
              fontVariations: const <FontVariation>[FontVariation.weight(700)],
              color: colors.text,
            ),
          ),
          TextSpan(text: changeId.substring(prefix, shown)),
          if (data.changeOffset != null) TextSpan(text: '/${data.changeOffset}'),
        ],
      ),
    );
  }
}

/// The list's last line (kit.css:25).
class _StackHint extends StatelessWidget {
  const _StackHint({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 3),
          child: Text(
            context.l10n.stackExpandHint(count),
            style: ZsType.meta.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
          ),
        ),
      ),
    );
  }
}
