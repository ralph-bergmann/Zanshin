// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'bookmark_row_tile.dart';
import 'list_model.dart';

/// The state of the local bookmark [name] on the inspector's chip: the mark, the colour and the spoken words of its row
/// in the Bookmarks panel. The chip has no second line to say it, so a bookmark without a tracked remote reads "local"
/// and a conflict "conflicted". Nothing while [model] has no row of that name.
class BookmarkChipState extends StatelessWidget {
  /// The state of [name] in [model].
  const BookmarkChipState({required this.model, required this.name, super.key});

  /// The project's bookmark list.
  final ListModel model;

  /// The bookmark's name.
  final String name;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final BookmarkRow? row = model.rows.where((r) => r.remote == null && r.bookmark.name == name).firstOrNull;
      if (row == null) {
        return const SizedBox.shrink();
      }
      final AppLocalizations strings = context.l10n;
      return Text(
        row.state == BookmarkRowState.local
            ? strings.inspectorBookmarkLocal
            : bookmarkStateShort(strings, row) ?? strings.inspectorBookmarkConflicted,
        semanticsLabel: bookmarkStateLong(strings, row),
        style: ZsType.id.copyWith(
          fontSize: ZsType.fsXs,
          color: bookmarkStateColor(ZsColors.of(context), row.state),
        ),
      );
    },
  );
}
