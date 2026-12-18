// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../window/app_window_actions.dart';
import 'graph_count.dart';
import 'graph_gap_legend.dart';
import 'graph_preferences.dart';
import 'graph_search_controller.dart';
import 'graph_search_field.dart';
import 'graph_view_model.dart';
import 'graph_view_options_button.dart';

// The graph's controls in the floating top bar (Story 10.7; DS ui_kits/desktop/chrome.jsx:80-106, kit.css:59-62,
// :210-211): GraphCount, GraphViewControls (the VIEW island's content) and NewChangeButton (the ACTION slot's island).

/// The window width at or below which the count and its separator are not built (DS kit.css:210).
const double graphCountHideWidth = 1040;

/// The VIEW island's graph controls (Story 10.7): 10.21's [GraphSearchField] (when a search is given) and a separator,
/// 10.19's [GraphGapLegend], the [GraphCount], a separator and the View options button with its popover. At a window
/// width of at most [graphCountHideWidth] the legend, the count and its separator are not built.
///
/// **View options** (DS chrome.jsx:87-98; kit.css:62): a [ZsPopover] 340 wide, 14 below the button, its right edge 5
/// right of the button's, kept 8 inside the window: "View options" over Layout (Free | Compact), Detailed cards,
/// Group stacks and Card width (160–400 in 10s), all bound to [preferences], then "Appearance, diffs and more" ·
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
