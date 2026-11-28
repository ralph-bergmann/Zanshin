// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../window/app_window_actions.dart';
import 'sync_model.dart';

/// Opens the Push window for [sync]'s Push sheet (Story 11.31): around [child] (the graph slot), it turns each new
/// request of [sync] ([SyncModel.pushRequests]) into [AppWindowActions.openPush], which opens the window or brings it to
/// the front. The window itself shows the sheet; nothing is drawn over the project window.
// WHY: SyncModel is project-scoped and cannot reach the window actions; the host lives in the project window, under
// its AppWindowActionsScope, and keeps the last request it saw so a rebuild never reopens the window.
// ignore: extra_lints/avoid_stateful_widget
class PushSheetHost extends StatefulWidget {
  /// The opener of [sync]'s Push window around [child].
  const PushSheetHost({required this.sync, required this.child, super.key});

  /// The open repository's sync.
  final SyncModel sync;

  /// What the host wraps.
  final Widget child;

  @override
  State<PushSheetHost> createState() => _PushSheetHostState();
}

class _PushSheetHostState extends State<PushSheetHost> {
  late final _requests = _PushRequests(widget.sync);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requests.actions = AppWindowActionsScope.maybeOf(context);
  }

  @override
  void didUpdateWidget(PushSheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _requests.follow(widget.sync);
  }

  @override
  void dispose() {
    _requests.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Follows a sync's Push requests and turns each new one into [AppWindowActions.openPush].
class _PushRequests {
  _PushRequests(this._sync) : _seen = _sync.pushRequests {
    _sync.addListener(_changed);
  }

  SyncModel _sync;

  /// The last request seen; a rebuild or remount never counts as a new one.
  int _seen;

  /// The window actions of the host's window; null outside one.
  AppWindowActions? actions;

  /// Follows [next] instead, when the host gets another sync.
  void follow(SyncModel next) {
    if (identical(next, _sync)) {
      return;
    }
    _sync.removeListener(_changed);
    _sync = next..addListener(_changed);
    _seen = next.pushRequests;
  }

  void dispose() => _sync.removeListener(_changed);

  void _changed() {
    final SyncModel sync = _sync;
    final int requests = sync.pushRequests;
    if (requests == _seen) {
      return;
    }
    _seen = requests;
    if (sync.pushSheet != null) {
      unawaited(actions?.openPush());
    }
  }
}
