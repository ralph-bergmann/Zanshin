// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:ui' show PathMetric;

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType, TextField;

import '../../l10n/zs_localizations.dart';
import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../zs_strings.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_control_text.dart';
import 'zs_field_list.dart';
import 'zs_focus_ring.dart';
import 'zs_kbd.dart';
import 'zs_lerp_builder.dart';
import 'zs_menu.dart';
import 'zs_text_rung.dart';
import 'zs_tooltip.dart';

/// A text controller that draws the selected glyphs in `--selection-text` (decision 16.10; DS readme.md:175-179),
/// as macOS draws them in `selectedTextColor`: every selected glyph — dim, faint and mono included — reads in
/// `--text` on the highlight.
///
/// It recolours only while the field may compose, that is while it has focus and is not read-only; a read-only text
/// keeps its colours (known debt, decision 16.10). An input method's composing range keeps Flutter's underline.
class ZsTextEditingController extends TextEditingController {
  /// A controller starting with [text].
  ZsTextEditingController({super.text});

  /// The UTF-16 range [ZsTextField.errorRange] marks in `--rem`; the field sets it before each build.
  TextRange? _errorRange;

  @override
  TextSpan buildTextSpan({required BuildContext context, required bool withComposing, TextStyle? style}) {
    final TextSelection selection = value.selection;
    final bool composing = value.isComposingRangeValid && !value.composing.isCollapsed;
    final bool selecting = withComposing && selection.isValid && !selection.isCollapsed && selection.end <= text.length;
    final TextRange? error = _errorRange;
    final bool marking = error != null && error.isValid && !error.isCollapsed && error.end <= text.length;
    // The error mark shows unfocused too (withComposing is false then); an input method's composing range wins.
    if ((withComposing && composing) || (!selecting && !marking)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final ZsColors colors = ZsColors.of(context);
    // Cut the text at every range edge; a selected glyph reads as selected, an error glyph elsewhere in `--rem`.
    final List<int> cuts = <int>{
      0,
      text.length,
      if (selecting) ...<int>[selection.start, selection.end],
      if (marking) ...<int>[error.start, error.end],
    }.toList()..sort();
    return TextSpan(
      style: style,
      children: <InlineSpan>[
        for (var i = 0; i + 1 < cuts.length; i++)
          TextSpan(
            text: text.substring(cuts[i], cuts[i + 1]),
            style: selecting && cuts[i] >= selection.start && cuts[i] < selection.end
                ? TextStyle(color: colors.selectionText)
                : marking && cuts[i] >= error.start && cuts[i] < error.end
                ? TextStyle(color: colors.rem)
                : null,
          ),
      ],
    );
  }
}

/// A text field's size (DS components/forms/TextField.d.ts; forms.css:100-102).
enum ZsTextFieldSize {
  /// 30 high, `--fs-control`: settings.
  sm,

  /// 36 high, `--fs-base` semibold: the composer's summary.
  md,

  /// 36 high, `--fs-lg` semibold: the describe summary.
  lg,
}

typedef _WellLook = ({Color fill, Color border, Color halo});

_WellLook _lerpWell(_WellLook a, _WellLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  border: Color.lerp(a.border, b.border, t)!,
  halo: Color.lerp(a.halo, b.halo, t)!,
);

const _clear = Color(0x00000000);

/// Paints a field's well: its halo (`0 0 0 3px`), its fill and its 1 px border, solid or dashed.
class _WellPainter extends CustomPainter {
  _WellPainter({required this.look, required this.radius, required this.halo, this.dashed = false});

  /// A 1 px dashed border's dash and gap.
  static const double _dash = 3;

  final _WellLook look;
  final double radius;
  final double halo;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    if (look.halo.a > 0) {
      canvas.drawDRRect(rrect.inflate(halo), rrect, Paint()..color = look.halo);
    }
    canvas.drawRRect(rrect, Paint()..color = look.fill);
    if (look.border.a == 0) {
      return;
    }
    if (!dashed) {
      canvas.drawDRRect(rrect, rrect.deflate(1), Paint()..color = look.border);
      return;
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = look.border;
    final outline = Path()..addRRect(rrect.deflate(.5));
    for (final PathMetric metric in outline.computeMetrics()) {
      for (double d = 0; d < metric.length; d += _dash * 2) {
        canvas.drawPath(metric.extractPath(d, d + _dash), line);
      }
    }
  }

  @override
  bool shouldRepaint(_WellPainter oldDelegate) =>
      oldDelegate.look != look ||
      oldDelegate.radius != radius ||
      oldDelegate.halo != halo ||
      oldDelegate.dashed != dashed;
}

/// Routes ↑ ↓ Home End ↩ to an attached field list and Esc to [onEscape]; true from [onEscape] handles the key.
KeyEventResult _fieldKeys(KeyEvent event, ZsFieldListController? list, bool Function() onEscape) {
  if (event is KeyUpEvent) {
    return KeyEventResult.ignored;
  }
  final LogicalKeyboardKey key = event.logicalKey;
  if (list != null && list.attached) {
    if (key == LogicalKeyboardKey.arrowDown) {
      list.next();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      list.previous();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      list.first();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      list.last();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) && list.activate()) {
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      list.detach();
      return KeyEventResult.handled;
    }
  }
  if (key == LogicalKeyboardKey.escape && event is KeyDownEvent && onEscape()) {
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// The text field leaves Esc to its ancestors.
bool _passEscape() => false;

/// The text context menu (DS components/forms/TextField.prompt.md:11): a Zs menu at the pointer with Undo · Redo —
/// Cut · Copy · Paste — Select all, the shortcuts in the right column, no icons, each enabled per the field's state.
/// Focus stays in the field; the menu takes the pointer only.
///
/// Claude's proposal (Story 11.11): the text menu is built with the control library rather than left to later. Public
/// for a field built on another text widget (the config file editor); [undo] must be that field's undo controller.
Widget zsTextContextMenu(BuildContext context, EditableTextState state, UndoHistoryController undo) {
  void run(VoidCallback action) {
    action();
    state.hideToolbar();
  }

  const SelectionChangedCause cause = SelectionChangedCause.toolbar;
  final String text = state.textEditingValue.text;
  final TextSelection selection = state.textEditingValue.selection;
  final ZsLocalizations strings = zsStrings(context);
  final bool readOnly = state.widget.readOnly;
  final entries = <ZsMenuEntry>[
    ZsMenuItem(
      label: strings.textMenuUndo,
      shortcut: '⌘Z',
      enabled: !readOnly && undo.value.canUndo,
      onSelected: () => run(undo.undo),
    ),
    ZsMenuItem(
      label: strings.textMenuRedo,
      shortcut: '⇧⌘Z',
      enabled: !readOnly && undo.value.canRedo,
      onSelected: () => run(undo.redo),
    ),
    const ZsMenuSeparator(),
    ZsMenuItem(
      label: strings.textMenuCut,
      shortcut: '⌘X',
      enabled: state.cutEnabled,
      onSelected: () => run(() => state.cutSelection(cause)),
    ),
    ZsMenuItem(
      label: strings.textMenuCopy,
      shortcut: '⌘C',
      enabled: state.copyEnabled,
      onSelected: () => run(() => state.copySelection(cause)),
    ),
    ZsMenuItem(
      label: strings.textMenuPaste,
      shortcut: '⌘V',
      enabled: state.pasteEnabled,
      onSelected: () => run(() => unawaited(state.pasteText(cause))),
    ),
    const ZsMenuSeparator(),
    ZsMenuItem(
      label: strings.textMenuSelectAll,
      shortcut: '⌘A',
      // Flutter follows the native macOS text menu, which has no Select all (`selectAllEnabled` is false there); the
      // DS's menu has it, enabled while not everything is selected.
      enabled: text.isNotEmpty && !(selection.start == 0 && selection.end == text.length),
      onSelected: () => run(() => state.selectAll(cause)),
    ),
  ];
  // The selection overlay lays the menu out in global coordinates (the toolbar's follower undoes the field's
  // offset), as material's desktop toolbar relies on.
  return CustomSingleChildLayout(
    delegate: _AtPointLayout(state.contextMenuAnchors.primaryAnchor),
    child: TextFieldTapRegion(
      child: ZsMenuPanel(
        entries: entries,
        takeFocus: false,
        onActivated: (item) => item.onSelected?.call(),
        onDismiss: state.hideToolbar,
      ),
    ),
  );
}

/// Places a menu with its top left at a point, clamped 8 inside the overlay.
class _AtPointLayout extends SingleChildLayoutDelegate {
  _AtPointLayout(this.at);

  static const double _margin = 8;

  final Offset at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    at.dx.clamp(_margin, (size.width - _margin - childSize.width).clamp(_margin, double.infinity)),
    at.dy.clamp(_margin, (size.height - _margin - childSize.height).clamp(_margin, double.infinity)),
  );

  @override
  bool shouldRelayout(_AtPointLayout oldDelegate) => oldDelegate.at != at;
}

/// The inset text field (DS components/forms/TextField.{d.ts,jsx,prompt.md}; forms.css:91-109): material_ui's
/// `TextField` without a decoration inside a painted well — `--field-bg`, a 1 px `--fl-border`, radius `--radius-md`.
///
/// | state | edge | halo |
/// |---|---|---|
/// | rest | `--fl-border` | — |
/// | hover | `--border-strong` | — |
/// | focus (any focus — text entry is the exception to keyboard-only rings) | `--accent-line` | 3 px `--accent-ring` |
/// | error | `--error` | focused: `--error-ring` |
/// | read-only | dashed `--fl-border`, no fill, `--text-muted`, still selectable | — |
/// | inactive window | `--fl-border` | none, and no caret (DS tokens/inactive.css:19-22) |
///
/// Sizes: sm 30 / `--fs-control`, md 36 / `--fs-base` 600, lg 36 / `--fs-lg` 600, padding 0 10; [multiline] is the
/// details area (padding 8 10, `--fs-base`, line height 1.5, at least 62 high); [mono] sets JetBrains Mono at
/// `--fs-md`. The placeholder is `--text-faint`. An [error] message sits 5 below in `--fs-sm` `--rem` with the alert
/// mark. Colours fade on `--dur-hover`; nothing moves. The cursor is the I-beam, read-only included.
///
/// Selection: the macOS highlight from the window root, the selected glyphs in `--selection-text`
/// ([ZsTextEditingController]). The context menu is a Zs menu ([contextMenu]). With a [fieldList] attached, ↑ ↓
/// Home End ↩ go to the list and the first Esc detaches it.
// WHY: Flutter needs a State for the text controller and FocusNode the field owns when the caller gives none.
// ignore: inject_lints/avoid_stateful_widget
class ZsTextField extends StatefulWidget implements ZsControl {
  /// A field editing [controller]'s text.
  const ZsTextField({
    this.controller,
    this.focusNode,
    this.size = ZsTextFieldSize.sm,
    this.multiline = false,
    this.mono = false,
    this.error,
    this.errorRange,
    this.readOnly = false,
    this.placeholder,
    this.label,
    this.disabledReason,
    this.enabled = true,
    this.fieldList,
    this.contextMenu = true,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// The message line's gap and inset (DS components/forms/forms.css:106-107).
  static const double _messageGap = 5;

  /// The text; the field keeps its own when null.
  final ZsTextEditingController? controller;

  /// Rewrite every edit, typed and pasted alike, before it lands.
  final List<TextInputFormatter>? inputFormatters;

  /// The UTF-16 range of the text the [error] is about, drawn in `--rem` (a revset's parse span); none when null.
  final TextRange? errorRange;

  /// The field's focus node; the field keeps its own when null.
  final FocusNode? focusNode;

  /// sm, md or lg.
  final ZsTextFieldSize size;

  /// Whether the field is the multi-line area.
  final bool multiline;

  /// Whether the text is JetBrains Mono (revsets, config values).
  final bool mono;

  /// The field is invalid; a non-empty message shows below it and is its description.
  final String? error;

  /// Whether the text can only be read and selected.
  final bool readOnly;

  /// The hint shown while the field is empty.
  final String? placeholder;

  /// The field's accessible name (its row's label); the [placeholder] when null.
  final String? label;

  /// Why the field is disabled.
  final String? disabledReason;

  /// Whether the field takes input.
  final bool enabled;

  /// The field-attached list its keys drive while attached.
  final ZsFieldListController? fieldList;

  /// Whether a secondary click opens the Zs text menu.
  final bool contextMenu;

  /// Called on every edit.
  final ValueChanged<String>? onChanged;

  /// Called on ↩ (single line).
  final ValueChanged<String>? onSubmitted;

  /// A states controller; the catalogue forces hover and focus through it (they add to the real ones).
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  State<ZsTextField> createState() => _ZsTextFieldState();
}

class _ZsTextFieldState extends State<ZsTextField> {
  final _field = _FieldController(focusLabel: 'ZsTextField');

  @override
  void initState() {
    super.initState();
    _field.follow(controller: widget.controller, focus: widget.focusNode, states: widget.statesController);
  }

  @override
  void didUpdateWidget(ZsTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _field.follow(controller: widget.controller, focus: widget.focusNode, states: widget.statesController);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _field,
    builder: (context, _) => _TextFieldBody(field: _field, control: widget),
  );
}

/// What a text or search field keeps beside its widget: the text controller and focus node it owns when the caller
/// gives none, the ones it follows (the caller's or its own), the undo history and the hover. It notifies where the
/// field used to rebuild.
class _FieldController extends ChangeNotifier {
  _FieldController({required this.focusLabel});

  /// The debug label of the focus node it owns.
  final String focusLabel;

  ZsTextEditingController? _ownController;
  FocusNode? _ownFocus;
  final undo = UndoHistoryController();
  var _hovered = false;

  /// The text controller, focus node and states controller the caller gave last; null until the first [follow].
  ZsTextEditingController? _givenController;
  FocusNode? _givenFocus;
  WidgetStatesController? _givenStates;
  var _following = false;

  /// The text controller and focus node it follows: the caller's, else its own.
  late ZsTextEditingController controller;
  late FocusNode focus;

  // A focus or text listener may still run while the field goes.
  var _disposed = false;

  /// Follows the focus, the text and the forced states: on the first call all three, then each that is another one
  /// than the one given last.
  void follow({
    required ZsTextEditingController? controller,
    required FocusNode? focus,
    required WidgetStatesController? states,
  }) {
    final bool first = !_following;
    _following = true;
    if (first || focus != _givenFocus) {
      if (!first) {
        this.focus.removeListener(_changed);
      }
      _givenFocus = focus;
      this.focus = focus ?? (_ownFocus ??= FocusNode(debugLabel: focusLabel));
      this.focus.addListener(_changed);
    }
    if (first || controller != _givenController) {
      if (!first) {
        this.controller.removeListener(_changed);
      }
      _givenController = controller;
      this.controller = controller ?? (_ownController ??= ZsTextEditingController());
      this.controller.addListener(_changed);
    }
    if (states != _givenStates) {
      _givenStates?.removeListener(_changed);
      _givenStates = states;
      states?.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    focus.removeListener(_changed);
    controller.removeListener(_changed);
    _givenStates?.removeListener(_changed);
    _ownController?.dispose();
    _ownFocus?.dispose();
    undo.dispose();
    super.dispose();
  }

  void _changed() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _enter(PointerEnterEvent event) {
    _hovered = true;
    notifyListeners();
  }

  void _exit(PointerExitEvent event) {
    _hovered = false;
    notifyListeners();
  }

  /// Clears the query and reports it; [refocus] puts focus back into the field (the ✕).
  void clearQuery({required ValueChanged<String>? onChanged, required VoidCallback? onClear, required bool refocus}) {
    controller.clear();
    onChanged?.call('');
    onClear?.call();
    if (refocus) {
      focus.requestFocus();
    }
  }

  /// Esc clears a query, else leaves the field.
  bool escape({required ValueChanged<String>? onChanged, required VoidCallback? onClear}) {
    if (controller.text.isNotEmpty) {
      clearQuery(onChanged: onChanged, onClear: onClear, refocus: false);
    } else {
      focus.unfocus();
    }
    return true;
  }
}

Set<WidgetState> _forcedOf(WidgetStatesController? states) => states?.value ?? const <WidgetState>{};

_WellLook _wellLook(
  ZsColors c,
  ZsTextField control, {
  required bool hasFocus,
  required bool hovering,
  required bool inactive,
}) {
  final Set<WidgetState> forced = _forcedOf(control.statesController);
  final bool focused = (hasFocus || forced.contains(WidgetState.focused)) && !inactive;
  final bool hovered = hovering || forced.contains(WidgetState.hovered);
  final invalid = control.error != null;
  final bool disabled = !control.enabled || control.disabledReason != null;
  if (control.readOnly) {
    return (fill: _clear, border: c.flBorder, halo: _clear);
  }
  if (invalid) {
    return (fill: c.fieldBg, border: c.error, halo: focused ? c.errorRing : _clear);
  }
  if (focused) {
    return (fill: c.fieldBg, border: c.accentLine, halo: c.accentRing);
  }
  return (fill: c.fieldBg, border: hovered && !inactive && !disabled ? c.borderStrong : c.flBorder, halo: _clear);
}

TextStyle _fieldStyle(ZsColors colors, ZsTextField control) {
  final Color color = control.readOnly ? colors.textMuted : colors.text;
  if (control.mono) {
    return zsMono(ZsType.fsMd, height: ZsType.lhUi).copyWith(color: color);
  }
  if (control.multiline) {
    return zsSans(ZsType.fsBase, height: ZsType.lhUi).copyWith(color: color);
  }
  return switch (control.size) {
    ZsTextFieldSize.sm => zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: color),
    ZsTextFieldSize.md => zsSans(
      ZsType.fsBase,
      weight: FontWeight.w600,
      height: ZsType.lhSnug,
    ).copyWith(color: color),
    ZsTextFieldSize.lg => zsSans(ZsType.fsLg, weight: FontWeight.w600, height: ZsType.lhSnug).copyWith(color: color),
  };
}

/// The tree of [control] for the current state of [field].
class _TextFieldBody extends StatelessWidget {
  const _TextFieldBody({required this.field, required this.control});

  final _FieldController field;
  final ZsTextField control;

  @override
  Widget build(BuildContext context) {
    final ZsTextField widget = control;
    final ZsTextEditingController controller = field.controller;
    final FocusNode focus = field.focus;
    final bool disabled = !widget.enabled || widget.disabledReason != null;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool inactive = ZsAppearance.of(context).inactive;
    final TextStyle style = _fieldStyle(colors, widget);
    final String? placeholder = widget.placeholder;
    // Read by buildTextSpan in this frame's EditableText build, which follows this one.
    controller._errorRange = widget.errorRange;
    final Widget input = Stack(
      alignment: widget.multiline ? AlignmentDirectional.topStart : AlignmentDirectional.centerStart,
      children: <Widget>[
        if (placeholder != null && controller.text.isEmpty)
          ExcludeSemantics(
            child: Text(placeholder, style: style.copyWith(color: colors.textFaint), maxLines: 1, softWrap: false),
          ),
        Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: controller,
            focusNode: focus,
            undoController: field.undo,
            decoration: null,
            style: style,
            readOnly: widget.readOnly,
            enabled: !disabled,
            cursorColor: inactive ? _clear : (widget.error != null ? colors.error : colors.accentLine),
            maxLines: widget.multiline ? null : 1,
            minLines: widget.multiline ? 2 : null,
            keyboardType: widget.multiline ? TextInputType.multiline : TextInputType.text,
            inputFormatters: widget.inputFormatters,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            contextMenuBuilder: widget.contextMenu
                ? (context, state) => zsTextContextMenu(context, state, field.undo)
                : null,
          ),
        ),
      ],
    );
    final double height = widget.size == ZsTextFieldSize.sm ? metrics.controlMd : metrics.controlLg;
    final Widget well = ZsLerpBuilder<_WellLook>(
      value: _wellLook(colors, widget, hasFocus: focus.hasFocus, hovering: field._hovered, inactive: inactive),
      lerp: _lerpWell,
      duration: motion.durHover,
      curve: motion.easeState,
      builder: (context, look, child) => CustomPaint(
        painter: _WellPainter(look: look, radius: metrics.radiusMd, halo: metrics.fieldHalo, dashed: widget.readOnly),
        child: child,
      ),
      child: widget.multiline
          ? ConstrainedBox(
              // `min-height:62px`, `padding:8px 10px` (DS components/forms/forms.css:103).
              constraints: const BoxConstraints(minHeight: 62),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: input),
            )
          : SizedBox(
              height: height,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: input),
            ),
    );
    Widget result = MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.text,
      onEnter: field._enter,
      onExit: field._exit,
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: disabled ? null : focus.requestFocus,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: (node, event) => _fieldKeys(event, widget.fieldList, _passEscape),
          child: well,
        ),
      ),
    );
    final String? error = widget.error;
    // One structure with and without a message, so the EditableText keeps its state and focus when it toggles.
    result = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ZsTextField._messageGap,
      children: <Widget>[
        result,
        if (error != null && error.isNotEmpty)
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(left: 1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: ZanshinIcon(ZI.alert, size: ZsIconSize.sm, color: colors.rem),
                  ),
                  Expanded(
                    child: Text(
                      error,
                      style: zsSans(ZsType.fsSm, height: ZsType.lhSnug).copyWith(color: colors.rem),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    final String? reason = widget.disabledReason;
    // The text field's own node carries the text-field, enabled and read-only flags; this adds the name, the
    // identifier and the description without overlapping them.
    result = Semantics(
      identifier: widget.identifier,
      // Without a row label the placeholder names the field, as the search field's does.
      label: widget.label ?? widget.placeholder,
      hint: reason ?? (error != null && error.isNotEmpty ? error : null),
      child: result,
    );
    if (disabled) {
      result = Opacity(opacity: metrics.disabledOpacity, child: result);
    }
    if (reason != null) {
      result = ZsTooltip(
        message: reason,
        child: IgnorePointer(child: ExcludeFocus(child: result)),
      );
    }
    return result;
  }
}

typedef _SearchLook = ({Color fill, Color border, Color halo, Color placeholder});

_SearchLook _lerpSearch(_SearchLook a, _SearchLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  border: Color.lerp(a.border, b.border, t)!,
  halo: Color.lerp(a.halo, b.halo, t)!,
  placeholder: Color.lerp(a.placeholder, b.placeholder, t)!,
);

/// The list search field (DS components/forms/SearchField.{d.ts,jsx,prompt.md}; forms.css:58-69): 30 high, radius
/// `--radius-btn`, padding 0 5 0 9, gap 7; a named exception to the well — a quiet `--fl-hover` fill (hover `--fl-on`)
/// with a transparent edge, as NSSearchField. Focus is text entry's: an `--accent-line` edge with a 3 px
/// `--accent-ring` halo. The search mark is md `--text-dim`, the text `--fs-control`, the placeholder `--text-faint`
/// stepping up to dim on hover (decision 16.41). Under increased contrast the edge is `--border-strong` (DS
/// tokens/contrast.css:24); in an inactive window it is transparent, with no halo and no caret.
///
/// With a query a 20 px ✕ (an xs close mark, `--text-faint` → hover `--fl-on` / `--text`, pressed `--fl-press`, the
/// ring inside, named "Clear") replaces the [shortcutLabel] key cap, which shows only while the field is empty and
/// unfocused. Esc clears; Esc on an empty field leaves it. With a [fieldList] attached, ↑ ↓ Home End ↩ go to the list
/// and the first Esc detaches it.
// WHY: Flutter needs a State for the text controller and FocusNode the field owns when the caller gives none.
// ignore: inject_lints/avoid_stateful_widget
class ZsSearchField extends StatefulWidget implements ZsControl {
  /// A search field.
  const ZsSearchField({
    this.controller,
    this.focusNode,
    this.placeholder,
    this.label,
    this.shortcutLabel,
    this.onChanged,
    this.onClear,
    this.fieldList,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// The query; the field keeps its own when null.
  final ZsTextEditingController? controller;

  /// The field's focus node.
  final FocusNode? focusNode;

  /// The placeholder, also the default name; "Search" when null.
  final String? placeholder;

  /// The accessible name; the placeholder when null.
  final String? label;

  /// The key cap shown while the field is empty and unfocused ("/").
  final String? shortcutLabel;

  /// Called on every edit.
  final ValueChanged<String>? onChanged;

  /// Called after the ✕ or Esc cleared the query.
  final VoidCallback? onClear;

  /// The field-attached list its keys drive while attached.
  final ZsFieldListController? fieldList;

  /// A states controller; the catalogue forces hover and focus through it (they add to the real ones).
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  State<ZsSearchField> createState() => _ZsSearchFieldState();
}

class _ZsSearchFieldState extends State<ZsSearchField> {
  final _field = _FieldController(focusLabel: 'ZsSearchField');

  @override
  void initState() {
    super.initState();
    _field.follow(controller: widget.controller, focus: widget.focusNode, states: widget.statesController);
  }

  @override
  void didUpdateWidget(ZsSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _field.follow(controller: widget.controller, focus: widget.focusNode, states: widget.statesController);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _field,
    builder: (context, _) => _SearchFieldBody(field: _field, control: widget),
  );
}

/// The tree of [control] for the current state of [field].
class _SearchFieldBody extends StatelessWidget {
  const _SearchFieldBody({required this.field, required this.control});

  final _FieldController field;
  final ZsSearchField control;

  @override
  Widget build(BuildContext context) {
    final ZsSearchField widget = control;
    final Set<WidgetState> forced = _forcedOf(widget.statesController);
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final appearance = ZsAppearance.of(context);
    final bool inactive = appearance.inactive;
    final bool hasFocus = field.focus.hasFocus || forced.contains(WidgetState.focused);
    final bool focused = hasFocus && !inactive;
    final bool hover = (field._hovered || forced.contains(WidgetState.hovered)) && !inactive;
    final _SearchLook look = (
      fill: !focused && hover ? colors.flOn : colors.flHover,
      border: focused ? colors.accentLine : (appearance.increasedContrast && !inactive ? colors.borderStrong : _clear),
      halo: focused ? colors.accentRing : _clear,
      placeholder: ZsTextRung.of(colors, hovered: hover).faint,
    );
    final bool query = field.controller.text.isNotEmpty;
    final String? shortcut = widget.shortcutLabel;
    final TextStyle style = zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: colors.text);
    final String placeholder = widget.placeholder ?? zsStrings(context).searchPlaceholder;
    return Semantics(
      identifier: widget.identifier,
      label: widget.label ?? placeholder,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        onEnter: field._enter,
        onExit: field._exit,
        child: GestureDetector(
          excludeFromSemantics: true,
          onTap: field.focus.requestFocus,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: (node, event) => _fieldKeys(
              event,
              widget.fieldList,
              () => field.escape(onChanged: widget.onChanged, onClear: widget.onClear),
            ),
            child: ZsLerpBuilder<_SearchLook>(
              value: look,
              lerp: _lerpSearch,
              duration: motion.durHover,
              curve: motion.easeState,
              builder: (context, look, _) => CustomPaint(
                painter: _WellPainter(
                  look: (fill: look.fill, border: look.border, halo: look.halo),
                  radius: metrics.radiusBtn,
                  halo: metrics.fieldHalo,
                ),
                child: SizedBox(
                  height: metrics.controlMd,
                  child: Padding(
                    // `padding:0 5px 0 9px` inside the 1 px edge (DS components/forms/forms.css:61).
                    padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                    child: Row(
                      spacing: 7,
                      children: <Widget>[
                        ExcludeSemantics(
                          child: ZanshinIcon(ZI.search, size: ZsIconSize.md, color: colors.textDim),
                        ),
                        Expanded(
                          child: Stack(
                            alignment: AlignmentDirectional.centerStart,
                            children: <Widget>[
                              if (!query)
                                ExcludeSemantics(
                                  child: Text(
                                    placeholder,
                                    style: style.copyWith(color: look.placeholder),
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ),
                              Material(
                                type: MaterialType.transparency,
                                child: TextField(
                                  controller: field.controller,
                                  focusNode: field.focus,
                                  undoController: field.undo,
                                  decoration: null,
                                  style: style,
                                  cursorColor: inactive ? _clear : colors.accentLine,
                                  onChanged: widget.onChanged,
                                  contextMenuBuilder: (context, state) => zsTextContextMenu(context, state, field.undo),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (query)
                          _ClearButton(
                            onPressed: () =>
                                field.clearQuery(onChanged: widget.onChanged, onClear: widget.onClear, refocus: true),
                          )
                        else if (shortcut != null && !hasFocus)
                          Padding(padding: const EdgeInsets.only(right: 3), child: ZsKbd(shortcut)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The search field's ✕ (DS components/forms/forms.css:66-68): 20 px, round, an xs close mark.
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.onPressed});

  /// `width:20px;height:20px` (DS components/forms/forms.css:66).
  static const double _side = 20;

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ZsControlCore(
    onActivate: onPressed,
    semantics: SemanticsProperties(button: true, label: zsStrings(context).searchClear),
    ring: ZsRingPlacement.inside,
    ringRadius: _side / 2,
    builder: (context, status) {
      final ZsColors colors = ZsColors.of(context);
      final ZsMotion motion = ZsMotion.of(context);
      final bool lit = status.hovered || status.pressed;
      return ZsLerpBuilder<(Color, Color)>(
        value: (
          status.pressed ? colors.flPress : (status.hovered ? colors.flOn : _clear),
          lit ? colors.text : colors.textFaint,
        ),
        lerp: (a, b, t) => (Color.lerp(a.$1, b.$1, t)!, Color.lerp(a.$2, b.$2, t)!),
        duration: status.pressed ? motion.durInstant : motion.durHover,
        curve: motion.easeState,
        builder: (context, look, _) => DecoratedBox(
          decoration: BoxDecoration(color: look.$1, shape: BoxShape.circle),
          child: SizedBox.square(
            dimension: _side,
            child: Center(
              child: ZanshinIcon(ZI.close, size: ZsIconSize.xs, color: look.$2),
            ),
          ),
        ),
      );
    },
  );
}
