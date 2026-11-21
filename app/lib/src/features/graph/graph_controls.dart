// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/calm_controller.dart';
import '../shell/shell_scope.dart';
import '../window/app_window_actions.dart';
import 'graph_gap_legend.dart';
import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'graph_ports.dart';
import 'graph_preferences.dart';
import 'graph_search_controller.dart';
import 'graph_search_field.dart';
import 'graph_view_model.dart';

// The graph's controls in the floating top bar (Story 10.7; DS ui_kits/desktop/chrome.jsx:80-106, kit.css:59-62,
// :210-211): GraphCount, GraphViewControls (the VIEW island's content) and NewChangeButton (the ACTION slot's island).

/// The window width at or below which the count and its separator are not built (DS kit.css:210).
const double graphCountHideWidth = 1040;

/// The window width at or below which New change shows only its icon (DS kit.css:211).
const double newChangeIconOnlyWidth = 920;

/// The count (DS kit.css:59-60): "**N** of M" while the view shows fewer than `|all()|` changes, else "**M** changes"
/// ("**N** changes" while M is unknown); nothing without a layout. 12 px sans with tabular figures in `--text-dim`,
/// the number 600 in `--text-muted`; the tooltip "N of M changes shown" once M is known.
class GraphCount extends StatelessWidget {
  /// The count of [model]'s layout.
  const GraphCount({required this.model, super.key});

  /// The view model.
  final GraphViewModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final int? shown = model.shown;
      if (shown == null) {
        return const SizedBox.shrink();
      }
      // A revset naming hidden commits can show more than `all()` counts.
      final int? total = switch (model.total) {
        final int all => math.max(all, shown),
        null => null,
      };
      final ZsColors colors = ZsColors.of(context);
      final AppLocalizations strings = context.l10n;
      final TextStyle style = ZsType.body.copyWith(
        fontSize: ZsType.fsMd,
        height: 1,
        color: colors.textDim,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );
      final TextStyle bold = style.copyWith(
        fontWeight: ZsType.fwSemibold,
        fontVariations: const <FontVariation>[FontVariation.weight(600)],
        color: colors.textMuted,
      );
      final bool filtered = total != null && shown < total;
      final int number = filtered || total == null ? shown : total;
      // The message with a marker where the bold number goes, so the translation keeps its word order.
      const marker = '\u0000'; // l10n-ignore: a placeholder marker, never shown
      final String message = filtered
          ? strings.graphCountFiltered(marker, total)
          : strings.graphCountAll(number, marker);
      final List<String> parts = message.split(marker);
      final Widget text = Padding(
        // `.zk-n{padding:0 6px 0 2px}` (DS kit.css:59).
        padding: const EdgeInsets.fromLTRB(2, 0, 6, 0),
        child: Text.rich(
          TextSpan(
            style: style,
            children: <InlineSpan>[
              for (var i = 0; i < parts.length; i++) ...<InlineSpan>[
                if (i > 0) TextSpan(text: '$number', style: bold),
                TextSpan(text: parts[i]),
              ],
            ],
          ),
          maxLines: 1,
          softWrap: false,
        ),
      );
      return total == null ? text : ZsTooltip(message: strings.graphCountTooltip(shown, total), child: text);
    },
  );
}

/// The VIEW island's graph controls (Story 10.7): 10.21's [GraphSearchField] (when a search is given) and a separator,
/// 10.19's [GraphGapLegend], the [GraphCount], a separator and the View options button with its popover. At a window
/// width of at most [graphCountHideWidth] the legend, the count and its separator are not built.
///
/// **View options** (DS chrome.jsx:87-98; kit.css:62): a [ZsPopover] 340 wide, 14 below the button, its right edge 5
/// right of the button's, kept 8 inside the window: "Graph view" over Layout (Free | Compact), Detailed cards, Group
/// stacks and Card width (160–400 in 10s), all bound to [preferences], then "Appearance, diffs and more" ·
/// Settings…, which runs [onSettings], else the window actions' Settings on General (disabled without either; Story
/// 11.7). The button opens and
/// closes it; a press outside and Esc close it. Focus moves into it on open and back to the button on Esc; the Esc is
/// consumed and never reaches the graph. While open — its exit included — it holds the shell's calm scrolling.
class GraphViewControls extends StatelessWidget {
  /// The controls of [model] over [preferences].
  const GraphViewControls({
    required this.model,
    required this.preferences,
    this.search,
    this.onSettings,
    super.key,
  });

  /// The view model (the count).
  final GraphViewModel model;

  /// The graph search (Story 10.21), first in the island; none when null.
  final GraphSearchController? search;

  /// The View options.
  final GraphPreferences preferences;

  /// "Appearance, diffs and more"; null opens Settings on General through the window actions.
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.sizeOf(context).width > graphCountHideWidth;
    final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (search case final GraphSearchController search) ...<Widget>[
          Flexible(
            child: GraphSearchField(
              search: search,
              onEditConfigurations: windows == null ? null : () => unawaited(windows.openRevsetConfigs()),
            ),
          ),
          const ZsIslandSeparator(),
        ],
        // The gap legend before the count, hidden with it (Story 10.19).
        if (wide) ...<Widget>[
          GraphGapLegend(model: model, search: search),
          GraphCount(model: model),
          const ZsIslandSeparator(),
        ],
        GraphViewOptionsButton(
          preferences: preferences,
          onSettings:
              onSettings ??
              (windows == null ? null : () => unawaited(windows.openSettings(target: SettingsTarget.general))),
        ),
      ],
    );
  }
}

/// The View options button and its popover (see [GraphViewControls]).
// WHY: Flutter needs a State for the button's FocusNode and the popover's FocusScopeNode.
// ignore: inject_lints/avoid_stateful_widget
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
  late final _view = _ViewOptions(widget, context: context);

  @override
  void didUpdateWidget(GraphViewOptionsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _view.button = widget;
  }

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
      onOpen: _view.opened,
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
                  onSettings: widget.onSettings == null ? null : _view.settings,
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
/// the popover is open or leaving, the calm hold while it shows and the keys. It notifies where the button used to
/// rebuild.
class _ViewOptions extends ChangeNotifier {
  _ViewOptions(this.button, {required this.context});

  /// The button's element; the shell scope is looked up from it.
  final BuildContext context;

  /// Opens and closes the popover.
  final menu = MenuController();

  /// The button's focus.
  final focus = FocusNode(debugLabel: 'View options');

  /// The popover's focus scope.
  final popover = FocusScopeNode(debugLabel: 'View options popover');

  /// The button; the State swaps it when it gets another one.
  GraphViewOptionsButton button;

  /// Whether the popover is open (the button shows active).
  var open = false;

  /// Whether the popover is leaving.
  var closing = false;

  var _refocus = false;
  VoidCallback? _hide;
  CalmHold? _hold;

  // Stands in for the State's `mounted`: the focus request runs after a frame.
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

  /// "Appearance, diffs and more": closes the popover, then runs the button's `onSettings`.
  void settings() {
    _close(refocus: false);
    button.onSettings?.call();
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

  /// The popover opened: it holds the shell's calm scrolling and takes focus after this frame.
  void opened() {
    _hold?.release();
    _hold = ShellScope.maybeOf(context)?.openSurface();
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

  void _close({required bool refocus}) {
    if (menu.isOpen) {
      _refocus = refocus;
      menu.close();
    }
  }

  @override
  void dispose() {
    _hold?.release();
    focus.dispose();
    popover.dispose();
    _disposed = true;
    super.dispose();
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
          ZsOptionRow(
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
              value: options.layout,
              onChanged: preferences.setLayout,
              label: strings.graphLayout,
              identifier: 'graph-layout',
            ),
          ),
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
          ZsOptionRow(
            label: strings.graphCardWidth,
            child: ZsSlider(
              value: options.cardWidth,
              onChanged: preferences.setCardWidth,
              min: GraphMetrics.minCardWidth,
              max: GraphMetrics.maxCardWidth,
              step: GraphPreferences.cardWidthStep,
              unit: strings.graphCardWidthUnit,
              label: strings.graphCardWidth,
              identifier: 'graph-card-width',
            ),
          ),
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

/// New change, the top bar's one primary action (Story 10.7; DS chrome.jsx:105, kit.css:211): `jj new` on @ through
/// [GraphViewModel.run] (the model moves a selected @ to the born change and reveals it). Disabled while an action
/// runs or the working copy is stale, without [GraphActions], or without @ in the layout. At a window width of at most
/// [newChangeIconOnlyWidth] it shows only its icon.
class NewChangeButton extends StatelessWidget {
  /// New change for [model].
  const NewChangeButton({required this.model, super.key});

  /// The view model.
  final GraphViewModel model;

  @override
  Widget build(BuildContext context) {
    final bool iconOnly = MediaQuery.sizeOf(context).width <= newChangeIconOnlyWidth;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final GraphLayout? layout = model.layout;
        final int? at = layout?.workingCopyIndex;
        final String? parent = at == null ? null : layout!.keyOf(at);
        final bool enabled = parent != null && model.hasActions && model.actionsEnabled;
        return ZsTooltip(
          message: context.l10n.newChangeTooltip,
          child: ZsButton(
            label: context.l10n.newChange,
            variant: ZsButtonVariant.primary,
            size: ZsButtonSize.lg,
            icon: ZI.plus,
            iconOnly: iconOnly,
            onPressed: enabled ? () => unawaited(model.run(GraphNew(parents: <String>[parent]))) : null,
            identifier: 'graph-new-change',
          ),
        );
      },
    );
  }
}
