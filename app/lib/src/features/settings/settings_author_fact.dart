// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show WorkingCopyAuthor;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'settings_view_model.dart';

part 'settings_author_fact.factory.dart';

/// The working-copy-author fact after an identity write (9.28), the command verbatim.
class SettingsAuthorFact extends StatelessWidget {
  /// The fact of [vm]'s last identity write, or nothing.
  @assistedInject
  const SettingsAuthorFact({@assisted required this.vm, @assisted super.key});

  /// The view model.
  final SettingsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final WorkingCopyAuthor? author = vm.workingCopyAuthor;
    if (author == null) {
      return const SizedBox.shrink();
    }
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Text(
        context.l10n.settingsAuthorFact(
          author.name,
          author.email,
          'jj metaedit --update-author',
        ), // l10n-ignore: jj's command
        key: const ValueKey<String>('settings-author-fact'),
        style: ZsType.meta.copyWith(fontSize: ZsType.fsId, height: 1.45, color: colors.textDim),
      ),
    );
  }
}
