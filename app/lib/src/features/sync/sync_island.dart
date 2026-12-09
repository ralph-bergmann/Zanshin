// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'sync_model.dart';

/// The top bar's ACTION sync island (DS ui_kits/desktop/chrome.jsx:101-104): Reload, then Fetch and Push as icon buttons
/// at the bar size.
///
/// - **Reload** (⌘R): [onReload] reads the project and the graph again and asks the remotes what changed there; busy
///   while [SyncModel.reloading]; null disables it. While it waits for the remotes a press stops that, and its name and
///   tooltip say so; ⌘R does not stop it, so the tooltip leaves ⌘R out.
/// - **Fetch** has no shortcut; its tooltip says what a fetch from the default remotes does over `jj git fetch`, then one
///   line per remote naming the bookmarks found changed there, which the badge counts. While it runs (busy) a press stops
///   it: its name says so, and the tooltip under "Fetching… N%".
/// - **Push…** opens the Push sheet; its tooltip names the default push remotes over `jj git push`. While a push runs
///   without the sheet (busy) a press stops it: its name says so, and the tooltip under "Pushing…".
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
                _ReloadButton(onReload: onReload),
                ZsIconButton(icon: ZI.fetch, label: strings.menuFetch, identifier: 'sync-fetch'),
                ZsIconButton(icon: ZI.push, label: strings.menuPush, identifier: 'sync-push'),
              ],
            )
          : ListenableBuilder(
              listenable: sync,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _ReloadButton(
                    onReload: onReload,
                    busy: sync.reloading,
                    onStop: sync.waitsForRemotes ? sync.stopReload : null,
                  ),
                  _FetchButton(sync: sync),
                  _PushButton(sync: sync),
                ],
              ),
            ),
    );
  }
}

/// Reload, busy while it runs; [onStop] while it waits for the remotes.
class _ReloadButton extends StatelessWidget {
  const _ReloadButton({required this.onReload, this.busy = false, this.onStop});

  final VoidCallback? onReload;
  final bool busy;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final waits = onStop != null;
    return ZsTooltip(
      message: waits ? strings.syncReloadWaiting : strings.graphReloadTooltip,
      shortcut: waits ? null : '⌘R',
      child: ZsIconButton(
        icon: ZI.reload,
        label: waits ? strings.syncReloadStop : strings.menuReload,
        tooltip: false,
        busy: busy,
        onStop: onStop,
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

/// Fetch, with its progress and the bookmarks found changed on the remotes.
class _FetchButton extends StatelessWidget {
  const _FetchButton({required this.sync});

  final SyncModel sync;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final double? progress = sync.fetchProgress;
    final List<String> fetchRemotes = sync.fetchRemotes;
    final lines = <String>[
      if (sync.fetching) ...<String>[
        if (progress == null) strings.syncFetching else strings.syncFetchingPercent((progress * 100).round()),
        strings.syncClickToStop,
      ] else ...<String>[
        if (fetchRemotes.isEmpty) strings.syncFetchTooltipNoName else strings.syncFetchTooltip(fetchRemotes.join(', ')),
        for (final MapEntry<String, List<String>> entry in sync.remoteChanges.entries)
          strings.syncFetchChanged(entry.value.join(', '), entry.key),
      ],
    ];
    return ZsTooltip(
      message: lines.join('\n'),
      cmd: 'jj git fetch', // l10n-ignore: jj command
      child: ZsIconButton(
        icon: ZI.fetch,
        label: sync.fetching ? strings.syncFetchStop : strings.menuFetch,
        tooltip: false,
        badge: sync.badge,
        busy: sync.fetching,
        onStop: sync.stopFetch,
        onPressed: sync.canFetch ? () => unawaited(sync.fetch()) : null,
        disabledReason: _disabledReason(strings, sync, sync.fetchMissing),
        identifier: 'sync-fetch',
      ),
    );
  }
}

/// Push…, which opens the Push sheet; while a push without the sheet runs, busy, and a press stops it.
class _PushButton extends StatelessWidget {
  const _PushButton({required this.sync});

  final SyncModel sync;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final List<String> pushRemotes = sync.pushRemotes;
    final bool pushing = sync.pushing;
    return ZsTooltip(
      message: pushing
          ? <String>[strings.syncPushing, strings.syncClickToStop].join('\n')
          : pushRemotes.isEmpty
          ? strings.syncPushTooltipNoName
          : strings.syncPushTooltip(pushRemotes.join(', ')),
      cmd: 'jj git push', // l10n-ignore: jj command
      child: ZsIconButton(
        icon: ZI.push,
        label: pushing ? strings.pushStopName : strings.menuPush,
        tooltip: false,
        active: sync.pushSheet != null,
        busy: pushing,
        onStop: sync.stopPush,
        onPressed: sync.canPush ? sync.openPush : null,
        disabledReason: _disabledReason(strings, sync, sync.pushMissing),
        identifier: 'sync-push',
      ),
    );
  }
}
