// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType, TextField;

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
import 'zs_field_list_row.dart';
import 'zs_focus_ring.dart';
import 'zs_kbd.dart';
import 'zs_lerp_builder.dart';
import 'zs_text_field.dart';
import 'zs_text_rung.dart';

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
// ignore: extra_lints/avoid_stateful_widget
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

typedef _SearchLook = ({Color fill, Color border, Color halo, Color placeholder});

_SearchLook _lerpSearch(_SearchLook a, _SearchLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  border: Color.lerp(a.border, b.border, t)!,
  halo: Color.lerp(a.halo, b.halo, t)!,
  placeholder: Color.lerp(a.placeholder, b.placeholder, t)!,
);

class _ZsSearchFieldState extends State<ZsSearchField> {
  final _field = ZsFieldController(focusLabel: 'ZsSearchField');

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

  final ZsFieldController field;
  final ZsSearchField control;

  @override
  Widget build(BuildContext context) {
    final ZsSearchField widget = control;
    final Set<WidgetState> forced = zsForcedStatesOf(widget.statesController);
    final ZsColors colors = ZsColors.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final appearance = ZsAppearance.of(context);
    final bool inactive = appearance.inactive;
    final FocusNode focus = field.focus;
    final bool hasFocus = focus.hasFocus || forced.contains(WidgetState.focused);
    final bool hover = (field.hovered || forced.contains(WidgetState.hovered)) && !inactive;
    final _SearchLook look = _searchLook(colors, appearance, focused: hasFocus && !inactive, hover: hover);
    final String placeholder = widget.placeholder ?? zsStrings(context).searchPlaceholder;
    return Semantics(
      identifier: widget.identifier,
      label: widget.label ?? placeholder,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        onEnter: field.enter,
        onExit: field.exit,
        child: GestureDetector(
          excludeFromSemantics: true,
          onTap: focus.requestFocus,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: (node, event) => zsFieldKeys(
              event,
              widget.fieldList,
              () => field.escape(onChanged: widget.onChanged, onClear: widget.onClear),
            ),
            child: ZsLerpBuilder<_SearchLook>(
              value: look,
              lerp: _lerpSearch,
              duration: motion.durHover,
              curve: motion.easeState,
              builder: (context, look, _) => _SearchWell(
                field: field,
                control: widget,
                look: look,
                placeholder: placeholder,
                hasFocus: hasFocus,
                inactive: inactive,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The search field's colours: the fill, the edge, the halo and the placeholder.
_SearchLook _searchLook(ZsColors colors, ZsAppearance appearance, {required bool focused, required bool hover}) => (
  fill: !focused && hover ? colors.flOn : colors.flHover,
  border: focused
      ? colors.accentLine
      : (appearance.increasedContrast && !appearance.inactive ? colors.borderStrong : zsFieldClear),
  halo: focused ? colors.accentRing : zsFieldClear,
  placeholder: ZsTextRung.of(colors, hovered: hover).faint,
);

/// The field's well in [look]: the search mark, the text and the ✕ or key cap.
class _SearchWell extends StatelessWidget {
  const _SearchWell({
    required this.field,
    required this.control,
    required this.look,
    required this.placeholder,
    required this.hasFocus,
    required this.inactive,
  });

  final ZsFieldController field;
  final ZsSearchField control;
  final _SearchLook look;
  final String placeholder;
  final bool hasFocus;
  final bool inactive;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final bool query = field.controller.text.isNotEmpty;
    final String? shortcut = control.shortcutLabel;
    return CustomPaint(
      painter: ZsWellPainter(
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
                child: _SearchInput(
                  field: field,
                  onChanged: control.onChanged,
                  placeholder: placeholder,
                  query: query,
                  placeholderColor: look.placeholder,
                  inactive: inactive,
                ),
              ),
              if (query)
                _ClearButton(
                  onPressed: () =>
                      field.clearQuery(onChanged: control.onChanged, onClear: control.onClear, refocus: true),
                )
              else if (shortcut != null && !hasFocus)
                Padding(padding: const EdgeInsets.only(right: 3), child: ZsKbd(shortcut)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The query's text field, with the [placeholder] under it while there is no query.
class _SearchInput extends StatelessWidget {
  const _SearchInput({
    required this.field,
    required this.onChanged,
    required this.placeholder,
    required this.query,
    required this.placeholderColor,
    required this.inactive,
  });

  final ZsFieldController field;
  final ValueChanged<String>? onChanged;
  final String placeholder;

  /// Whether the field holds a query, which hides the [placeholder].
  final bool query;
  final Color placeholderColor;
  final bool inactive;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle style = zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: colors.text);
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: <Widget>[
        if (!query)
          ExcludeSemantics(
            child: Text(placeholder, style: style.copyWith(color: placeholderColor), maxLines: 1, softWrap: false),
          ),
        Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: field.controller,
            focusNode: field.focus,
            undoController: field.undo,
            decoration: null,
            style: style,
            cursorColor: inactive ? zsFieldClear : colors.accentLine,
            onChanged: onChanged,
            contextMenuBuilder: (context, state) => zsTextContextMenu(context, state, field.undo),
          ),
        ),
      ],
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
          status.pressed ? colors.flPress : (status.hovered ? colors.flOn : zsFieldClear),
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
