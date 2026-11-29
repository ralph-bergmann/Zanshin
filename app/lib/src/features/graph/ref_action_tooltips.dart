// SPDX-License-Identifier: MIT

import '../../l10n/strings.dart';
import 'graph_actions.dart';

/// What Track or Untrack ([action], a remote bookmark's or tag's) does to the user's work: the first line of its
/// tooltip, above the command (DS Tooltip, "What it says"). The Bookmarks view and the graph search share it; New
/// change here and Delete use `tipNewHere`, `tipDeleteBookmark` and `tipDeleteTag` directly.
String refActionTooltip(AppLocalizations strings, GraphAction action) => switch (action) {
  GraphBookmarkTrack() => strings.tipTrackBookmark,
  GraphTagTrack() => strings.tipTrackTag,
  GraphBookmarkUntrack() => strings.tipUntrackBookmark,
  GraphTagUntrack() => strings.tipUntrackTag,
  _ => throw ArgumentError.value(action, 'action', 'not a track or untrack action'),
};
