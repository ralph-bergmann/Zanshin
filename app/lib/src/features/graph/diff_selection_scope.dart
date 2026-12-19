// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, clampDouble, listEquals;
import 'package:flutter/gestures.dart' show HitTestEntry;
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        ClearSelectionEvent,
        RenderMetaData,
        SelectParagraphSelectionEvent,
        SelectWordSelectionEvent,
        Selectable,
        SelectedContent,
        SelectionEdgeUpdateEvent,
        SelectionEvent,
        SelectionEventType,
        SelectionGeometry,
        SelectionRegistrar,
        SelectionResult,
        SelectionStatus;
import 'package:flutter/widgets.dart';

import 'diff_change_row_selection.dart' show DiffRowContent, diffRowsText;
import 'diff_text_lead.dart';

/// The diff's text selection between the `SelectionArea` and the diff's scroll views (Story 10.52): a
/// [SelectionContainer] whose delegate takes the lines below a `DiffSelectionContent` directly, so the scroll views'
/// own selection handlers never run, and auto-scrolls [controllers] while a selection drag is held past an edge.
///
/// Why: Flutter's scroll selection delegate adds the scroll offset in local units and takes it off again in global
/// ones (`scrollable.dart` `_ScrollableSelectionContainerDelegate`); under the window zoom's scale k a drag then lands
/// (k − 1) × the offset below the pointer. Here every line maps the pointer through its own live transform, and the
/// two selection edges are kept in the content's coordinates, so a scroll moves them with the lines.
// WHY: Flutter needs a State for the selection delegate it owns.
// ignore: extra_lints/avoid_stateful_widget
class DiffSelectionScope extends StatefulWidget {
  /// The selection of the `DiffSelectionContent` below [child], auto-scrolling [controllers].
  const DiffSelectionScope({
    required this.controllers,
    required this.textScroll,
    required this.sides,
    required this.child,
    this.rightTextScroll,
    super.key,
  });

  /// The scroll positions a selection drag held past their edge scrolls; one without a client is skipped.
  final List<ScrollController> controllers;

  /// The horizontal scroll the text follows inside a content that stays in view.
  final ScrollController textScroll;

  /// Whether the texts stand on two sides (side by side): the copy keeps the side the selection started on, and a left
  /// text that runs on under the right cell yields the right half to it.
  final bool sides;

  /// The horizontal scroll the right side's texts follow when the sides scroll apart; null: they follow [textScroll].
  /// While the start side is known, a held drag does not scroll the other side.
  final ScrollController? rightTextScroll;

  /// The scroll views, with a `DiffSelectionContent` inside.
  final Widget child;

  @override
  State<DiffSelectionScope> createState() => _DiffSelectionScopeState();
}

class _DiffSelectionScopeState extends State<DiffSelectionScope> {
  final _delegate = _DiffSelectionDelegate();

  @override
  void initState() {
    super.initState();
    _delegate
      ..follow(widget.controllers)
      ..textScroll = widget.textScroll
      ..rightTextScroll = widget.rightTextScroll
      ..sides = widget.sides;
  }

  @override
  void didUpdateWidget(DiffSelectionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another text scroll or side rule is another layout: the kept edges would select other characters in its rows.
    if (widget.textScroll != oldWidget.textScroll ||
        widget.rightTextScroll != oldWidget.rightTextScroll ||
        widget.sides != oldWidget.sides) {
      context.findAncestorStateOfType<SelectableRegionState>()?.clearSelection();
    }
    _delegate
      ..follow(widget.controllers)
      ..textScroll = widget.textScroll
      ..rightTextScroll = widget.rightTextScroll
      ..sides = widget.sides;
  }

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  // The disabled container hides the registrar from the scroll views, so they build no selection handler. The pointer
  // that drives a drag goes up or is cancelled: its auto-scroll ends there, wherever it was released.
  @override
  Widget build(BuildContext context) => SelectionContainer(
    delegate: _delegate,
    child: _DiffSelectionHost(
      delegate: _delegate,
      child: Listener(
        onPointerUp: _delegate.pointerEnded,
        onPointerCancel: _delegate.pointerEnded,
        child: SelectionContainer.disabled(child: widget.child),
      ),
    ),
  );
}

/// The registrar and the content key of the [DiffSelectionScope] above [context], for a `DiffSelectionContent`, the
/// registrar of the right side's texts, and whether the selection started on the left side (null for no selection);
/// null outside a scope.
({SelectionRegistrar registrar, SelectionRegistrar right, Key content, ValueListenable<bool?> startsLeft})?
diffSelectionOf(BuildContext context) {
  final _DiffSelectionDelegate? delegate = context.dependOnInheritedWidgetOfExactType<_DiffSelectionHost>()?.delegate;
  return delegate == null
      ? null
      : (registrar: delegate, right: delegate.right, content: delegate.content, startsLeft: delegate.startsLeft);
}

/// Hands a [DiffSelectionScope]'s delegate to the `DiffSelectionContent` below it.
class _DiffSelectionHost extends InheritedWidget {
  const _DiffSelectionHost({required this.delegate, required super.child});

  final _DiffSelectionDelegate delegate;

  @override
  bool updateShouldNotify(_DiffSelectionHost oldWidget) => oldWidget.delegate != delegate;
}

/// Whether a selected fragment goes into the copy.
typedef _Kept = bool Function(Selectable selectable);

/// What an empty code line shows: an empty text registers no selectable, so a copy across it would drop the line.
/// A zero-width space keeps the line's height and width, and the copy turns it back into an empty line.
const emptyLineStandIn = '\u{200B}';

/// The scope's delegate: the lines register here; the stored edges live in the content's coordinates.
class _DiffSelectionDelegate extends StaticSelectionContainerDelegate {
  /// Flutter's own scroll selection speed (`scrollable.dart` `_kDefaultSelectToScrollVelocityScalar`).
  static const double _velocity = 30;

  /// The key of the box that moves with the lines, given to a `DiffSelectionContent`.
  final GlobalKey content = GlobalKey(debugLabel: 'diff selection content');

  final _scrollers = <ScrollableState, EdgeDraggingAutoScroller>{};

  /// Whether the start edge came down on the left side ([_onLeftSide]). Side by side, only that side shows the
  /// selection.
  final startsLeft = ValueNotifier<bool?>(null);

  /// The registrar of the right side's texts: they register here, marked as right.
  late final SelectionRegistrar right = _RightRegistrar(this);

  final _rights = <Selectable>{};

  /// The horizontal scroll the text follows inside the content.
  late ScrollController textScroll;

  /// Whether the texts stand on two sides ([DiffSelectionScope.sides]).
  var sides = false;

  /// The horizontal scroll the right side's texts follow; null: [textScroll].
  ScrollController? rightTextScroll;

  var _controllers = const <ScrollController>[];

  /// The last start and end edge in the content's coordinates, and whether it lay on the right side, x shifted by
  /// that side's text offset then, so they name the same characters at any later offset.
  ({Offset at, bool right})? _start;
  ({Offset at, bool right})? _end;

  /// Where Flutter last sent the start edge, until an event other than an edge comes or the pointer goes up: a press,
  /// which its drag sends again once it starts (`DragStartBehavior.down`).
  Offset? _pressAt;

  var _layoutScheduled = false;

  RenderBox? get _box => switch (content.currentContext?.findRenderObject()) {
    final RenderBox box when box.attached && box.hasSize => box,
    _ => null,
  };

  /// How far the left side's text (or all text) has moved left inside the content, as each cell's
  /// `DiffSideTextViewport` moves it.
  double get _textOffset => _offsetOf(textScroll);

  /// How far the right side's text has moved left inside the content.
  double get _rightOffset => rightTextScroll == null ? _textOffset : _offsetOf(rightTextScroll);

  /// Follows [controllers] when they are other ones.
  void follow(List<ScrollController> controllers) {
    if (listEquals(controllers, _controllers)) {
      return;
    }
    for (final ScrollController controller in _controllers) {
      controller.removeListener(_scrolled);
    }
    _controllers = List<ScrollController>.of(controllers);
    for (final ScrollController controller in _controllers) {
      controller.addListener(_scrolled);
    }
  }

  @override
  void updateLastSelectionEdgeLocation({required Offset globalSelectionEdgeLocation, required bool forEnd}) {
    final ({Offset at, bool right})? local = switch (_box) {
      final RenderBox box => _onSide(globalSelectionEdgeLocation, box),
      null => null,
    };
    if (forEnd) {
      _end = local;
    } else {
      _start = local;
      startsLeft.value = local == null ? null : !local.right;
    }
    super.updateLastSelectionEdgeLocation(globalSelectionEdgeLocation: globalSelectionEdgeLocation, forEnd: forEnd);
  }

  @override
  void clearInternalSelectionState() {
    _start = null;
    _end = null;
    startsLeft.value = null;
    super.clearInternalSelectionState();
  }

  @override
  void ensureChildUpdated(Selectable selectable) {
    _edgesWhereShown();
    super.ensureChildUpdated(selectable);
  }

  @override
  void didChangeSelectables() {
    _edgesWhereShown();
    super.didChangeSelectables();
  }

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    final SelectionResult result = _dispatchShown(_atPressed(event));
    if (event is ClearSelectionEvent) {
      _stopScrolling();
    }
    // Pending makes the SelectableRegion send the edge again next frame, so the selection follows the scroll.
    if (event is SelectionEdgeUpdateEvent && result != SelectionResult.pending && _autoScroll(event.globalPosition)) {
      return SelectionResult.pending;
    }
    return result;
  }

  // A word or line click goes to the text of the line under it alone: Flutter would give it to the first text whose
  // rect holds it, else to the nearest one, which beside a short or a hidden text is another line's. Beside the shown
  // part of the text, a word click selects the first or last word shown, cut where the text is hidden on that side.
  @override
  SelectionResult handleSelectWord(SelectWordSelectionEvent event) {
    final Offset click = event.globalPosition;
    final ({Selectable text, ({double from, double to}) span})? line = _lineAt(click);
    if (line == null) {
      return _selectNothing(click);
    }
    final (:Selectable text, :({double from, double to}) span) = line;
    final Rect rect = _rectOf(text);
    final double from = math.max(rect.left, span.from);
    final double to = math.min(rect.right, span.to);
    if (from >= to) {
      return _selectNothing(click);
    }
    final at = Offset(clampDouble(click.dx, from, to), _heightIn(rect, click));
    final SelectionGeometry before = text.value;
    dispatchSelectionEventToChild(text, SelectWordSelectionEvent(globalPosition: at));
    if (at.dx != click.dx && text.value != before) {
      // Straight to the text: the stored edges are still those of the selection before.
      text.dispatchSelectionEvent(
        at.dx > click.dx
            ? SelectionEdgeUpdateEvent.forStart(globalPosition: at)
            : SelectionEdgeUpdateEvent.forEnd(globalPosition: at),
      );
    }
    return _selected(text, before);
  }

  @override
  SelectionResult handleSelectParagraph(SelectParagraphSelectionEvent event) {
    final Offset click = event.globalPosition;
    final Selectable? text = _lineAt(click)?.text;
    if (text == null) {
      return _selectNothing(click);
    }
    final Rect rect = _rectOf(text);
    final at = Offset(clampDouble(click.dx, rect.left, rect.right), _heightIn(rect, click));
    final SelectionGeometry before = text.value;
    dispatchSelectionEventToChild(text, SelectParagraphSelectionEvent(globalPosition: at, absorb: event.absorb));
    return _selected(text, before);
  }

  // Every line is its own fragment, so the lines join with a line break. Side by side the two sides are different
  // code: the copy keeps the side where the selection started. Whole change rows of one block copy together, since jj
  // may split one line over several of them. Where no text is selected, as after a click, there is no copy: it would
  // only empty the clipboard. A selected empty line holds its stand-in.
  @override
  SelectedContent? getSelectedContent() {
    final _Kept? kept = _onStartSide();
    final contents = <SelectedContent>[
      for (final Selectable selectable in selectables)
        if (kept?.call(selectable) ?? true)
          if (selectable.getSelectedContent() case final SelectedContent content) content,
    ];
    return contents.every((content) => content.plainText.isEmpty)
        ? null
        : SelectedContent(plainText: _copied(contents));
  }

  // Side by side, a left line longer than its cell runs on under the right cell, clipped, and Flutter gives an edge to
  // the first text whose rect holds it. Past the left text's cell, an edge stops at the left cell's last character
  // shown while the selection keeps the left side; otherwise it lies past the left text's end, as past a short left
  // line, and the right cell's text gets it.
  @override
  SelectionResult dispatchSelectionEventToChild(Selectable selectable, SelectionEvent event) {
    final RenderBox? box = _box;
    if (event is! SelectionEdgeUpdateEvent ||
        !sides ||
        box == null ||
        !_pastLeftText(box, selectable, event.globalPosition)) {
      return super.dispatchSelectionEventToChild(selectable, event);
    }
    final Offset at = event.globalPosition;
    final Offset to =
        (event.type == SelectionEventType.endEdgeUpdate && (startsLeft.value ?? false)
            ? _leftShownEnd(box, selectable, at)
            : null) ??
        _pastEnd(selectable, at);
    return super.dispatchSelectionEventToChild(
      selectable,
      event.type == SelectionEventType.startEdgeUpdate
          ? SelectionEdgeUpdateEvent.forStart(globalPosition: to)
          : SelectionEdgeUpdateEvent.forEnd(globalPosition: to),
    );
  }

  /// The pointer that drove a drag went up or was cancelled: no auto-scroll goes on, and the next start edge at the
  /// same place comes from another press.
  void pointerEnded(PointerEvent event) {
    _pressAt = null;
    _stopScrolling();
  }

  @override
  void dispose() {
    _layoutScheduled = false;
    _stopScrolling();
    follow(const <ScrollController>[]);
    super.dispose();
    startsLeft.dispose();
  }

  /// Side by side, whether a fragment sits on the side where the selection started; null otherwise. A right text starts
  /// past the content's middle, a left one before it, wherever the text has scrolled. The press decides the side.
  _Kept? _onStartSide() {
    final RenderBox? box = _box;
    final int start = currentSelectionStartIndex;
    if (!sides || box == null || start < 0 || start >= selectables.length) {
      return null;
    }
    final double middle = box.size.width / 2;
    bool left(Selectable selectable) => _textStart(box, selectable) < middle;
    final bool startLeft = startsLeft.value ?? left(selectables[start]);
    return (selectable) => left(selectable) == startLeft;
  }

  /// Whether [global] lies on the left side: in a cell that starts left of the content's middle, else left of the
  /// middle; null without a content. The part gutter moves the cells' meeting point right of the middle.
  bool? _onLeftSide(Offset global) {
    final RenderBox? box = _box;
    if (box == null) {
      return null;
    }
    final double middle = box.size.width / 2;
    final RenderMetaData? cell = _leadAt(box, global)?.target;
    return box.globalToLocal(cell == null ? global : cell.localToGlobal(Offset.zero)).dx < middle;
  }

  /// Where [selectable]'s text starts in the content, wherever the text has scrolled.
  double _textStart(RenderBox box, Selectable selectable) =>
      box.globalToLocal(MatrixUtils.transformPoint(selectable.getTransformTo(null), Offset.zero)).dx +
      (_rights.contains(selectable) ? _rightOffset : _textOffset);

  /// [global] in [box], on its side ([_onLeftSide]), shifted by that side's text offset.
  ({Offset at, bool right}) _onSide(Offset global, RenderBox box) {
    final right = _onLeftSide(global) == false;
    return (at: box.globalToLocal(global).translate(right ? _rightOffset : _textOffset, 0), right: right);
  }

  /// Where [box] shows [edge] now.
  Offset _shown(RenderBox box, ({Offset at, bool right}) edge) =>
      box.localToGlobal(edge.at.translate(-(edge.right ? _rightOffset : _textOffset), 0));

  /// [event]; a start edge at the press's place again, sent when the drag starts, moves to where the character pressed
  /// shows now: the text may have scrolled under the pointer held still.
  SelectionEvent _atPressed(SelectionEvent event) {
    if (event is! SelectionEdgeUpdateEvent) {
      _pressAt = null;
      return event;
    }
    if (event.type != SelectionEventType.startEdgeUpdate) {
      return event;
    }
    final again = event.globalPosition == _pressAt;
    _pressAt = event.globalPosition;
    final RenderBox? box = _box;
    final ({Offset at, bool right})? start = _start;
    if (!again || box == null || start == null) {
      return event;
    }
    final Offset shown = _shown(box, start);
    // Moved out of view, the character pressed gives way to the nearest one its cell shows: the start keeps its side.
    final ({double from, double to})? span = _spanAt(Offset(event.globalPosition.dx, shown.dy));
    return SelectionEdgeUpdateEvent.forStart(
      globalPosition: span == null ? shown : Offset(clampDouble(shown.dx, span.from, span.to), shown.dy),
      granularity: event.granularity,
    );
  }

  /// How far the text on [scroll] has moved left inside the content; negative while the scroll is past its left end.
  double _offsetOf(ScrollController? scroll) => switch (scroll) {
    final ScrollController scroll when scroll.hasClients => scroll.offset,
    _ => 0,
  };

  /// Side by side, whether [global] lies right of the middle, off the cell of [selectable]'s left text: on the right
  /// cell or an empty one. A conflict header's one cell spans the middle, so its text keeps the edge.
  bool _pastLeftText(RenderBox box, Selectable selectable, Offset global) {
    final double middle = box.size.width / 2;
    final double start = _textStart(box, selectable);
    if (start >= middle || box.globalToLocal(global).dx < middle) {
      return false;
    }
    final RenderMetaData? cell = _leadAt(box, global)?.target;
    return cell == null || box.globalToLocal(cell.localToGlobal(Offset.zero)).dx > start;
  }

  /// At [at]'s height, the right edge of the span where the left cell around [selectable]'s text shows it; null on no
  /// left cell there.
  Offset? _leftShownEnd(RenderBox box, Selectable selectable, Offset at) {
    final double start = box.localToGlobal(Offset(_textStart(box, selectable), 0)).dx;
    if (_leadAt(box, Offset(start, at.dy)) case (:final RenderMetaData target, :final DiffTextLead lead)) {
      return Offset(target.localToGlobal(Offset(target.size.width - lead.trailing, 0)).dx, at.dy);
    }
    return null;
  }

  /// At [at]'s height, just right of [selectable]'s text.
  Offset _pastEnd(Selectable selectable, Offset at) => Offset(_rectOf(selectable).right + 1, at.dy);

  /// [selectable]'s text in global coordinates, its hidden part included.
  Rect _rectOf(Selectable selectable) => MatrixUtils.transformRect(
    selectable.getTransformTo(null),
    selectable.boundingBoxes.fold(Rect.zero, (all, rect) => all.expandToInclude(rect)),
  );

  /// Whether [y] lies in [rect]'s height.
  bool _holds(Rect rect, double y) => y >= rect.top && y < rect.bottom;

  /// [click]'s height in [rect], a text that may be lower than its cell: else [rect]'s middle.
  double _heightIn(Rect rect, Offset click) => _holds(rect, click.dy) ? click.dy : rect.center.dy;

  /// Makes [text] the only one selected after a click in it changed its selection from [before]. An unchanged one was
  /// selected already, maybe with other lines: a right-click there keeps them, their edges and their side.
  SelectionResult _selected(Selectable text, SelectionGeometry before) {
    if (text.value == before) {
      return SelectionResult.end;
    }
    for (final Selectable other in selectables) {
      if (other != text) {
        dispatchSelectionEventToChild(other, const ClearSelectionEvent());
      }
    }
    currentSelectionStartIndex = currentSelectionEndIndex = selectables.indexOf(text);
    didReceiveSelectionBoundaryEvents();
    // The start edge now lies at the selection's first character, which may be scrolled out of view on the other side:
    // the text decides the side.
    startsLeft.value = !_rights.contains(text);
    return SelectionResult.end;
  }

  /// Collapses the selection at [click], so a drag that goes on from there selects from the click. An uncollapsed one
  /// stays: the click is then a right-click, which sends a word click too; a double click's first click collapses it.
  SelectionResult _selectNothing(Offset click) {
    if (value.status == SelectionStatus.uncollapsed) {
      return SelectionResult.end;
    }
    final Offset at = _shownAt(click) ?? click;
    handleClearSelection(const ClearSelectionEvent());
    handleSelectionEdgeUpdate(SelectionEdgeUpdateEvent.forStart(globalPosition: at));
    handleSelectionEdgeUpdate(SelectionEdgeUpdateEvent.forEnd(globalPosition: at));
    return SelectionResult.end;
  }

  /// The text of the line whose row or cell lies under [global], and the span where it shows; null on no line, as on an
  /// empty cell, a gap row or below the last line.
  ({Selectable text, ({double from, double to}) span})? _lineAt(Offset global) {
    final RenderBox? box = _box;
    if (box == null) {
      return null;
    }
    final onCell = _leadAt(box, global) != null;
    // The part gutter belongs to the left cell beside it, which reaches the content's middle.
    final cellAt = onCell ? global : Offset(box.localToGlobal(Offset(box.size.width / 2 - 1, 0)).dx, global.dy);
    final RenderMetaData? cell = _leadAt(box, cellAt)?.target;
    final ({double from, double to})? span = _spanAt(cellAt);
    if (cell == null || span == null) {
      return _noteAt(global.dy);
    }
    final bool right = sides && _onLeftSide(global) == false;
    if (right && !onCell) {
      return null;
    }
    // Unified, the marker of a missing newline has a row of its own below its line's: it finds the line above.
    final double bottom = cell.localToGlobal(Offset(0, cell.size.height)).dy;
    final Selectable? text = selectables.reversed
        .where((text) => _rights.contains(text) == right && _rectOf(text).center.dy < bottom)
        .firstOrNull;
    return text == null ? null : (text: text, span: span);
  }

  /// The mode note, which stands above the lines in no cell, at the height [y]; null elsewhere.
  ({Selectable text, ({double from, double to}) span})? _noteAt(double y) {
    for (final Selectable text in selectables) {
      final Rect rect = _rectOf(text);
      if (!_rights.contains(text) && _holds(rect, y)) {
        return (text: text, span: (from: rect.left, to: rect.right));
      }
    }
    return null;
  }

  /// Dispatches [event]; an edge on a [DiffTextLead] outside the span where its line's text shows lands on the span's
  /// nearest edge, at the first or last character shown: outside the span the text is hidden, or there is none (the gap
  /// while the scroll is past its left end).
  SelectionResult _dispatchShown(SelectionEvent event) {
    final Offset? at = event is SelectionEdgeUpdateEvent ? _shownAt(event.globalPosition) : null;
    if (at == null) {
      return super.dispatchSelectionEvent(event);
    }
    // A moved edge goes by character: a word around the shown edge may run on into the hidden text.
    return super.dispatchSelectionEvent(
      event.type == SelectionEventType.startEdgeUpdate
          ? SelectionEdgeUpdateEvent.forStart(globalPosition: at)
          : SelectionEdgeUpdateEvent.forEnd(globalPosition: at),
    );
  }

  /// [global] moved into the span where the text of the [DiffTextLead] under it shows; null on no lead or in the span.
  Offset? _shownAt(Offset global) {
    final ({double from, double to})? span = _spanAt(global);
    final double x = span == null ? global.dx : clampDouble(global.dx, span.from, span.to);
    return x == global.dx ? null : Offset(x, global.dy);
  }

  /// The span where the text of the [DiffTextLead] under [global] shows, in global x; null on no lead.
  ({double from, double to})? _spanAt(Offset global) {
    final RenderBox? box = _box;
    if (box == null) {
      return null;
    }
    final ({RenderMetaData target, DiffTextLead lead})? found = _leadAt(box, global);
    if (found == null) {
      return null;
    }
    final (:RenderMetaData target, :DiffTextLead lead) = found;
    // While its scroll is past its left end, the text starts right of the slot's left edge by the overscroll, rounded
    // up: rounding errors must not put a selection edge left of the text, where it goes to the line above.
    final double overscroll = math.max(0, -((_onLeftSide(global) ?? true) ? _textOffset : _rightOffset));
    final double from = target.localToGlobal(Offset(lead.inset + overscroll.ceilToDouble(), 0)).dx;
    // A slot narrower than its lead's inset and trailing shows nothing: the span is its left edge alone.
    return (from: from, to: math.max(from, target.localToGlobal(Offset(target.size.width - lead.trailing, 0)).dx));
  }

  /// The [DiffTextLead] under [global] and the box that carries it; null on none.
  ({RenderMetaData target, DiffTextLead lead})? _leadAt(RenderBox box, Offset global) {
    final result = BoxHitTestResult();
    box.hitTest(result, position: box.globalToLocal(global));
    for (final HitTestEntry entry in result.path) {
      if (entry.target case final RenderMetaData target) {
        if (target.metaData case final DiffTextLead lead) {
          return (target: target, lead: lead);
        }
      }
    }
    return null;
  }

  /// Moves the stored global edges to where the content shows their points now (a scroll moved it).
  void _edgesWhereShown() {
    final RenderBox? box = _box;
    if (box == null) {
      return;
    }
    if (_start case final ({Offset at, bool right}) start) {
      super.updateLastSelectionEdgeLocation(globalSelectionEdgeLocation: _shown(box, start), forEnd: false);
    }
    if (_end case final ({Offset at, bool right}) end) {
      super.updateLastSelectionEdgeLocation(globalSelectionEdgeLocation: _shown(box, end), forEnd: true);
    }
  }

  /// Starts or steers the auto-scroll of every scroll position toward [global]; whether one scrolls. With the sides
  /// apart and the start side known, the other side's scroll stays.
  bool _autoScroll(Offset global) {
    final target = Rect.fromCenter(center: global, width: 0, height: 0);
    final live = <ScrollableState>{};
    var scrolling = false;
    final ScrollController? otherSide = switch ((rightTextScroll, startsLeft.value)) {
      (final ScrollController right, true) => right,
      (ScrollController(), false) => textScroll,
      _ => null,
    };
    for (final ScrollController controller in _controllers) {
      if (controller == otherSide) {
        continue;
      }
      for (final ScrollPosition position in controller.positions) {
        if (position.context case final ScrollableState scrollable) {
          live.add(scrollable);
          final EdgeDraggingAutoScroller scroller = (_scrollers[scrollable] ??= EdgeDraggingAutoScroller(
            scrollable,
            velocityScalar: _velocity,
          ))..startAutoScrollIfNecessary(target);
          scrolling = scrolling || scroller.scrolling;
        }
      }
    }
    _scrollers.removeWhere((scrollable, scroller) {
      if (live.contains(scrollable)) {
        return false;
      }
      scroller.stopAutoScroll();
      return true;
    });
    return scrolling;
  }

  void _stopScrolling() {
    for (final EdgeDraggingAutoScroller scroller in _scrollers.values) {
      scroller.stopAutoScroll();
    }
    _scrollers.clear();
  }

  // The lines moved under the container: its geometry follows once the frame is laid out, as Flutter's does.
  void _scrolled() {
    if (_layoutScheduled) {
      return;
    }
    _layoutScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_layoutScheduled) {
        _layoutScheduled = false;
        layoutDidChange();
      }
    }, debugLabel: 'DiffSelectionScope.layoutDidChange');
  }
}

/// Registers the right side's texts with [_delegate], which marks them as right.
class _RightRegistrar implements SelectionRegistrar {
  _RightRegistrar(this._delegate);

  final _DiffSelectionDelegate _delegate;

  @override
  void add(Selectable selectable) {
    _delegate._rights.add(selectable);
    _delegate.add(selectable);
  }

  @override
  void remove(Selectable selectable) {
    _delegate._rights.remove(selectable);
    _delegate.remove(selectable);
  }
}

/// The copy of the selected [contents], one line after the other; consecutive whole change rows of one block copy
/// together ([diffRowsText]).
String _copied(List<SelectedContent> contents) {
  final texts = <String>[];
  final rows = <DiffRowContent>[];
  void endRows() {
    if (rows.isNotEmpty) {
      texts.add(diffRowsText(rows));
      rows.clear();
    }
  }

  for (final content in contents) {
    if (content is DiffRowContent && content.whole) {
      if (rows.isNotEmpty && !identical(rows.last.block, content.block)) {
        endRows();
      }
      rows.add(content);
    } else {
      endRows();
      // shortcut: a source line that is exactly one U+200B copies as empty; mark stand-ins if that ever matters.
      texts.add(content.plainText == emptyLineStandIn ? '' : content.plainText);
    }
  }
  endRows();
  return texts.join('\n');
}
