// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinWarning, ZanshinWarningCode;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_actions.dart' show jjCommand;
import '../graph/graph_layout.dart' show commandRefSymbol, shownRefSymbol;
import '../projects/project_session.dart' show ProjectOpenReport;
import '../shell/shell_ref.dart';
import '../shell/shell_toasts.dart';

/// The project window's "Opened ‹name›" toast for [report], under the report's title for a project that was only
/// listed: each warning as a warn clause, every line in the tooltip, in mono while a warning holds a diagram of jj's;
/// with remote bookmarks the conversion left untracked, the CLI's post-`jj git init` hint and a Track / Track all
/// action ([onTrack]; null once it ran) for its one `jj bookmark track` command.
// WHY: the toast host and the list's rows read the returned ZsToast as data (forHost); a widget class would hide that
// type.
// ignore: extra_lints/avoid_returning_widgets
ZsToast openReportToast(
  BuildContext context,
  ProjectOpenReport report, {
  required VoidCallback? onTrack,
  required VoidCallback onDismiss,
}) {
  final AppLocalizations strings = context.l10n;
  final ZsColors colors = ZsColors.of(context);
  final List<String> untracked = report.trackableRemoteBookmarks;
  final String slot = toastSlot(0);
  final String? title = report.title;
  final InlineSpan name = title == null
      ? toastSpan(strings.toastOpened(slot), <InlineSpan>[TextSpan(text: report.name)])
      : TextSpan(text: title);
  final InlineSpan opened = toastWithWarnings(colors, name, report.warnings);
  final (:int maxLines, :InlineSpan? lead) = toastLines(name, report.warnings);
  final String tooltip = _openReportTooltip(strings, report, untracked: untracked);
  return ZsToast(
    tone: untracked.isEmpty ? ZsToastTone.success : ZsToastTone.warn,
    message: untracked.isEmpty
        ? opened
        // A project that was only listed is another repository: the open one's bookmark of that name is not the one
        // meant.
        : _untrackedMessage(strings, colors, opened: opened, untracked: untracked, slot: slot, here: title == null),
    maxLines: maxLines,
    lead: lead,
    tooltip: tooltip,
    tooltipMono: JjMessage(tooltip).hasDiagram,
    actions: <ZsToastAction>[
      if (untracked.isNotEmpty && onTrack != null)
        ZsToastAction(
          label: untracked.length == 1 ? strings.toastTrack : strings.toastTrackAll,
          tooltip: strings.tipTrackOpened(untracked.length),
          cmd: _trackCommand(untracked),
          identifier: 'project-toast-track',
          onPressed: onTrack,
        ),
    ],
    onDismiss: onDismiss,
    identifier: 'project-toast',
  );
}

/// The toast's message when the conversion left the remote bookmarks [untracked]: [opened], then the one bookmark or
/// their number. [here] says whether they are bookmarks of the open project.
InlineSpan _untrackedMessage(
  AppLocalizations strings,
  ZsColors colors, {
  required InlineSpan opened,
  required List<String> untracked,
  required String slot,
  required bool here,
}) => TextSpan(
  children: <InlineSpan>[
    opened,
    const TextSpan(text: ' · '), // l10n-ignore: separator
    if (untracked.length == 1)
      toastSpan(strings.toastOpenedUntrackedOne(slot), <InlineSpan>[
        toastMono(
          colors,
          shownRefSymbol(untracked.single),
          ref: here ? ShellRef.symbol(RefKind.bookmark, untracked.single) : null,
        ),
      ])
    else
      TextSpan(text: strings.toastOpenedUntrackedMany(untracked.length)),
  ],
);

/// `jj bookmark track` of [symbols], which are as jj prints them.
String _trackCommand(List<String> symbols) =>
    jjCommand(<String>['bookmark', 'track', ...symbols.map(commandRefSymbol)]); // l10n-ignore: jj command

/// The toast's tooltip: [report]'s warnings, each text once, with the CLI's hint for the [untracked] remote bookmarks
/// and their command where the CLI prints it, the names and the command spelled as everywhere in the app.
String _openReportTooltip(
  AppLocalizations strings,
  ProjectOpenReport report, {
  required List<String> untracked,
}) => <String>[
  ...<String>{
    for (final ZanshinWarning w in report.warnings)
      if (!_afterHint(w)) w.message,
  },
  if (untracked.isNotEmpty) ...<String>[
    "Hint: The following remote bookmarks aren't associated with the existing local bookmarks:", // l10n-ignore: jj's text
    for (final String symbol in untracked) '  ${shownRefSymbol(symbol)}',
    'Hint: Run the following command to keep local bookmarks updated on future pulls:', // l10n-ignore: jj's text
    '  ${_trackCommand(untracked)}',
    strings.toastUntrackedHelp,
  ],
  for (final ZanshinWarning w in report.warnings)
    if (_afterHint(w)) w.message,
].join('\n');

/// Whether the warning [w] goes after the untracked-bookmarks hint: the CLI prints the hint after the conversion's
/// other warnings and before the linked-worktree one (`init.rs:285`).
bool _afterHint(ZanshinWarning w) => w.code == ZanshinWarningCode.colocatedInGitWorktree;
