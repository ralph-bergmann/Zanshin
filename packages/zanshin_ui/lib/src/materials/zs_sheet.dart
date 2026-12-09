// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_elevation.dart';
import '../design/zs_glass_filter.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import 'zs_surface.dart';
import 'zs_surface_transition.dart';

/// The modal sheet on its scrim, for the short modal confirmations, ConfirmDialog (decision 16.17; DS
/// components/surfaces/surfaces.css:26-30; Dialog.prompt.md:1, :7-8). It fills its parent, which places it over the
/// window's content at `--z-dialog`; its content is ConfirmDialog's (11.11).
///
/// **Scrim:** `--scrim` dims the window and does not blur it, so the graph stays readable behind the sheet (sync #35):
/// `--scrim-blur` is `none` in every appearance. Should a token set it again, the blur sits in a backdrop group of its
/// own, since backdrop filters that overlap must not share a group, and follows the fade through the filter's alpha
/// f = a·(1 − Lα) / (1 − a·Lα), Lα the `--scrim` colour's alpha — exactly CSS opacity a over the whole scrim. The
/// scrim fades in over `--dur-pop` on `--ease-state` and out over `--dur-exit-lg` on `--ease-exit`. A click on it does
/// nothing and reaches nothing beneath; it hides the semantics beneath it until the exit starts. Under reduce
/// transparency and increased contrast it takes the darker scrim colour of the tokens.
///
/// **Sheet:** [ZsSurface] with `--fl-sheen` over `--fl-bg-solid`, a 1 px `--fl-border`, `--shadow-dialog` and
/// `--radius-dialog`, clipped, centred, [width] × [height] (its content's size where null) but at most the parent
/// less 48 per axis; it enters and leaves as [ZsSurfaceMotion.sheet].
///
/// **Keys and focus** (DS components/surfaces/Dialog.jsx:7-24; readme.md:145): Esc runs [onCancel], except while
/// [busy] or [closing]. After the first frame focus moves to [initialFocus], else to the sheet's first control, else
/// to the sheet itself; a new [initialFocus] while the sheet shows takes the focus too. Tab and Shift+Tab stay inside,
/// also from the sheet itself. When [closing] turns true the sheet takes no pointer and no focus, and focus returns to
/// the node that had it before the sheet opened (Claude's proposal: at the start of the exit rather than at unmount, so
/// no key reaches a leaving sheet), or at dispose if it never closed; an opener that is gone by then gets nothing.
/// VoiceOver reads the sheet as a route named [semanticLabel] until the exit starts; from then on it reads what lies
/// beneath again.
// WHY: Flutter needs a State as the vsync of the fade's AnimationController and for the FocusScopeNode it owns.
// ignore: extra_lints/avoid_stateful_widget
class ZsSheet extends StatefulWidget {
  /// Shows [child] on a sheet over a scrim.
  const ZsSheet({
    required this.semanticLabel,
    required this.onCancel,
    required this.child,
    this.busy = false,
    this.closing = false,
    this.onClosed,
    this.initialFocus,
    this.width,
    this.height,
    super.key,
  });

  /// The sheet's distance from the edges of its parent, both sides together: `max-width:calc(100% - 48px)` and
  /// `max-height:calc(100% - 48px)` (DS components/surfaces/surfaces.css:30).
  static const _margin = 48.0;
  static final _openViews = ValueNotifier<Set<int>>(const <int>{});

  // Sheets never stack, but two in one view must not let the first dispose drop the view.
  static final _sheetsPerView = <int, int>{};

  /// The ids of the Flutter views a sheet shows in, from its mount to its dispose — the menu bar greys what such a
  /// window must not do while it waits for an answer (Story 11.13). It changes during build and tree finalisation, so a
  /// listener must not rebuild synchronously; defer the rebuild (a microtask, as `AppMenuModel` does).
  // WHY: public API of the control, read by the app's menu bar model in another library.
  // ignore: extra_lints/prefer_widget_private_members
  static ValueListenable<Set<int>> get openViews => _openViews;

  static void _opened(int viewId) {
    _sheetsPerView[viewId] = (_sheetsPerView[viewId] ?? 0) + 1;
    _openViews.value = Set<int>.unmodifiable(_sheetsPerView.keys);
  }

  static void _gone(int viewId) {
    final int left = (_sheetsPerView[viewId] ?? 1) - 1;
    if (left > 0) {
      _sheetsPerView[viewId] = left;
      return;
    }
    _sheetsPerView.remove(viewId);
    _openViews.value = Set<int>.unmodifiable(_sheetsPerView.keys);
  }

  /// The name VoiceOver reads for the sheet (the dialog's title).
  final String semanticLabel;

  /// Runs on Esc, the sheet's cancel; the content's Cancel button calls it too.
  final VoidCallback onCancel;

  /// Whether the task runs (pushing): Esc does nothing.
  final bool busy;

  /// Whether the sheet is leaving; the parent keeps it mounted until [onClosed].
  final bool closing;

  /// Runs once when the exit completes.
  final VoidCallback? onClosed;

  /// The node that takes focus when the sheet opens; null for the first control.
  final FocusNode? initialFocus;

  /// The sheet's width; null for its content's.
  final double? width;

  /// The sheet's height; null for its content's.
  final double? height;

  /// The sheet's content.
  final Widget child;

  @override
  State<ZsSheet> createState() => _ZsSheetState();
}

class _ZsSheetState extends State<ZsSheet> with SingleTickerProviderStateMixin {
  late final _sheet = _SheetController(this);

  final _scrimGroup = BackdropKey();

  /// Moves the faded layer, and the content's state with it, when the scrim's filter comes or goes.
  final GlobalKey _layer = GlobalKey();

  @override
  void initState() {
    super.initState();
    _sheet
      ..addListener(() => widget.onClosed?.call())
      ..attach(closing: widget.closing, initialFocus: widget.initialFocus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sheet.start(View.of(context).viewId, ZsMotion.of(context));
  }

  @override
  void didUpdateWidget(ZsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sheet.follow(ZsMotion.of(context), closing: widget.closing, initialFocus: widget.initialFocus);
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsElevation elevation = ZsElevation.of(context);
    final bool closing = widget.closing;
    final CurvedAnimation fade = closing ? _sheet._fadeOut : _sheet._fadeIn;
    Widget layer = FadeTransition(
      key: _layer,
      opacity: fade,
      child: _SheetLayer(sheet: widget, controller: _sheet, colors: colors, elevation: elevation),
    );
    final ZsGlassFilter? blur = elevation.scrimBlur;
    if (blur != null) {
      final faded = layer;
      final double scrimAlpha = colors.scrim.a;
      layer = AnimatedBuilder(
        animation: fade,
        builder: (context, child) => BackdropFilter.grouped(
          filter: blur.toImageFilter(alpha: fade.value * (1 - scrimAlpha) / (1 - fade.value * scrimAlpha)),
          child: child,
        ),
        child: faded,
      );
    }
    // The filter changes every frame of the fade; the boundary keeps that repaint off the window around the sheet.
    return RepaintBoundary(
      child: SizedBox.expand(
        child: ClipRect(
          child: BackdropGroup(
            backdropKey: _scrimGroup,
            child: IgnorePointer(ignoring: closing, child: layer),
          ),
        ),
      ),
    );
  }
}

/// What the sheet owns beside its look: the fade, the focus scope, the opener focus returns to and the count in
/// [ZsSheet.openViews]. It is built with the sheet's vsync, keeps the `closing` and `initialFocus` it was last handed
/// for its post-frame focus moves, and notifies its listeners once each time the exit completes.
class _SheetController extends ChangeNotifier {
  _SheetController(TickerProvider vsync) : _fade = AnimationController(vsync: vsync) {
    _fade.addListener(_onTick);
  }

  static const _keys = <ShortcutActivator, Intent>{SingleActivator(LogicalKeyboardKey.escape): DismissIntent()};

  final AnimationController _fade;
  late final CurvedAnimation _fadeIn;

  /// Runs the controller back from 1 on the exit curve, flipped so the value is the remaining opacity.
  late final CurvedAnimation _fadeOut;

  final _scope = FocusScopeNode(debugLabel: 'ZsSheet');

  FocusNode? _opener;
  var _focusReturned = false;

  /// Whether the sheet leaves, and the node to focus first, as last handed in.
  var _closing = false;
  FocusNode? _initialFocus;

  /// Whether the running exit has reported its end.
  var _reported = false;
  var _started = false;

  /// The view this sheet counts in [ZsSheet.openViews].
  int? _viewId;

  // The first frame's focus move may run after the sheet is gone.
  var _disposed = false;

  /// Remembers the node focus returns to and moves focus into the sheet after the first frame.
  void attach({required bool closing, required FocusNode? initialFocus}) {
    _closing = closing;
    _initialFocus = initialFocus;
    _opener = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback(_focusInitial);
  }

  /// Counts the sheet in the view [viewId] and plays the entrance, once, when the view and the motion tokens are
  /// readable.
  void start(int viewId, ZsMotion motion) {
    if (!_started) {
      _started = true;
      _viewId = viewId;
      ZsSheet._opened(viewId);
      _fadeIn = CurvedAnimation(parent: _fade, curve: motion.easeState);
      _fadeOut = CurvedAnimation(parent: _fade, curve: motion.easeExit.flipped);
      _run(motion);
    }
  }

  /// Plays the exit or the entrance again when [closing] turns.
  void follow(ZsMotion motion, {required bool closing, required FocusNode? initialFocus}) {
    final moved = initialFocus != _initialFocus;
    _initialFocus = initialFocus;
    final WidgetsBinding binding = WidgetsBinding.instance;
    if (closing != _closing) {
      _closing = closing;
      _run(motion);
      // After this frame, so the focus this frame's ExcludeFocus gives up does not override the return.
      binding.addPostFrameCallback(closing ? (_) => _returnFocus() : _focusInitial);
    } else if (moved) {
      // The content's first control changed while it shows (a question that turns destructive): Space must not press
      // the old one.
      binding.addPostFrameCallback(_focusInitial);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_viewId case final int viewId) {
      ZsSheet._gone(viewId);
    }
    _returnFocus();
    _fadeIn.dispose();
    _fadeOut.dispose();
    _fade.dispose();
    _scope.dispose();
    super.dispose();
  }

  /// Esc: runs [onCancel] unless the sheet is [busy] or [closing].
  Object? cancel({required bool busy, required bool closing, required VoidCallback onCancel}) {
    if (!busy && !closing) {
      onCancel();
    }
    return null;
  }

  void _run(ZsMotion motion) {
    if (_closing) {
      _reported = false;
      _fade
        ..reverseDuration = motion.durExitLg
        ..reverse(from: 1);
    } else {
      _focusReturned = false;
      _fade
        ..duration = motion.durPop
        ..forward(from: 0);
    }
  }

  // On the frame the exit reaches its end, rather than on the next one, where the controller reports dismissed.
  void _onTick() {
    if (_closing && !_reported && _fade.value == 0) {
      _reported = true;
      notifyListeners();
    }
  }

  void _focusInitial([Duration? _]) {
    if (_disposed || _closing) {
      return;
    }
    final FocusNode? initial = _initialFocus;
    if (initial != null && initial.context != null && initial.canRequestFocus) {
      initial.requestFocus();
      return;
    }
    final FocusTraversalPolicy policy = FocusTraversalGroup.maybeOfNode(_scope) ?? ReadingOrderTraversalPolicy();
    (policy.findFirstFocus(_scope, ignoreCurrentFocus: true) ?? _scope).requestFocus();
  }

  void _returnFocus() {
    if (_focusReturned) {
      return;
    }
    _focusReturned = true;
    final FocusNode? opener = _opener;
    if (opener == null || opener == FocusManager.instance.rootScope || !(opener.context?.mounted ?? false)) {
      return;
    }
    opener.requestFocus();
  }
}

/// The faded layer's content: the scrim, which blocks the window's semantics while the sheet is open, and the sheet
/// centred in its margin.
class _SheetLayer extends StatelessWidget {
  const _SheetLayer({required this.sheet, required this.controller, required this.colors, required this.elevation});

  final ZsSheet sheet;
  final _SheetController controller;
  final ZsColors colors;
  final ZsElevation elevation;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      BlockSemantics(
        blocking: !sheet.closing,
        child: MouseRegion(
          cursor: SystemMouseCursors.basic,
          child: ColoredBox(color: colors.scrim),
        ),
      ),
      Center(
        child: Padding(
          padding: const EdgeInsets.all(ZsSheet._margin / 2),
          child: SizedBox(
            width: sheet.width,
            height: sheet.height,
            child: _SheetPanel(sheet: sheet, controller: controller, colors: colors, elevation: elevation),
          ),
        ),
      ),
    ],
  );
}

/// The sheet itself: the dialog route VoiceOver reads, entering and leaving on its surface, with the content in the
/// sheet's focus scope under its Esc shortcut, which runs [ZsSheet.onCancel] unless the sheet is busy or closing.
class _SheetPanel extends StatelessWidget {
  const _SheetPanel({required this.sheet, required this.controller, required this.colors, required this.elevation});

  final ZsSheet sheet;
  final _SheetController controller;
  final ZsColors colors;
  final ZsElevation elevation;

  @override
  Widget build(BuildContext context) {
    final bool closing = sheet.closing;
    return ExcludeSemantics(
      excluding: closing,
      child: Semantics(
        container: true,
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: sheet.semanticLabel,
        child: ZsSurfaceTransition(
          motion: ZsSurfaceMotion.sheet,
          closing: closing,
          child: ZsSurface(
            fill: colors.flBgSolid,
            sheen: colors.flSheen,
            border: colors.flBorder,
            shadow: elevation.shadowDialog,
            radius: ZsMetrics.of(context).radiusDialog,
            clip: true,
            child: ExcludeFocus(
              excluding: closing,
              child: Shortcuts(
                shortcuts: _SheetController._keys,
                child: Actions(
                  actions: <Type, Action<Intent>>{
                    DismissIntent: CallbackAction<DismissIntent>(
                      onInvoke: (_) => controller.cancel(busy: sheet.busy, closing: closing, onCancel: sheet.onCancel),
                    ),
                  },
                  child: FocusScope(node: controller._scope, child: sheet.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
