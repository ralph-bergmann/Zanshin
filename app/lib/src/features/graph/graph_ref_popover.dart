// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;

/// Where a ref popover hangs (Story 11.31), in global coordinates: the `card` it acts on (or a Bookmarks list row) and
/// the `chip` it came from — the bookmark circle, the tag pill — or null from the card menu.
typedef GraphRefAnchor = ({Rect card, Rect? chip});

/// The popover's distance from the card's side.
const double _gap = 12;

/// How far the popover's top sits above the chip's (or the card's) top, so its title lines up with the chip.
const double _lift = 11;

/// The popover's smallest distance to the overlay's edges.
const double _margin = 8;

/// Where a popover of [child]'s size goes in an overlay of [overlay]'s size (Feedback Study 4b), all in the overlay's
/// coordinates: right of the [card], 12 apart, its top 11 above the [chip]'s (else the card's) top; on the card's left
/// side when it would leave the overlay on the right; then kept 8 inside the overlay.
Offset graphRefPopoverOffset({required Size overlay, required Size child, required Rect card, Rect? chip}) {
  double left = card.right + _gap;
  if (left + child.width + _margin > overlay.width) {
    left = card.left - _gap - child.width;
  }
  final double top = (chip ?? card).top - _lift;
  return Offset(
    left.clamp(_margin, math.max(_margin, overlay.width - _margin - child.width)),
    top.clamp(_margin, math.max(_margin, overlay.height - _margin - child.height)),
  );
}

/// A ref popover (Story 11.31; DS `.zs-namepop`, components/menus/menus.css:75-84; Feedback Study 4b): the name field
/// and the move picker beside the card, nothing dimmed. It fills the root overlay and places itself at [anchor]
/// ([graphRefPopoverOffset]), [width] wide on the menu material with padding 12 and its parts 8 apart: the head (the
/// bold [title] over the dim "on ‹[id]› ‹[subject]›"), [children], the [command] in a quiet box, and the footer — the
/// [note] (default "↩ ‹[confirmLabel]› · Esc cancels") left and the small primary button right, which runs [onConfirm]
/// (null disables it) and is [busy] while a confirm waits. No Cancel button.
///
/// Esc, a click outside or VoiceOver's dismiss runs [onCancel]; after Esc, once [closing] or when it leaves, the focus
/// goes back to what had it when the popover opened. After
/// the first frame focus moves to [initialFocus]. It enters and leaves as [ZsSurfaceMotion.popover]; [onClosed] runs
/// once the exit ends, and while [closing] it takes no pointer and no key. VoiceOver reads it as a dialog named
/// [title]. Identifiers: [identifier], `‹identifier›-confirm`; the command's text is keyed `‹identifier›-command`.
// WHY: Flutter needs a State for the popover's FocusScopeNode and the node it gives the focus back to.
// ignore: extra_lints/avoid_stateful_widget
class GraphRefPopover extends StatefulWidget {
  /// A popover titled [title] at [anchor].
  const GraphRefPopover({
    required this.anchor,
    required this.width,
    required this.title,
    required this.id,
    required this.command,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onCancel,
    required this.identifier,
    required this.children,
    this.subject,
    this.note,
    this.initialFocus,
    this.busy = false,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// The name popover's width.
  static const double nameWidth = 320;

  /// The move picker's width.
  static const double moveWidth = 360;

  /// Where it hangs, in global coordinates.
  final GraphRefAnchor anchor;

  /// Its width.
  final double width;

  /// The title, also its VoiceOver name.
  final String title;

  /// The change id of the head's "on" line; null for none.
  final ZsChangeId? id;

  /// The change's subject after the id; null for none.
  final String? subject;

  /// The fields, the lists and the notes between the head and the command.
  final List<Widget> children;

  /// The live jj command; blank while there is none.
  final String command;

  /// The footer's left part; null for the keys' hint.
  final Widget? note;

  /// The small primary button's label, also the hint's verb.
  final String confirmLabel;

  /// Runs on the small primary button; null disables it.
  final VoidCallback? onConfirm;

  /// Whether a confirm waits for jj's answer: the button shows it and takes no press.
  final bool busy;

  /// Runs on Esc and a click outside.
  final VoidCallback onCancel;

  /// What takes the focus after the first frame.
  final FocusNode? initialFocus;

  /// Whether the popover leaves.
  final bool closing;

  /// Runs once the exit ends.
  final VoidCallback? onClosed;

  /// The popover's identifier.
  final String identifier;

  @override
  State<GraphRefPopover> createState() => _GraphRefPopoverState();
}

class _GraphRefPopoverState extends State<GraphRefPopover> {
  final _popover = _RefPopoverController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.closing) {
        _popover.focus(widget.initialFocus);
      }
    });
  }

  @override
  void didUpdateWidget(GraphRefPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing && !oldWidget.closing) {
      _popover.giveBack();
    }
  }

  @override
  void deactivate() {
    // Before the scope beneath detaches, while it still knows it has the focus.
    _popover.giveBack();
    super.deactivate();
  }

  @override
  void dispose() {
    _popover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final GraphRefPopover popover = widget;
    final bool closing = popover.closing;
    final RenderObject? theater = Overlay.maybeOf(context, rootOverlay: true)?.context.findRenderObject();
    final GraphRefAnchor anchor = popover.anchor;
    final Rect? chip = anchor.chip;
    return CustomSingleChildLayout(
      delegate: _RefPopoverLayout(
        card: _local(theater, anchor.card),
        chip: chip == null ? null : _local(theater, chip),
      ),
      child: IgnorePointer(
        ignoring: closing,
        child: ZsOverlayTapRegion(
          child: TapRegion(
            onTapOutside: (_) => closing ? null : popover.onCancel(),
            child: FocusScope(
              node: _popover.scope,
              onKeyEvent: (node, event) => _popover.onKey(event, closing: closing, onCancel: popover.onCancel),
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                scopesRoute: true,
                namesRoute: true,
                label: popover.title,
                identifier: popover.identifier,
                onDismiss: closing ? null : popover.onCancel,
                child: ZsSurfaceTransition(
                  motion: ZsSurfaceMotion.popover,
                  closing: closing,
                  onClosed: popover.onClosed,
                  child: _Card(popover: popover),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The popover's material, [GraphRefPopover.width] wide: head, content, command, footer.
class _Card extends StatelessWidget {
  const _Card({required this.popover});

  final GraphRefPopover popover;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: popover.width,
    child: ZsMenuMaterial(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: <Widget>[
          _Head(popover: popover),
          ...popover.children,
          _Command(popover: popover),
          _Footer(popover: popover),
        ],
      ),
    ),
  );
}

/// [rect] (global) in the coordinates of the root overlay's [theater]; as it is without a laid-out one.
Rect _local(RenderObject? theater, Rect rect) => theater is RenderBox && theater.hasSize
    ? Rect.fromPoints(theater.globalToLocal(rect.topLeft), theater.globalToLocal(rect.bottomRight))
    : rect;

/// What a ref popover keeps beside its widget: its focus scope and the node that had the focus when it opened, which
/// Esc, closing and leaving give the focus back to.
class _RefPopoverController {
  /// The popover's focus scope.
  final scope = FocusScopeNode(debugLabel: 'ref popover');

  /// What had the focus when the popover opened.
  final FocusNode? _opener = FocusManager.instance.primaryFocus;

  /// Moves the focus to [initial], else into the popover.
  void focus(FocusNode? initial) => (initial ?? scope).requestFocus();

  /// Esc, unless [closing]: the focus goes back to the opener and [onCancel] runs.
  KeyEventResult onKey(KeyEvent event, {required bool closing, required VoidCallback onCancel}) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape || closing) {
      return KeyEventResult.ignored;
    }
    giveBack();
    onCancel();
    return KeyEventResult.handled;
  }

  /// Gives the focus back to the opener, while it is still mounted and the popover holds the focus.
  void giveBack() {
    final FocusNode? opener = _opener;
    if (scope.hasFocus && opener != null && opener.context != null) {
      opener.requestFocus();
    }
  }

  void dispose() => scope.dispose();
}

/// The bold title over the dim "on ‹id› ‹subject›".
class _Head extends StatelessWidget {
  const _Head({required this.popover});

  final GraphRefPopover popover;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? subject = popover.subject;
    final ZsChangeId? id = popover.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            popover.title,
            style: ZsType.control.copyWith(
              fontWeight: FontWeight.w600,
              fontVariations: const <FontVariation>[FontVariation.weight(600)],
              color: colors.text,
            ),
          ),
        ),
        if (id != null)
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                toastSpan(context.l10n.nameSheetOn(toastSlot(0)), <InlineSpan>[
                  id.span(
                    ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
                    strong: colors.text,
                  ),
                ]),
                if (subject != null && subject.isNotEmpty) TextSpan(text: ' $subject'),
              ],
            ),
            key: ValueKey<String>('${popover.identifier}-on'),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
          ),
      ],
    );
  }
}

/// The live command in a quiet box; blank while there is none.
class _Command extends StatelessWidget {
  const _Command({required this.popover});

  final GraphRefPopover popover;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String command = popover.command;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.flHover,
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusSm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(
          command.isEmpty ? ' ' : command,
          key: ValueKey<String>('${popover.identifier}-command'),
          style: ZsType.id.copyWith(fontSize: ZsType.fsSm, height: 1.5, color: colors.textMuted),
        ),
      ),
    );
  }
}

/// The note (default: the keys' hint) left, the small primary button right.
class _Footer extends StatelessWidget {
  const _Footer({required this.popover});

  final GraphRefPopover popover;

  @override
  Widget build(BuildContext context) {
    final String label = popover.confirmLabel;
    return Row(
      spacing: 8,
      children: <Widget>[
        Expanded(
          child:
              popover.note ??
              Text(
                context.l10n.nameSheetHint(label),
                style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: ZsColors.of(context).textFaint),
              ),
        ),
        ZsButton(
          label: label,
          variant: ZsButtonVariant.primary,
          busy: popover.busy,
          identifier: '${popover.identifier}-confirm',
          onPressed: popover.onConfirm,
        ),
      ],
    );
  }
}

/// Places the popover by [graphRefPopoverOffset] in the overlay it fills.
class _RefPopoverLayout extends SingleChildLayoutDelegate {
  _RefPopoverLayout({required this.card, required this.chip});

  final Rect card;
  final Rect? chip;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(
    Size(math.max(0, constraints.maxWidth - 2 * _margin), math.max(0, constraints.maxHeight - 2 * _margin)),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      graphRefPopoverOffset(overlay: size, child: childSize, card: card, chip: chip);

  @override
  bool shouldRelayout(_RefPopoverLayout oldDelegate) => oldDelegate.card != card || oldDelegate.chip != chip;
}
