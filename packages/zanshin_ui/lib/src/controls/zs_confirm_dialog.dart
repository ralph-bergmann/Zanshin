// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/zs_localizations.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../materials/zs_sheet.dart';
import '../zs_strings.dart';
import 'zs_button.dart';
import 'zs_control.dart';
import 'zs_control_text.dart';
import 'zs_default_button_scope.dart';
import 'zs_scroll_area.dart';

/// The confirmation sheet for the few things `jj undo` cannot take back (DS
/// components/controls/ConfirmDialog.{d.ts,jsx,prompt.md}; controls.css:135-145), the content of 11.2's `ZsSheet`
/// ([width], 420 by default): padding 20 20 16, rows 10 apart — the title (600 `--fs-lg`/1.35, `--tracking-dialog`; warn adds
/// `ZI.conflict` lg in `--warn`), the [body] (`--fs-control`/1.5 in `--text-muted`), the exact command [cmd] in a well
/// (padding 8 10, radius `--radius-md`, `--code-bg`, a 1 px `--fl-border`, `--fs-id` mono/1.55), and the footer 8
/// below: the destructive hint "⌘↩ confirms" (`--fs-sm`, `--text-faint`) on the left, then Cancel, an optional
/// secondary choice ([secondaryLabel], quiet like Cancel) and the confirm button (md; destructive or the gold primary),
/// 8 apart. With a secondary choice the hint gives way and the buttons sit right-aligned. Without [confirmLabel] there
/// is no confirm button and no hint: the choices are Cancel and the secondary one. When the height is not enough, the
/// body and the command scroll between the title and the footer.
///
/// **Keys.** ↩ runs the default button wherever the focus is (a `ZsDefaultButtonScope`); Space presses the focused
/// button. Destructive: Cancel is the default and has the focus, ⌘↩ confirms. Warn and standard: the gold primary is
/// the default and has the focus; without a confirm button Cancel is the default and has the focus. Esc cancels; Tab
/// stays inside; a click on the scrim does nothing; focus returns to the opener (all `ZsSheet`'s). While [busy] the
/// confirm button shows a spinner and ⌘↩, ↩ and Esc do nothing. VoiceOver: the sheet named by the title.
// WHY: Flutter needs a State for the buttons' FocusNodes and the body's ScrollController it owns.
// ignore: extra_lints/avoid_stateful_widget
class ZsConfirmDialog extends StatefulWidget implements ZsControl {
  /// A confirmation asking [title].
  const ZsConfirmDialog({
    required this.title,
    required this.onCancel,
    this.confirmLabel,
    this.onConfirm,
    this.secondaryLabel,
    this.onSecondary,
    this.body,
    this.cmd,
    this.cancelLabel,
    this.tone = ZsConfirmTone.destructive,
    this.busy = false,
    this.closing = false,
    this.onClosed,
    this.width = 420,
    this.identifier,
    super.key,
  });

  /// The question, in sentence case, ending with "?".
  final String title;

  /// What changes and what cannot be recovered.
  final Widget? body;

  /// The exact jj command, shown in a mono well.
  final String? cmd;

  /// The confirm button's verb ("Clear history"); no confirm button when null.
  final String? confirmLabel;

  /// The secondary choice's label, between Cancel and the confirm button; none when null.
  final String? secondaryLabel;

  /// The cancel button's label; "Cancel" when null.
  final String? cancelLabel;

  /// Destructive, warn or standard.
  final ZsConfirmTone tone;

  /// Runs on the confirm button and ⌘↩; the button is off while this is null.
  final VoidCallback? onConfirm;

  /// Runs on the secondary button.
  final VoidCallback? onSecondary;

  /// Runs on Cancel and Esc.
  final VoidCallback onCancel;

  /// Whether the confirmed action runs.
  final bool busy;

  /// Whether the sheet leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  /// The sheet's width.
  final double width;

  @override
  final String? identifier;

  @override
  State<ZsConfirmDialog> createState() => _ZsConfirmDialogState();
}

/// A confirmation's tone (DS components/controls/ConfirmDialog.d.ts).
enum ZsConfirmTone {
  /// The filled red button is the one primary; focus starts on Cancel; ⌘↩ confirms.
  destructive,

  /// The gold primary, focused; the `conflict` mark in `--warn` before the title.
  warn,

  /// The gold primary, focused.
  standard,
}

class _ZsConfirmDialogState extends State<ZsConfirmDialog> {
  final _nodes = _ConfirmNodes();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _nodes.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsConfirmDialog dialog = widget;
    // A destructive dialog confirms only on ⌘↩.
    final destructive = dialog.tone == ZsConfirmTone.destructive;
    // Cancel is the default button and has the focus; otherwise the confirm button is and has it.
    final bool cancelIsDefault = destructive || dialog.confirmLabel == null;
    return ZsSheet(
      semanticLabel: widget.title,
      onCancel: widget.onCancel,
      busy: widget.busy,
      closing: widget.closing,
      onClosed: widget.onClosed,
      initialFocus: cancelIsDefault ? _nodes.cancel : _nodes.confirm,
      width: widget.width,
      child: Semantics(
        identifier: widget.identifier,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: (node, event) => _confirmKey(event, destructive: destructive, dialog: dialog),
          child: ZsDefaultButtonScope(
            onDefault: dialog.busy ? null : (cancelIsDefault ? dialog.onCancel : dialog.onConfirm),
            child: Padding(
              // `padding:20px 20px 16px` (DS components/controls/controls.css:136).
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: <Widget>[
                  _ConfirmTitle(dialog: dialog, colors: colors),
                  if (dialog.body != null || dialog.cmd != null)
                    Flexible(
                      child: _ConfirmBody(dialog: dialog, scroll: _scroll, colors: colors),
                    ),
                  _ConfirmFooter(dialog: dialog, destructive: destructive, nodes: _nodes, colors: colors),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [dialog]'s title, after the warn tone's `conflict` mark.
class _ConfirmTitle extends StatelessWidget {
  const _ConfirmTitle({required this.dialog, required this.colors});

  final ZsConfirmDialog dialog;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: <Widget>[
      if (dialog.tone == ZsConfirmTone.warn) ZanshinIcon(ZI.conflict, size: ZsIconSize.lg, color: colors.warn),
      Expanded(
        child: Text(
          dialog.title,
          style: zsSans(ZsType.fsLg, weight: FontWeight.w600, height: ZsType.lhSnug).copyWith(
            color: colors.text,
            letterSpacing: ZsType.trackingDialog * ZsType.fsLg,
          ),
        ),
      ),
    ],
  );
}

/// [dialog]'s body and command, scrolling on [scroll] when the height is not enough for them.
class _ConfirmBody extends StatelessWidget {
  const _ConfirmBody({required this.dialog, required this.scroll, required this.colors});

  final ZsConfirmDialog dialog;
  final ScrollController scroll;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final Widget? body = dialog.body;
    final String? cmd = dialog.cmd;
    return ZsScrollArea(
      controller: scroll,
      child: SingleChildScrollView(
        controller: scroll,
        // Empty space beside the body goes on moving the dialog's window.
        hitTestBehavior: HitTestBehavior.deferToChild,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: <Widget>[
            if (body != null)
              DefaultTextStyle.merge(
                style: zsSans(ZsType.fsControl, height: ZsType.lhUi).copyWith(color: colors.textMuted),
                child: body,
              ),
            if (cmd != null) _ConfirmCommand(cmd: cmd, colors: colors, radius: ZsMetrics.of(context).radiusMd),
          ],
        ),
      ),
    );
  }
}

/// The exact jj command [cmd] in its mono well.
class _ConfirmCommand extends StatelessWidget {
  const _ConfirmCommand({required this.cmd, required this.colors, required this.radius});

  final String cmd;
  final ZsColors colors;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.codeBg,
      border: Border.all(color: colors.flBorder),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Padding(
      // `padding:8px 10px` inside the 1 px border (DS components/controls/controls.css:143).
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      child: Text(cmd, style: zsMono(ZsType.fsId, height: 1.55).copyWith(color: colors.textMuted)),
    ),
  );
}

/// [dialog]'s footer: the destructive shortcut hint, Cancel and the confirm button on [nodes].
class _ConfirmFooter extends StatelessWidget {
  const _ConfirmFooter({
    required this.dialog,
    required this.destructive,
    required this.nodes,
    required this.colors,
  });

  final ZsConfirmDialog dialog;
  final bool destructive;
  final _ConfirmNodes nodes;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final ZsLocalizations strings = zsStrings(context);
    final String? confirmLabel = dialog.confirmLabel;
    final String? secondaryLabel = dialog.secondaryLabel;
    final buttons = <Widget>[
      ZsButton(
        label: dialog.cancelLabel ?? strings.confirmCancel,
        size: ZsButtonSize.md,
        focusNode: nodes.cancel,
        onPressed: () => _unlessBusy(dialog, dialog.onCancel),
      ),
      if (secondaryLabel != null)
        ZsButton(
          label: secondaryLabel,
          size: ZsButtonSize.md,
          onPressed: () => _unlessBusy(dialog, dialog.onSecondary),
        ),
      if (confirmLabel != null)
        ZsButton(
          label: confirmLabel,
          size: ZsButtonSize.md,
          variant: destructive ? ZsButtonVariant.destructive : ZsButtonVariant.primary,
          focusNode: nodes.confirm,
          busy: dialog.busy,
          onPressed: dialog.onConfirm == null ? null : () => _unlessBusy(dialog, dialog.onConfirm),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      // A secondary choice takes the hint's room: the buttons sit right-aligned and wrap rather than overflow.
      child: secondaryLabel != null
          ? Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: buttons)
          : Row(
              spacing: 8,
              children: <Widget>[
                Expanded(
                  child: destructive && confirmLabel != null
                      ? Text(
                          strings.confirmShortcutHint,
                          style: zsSans(ZsType.fsSm, height: ZsType.lhSnug).copyWith(color: colors.textFaint),
                        )
                      : const SizedBox.shrink(),
                ),
                ...buttons,
              ],
            ),
    );
  }
}

/// Runs [action] unless [dialog]'s confirmed action runs.
void _unlessBusy(ZsConfirmDialog dialog, VoidCallback? action) {
  if (!dialog.busy) {
    action?.call();
  }
}

/// The dialog's two button focus nodes.
class _ConfirmNodes {
  /// Cancel's focus.
  final cancel = FocusNode(debugLabel: 'ZsConfirmDialog cancel');

  /// The confirm button's focus.
  final confirm = FocusNode(debugLabel: 'ZsConfirmDialog confirm');

  void dispose() {
    cancel.dispose();
    confirm.dispose();
  }
}

/// ⌘↩ confirms a [destructive] [dialog] unless the confirmed action runs; without a confirm button it does nothing.
KeyEventResult _confirmKey(KeyEvent event, {required bool destructive, required ZsConfirmDialog dialog}) {
  final LogicalKeyboardKey key = event.logicalKey;
  if (key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) {
    return KeyEventResult.ignored;
  }
  final HardwareKeyboard keyboard = HardwareKeyboard.instance;
  // With ⌃ it stays unhandled: ⌃↩ is the Mac's context-menu key.
  if (!keyboard.isMetaPressed || keyboard.isControlPressed) {
    return KeyEventResult.ignored;
  }
  final VoidCallback? confirm = dialog.onConfirm;
  if (confirm == null) {
    return KeyEventResult.handled;
  }
  if (!destructive) {
    return KeyEventResult.ignored;
  }
  if (event is KeyDownEvent && !dialog.busy) {
    confirm();
  }
  return KeyEventResult.handled;
}
