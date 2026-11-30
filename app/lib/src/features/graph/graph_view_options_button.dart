// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/calm_controller.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'graph_preferences.dart';
import 'graph_view_controls.dart';

/// The View options button and its popover (see [GraphViewControls]).
// WHY: Flutter needs a State for the button's FocusNode and the popover's FocusScopeNode.
// ignore: extra_lints/avoid_stateful_widget
class GraphViewOptionsButton extends StatefulWidget {
  /// The button over [preferences].
  const GraphViewOptionsButton({required this.preferences, this.onSettings, super.key});

  /// The popover's gap below the button (`.zk-pop-r{top:calc(100% + 14px)}`, DS kit.css:62).
  static const double popoverGap = 14;

  /// How far the popover's right edge lies right of the button's (`.zk-pop-r{right:-5px}`, DS kit.css:62).
  static const double popoverOverhang = 5;

  /// The View options.
  final GraphPreferences preferences;

  /// "Appearance, diffs and more"; null disables the row.
  final VoidCallback? onSettings;

  @override
  State<GraphViewOptionsButton> createState() => _GraphViewOptionsButtonState();
}

class _GraphViewOptionsButtonState extends State<GraphViewOptionsButton> {
  final _view = _ViewOptions();

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => RawMenuAnchor(
      controller: _view.menu,
      consumeOutsideTaps: true,
      onOpenRequested: _view.openRequested,
      onCloseRequested: _view.closeRequested,
      onOpen: () => _view.opened(ShellScope.maybeOf(context)),
      onClose: _view.closed,
      overlayBuilder: (context, info) => Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: _PopoverLayout(info.anchorRect),
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            onTapOutside: _view.tapOutside,
            child: FocusScope(
              node: _view.popover,
              onKeyEvent: _view.onKey,
              child: ListenableBuilder(
                listenable: widget.preferences,
                builder: (context, _) => _ViewOptionsPopover(
                  preferences: widget.preferences,
                  closing: _view.closing,
                  onClosed: _view.popoverClosed,
                  onSettings: widget.onSettings == null ? null : () => _view.settings(widget.onSettings),
                ),
              ),
            ),
          ),
        ),
      ),
      builder: (context, controller, child) => ZsIconButton(
        icon: ZI.viewOptions,
        label: context.l10n.graphViewOptions,
        active: _view.open,
        focusNode: _view.focus,
        onPressed: _view.toggle,
        identifier: 'graph-view-options',
      ),
    ),
  );
}

/// What the View options button does beside showing itself: the menu, the button's and the popover's focus, whether
/// the popover is open or leaving, the calm hold while it shows and the keys. The shell and the button's `onSettings`
/// come in with the calls. It notifies where the button used to rebuild.
class _ViewOptions extends ChangeNotifier {
  /// Opens and closes the popover.
  final menu = MenuController();

  /// The button's focus.
  final focus = FocusNode(debugLabel: 'View options');

  /// The popover's focus scope.
  final popover = FocusScopeNode(debugLabel: 'View options popover');

  /// Whether the popover is open (the button shows active).
  var open = false;

  /// Whether the popover is leaving.
  var closing = false;

  var _refocus = false;
  VoidCallback? _hide;
  CalmHold? _hold;

  // The focus request runs after a frame, when the controller may be disposed.
  var _disposed = false;

  /// The menu asks to open: the popover shows at once.
  void openRequested(Offset? position, VoidCallback show) {
    _hide = null;
    open = true;
    closing = false;
    notifyListeners();
    show();
  }

  /// The menu asks to close: the popover plays its exit first, then [popoverClosed] hides it.
  void closeRequested(VoidCallback hide) {
    if (closing) {
      return;
    }
    _hide = hide;
    open = false;
    closing = true;
    notifyListeners();
  }

  /// The popover's exit completed.
  void popoverClosed() {
    final VoidCallback? hide = _hide;
    _hide = null;
    hide?.call();
  }

  /// "Appearance, diffs and more": closes the popover, then runs the button's [onSettings].
  void settings(VoidCallback? onSettings) {
    _close(refocus: false);
    onSettings?.call();
  }

  /// A press outside the popover closes it, focus staying where the press put it.
  void tapOutside(PointerDownEvent _) => _close(refocus: false);

  /// The button opens the popover, or closes it and keeps focus on the button.
  void toggle() {
    if (menu.isOpen) {
      _close(refocus: true);
    } else {
      menu.open();
    }
  }

  /// The popover opened: it holds the [shell]'s calm scrolling and takes focus after this frame.
  void opened(ShellController? shell) {
    _hold?.release();
    _hold = shell?.openSurface();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && !closing) {
        popover.requestFocus();
      }
    });
  }

  /// The popover is gone.
  void closed() {
    _hold?.release();
    _hold = null;
    if (_refocus && focus.context != null) {
      focus.requestFocus();
    }
    _refocus = false;
  }

  /// Esc closes the popover, focus back on the button; the key never reaches the graph.
  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      _close(refocus: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _hold?.release();
    focus.dispose();
    popover.dispose();
    _disposed = true;
    super.dispose();
  }

  void _close({required bool refocus}) {
    if (menu.isOpen) {
      _refocus = refocus;
      menu.close();
    }
  }
}

/// The popover's rows (DS chrome.jsx:88-97).
class _ViewOptionsPopover extends StatelessWidget {
  const _ViewOptionsPopover({
    required this.preferences,
    required this.closing,
    required this.onClosed,
    required this.onSettings,
  });

  final GraphPreferences preferences;
  final bool closing;
  final VoidCallback onClosed;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphViewOptions options = preferences.options;
    // ZsPopover's default width is the design's 340.
    return ZsPopover(
      label: strings.graphViewOptions,
      closing: closing,
      onClosed: onClosed,
      identifier: 'graph-view-options-popover',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: <Widget>[
          ZsPopoverHeader(strings.graphViewTitle),
          _LayoutRow(preferences: preferences),
          ZsOptionRow(
            label: strings.graphDetailedCards,
            child: ZsSwitch(
              value: options.detailedCards,
              onChanged: preferences.setDetailedCards,
              label: strings.graphDetailedCards,
              identifier: 'graph-detailed-cards',
            ),
          ),
          ZsTooltip(
            message: strings.graphGroupStacksTooltip,
            child: ZsOptionRow(
              label: strings.graphGroupStacks,
              child: ZsSwitch(
                value: preferences.groupStacks,
                onChanged: preferences.setGroupStacks,
                label: strings.graphGroupStacks,
                identifier: 'graph-group-stacks',
              ),
            ),
          ),
          _CardWidthRow(preferences: preferences),
          const ZsPopoverSeparator(),
          ZsOptionLink(
            label: strings.graphMoreSettings,
            action: strings.settingsEllipsis,
            onPressed: onSettings,
            identifier: 'graph-more-settings',
          ),
        ],
      ),
    );
  }
}

/// The Layout row: Free or Compact.
class _LayoutRow extends StatelessWidget {
  const _LayoutRow({required this.preferences});

  final GraphPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return ZsOptionRow(
      label: strings.graphLayout,
      child: ZsSegmented<GraphMode>(
        segments: <ZsSegment<GraphMode>>[
          ZsSegment<GraphMode>(
            value: GraphMode.free,
            label: strings.graphLayoutFree,
            tooltip: strings.graphLayoutFreeTooltip,
          ),
          ZsSegment<GraphMode>(
            value: GraphMode.compact,
            label: strings.graphLayoutCompact,
            tooltip: strings.graphLayoutCompactTooltip,
          ),
        ],
        value: preferences.options.layout,
        onChanged: preferences.setLayout,
        label: strings.graphLayout,
        identifier: 'graph-layout',
      ),
    );
  }
}

/// The Card width row: a slider over the card widths.
class _CardWidthRow extends StatelessWidget {
  const _CardWidthRow({required this.preferences});

  final GraphPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return ZsOptionRow(
      label: strings.graphCardWidth,
      child: ZsSlider(
        value: preferences.options.cardWidth,
        onChanged: preferences.setCardWidth,
        min: GraphMetrics.minCardWidth,
        max: GraphMetrics.maxCardWidth,
        step: GraphPreferences.cardWidthStep,
        unit: strings.graphCardWidthUnit,
        label: strings.graphCardWidth,
        identifier: 'graph-card-width',
      ),
    );
  }
}

/// Places the popover [GraphViewOptionsButton.popoverGap] below the button, its right edge
/// [GraphViewOptionsButton.popoverOverhang] right of the button's, kept 8 inside the window.
class _PopoverLayout extends SingleChildLayoutDelegate {
  _PopoverLayout(this.anchor);

  static const double _margin = 8;

  final Rect anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(
    Size(math.max(0, constraints.maxWidth - 2 * _margin), math.max(0, constraints.maxHeight - 2 * _margin)),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final double x = anchor.right + GraphViewOptionsButton.popoverOverhang - childSize.width;
    final double y = anchor.bottom + GraphViewOptionsButton.popoverGap;
    return Offset(
      math.max(_margin, math.min(x, size.width - _margin - childSize.width)),
      math.max(_margin, math.min(y, size.height - _margin - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_PopoverLayout oldDelegate) => oldDelegate.anchor != anchor;
}
