// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'sync_model.dart';

/// The top bar's ACTION sync island (Story 10.12, Story 11.8; DS ui_kits/desktop/chrome.jsx:101-104): Reload, then
/// Fetch and Push as the 11.11 icon buttons at the bar size.
///
/// - **Reload** (⌘R): an icon button; [onReload] reads the project, the graph and the remotes again; busy while
///   [SyncModel.reloading]; null disables it.
/// - **Fetch** has no shortcut; its tooltip says what a fetch from the default remotes does over `jj git fetch`, one line
///   per remote naming the bookmarks the poll found changed, or "Fetching… N%" while it runs (busy). The badge counts
///   them.
/// - **Push…** opens the Push sheet; its tooltip names the default push remotes over `jj git push`.
/// - A tooltip with no remote to name leaves the name out.
/// - Both are disabled without [sync], while the working copy is stale ("Working copy is stale", before any other
///   reason), without a remote ("No remote") and while jj refuses to read the remotes ("The remotes could not be read");
///   Fetch also without a default remote ("No default remote to fetch from"). Before jj's first answer they are disabled
///   without a reason.
class SyncIsland extends StatelessWidget {
  /// The island of [sync] with Reload running [onReload].
  const SyncIsland({required this.onReload, this.sync, super.key});

  /// Reload; null while nothing can reload.
  final VoidCallback? onReload;

  /// The open repository's sync; null without one.
  final SyncModel? sync;

  @override
  Widget build(BuildContext context) {
    final SyncModel? sync = this.sync;
    final AppLocalizations strings = context.l10n;
    return ZsIsland(
      child: sync == null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _ReloadButton(onReload: onReload, busy: false),
                ZsIconButton(icon: ZI.fetch, label: strings.menuFetch, identifier: 'sync-fetch'),
                ZsIconButton(icon: ZI.push, label: strings.menuPush, identifier: 'sync-push'),
              ],
            )
          : ListenableBuilder(
              listenable: sync,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _ReloadButton(onReload: onReload, busy: sync.reloading),
                  _FetchButton(sync: sync),
                  _PushButton(sync: sync),
                ],
              ),
            ),
    );
  }
}

/// Reload (Story 10.51): an icon button, busy while the reads run.
class _ReloadButton extends StatelessWidget {
  const _ReloadButton({required this.onReload, required this.busy});

  final VoidCallback? onReload;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return ZsTooltip(
      message: strings.graphReloadTooltip,
      shortcut: '⌘R',
      child: ZsIconButton(
        icon: ZI.reload,
        label: strings.menuReload,
        tooltip: false,
        busy: busy,
        onPressed: onReload,
        identifier: 'graph.reload',
      ),
    );
  }
}

String? _disabledReason(AppLocalizations strings, SyncModel sync, MissingRemote? missing) => sync.stale
    ? strings.staleTitle
    : switch (missing) {
        null => null,
        MissingRemote.none => strings.syncNoRemote,
        MissingRemote.noDefault => strings.syncNoDefaultRemote,
        MissingRemote.unreadable => strings.remotesUnreadable,
      };

/// Fetch, with its progress and the bookmarks the poll found changed.
class _FetchButton extends StatelessWidget {
  const _FetchButton({required this.sync});

  final SyncModel sync;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final double? progress = sync.fetchProgress;
    final List<String> fetchRemotes = sync.fetchRemotes;
    final String message;
    if (sync.fetching) {
      message = progress == null ? strings.syncFetching : strings.syncFetchingPercent((progress * 100).round());
    } else {
      message = <String>[
        if (fetchRemotes.isEmpty) strings.syncFetchTooltipNoName else strings.syncFetchTooltip(fetchRemotes.join(', ')),
        for (final MapEntry<String, List<String>> entry in sync.remoteChanges.entries)
          strings.syncFetchChanged(entry.value.join(', '), entry.key),
      ].join('\n');
    }
    return ZsTooltip(
      message: message,
      cmd: 'jj git fetch', // l10n-ignore: jj command
      child: ZsIconButton(
        icon: ZI.fetch,
        label: strings.menuFetch,
        tooltip: false,
        badge: sync.badge,
        busy: sync.fetching,
        onPressed: sync.canFetch || sync.fetching ? () => unawaited(sync.fetch()) : null,
        disabledReason: _disabledReason(strings, sync, sync.fetchMissing),
        identifier: 'sync-fetch',
      ),
    );
  }
}

/// Push…, which opens the Push sheet.
class _PushButton extends StatelessWidget {
  const _PushButton({required this.sync});

  final SyncModel sync;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final List<String> pushRemotes = sync.pushRemotes;
    return ZsTooltip(
      message: pushRemotes.isEmpty ? strings.syncPushTooltipNoName : strings.syncPushTooltip(pushRemotes.join(', ')),
      cmd: 'jj git push', // l10n-ignore: jj command
      child: ZsIconButton(
        icon: ZI.push,
        label: strings.menuPush,
        tooltip: false,
        active: sync.pushSheet != null,
        onPressed: sync.canPush ? sync.openPush : null,
        disabledReason: _disabledReason(strings, sync, sync.pushMissing),
        identifier: 'sync-push',
      ),
    );
  }
}
