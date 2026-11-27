// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart'
    show ClearSelectionEvent, Selectable, SelectionEdgeUpdateEvent, SelectionEvent, SelectionRegistrar, SelectionResult;
import 'package:flutter/widgets.dart';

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
  const DiffSelectionScope({required this.controllers, required this.child, this.textScroll, super.key});

  /// The scroll positions a selection drag held past their edge scrolls; one without a client is skipped.
  final List<ScrollController> controllers;

  /// The horizontal scroll the text follows inside a content that stays in view (side by side); null when the text
  /// moves with the content.
  final ScrollController? textScroll;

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
      ..textScroll = widget.textScroll;
  }

  @override
  void didUpdateWidget(DiffSelectionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _delegate
      ..follow(widget.controllers)
      ..textScroll = widget.textScroll;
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

/// The registrar and the content key of the [DiffSelectionScope] above [context], for a `DiffSelectionContent`; null
/// outside a scope.
({SelectionRegistrar registrar, Key content})? diffSelectionOf(BuildContext context) {
  final _DiffSelectionDelegate? delegate = context.dependOnInheritedWidgetOfExactType<_DiffSelectionHost>()?.delegate;
  return delegate == null ? null : (registrar: delegate, content: delegate.content);
}

/// Hands a [DiffSelectionScope]'s delegate to the `DiffSelectionContent` below it.
class _DiffSelectionHost extends InheritedWidget {
  const _DiffSelectionHost({required this.delegate, required super.child});

  final _DiffSelectionDelegate delegate;

  @override
  bool updateShouldNotify(_DiffSelectionHost oldWidget) => oldWidget.delegate != delegate;
}

/// The scope's delegate: the lines register here; the stored edges live in the content's coordinates.
class _DiffSelectionDelegate extends StaticSelectionContainerDelegate {
  /// Flutter's own scroll selection speed (`scrollable.dart` `_kDefaultSelectToScrollVelocityScalar`).
  static const double _velocity = 30;

  /// The key of the box that moves with the lines, given to a `DiffSelectionContent`.
  final GlobalKey content = GlobalKey(debugLabel: 'diff selection content');

  final _scrollers = <ScrollableState, EdgeDraggingAutoScroller>{};

  /// The horizontal scroll the text follows inside the content; null when the text moves with the content.
  ScrollController? textScroll;

  var _controllers = const <ScrollController>[];

  /// The last start and end edge in the content's coordinates, x shifted by [textScroll]'s offset then, so they name
  /// the same characters at any later offset.
  Offset? _start;
  Offset? _end;

  var _layoutScheduled = false;

  RenderBox? get _box => switch (content.currentContext?.findRenderObject()) {
    final RenderBox box when box.attached && box.hasSize => box,
    _ => null,
  };

  /// How far the text has moved left inside the content, as `DiffPinned` moves it.
  double get _textOffset => switch (textScroll) {
    final ScrollController scroll when scroll.hasClients => math.max(0, scroll.offset),
    _ => 0,
  };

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
    final Offset? local = _box?.globalToLocal(globalSelectionEdgeLocation).translate(_textOffset, 0);
    if (forEnd) {
      _end = local;
    } else {
      _start = local;
    }
    super.updateLastSelectionEdgeLocation(globalSelectionEdgeLocation: globalSelectionEdgeLocation, forEnd: forEnd);
  }

  @override
  void clearInternalSelectionState() {
    _start = null;
    _end = null;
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
    final SelectionResult result = super.dispatchSelectionEvent(event);
    if (event is ClearSelectionEvent) {
      _stopScrolling();
    }
    // Pending makes the SelectableRegion send the edge again next frame, so the selection follows the scroll.
    if (event is SelectionEdgeUpdateEvent && result != SelectionResult.pending && _autoScroll(event.globalPosition)) {
      return SelectionResult.pending;
    }
    return result;
  }

  /// The pointer that drove a drag went up or was cancelled: no auto-scroll goes on.
  void pointerEnded(PointerEvent event) => _stopScrolling();

  @override
  void dispose() {
    _layoutScheduled = false;
    _stopScrolling();
    follow(const <ScrollController>[]);
    super.dispose();
  }

  /// Moves the stored global edges to where the content shows their points now (a scroll moved it).
  void _edgesWhereShown() {
    final RenderBox? box = _box;
    if (box == null) {
      return;
    }
    final double shift = -_textOffset;
    if (_start case final Offset start) {
      super.updateLastSelectionEdgeLocation(
        globalSelectionEdgeLocation: box.localToGlobal(start.translate(shift, 0)),
        forEnd: false,
      );
    }
    if (_end case final Offset end) {
      super.updateLastSelectionEdgeLocation(
        globalSelectionEdgeLocation: box.localToGlobal(end.translate(shift, 0)),
        forEnd: true,
      );
    }
  }

  /// Starts or steers the auto-scroll of every scroll position toward [global]; whether one scrolls.
  bool _autoScroll(Offset global) {
    final target = Rect.fromCenter(center: global, width: 0, height: 0);
    final live = <ScrollableState>{};
    var scrolling = false;
    for (final ScrollController controller in _controllers) {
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
