// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:ui' show PathMetric;

import 'package:flutter/rendering.dart' show RenderEditable;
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
import 'zs_control_text.dart';
import 'zs_field_list_row.dart';
import 'zs_lerp_builder.dart';
import 'zs_menu_anchor.dart';
import 'zs_menu_panel.dart';
import 'zs_overlay_tap_region.dart';
import 'zs_tooltip.dart';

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
// ignore: extra_lints/avoid_stateful_widget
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

  /// Whether a secondary click, ⌃↩, the context-menu key and ⇧F10 open the Zs text menu.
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
    final TextRange? selected = selecting ? selection : null;
    final TextRange? marked = marking ? error : null;
    return TextSpan(
      style: style,
      children: <InlineSpan>[
        for (var i = 0; i + 1 < cuts.length; i++)
          TextSpan(
            text: text.substring(cuts[i], cuts[i + 1]),
            style: _segmentStyle(cuts[i], selected: selected, marked: marked, colors: colors),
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

/// The fill, border and halo a field's well paints in one state.
typedef ZsWellLook = ({Color fill, Color border, Color halo});

/// Opens the text menu on its keys ([zsTextMenuKey]), else routes ↑ ↓ Home End ↩ to an attached field list and Esc to
/// [onEscape]; true from [onEscape] handles the key.
KeyEventResult zsFieldKeys(KeyEvent event, ZsFieldListController? list, ValueGetter<bool> onEscape) {
  // Before the list, which would take the ↩ of ⌃↩.
  if (zsTextMenuKey(event) case final KeyEventResult result) {
    return result;
  }
  if (event is KeyUpEvent) {
    return KeyEventResult.ignored;
  }
  final LogicalKeyboardKey key = event.logicalKey;
  if (list != null && list.attached && _listKey(key, list)) {
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.escape && event is KeyDownEvent && onEscape()) {
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// No colour: a fill, border or halo a field does not paint.
const zsFieldClear = Color(0x00000000);

/// Paints a field's well: its halo (`0 0 0 3px`), its fill and its 1 px border, solid or dashed.
class ZsWellPainter extends CustomPainter {
  ZsWellPainter({required this.look, required this.radius, required this.halo, this.dashed = false});

  /// A 1 px dashed border's dash and gap.
  static const double _dash = 3;

  final ZsWellLook look;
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
  bool shouldRepaint(ZsWellPainter oldDelegate) =>
      oldDelegate.look != look ||
      oldDelegate.radius != radius ||
      oldDelegate.halo != halo ||
      oldDelegate.dashed != dashed;
}

/// The keys that open a text field's menu: ⌃↩ (the Mac's key for a context menu; AppKit binds ⌃ with the keypad's Enter
/// to the same line break), the context-menu key and ⇧F10.
const _textMenuKeys = <SingleActivator>[
  SingleActivator(LogicalKeyboardKey.enter, control: true),
  SingleActivator(LogicalKeyboardKey.numpadEnter, control: true),
  SingleActivator(LogicalKeyboardKey.contextMenu),
  SingleActivator(LogicalKeyboardKey.f10, shift: true),
];

/// Where a field's menu was last opened by key: the caret's bottom in the window, and the field's last right-click at
/// that moment. Flutter rebuilds the menu without saying what opened it; a later right-click leaves another place.
final _openedByKey = Expando<({Offset caret, Offset? click})>('text menu opened by key');

/// Opens the focused text field's menu at its caret on ⌃↩, the context-menu key and ⇧F10; a field without a menu does
/// nothing. Null for another key, or when no text field has the focus.
///
/// A field built on another text widget than the Zs fields calls it first in its key handler. Left to AppKit's text
/// input, ⌃↩ inserts a line separator, also into a single-line field.
KeyEventResult? zsTextMenuKey(KeyEvent event) {
  if (!_textMenuKeys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
    return null;
  }
  // The focused widget decides, not the handler's field: a search field's clear button lies inside the same handler.
  final EditableTextState? state = FocusManager.instance.primaryFocus?.context
      ?.findAncestorStateOfType<EditableTextState>();
  if (state == null) {
    return null;
  }
  final TextEditingValue(:bool isComposingRangeValid, :TextRange composing, :TextSelection selection) =
      state.textEditingValue;
  // An input method's composition owns the keys that an open menu would take (Enter commits the candidate).
  final bool isComposing = isComposingRangeValid && !composing.isCollapsed;
  if (event is KeyDownEvent && !isComposing && state.widget.contextMenuBuilder != null) {
    final TextPosition caret = selection.extent;
    // Flutter hides the menu of a caret out of view, which would still take the keys.
    state.bringIntoView(caret);
    final RenderEditable editable = state.renderEditable;
    _openedByKey[state] = (
      caret: editable.localToGlobal(editable.getLocalRectForCaret(caret).bottomLeft),
      click: editable.lastSecondaryTapDownPosition,
    );
    // `showToolbar` shows nothing in a field that had no selection overlay yet; `toggleToolbar` creates it.
    state
      ..hideToolbar()
      ..toggleToolbar();
  }
  // A repeat too: AppKit would insert the line break for it.
  return KeyEventResult.handled;
}

/// The text context menu (DS components/forms/TextField.prompt.md:11): a Zs menu with Undo · Redo — Cut · Copy ·
/// Paste — Select all, the shortcuts in the right column, no icons, each enabled per the field's state. Focus stays in
/// the field. By right-click the menu opens at the pointer and takes the pointer only; by key ([zsTextMenuKey]) it
/// opens at the caret and takes the keys.
///
/// Public for a field built on another text widget (the config file editor); [undo] must be that field's undo
/// controller.
// WHY: public API of the control, the builder that a field's `contextMenuBuilder` calls.
// ignore: extra_lints/avoid_returning_widgets
Widget zsTextContextMenu(BuildContext context, EditableTextState state, UndoHistoryController undo) {
  final ({Offset caret, Offset? click})? opened = _openedByKey[state];
  final bool byKey = opened != null && identical(opened.click, state.renderEditable.lastSecondaryTapDownPosition);
  // The selection overlay lays the menu out in global coordinates (the toolbar's follower undoes the field's
  // offset), as material's desktop toolbar relies on.
  return CustomSingleChildLayout(
    delegate: _AtPointLayout(byKey ? opened.caret : state.contextMenuAnchors.primaryAnchor),
    child: ZsOverlayTapRegion(
      from: state.context,
      child: TextFieldTapRegion(
        // The field's own group, or a click on a row is a click outside a field that has another one.
        groupId: state.widget.groupId,
        child: TapRegion(
          // A press on another part of the field (a pill, a clear button) keeps the focus, and with it this menu, which
          // would go on taking the keys.
          onTapOutside: byKey ? (_) => state.hideToolbar() : null,
          child: ZsMenuPanel(
            entries: _textMenuEntries(state, undo, zsStrings(context)),
            takeFocus: false,
            takeKeys: byKey,
            onActivated: (item) => item.onSelected?.call(),
            onDismiss: state.hideToolbar,
          ),
        ),
      ),
    ),
  );
}

/// The states the catalogue forces through [states]; none without one.
Set<WidgetState> zsForcedStatesOf(WidgetStatesController? states) => states?.value ?? const <WidgetState>{};

/// The colour of the text segment starting at [start]: `--selection-text` inside [selected], else `--rem` inside
/// [marked], else none.
TextStyle? _segmentStyle(
  int start, {
  required TextRange? selected,
  required TextRange? marked,
  required ZsColors colors,
}) {
  if (selected != null && start >= selected.start && start < selected.end) {
    return TextStyle(color: colors.selectionText);
  }
  if (marked != null && start >= marked.start && start < marked.end) {
    return TextStyle(color: colors.rem);
  }
  return null;
}

/// Moves, activates or detaches the attached [list] on [key]; true when the key is handled.
bool _listKey(LogicalKeyboardKey key, ZsFieldListController list) {
  if (key == LogicalKeyboardKey.arrowDown) {
    list.next();
    return true;
  }
  if (key == LogicalKeyboardKey.arrowUp) {
    list.previous();
    return true;
  }
  if (key == LogicalKeyboardKey.home) {
    list.first();
    return true;
  }
  if (key == LogicalKeyboardKey.end) {
    list.last();
    return true;
  }
  if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) && list.activate()) {
    return true;
  }
  if (key == LogicalKeyboardKey.escape) {
    list.detach();
    return true;
  }
  return false;
}

/// The text menu's rows for [state], each enabled per the field's state; picking one runs it and hides the menu.
List<ZsMenuEntry> _textMenuEntries(EditableTextState state, UndoHistoryController undo, ZsLocalizations strings) {
  const SelectionChangedCause cause = SelectionChangedCause.toolbar;
  final TextEditingValue(:String text, :TextSelection selection) = state.textEditingValue;
  final bool readOnly = state.widget.readOnly;
  final UndoHistoryValue history = undo.value;
  return <ZsMenuEntry>[
    ZsMenuItem(
      label: strings.textMenuUndo,
      shortcut: '⌘Z',
      enabled: !readOnly && history.canUndo,
      onSelected: () => _runAndHide(state, undo.undo),
    ),
    ZsMenuItem(
      label: strings.textMenuRedo,
      shortcut: '⇧⌘Z',
      enabled: !readOnly && history.canRedo,
      onSelected: () => _runAndHide(state, undo.redo),
    ),
    const ZsMenuSeparator(),
    ZsMenuItem(
      label: strings.textMenuCut,
      shortcut: '⌘X',
      enabled: state.cutEnabled,
      onSelected: () => _runAndHide(state, () => state.cutSelection(cause)),
    ),
    ZsMenuItem(
      label: strings.textMenuCopy,
      shortcut: '⌘C',
      enabled: state.copyEnabled,
      onSelected: () => _runAndHide(state, () => state.copySelection(cause)),
    ),
    ZsMenuItem(
      label: strings.textMenuPaste,
      shortcut: '⌘V',
      enabled: state.pasteEnabled,
      onSelected: () => _runAndHide(state, () => unawaited(state.pasteText(cause))),
    ),
    const ZsMenuSeparator(),
    ZsMenuItem(
      label: strings.textMenuSelectAll,
      shortcut: '⌘A',
      // Flutter follows the native macOS text menu, which has no Select all (`selectAllEnabled` is false there); the
      // DS's menu has it, enabled while not everything is selected.
      enabled: text.isNotEmpty && !(selection.start == 0 && selection.end == text.length),
      onSelected: () => _runAndHide(state, () => state.selectAll(cause)),
    ),
  ];
}

/// Runs a text menu row's [action] and hides [state]'s menu.
void _runAndHide(EditableTextState state, VoidCallback action) {
  action();
  state.hideToolbar();
}

ZsWellLook _lerpWell(ZsWellLook a, ZsWellLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  border: Color.lerp(a.border, b.border, t)!,
  halo: Color.lerp(a.halo, b.halo, t)!,
);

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

class _ZsTextFieldState extends State<ZsTextField> {
  final _field = ZsFieldController(focusLabel: 'ZsTextField');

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
class ZsFieldController extends ChangeNotifier {
  ZsFieldController({required this.focusLabel});

  /// The debug label of the focus node it owns.
  final String focusLabel;
  final undo = UndoHistoryController();

  ZsTextEditingController? _ownController;
  FocusNode? _ownFocus;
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

  /// Whether the pointer is over the field.
  bool get hovered => _hovered;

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

  /// The pointer entered the field.
  void enter(PointerEnterEvent event) {
    _hovered = true;
    notifyListeners();
  }

  /// The pointer left the field.
  void exit(PointerExitEvent event) {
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

  void _changed() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

/// The text field leaves Esc to its ancestors.
bool _passEscape() => false;

ZsWellLook _wellLook(
  ZsColors c,
  ZsTextField control, {
  required bool hasFocus,
  required bool hovering,
  required bool inactive,
}) {
  final Set<WidgetState> forced = zsForcedStatesOf(control.statesController);
  final bool focused = (hasFocus || forced.contains(WidgetState.focused)) && !inactive;
  final bool hovered = hovering || forced.contains(WidgetState.hovered);
  final invalid = control.error != null;
  final bool disabled = !control.enabled || control.disabledReason != null;
  if (control.readOnly) {
    return (fill: zsFieldClear, border: c.flBorder, halo: zsFieldClear);
  }
  if (invalid) {
    return (fill: c.fieldBg, border: c.error, halo: focused ? c.errorRing : zsFieldClear);
  }
  if (focused) {
    return (fill: c.fieldBg, border: c.accentLine, halo: c.accentRing);
  }
  return (fill: c.fieldBg, border: hovered && !inactive && !disabled ? c.borderStrong : c.flBorder, halo: zsFieldClear);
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

  final ZsFieldController field;
  final ZsTextField control;

  @override
  Widget build(BuildContext context) {
    final ZsTextField widget = control;
    final bool disabled = !widget.enabled || widget.disabledReason != null;
    final metrics = ZsMetrics.of(context);
    // Read by buildTextSpan in this frame's EditableText build, which follows this one.
    field.controller._errorRange = widget.errorRange;
    final String? error = widget.error;
    // One structure with and without a message, so the EditableText keeps its state and focus when it toggles.
    Widget result = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ZsTextField._messageGap,
      children: <Widget>[
        _FieldFrame(field: field, control: widget, disabled: disabled),
        if (error != null && error.isNotEmpty) _FieldMessage(error),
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

/// The field's well around its input, with the hover, the click that focuses it and the list keys.
class _FieldFrame extends StatelessWidget {
  const _FieldFrame({required this.field, required this.control, required this.disabled});

  final ZsFieldController field;
  final ZsTextField control;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool inactive = ZsAppearance.of(context).inactive;
    final FocusNode focus = field.focus;
    final Widget input = _FieldInput(field: field, control: control, disabled: disabled, inactive: inactive);
    final double height = control.size == ZsTextFieldSize.sm ? metrics.controlMd : metrics.controlLg;
    final Widget well = ZsLerpBuilder<ZsWellLook>(
      value: _wellLook(colors, control, hasFocus: focus.hasFocus, hovering: field.hovered, inactive: inactive),
      lerp: _lerpWell,
      duration: motion.durHover,
      curve: motion.easeState,
      builder: (context, look, child) => CustomPaint(
        painter: ZsWellPainter(look: look, radius: metrics.radiusMd, halo: metrics.fieldHalo, dashed: control.readOnly),
        child: child,
      ),
      child: control.multiline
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
    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.text,
      onEnter: field.enter,
      onExit: field.exit,
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: disabled ? null : focus.requestFocus,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: (node, event) => zsFieldKeys(event, control.fieldList, _passEscape),
          child: well,
        ),
      ),
    );
  }
}

/// The placeholder and the editable text.
class _FieldInput extends StatelessWidget {
  const _FieldInput({required this.field, required this.control, required this.disabled, required this.inactive});

  final ZsFieldController field;
  final ZsTextField control;
  final bool disabled;
  final bool inactive;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle style = _fieldStyle(colors, control);
    final String? placeholder = control.placeholder;
    final bool multiline = control.multiline;
    return Stack(
      alignment: multiline ? AlignmentDirectional.topStart : AlignmentDirectional.centerStart,
      children: <Widget>[
        if (placeholder != null && field.controller.text.isEmpty)
          ExcludeSemantics(
            child: Text(placeholder, style: style.copyWith(color: colors.textFaint), maxLines: 1, softWrap: false),
          ),
        Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: field.controller,
            focusNode: field.focus,
            undoController: field.undo,
            decoration: null,
            style: style,
            readOnly: control.readOnly,
            enabled: !disabled,
            cursorColor: inactive ? zsFieldClear : (control.error != null ? colors.error : colors.accentLine),
            maxLines: multiline ? null : 1,
            minLines: multiline ? 2 : null,
            keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
            inputFormatters: control.inputFormatters,
            onChanged: control.onChanged,
            onSubmitted: control.onSubmitted,
            contextMenuBuilder: control.contextMenu
                ? (context, state) => zsTextContextMenu(context, state, field.undo)
                : null,
          ),
        ),
      ],
    );
  }
}

/// The error message under the field: the alert icon and [message] in `--rem`.
class _FieldMessage extends StatelessWidget {
  const _FieldMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return ExcludeSemantics(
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
                message,
                style: zsSans(ZsType.fsSm, height: ZsType.lhSnug).copyWith(color: colors.rem),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
