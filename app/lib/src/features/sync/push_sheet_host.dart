// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../shell/calm_controller.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'push_sheet.dart';
import 'push_sheet_model.dart';
import 'sync_model.dart';

/// Mounts the Push sheet of [sync] over the window while one is open (Story 11.8): a [ZsSheet] in the root overlay,
/// around [child] (the graph slot — not glass, so no glass mounts inside other glass). While it shows — its exit
/// included — it holds the shell's calm scrolling (I1), released when it closes or this host unmounts.
// WHY: the overlay and the calm hold of a shown sheet must end with this host, which is not keyed per project and
// follows the next project's sync; an owner above it would keep the hold after the host leaves the tree.
// ignore: inject_lints/avoid_stateful_widget
class PushSheetHost extends StatefulWidget {
  /// The host of [sync]'s sheet around [child].
  const PushSheetHost({required this.sync, required this.child, super.key});

  /// The open repository's sync.
  final SyncModel sync;

  /// What the host wraps.
  final Widget child;

  @override
  State<PushSheetHost> createState() => _PushSheetHostState();
}

class _PushSheetHostState extends State<PushSheetHost> {
  late final _host = _PushSheetHostController(widget.sync);

  @override
  void initState() {
    super.initState();
    _host.attach();
    // Catches up after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _host.update() : null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _host.follow(widget.sync, shell: ShellScope.maybeOf(context));
  }

  @override
  void didUpdateWidget(PushSheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _host.follow(widget.sync, shell: ShellScope.maybeOf(context));
  }

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _host,
    builder: (context, child) => OverlayPortal(
      controller: _host.portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context) {
        final PushSheetModel? sheet = _host.shown;
        return sheet == null
            ? const SizedBox.shrink()
            : Positioned.fill(
                child: PushSheet(model: sheet, onClosed: widget.sync.pushSheetClosed),
              );
      },
      child: child,
    ),
    child: widget.child,
  );
}

/// Follows the sync's open Push sheet: shows or hides it in the root overlay and holds the shell's calm scrolling while
/// it shows. Notifies when the shown sheet changes, so the host rebuilds its overlay child.
class _PushSheetHostController extends ChangeNotifier {
  _PushSheetHostController(this._sync);

  /// The overlay that shows the sheet.
  final portal = OverlayPortalController();

  /// The sheet the overlay shows, or null.
  PushSheetModel? shown;

  SyncModel _sync;

  /// The host's shell, which a shown sheet holds calm through.
  ShellController? _shell;
  CalmHold? _hold;

  /// Follows [next] instead, when the host gets another sync, and keeps the host's [shell].
  void follow(SyncModel next, {required ShellController? shell}) {
    _shell = shell;
    if (_sync != next) {
      _sync.removeListener(update);
      _sync = next;
      next.addListener(update);
      update();
    }
  }

  /// Starts following the sync.
  void attach() => _sync.addListener(update);

  /// Shows the sync's current sheet, or hides the overlay without one.
  void update() {
    final PushSheetModel? sheet = _sync.pushSheet;
    if (identical(sheet, shown)) {
      return;
    }
    shown = sheet;
    notifyListeners();
    if (sheet == null) {
      _hold?.release();
      _hold = null;
      portal.hide();
    } else {
      _hold ??= _shell?.openSurface();
      portal.show();
    }
  }

  @override
  void dispose() {
    _sync.removeListener(update);
    _hold?.release();
    super.dispose();
  }
}
