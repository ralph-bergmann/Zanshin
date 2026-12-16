// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:ui' show FlutterView;

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show SelectionArea;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';

/// `ZsChangeId.span` and `ZsCommitId.span`.
typedef _IdSpan = TextSpan Function(TextStyle style, {required Color strong});

/// A change id or commit id that copies itself, in the inspector's header and in every peek: the short id with its
/// unique prefix set off, and `jj` or `git` lowered after it.
///
/// "Click to copy" over the full id is its tooltip. A click writes the full id to the clipboard and shows "Copied" under
/// it for a moment; a refused write opens a popover with the full id as selectable text, until a click outside or Esc.
/// It is a Tab stop, ↩ and Space copy too, and the result is announced; a host that must not have Tab stops puts an
/// `ExcludeFocus` around it.
// WHY: Flutter needs a State for the bubble's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class CopyId extends StatefulWidget {
  /// The change [id], with its `/n` where it has one.
  CopyId.change(ZsChangeId id, {required this.identifier, this.fontSize = ZsType.fsId, super.key})
    : _span = id.span,
      _label = id.short(),
      _full = id.full,
      _tool = 'jj'; // l10n-ignore: the tool's name

  /// The commit [id]. VoiceOver reads it whole.
  CopyId.commit(ZsCommitId id, {required this.identifier, this.fontSize = ZsType.fsId, super.key})
    : _span = id.span,
      _label = id.id,
      _full = id.id,
      _tool = 'git'; // l10n-ignore: the tool's name

  /// How long "Copied" shows.
  static const _copiedFor = Duration(milliseconds: 1300);

  /// The semantics identifier of the id; its popover's is this one with `-popover` after it.
  final String identifier;

  /// The size of the id's text.
  final double fontSize;

  final _IdSpan _span;
  final String _label;
  final String _full;
  final String _tool;

  @override
  State<CopyId> createState() => _CopyIdState();
}

class _CopyIdState extends State<CopyId> with SingleTickerProviderStateMixin {
  late final _id = _CopyIdController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _id.fade
      ..duration = motion.durHover
      ..reverseDuration = motion.durExit;
  }

  @override
  void didUpdateWidget(CopyId oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._full != oldWidget._full) {
      _id.idChanged();
    }
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _CopyIdBody(id: widget, controller: _id);
}

/// [id]'s text, its tooltip and its "Copied".
class _CopyIdBody extends StatelessWidget {
  const _CopyIdBody({required this.id, required this.controller});

  final CopyId id;
  final _CopyIdController controller;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final LayerLink link = controller.link;
    final Widget text = _CopyIdText(
      id: id._span(
        ZsType.id.copyWith(fontSize: id.fontSize, color: colors.textFaint),
        strong: colors.text,
      ),
      tool: id._tool,
    );
    return OverlayPortal(
      controller: controller.copied,
      overlayChildBuilder: (context) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          offset: const Offset(0, 8),
          child: IgnorePointer(
            child: controller.copiedId == id._full
                ? ZsTooltipBubble(animation: controller.fade, message: l10n.inspectorIdCopied)
                : null,
          ),
        ),
      ),
      child: CompositedTransformTarget(
        link: link,
        child: ZsTooltip(
          message: l10n.inspectorCopyId,
          cmd: id._full,
          child: ZsControlCore(
            identifier: id.identifier,
            onActivate: () => _copy(context, id, controller),
            cursor: SystemMouseCursors.click,
            ring: ZsRingPlacement.outside,
            ringRadius: 3,
            semantics: SemanticsProperties(button: true, label: id._label, hint: l10n.inspectorCopyIdHint),
            builder: (context, status) => text,
          ),
        ),
      ),
    );
  }
}

/// Copies [id], whose body's [context] it is. Everything the answer needs is read first: the peek around the id may be
/// gone when the clipboard answers.
void _copy(BuildContext context, CopyId id, _CopyIdController controller) {
  final AppLocalizations l10n = context.l10n;
  final OverlayState overlay = Overlay.of(context);
  final box = context.findRenderObject()! as RenderBox;
  final Rect at = MatrixUtils.transformRect(
    box.getTransformTo(overlay.context.findRenderObject()),
    Offset.zero & box.size,
  );
  final CapturedThemes themes = InheritedTheme.capture(from: context, to: overlay.context);
  VoidCallback openPopover() {
    if (!overlay.mounted) {
      return () {};
    }
    OverlayEntry? entry;
    void close() {
      entry
        ?..remove()
        ..dispose();
      entry = null;
    }

    overlay.insert(
      entry = OverlayEntry(
        builder: (_) => themes.wrap(
          _CopyIdPopover(full: id._full, identifier: '${id.identifier}-popover', id: at, onClose: close),
        ),
      ),
    );
    return close;
  }

  unawaited(
    controller.copy(
      id._full,
      warmFor: ZsMotion.of(context).durTooltipWarm,
      copiedText: l10n.inspectorIdCopied,
      failedText: l10n.inspectorIdCopyFailed,
      view: View.of(context),
      direction: Directionality.of(context),
      openPopover: openPopover,
    ),
  );
}

/// A copy id's text: [id], then [tool] lowered in `--text-faint`.
class _CopyIdText extends StatelessWidget {
  const _CopyIdText({required this.id, required this.tool});

  final TextSpan id;
  final String tool;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: <InlineSpan>[
        id,
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Transform.translate(
            offset: const Offset(1, 3),
            child: Text(
              tool,
              style: ZsType.id.copyWith(fontSize: ZsType.fs2xs, color: ZsColors.of(context).textFaint),
            ),
          ),
        ),
      ],
    ),
    // The line's own style, so that the subscript sits on the id's baseline.
    style: id.style,
    maxLines: 1,
    softWrap: false,
  );
}

/// What a [CopyId] does beside showing itself: the copy, and the "Copied" bubble with its fade and timer.
class _CopyIdController {
  _CopyIdController({required TickerProvider vsync}) : fade = AnimationController(vsync: vsync);

  final link = LayerLink();
  final copied = OverlayPortalController();
  final AnimationController fade;

  /// The full id that "Copied" is about. The bubble shows only under this one: when the clipboard answers, the widget can
  /// stand for another id.
  String? copiedId;
  Timer? _timer;
  var _disposed = false;

  /// Closes the popover of the last refused copy.
  VoidCallback? _closePopover;

  /// Copies [full]; "Copied" starts the tooltips' warm window of [warmFor] as it leaves. [openPopover] shows [full] when
  /// the clipboard refuses, also when the id is gone by then, and returns what closes it. [copiedText] or [failedText]
  /// is announced on [view] in [direction]: the bubble and the popover lie outside the id's node.
  Future<void> copy(
    String full, {
    required Duration warmFor,
    required String copiedText,
    required String failedText,
    required FlutterView view,
    required TextDirection direction,
    required ValueGetter<VoidCallback> openPopover,
  }) async {
    var refused = false;
    try {
      await Clipboard.setData(ClipboardData(text: full));
    } on Exception {
      refused = true;
    }
    unawaited(SemanticsService.sendAnnouncement(view, refused ? failedText : copiedText, direction));
    _closePopover?.call();
    _closePopover = refused ? openPopover() : null;
    if (_disposed) {
      return;
    }
    _timer?.cancel();
    if (refused) {
      copied.hide();
      return;
    }
    copiedId = full;
    copied.show();
    fade.forward(from: 0);
    _timer = Timer(CopyId._copiedFor, () async {
      ZsTooltip.markClosed(warmFor);
      await fade.reverse();
      if (!_disposed) {
        copied.hide();
      }
    });
  }

  /// Ends "Copied": the widget stands for another id now. [copied] itself stays open, as it must not be hidden while the
  /// widget updates.
  void idChanged() {
    _timer?.cancel();
    copiedId = null;
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    fade.dispose();
  }
}

/// The popover a refused copy opens at the [id]'s rect: the [full] id as selectable text. It stands on its own in the
/// overlay, so that it stays when the peek with the id closes.
// WHY: Flutter needs a State to own the FocusNode; it gives the focus back to what had it as the popover closes.
// ignore: extra_lints/avoid_stateful_widget
class _CopyIdPopover extends StatefulWidget {
  const _CopyIdPopover({
    required this.full,
    required this.identifier,
    required this.id,
    required this.onClose,
  });

  final String full;
  final String identifier;
  final Rect id;
  final VoidCallback onClose;

  @override
  State<_CopyIdPopover> createState() => _CopyIdPopoverState();
}

class _CopyIdPopoverState extends State<_CopyIdPopover> {
  final _focus = FocusNode(debugLabel: 'copy id popover');

  @override
  void initState() {
    super.initState();
    // Taken even from a focused graph, so that Esc reaches the popover first.
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
    delegate: _BelowId(widget.id),
    child: TapRegion(
      onTapOutside: (_) => widget.onClose(),
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        },
        child: Focus(
          focusNode: _focus,
          child: ZsMenuMaterial(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Semantics(
              identifier: widget.identifier,
              child: SelectionArea(
                child: Text(widget.full, style: ZsType.id.copyWith(color: ZsColors.of(context).text)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Places the popover 8 px under [id] from its left edge, or above it without room below, 8 px inside the window.
class _BelowId extends SingleChildLayoutDelegate {
  const _BelowId(this.id);

  static const double _gap = 8;

  final Rect id;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.deflate(const EdgeInsets.all(_gap)).loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => positionDependentBox(
    size: size,
    childSize: childSize,
    target: Offset(id.left + childSize.width / 2, id.center.dy),
    preferBelow: true,
    verticalOffset: id.height / 2 + _gap,
    margin: _gap,
  );

  @override
  bool shouldRelayout(_BelowId oldDelegate) => oldDelegate.id != id;
}
