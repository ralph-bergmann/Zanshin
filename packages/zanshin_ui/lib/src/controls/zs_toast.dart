// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show RenderParagraph, RenderProxyBox, SemanticsProperties, SemanticsRole;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../materials/zs_glass.dart';
import '../zs_strings.dart';
import 'zs_control_core.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';
import 'zs_tooltip.dart';

/// The operation toast's look (DS components/overlays/Toast.{jsx,prompt.md}; overlays.css:4-22): a 36 px
/// (`--control-lg`) glass pill — `ZsGlass(fill: strong, blur: regular, radius: radiusPill)`, warn tinted with
/// `--warn-bg` and edged in `--warn` at 62 %, error the same with `--rem-bg` / `--rem` — padding 0 5 0 15, gap 8;
/// the warn or error glyph (md, margin-left −3), [message] in `--type-control` `--text` on one line, ellipsized (with
/// [maxLines] above 1 on up to that many lines, line height 1.35, 8 above and below: at least 36 px high, the toast
/// grows with them and keeps the corners of the 36 px pill); the [actions] as 26 px (`--control-sm`) quiet pills,
/// padding 0 13, margin-left 4, 500 `--text` on `--fl-hover` → hover `--fl-on` → pressed `--fl-press`, each with its
/// command as tooltip; × a 26 px circle, `ZI.close` xs in `--text-dim`, hover `--fl-hover` / `--text`, pressed
/// `--fl-on`, labelled "Dismiss". Focus rings are `--focus-ring`.
///
/// Look only: the host places, times and animates it. [tooltip] shows over the text (a report with several lines).
/// [actionFocusSkip] keeps the buttons out of Tab (the toast is not in the Tab order while you work; DS
/// Toast.prompt.md:15) — they still take focus when it is moved to them. VoiceOver: success and warn are a polite live
/// region, error a `SemanticsRole.alert`; the label is [semanticsLabel] or the plain text.
// WHY: Flutter needs a State for the buttons' FocusNodes it owns.
// ignore: extra_lints/avoid_stateful_widget
class ZsToast extends StatefulWidget {
  /// A toast saying [message].
  const ZsToast({
    required this.message,
    this.tone = ZsToastTone.success,
    this.actions = const <ZsToastAction>[],
    this.onDismiss,
    this.tooltip,
    this.tooltipMono = false,
    this.actionFocusSkip = false,
    this.onLines,
    this.maxLines = 1,
    this.lead,
    this.semanticsLabel,
    this.identifier,
    super.key,
  });

  /// The text, its ids in mono.
  final InlineSpan message;

  /// What VoiceOver says instead of [message]'s plain text; null for that text.
  final String? semanticsLabel;

  /// How many lines of [message] show at most, the rest ellipsized. Above 1 the toast grows with them.
  final int maxLines;

  /// The start of [message] that never takes more than one line: when it does not fit on one, [message] shows one line
  /// whatever [maxLines] says, and without a [tooltip] of its own the toast's tooltip says the whole [message]. Null for
  /// a message that may wrap anywhere.
  final InlineSpan? lead;

  /// The tone.
  final ZsToastTone tone;

  /// Undo, Redo, Retry.
  final List<ZsToastAction> actions;

  /// The ×; none without it.
  final VoidCallback? onDismiss;

  /// A tooltip over the text.
  final String? tooltip;

  /// The [tooltip] is jj's own text: shown in mono, its lines kept ([ZsTooltip.mono]).
  final bool tooltipMono;

  /// Whether Tab skips the buttons.
  final bool actionFocusSkip;

  /// Called after the frame with how many lines of [message] show, wrapped ones included: the first time, and whenever
  /// the number changes. The host times the toast by it.
  final ValueChanged<int>? onLines;

  /// The toast's `Semantics(identifier:)`.
  final String? identifier;

  @override
  State<ZsToast> createState() => _ZsToastState();
}

/// A toast's tone (DS components/overlays/Toast.jsx:5; overlays.css:7-11).
enum ZsToastTone {
  /// What happened, with Undo: no glyph.
  success,

  /// Refused, nothing changed: the `conflict` glyph in `--warn`.
  warn,

  /// Failed, with an action such as Retry: the `alert` glyph in `--rem`, role alert.
  error,
}

/// One of a toast's quiet pill buttons (Undo, Redo, Retry).
@immutable
class ZsToastAction {
  /// A button labelled [label] whose tooltip says what it does ([tooltip]) over the jj command it runs ([cmd]).
  const ZsToastAction({
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.cmd,
    this.identifier,
  });

  /// The verb.
  final String label;

  /// What the action does to the user's work, as one plain sentence.
  final String tooltip;

  /// The jj command it runs, shown under [tooltip].
  final String? cmd;

  /// Runs on activation.
  final VoidCallback onPressed;

  /// The button's `Semantics(identifier:)`.
  final String? identifier;
}

/// The host's copy of a [ZsToast] with what only the host knows.
extension ZsToastForHost on ZsToast {
  /// This toast with the host's [actionFocusSkip], [onLines] and [semanticsLabel]; without the last it keeps its own.
  // WHY: the host reads the copy as a ZsToast, its fields as data; a widget class would lose the type.
  // ignore: extra_lints/avoid_returning_widgets
  ZsToast forHost({required bool actionFocusSkip, ValueChanged<int>? onLines, String? semanticsLabel}) => ZsToast(
    message: message,
    tone: tone,
    actions: actions,
    onDismiss: onDismiss,
    tooltip: tooltip,
    tooltipMono: tooltipMono,
    actionFocusSkip: actionFocusSkip,
    onLines: onLines,
    maxLines: maxLines,
    lead: lead,
    semanticsLabel: semanticsLabel ?? this.semanticsLabel,
    identifier: identifier,
    key: key,
  );
}

class _ZsToastState extends State<ZsToast> {
  final _nodes = _ToastNodes();

  @override
  void dispose() {
    _nodes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsToastTone tone = widget.tone;
    final metrics = ZsMetrics.of(context);
    final ZsColors colors = ZsColors.of(context);
    final String? glyph = switch (tone) {
      ZsToastTone.success => null,
      ZsToastTone.warn => ZI.conflict,
      ZsToastTone.error => ZI.alert,
    };
    final glass = ZsGlass(
      fill: ZsGlassFill.strong,
      // Half-circle ends as high as several lines would cut their corners: the one-line pill's stay (`border-radius`,
      // DS components/overlays/overlays.css `.zs-toast.is-multiline`).
      radius: widget.maxLines > 1 ? metrics.controlLg / 2 : metrics.radiusPill,
      // Warn and error are tinted and edged in their tone, so they are noticed; success stays neutral (DS
      // components/overlays/overlays.css `.zs-toast.is-warn`, `.is-error`).
      tint: switch (tone) {
        ZsToastTone.success => null,
        ZsToastTone.warn => colors.warnBg,
        ZsToastTone.error => colors.remBg,
      },
      border: switch (tone) {
        ZsToastTone.success => null,
        ZsToastTone.warn => colors.warn.withValues(alpha: .62),
        ZsToastTone.error => colors.rem.withValues(alpha: .62),
      },
      // `padding:0 5px 0 15px`; the glyph's `margin-left:-3px` (DS components/overlays/overlays.css `.zs-toast`,
      // `.zs-toast-ic`).
      padding: EdgeInsets.only(left: glyph == null ? 15 : 12, right: 5),
      child: _ToastRow(toast: widget, nodes: _nodes, glyph: glyph),
    );
    return Semantics(
      container: true,
      identifier: widget.identifier,
      liveRegion: tone != ZsToastTone.error,
      role: tone == ZsToastTone.error ? SemanticsRole.alert : null,
      label: widget.semanticsLabel ?? widget.message.toPlainText(),
      child: widget.maxLines > 1
          ? ConstrainedBox(
              constraints: BoxConstraints(minHeight: metrics.controlLg),
              child: glass,
            )
          : SizedBox(height: metrics.controlLg, child: glass),
    );
  }
}

/// The toast's glyph, message, action buttons and ×, in a row.
class _ToastRow extends StatelessWidget {
  const _ToastRow({required this.toast, required this.nodes, required this.glyph});

  final ZsToast toast;
  final _ToastNodes nodes;
  final String? glyph;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final List<ZsToastAction> actions = toast.actions;
    final String? glyph = this.glyph;
    final String? hover = toast.tooltip;
    final bool multiline = toast.maxLines > 1;
    final InlineSpan? lead = multiline ? toast.lead : null;
    Widget text = lead == null
        ? _ToastText(toast: toast, maxLines: toast.maxLines)
        : _ToastLedText(toast: toast, lead: lead);
    if (hover != null) {
      text = ZsTooltip(message: hover, placement: ZsTooltipPlacement.above, mono: toast.tooltipMono, child: text);
    }
    if (multiline) {
      // `margin-block:8px` (DS components/overlays/overlays.css `.zs-toast.is-multiline .zs-toast-t`).
      text = Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: text);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: <Widget>[
        if (glyph != null)
          ZanshinIcon(glyph, size: ZsIconSize.md, color: toast.tone == ZsToastTone.warn ? colors.warn : colors.rem),
        Flexible(child: ExcludeSemantics(child: text)),
        for (final (int i, ZsToastAction action) in actions.indexed)
          Padding(
            // `margin-left:4px` (DS components/overlays/overlays.css:17).
            padding: EdgeInsets.only(left: i == 0 ? 4 : 0),
            child: _ActionButton(
              action: action,
              focusNode: nodes.node(i, skip: toast.actionFocusSkip),
            ),
          ),
        if (toast.onDismiss case final VoidCallback dismiss)
          _DismissButton(
            onPressed: dismiss,
            focusNode: nodes.node(actions.length, skip: toast.actionFocusSkip),
          ),
      ],
    );
  }
}

/// The message of [toast] on all its lines while its [lead] fits on one, else on one line.
class _ToastLedText extends StatelessWidget {
  const _ToastLedText({required this.toast, required this.lead});

  final ZsToast toast;
  final InlineSpan lead;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (_fitsOneLine(context, lead, constraints.maxWidth)) {
        return _ToastText(toast: toast, maxLines: toast.maxLines);
      }
      final line = _ToastText(toast: toast, maxLines: 1);
      // What the one line cuts shows nowhere else.
      return toast.tooltip == null
          ? ZsTooltip(message: toast.message.toPlainText(), placement: ZsTooltipPlacement.above, child: line)
          : line;
    },
  );
}

/// Whether [text], in the toast's style, fits on one line of [width].
bool _fitsOneLine(BuildContext context, InlineSpan text, double width) {
  final painter = TextPainter(
    text: TextSpan(style: DefaultTextStyle.of(context).style.merge(ZsType.control), children: <InlineSpan>[text]),
    maxLines: 1,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width);
  final bool fits = !painter.didExceedMaxLines;
  painter.dispose();
  return fits;
}

/// The message of [toast] on at most [maxLines] lines.
class _ToastText extends StatelessWidget {
  const _ToastText({required this.toast, required this.maxLines});

  final ZsToast toast;
  final int maxLines;

  @override
  Widget build(BuildContext context) => _LineMeter(
    onLines: toast.onLines,
    child: Text.rich(
      toast.message,
      // `line-height:1.35` (DS components/overlays/overlays.css `.zs-toast.is-multiline`).
      style: ZsType.control.copyWith(color: ZsColors.of(context).text, height: toast.maxLines > 1 ? 1.35 : null),
      maxLines: maxLines,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// Tells [onLines] how many lines the text in it shows ([ZsToast.onLines]).
class _LineMeter extends SingleChildRenderObjectWidget {
  const _LineMeter({required this.onLines, required super.child});

  final ValueChanged<int>? onLines;

  @override
  _RenderLineMeter createRenderObject(BuildContext context) => _RenderLineMeter(onLines);

  @override
  void updateRenderObject(BuildContext context, _RenderLineMeter renderObject) => renderObject.onLines = onLines;
}

class _RenderLineMeter extends RenderProxyBox {
  _RenderLineMeter(this.onLines);

  ValueChanged<int>? onLines;

  int? _told;

  @override
  void performLayout() {
    super.performLayout();
    final RenderParagraph? text = _paragraphIn(child);
    if (onLines == null || text == null) {
      return;
    }
    final int lines = _linesOf(text);
    if (lines != _told) {
      _told = lines;
      // Not now: the host may rebuild on it, and this is the layout phase.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (attached) {
          onLines?.call(lines);
        }
      });
    }
  }
}

/// The first paragraph at or below [node].
RenderParagraph? _paragraphIn(RenderObject? node) {
  if (node == null || node is RenderParagraph) {
    return node as RenderParagraph?;
  }
  RenderParagraph? found;
  node.visitChildren((child) => found ??= _paragraphIn(child));
  return found;
}

/// How many lines [text] shows as it is laid out. A `RenderParagraph` does not tell, so its text is laid out once more.
int _linesOf(RenderParagraph text) {
  final painter = TextPainter(
    text: text.text,
    textAlign: text.textAlign,
    textDirection: text.textDirection,
    textScaler: text.textScaler,
    maxLines: text.maxLines,
    ellipsis: '…', // l10n-ignore: what `TextOverflow.ellipsis` draws
    locale: text.locale,
    strutStyle: text.strutStyle,
    textWidthBasis: text.textWidthBasis,
    textHeightBehavior: text.textHeightBehavior,
  )..layout(maxWidth: text.constraints.maxWidth);
  final int lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

/// The toast's button focus nodes: one per action, then the ×'s. A node of its own, not an `ExcludeFocusTraversal`
/// above: a `Focus` rebuilt under one writes its node's ancestor-derived `skipTraversal` back as its own, and the
/// button would stay skipped.
class _ToastNodes {
  final _nodes = <FocusNode>[];

  /// The node of button [i], made on first use, with Tab skipping it when [skip].
  FocusNode node(int i, {required bool skip}) {
    while (_nodes.length <= i) {
      _nodes.add(FocusNode(debugLabel: 'ZsToast button'));
    }
    return _nodes[i]..skipTraversal = skip;
  }

  void dispose() {
    for (final FocusNode node in _nodes) {
      node.dispose();
    }
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.action, required this.focusNode});

  final ZsToastAction action;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return ZsTooltip(
      message: action.tooltip,
      cmd: action.cmd,
      placement: ZsTooltipPlacement.above,
      child: ZsControlCore(
        identifier: action.identifier,
        focusNode: focusNode,
        onActivate: action.onPressed,
        semantics: SemanticsProperties(button: true, label: action.label),
        ring: ZsRingPlacement.outside,
        ringRadius: metrics.controlSm / 2,
        builder: (context, status) {
          final ZsColors colors = ZsColors.of(context);
          final Color fill = status.pressed ? colors.flPress : (status.hovered ? colors.flOn : colors.flHover);
          return _Pill(
            fill: fill,
            pressed: status.pressed,
            child: SizedBox(
              height: metrics.controlSm,
              child: Padding(
                // `padding:0 13px` (DS components/overlays/overlays.css:17).
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    action.label,
                    // `font-weight:500` (DS components/overlays/overlays.css:17).
                    style: ZsType.control.copyWith(color: colors.text, fontWeight: ZsType.fwMedium),
                    softWrap: false,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DismissButton extends StatelessWidget {
  const _DismissButton({required this.onPressed, required this.focusNode});

  final VoidCallback onPressed;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return ZsControlCore(
      identifier: 'toast-dismiss',
      focusNode: focusNode,
      onActivate: onPressed,
      semantics: SemanticsProperties(button: true, label: zsStrings(context).toastDismiss),
      ring: ZsRingPlacement.outside,
      ringRadius: metrics.controlSm / 2,
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        final bool lit = status.hovered || status.pressed;
        final Color fill = status.pressed ? colors.flOn : (status.hovered ? colors.flHover : const Color(0x00000000));
        return _Pill(
          fill: fill,
          pressed: status.pressed,
          child: SizedBox.square(
            dimension: metrics.controlSm,
            child: Center(
              child: ZanshinIcon(ZI.close, size: ZsIconSize.xs, color: lit ? colors.text : colors.textDim),
            ),
          ),
        );
      },
    );
  }
}

/// A pill whose fill fades on `--dur-hover` / `--ease-state`, the press at once.
class _Pill extends StatelessWidget {
  const _Pill({required this.fill, required this.pressed, required this.child});

  final Color fill;
  final bool pressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    return ZsLerpBuilder<Color>(
      value: fill,
      lerp: (a, b, t) => Color.lerp(a, b, t)!,
      duration: pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      child: child,
      builder: (context, color, child) => DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
        child: child,
      ),
    );
  }
}
