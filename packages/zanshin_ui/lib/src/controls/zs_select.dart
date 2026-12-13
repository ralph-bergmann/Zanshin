// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../zs_strings.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_control_text.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';
import 'zs_menu_anchor.dart';
import 'zs_menu_panel.dart';
import 'zs_overlay_tap_region.dart';

/// The pop-up button for settings with a handful of fixed choices (DS components/forms/Select.{d.ts,jsx,prompt.md};
/// forms.css:111-119).
///
/// **Trigger:** 30 high, at least 170 wide, padding 0 5 0 10, gap 8, the field's well (`--field-bg`, a 1 px
/// `--fl-border`, hover and open `--border-strong`, pressed `--fl-hover` laid over it), radius `--radius-md`, the
/// value at `--fs-control` (mono: `--fs-md`), the double chevron sm `--text-dim`. Focus is the outside ring — it is a
/// button, not text entry.
///
/// **List:** the menu's rows with a radio check on the chosen one. Over the trigger (`Select.jsx:33-46`, `:74`): the
/// chosen row lies centred on the trigger, its text at the trigger's text x (left −29), at least the trigger + 40 and
/// at most 360 wide; at most the window − 16 high, scrolled so the chosen row stays at the trigger; then the whole
/// list shifts to stay 8 px inside the window on both axes. Below: 4 under the trigger, its width. It grows out of
/// the chosen row (`--dur-menu`, glide; only fades under reduce motion) and fades out on `--dur-exit`.
///
/// **Input:** a press opens it with the keyboard highlight on the chosen row (Space, ↩, ↑, ↓ too; inside a sheet,
/// dialog or form with a default button ↩ runs that default); press – drag – release picks the row under the pointer in
/// one gesture (after more than 4 px or 300 ms); a click on the open trigger closes it (Claude's proposal); then the
/// menu's keys, typeahead on `text`; picking blinks the row, refocuses the trigger and calls [onChanged]; Esc closes and
/// refocuses the trigger; a click outside closes it without refocusing. VoiceOver: a button named "‹label›: ‹value›",
/// expanded while open; the list a menu of radio rows.
// WHY: Flutter needs a State for the trigger's FocusNode and the list's ScrollController it owns.
// ignore: extra_lints/avoid_stateful_widget
class ZsSelect<T> extends StatefulWidget implements ZsControl {
  /// A select over [options] showing [value].
  const ZsSelect({
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.mono = false,
    this.placement = ZsSelectPlacement.over,
    this.onCustom,
    this.disabledReason,
    this.focusNode,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// `min-width:170px` (DS components/forms/forms.css:112).
  static const double _minWidth = 170;

  /// The list's extra width over the trigger, its widest, and its left offset (DS components/forms/Select.jsx:7-8,
  /// :45, :74).
  static const double _extraWidth = 40;
  static const double _maxWidth = 360;
  static const double _left = 29;

  /// The window margin, and the gap of a pull-down (DS components/forms/Select.jsx:8, :39).
  static const double _margin = 8;
  static const double _below = 4;

  /// A drag past this many pixels, or a press held this long, makes the release pick (DS
  /// components/forms/Select.jsx:54).
  static const double _dragSlop = 4;
  static const _holdPick = Duration(milliseconds: 300);

  /// The menu's row, gap, separator, header and inset heights, for the geometry before layout (DS
  /// components/menus/menus.css:6, :13-15, :33).
  static const double _row = 28;
  static const double _gap = 1;
  static const double _separator = 9;
  static const double _inset = 6;

  /// The list's entries.
  final List<ZsSelectEntry<T>> options;

  /// The chosen value.
  final T value;

  /// Called with a newly chosen value; null disables the select.
  final ValueChanged<T>? onChanged;

  /// The setting's name.
  final String? label;

  /// Whether every value is JetBrains Mono (bookmarks, remotes).
  final bool mono;

  /// Over (pick a value) or below (a pull-down).
  final ZsSelectPlacement placement;

  /// Runs for the "Custom…" row.
  final VoidCallback? onCustom;

  /// Why the select is disabled.
  final String? disabledReason;

  /// The trigger's focus node.
  final FocusNode? focusNode;

  /// A states controller; the catalogue forces states through it.
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  State<ZsSelect<T>> createState() => _ZsSelectState<T>();
}

/// One entry of a [ZsSelect]'s list.
sealed class ZsSelectEntry<T> {
  const ZsSelectEntry();
}

/// A value the select can show.
final class ZsSelectOption<T> extends ZsSelectEntry<T> {
  /// An option for [value] labelled [label].
  const ZsSelectOption({required this.value, required this.label, this.text, this.mono = false, this.enabled = true});

  /// The value.
  final T value;

  /// What the trigger and the row show.
  final String label;

  /// What typeahead matches, when it differs from [label].
  final String? text;

  /// Whether the label is JetBrains Mono.
  final bool mono;

  /// Whether it can be chosen; a disabled row shows at .4 and is skipped.
  final bool enabled;
}

/// A hairline between groups of options.
final class ZsSelectSeparator<T> extends ZsSelectEntry<T> {
  /// A separator.
  const ZsSelectSeparator();
}

/// A caps heading over a group of options.
final class ZsSelectHeader<T> extends ZsSelectEntry<T> {
  /// A heading reading [label].
  const ZsSelectHeader(this.label);

  /// The heading.
  final String label;
}

/// The last row, "Custom…": it calls `ZsSelect.onCustom` instead of choosing a value.
final class ZsSelectCustom<T> extends ZsSelectEntry<T> {
  /// A custom row labelled [label].
  const ZsSelectCustom({this.label});

  /// The row's label; "Custom…" when null.
  final String? label;
}

/// Where a select's list opens (DS components/forms/Select.d.ts).
enum ZsSelectPlacement {
  /// Over the trigger, the chosen row on it: picking a value (the macOS pop-up button).
  over,

  /// Below the trigger, its width: a pull-down that runs commands.
  below,
}

typedef _TriggerLook = ({Color fill, Color veil, Color border});

_TriggerLook _lerpTrigger(_TriggerLook a, _TriggerLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  veil: Color.lerp(a.veil, b.veil, t)!,
  border: Color.lerp(a.border, b.border, t)!,
);

class _ZsSelectState<T> extends State<ZsSelect<T>> {
  late final _select = _SelectController();

  @override
  void dispose() {
    _select.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _select,
    builder: (context, _) => _SelectAnchor<T>(select: widget, controller: _select),
  );
}

/// What a [ZsSelect] keeps: the list's anchor and panel, its own focus node when none is given, the list's scroll
/// position, the press that may pick a row on release, and whether the list leaves. It notifies where the select used
/// to rebuild.
class _SelectController extends ChangeNotifier {
  final _menu = MenuController();
  final _panel = GlobalKey<ZsMenuPanelState>();
  FocusNode? _ownFocus;
  var _rowKeys = <GlobalKey>[];
  var _closing = false;
  var _refocus = false;
  VoidCallback? _hide;

  /// The list's scroll position, new for every opening so its first offset brings the chosen row to the trigger.
  ScrollController? _scroll;
  var _openings = 0;
  var _scrollOpening = -1;
  PointerDownEvent? _press;

  /// The trigger's focus: [given], else the select's own node.
  FocusNode focusFor(FocusNode? given) => given ?? (_ownFocus ??= FocusNode(debugLabel: 'ZsSelect'));

  @override
  void dispose() {
    _scroll?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _openRequested(Offset? position, VoidCallback show) {
    _hide = null;
    _closing = false;
    notifyListeners();
    show();
  }

  void _closeRequested(VoidCallback hide) {
    if (_closing) {
      return;
    }
    _hide = hide;
    _closing = true;
    notifyListeners();
  }

  void _closed(FocusNode focus) {
    if (_refocus && (focus.context?.mounted ?? false)) {
      focus.requestFocus();
    }
    _refocus = false;
    notifyListeners();
  }

  /// The list's exit is over: the overlay goes.
  void _exited() {
    final VoidCallback? hide = _hide;
    _hide = null;
    hide?.call();
  }

  ScrollController _scrollFor(double offset) {
    if (_scrollOpening != _openings) {
      _scroll?.dispose();
      _scroll = ScrollController(initialScrollOffset: offset);
      _scrollOpening = _openings;
    }
    return _scroll!;
  }

  /// Opens the list of [rows] entries when the select is [enabled] and the list is closed.
  void _open({required bool enabled, required int rows}) {
    if (!enabled || _menu.isOpen) {
      return;
    }
    _rowKeys = <GlobalKey>[for (var i = 0; i < rows; i++) GlobalKey()];
    _openings++;
    _menu.open();
  }

  void _close({required bool refocus}) {
    if (!_menu.isOpen) {
      return;
    }
    _refocus = refocus;
    _menu.close();
  }

  void _dismiss() => _close(refocus: true);

  /// A row was activated: focus goes back to the trigger's [focus], then the row's command runs.
  void _picked(ZsMenuItem item, FocusNode focus) {
    if (focus.context?.mounted ?? false) {
      focus.requestFocus();
    }
    item.onSelected?.call();
    _close(refocus: false);
  }

  void _pointerDown(PointerDownEvent event, {required bool enabled, required int rows}) {
    if (!enabled || event.buttons & kPrimaryButton == 0) {
      return;
    }
    if (_menu.isOpen) {
      _close(refocus: false);
      return;
    }
    _press = event;
    _open(enabled: enabled, rows: rows);
  }

  /// A release after a drag or a hold picks the row under the pointer, blinking for [blinkFor], then refocuses
  /// [focus].
  void _pointerUp(PointerUpEvent event, {required Duration blinkFor, required FocusNode focus}) {
    final PointerDownEvent? press = _press;
    _press = null;
    if (press == null || !_menu.isOpen) {
      return;
    }
    final bool moved =
        (event.position - press.position).distance > ZsSelect._dragSlop ||
        event.timeStamp - press.timeStamp > ZsSelect._holdPick;
    if (!moved) {
      return;
    }
    for (var i = 0; i < _rowKeys.length; i++) {
      final row = _rowKeys[i].currentContext?.findRenderObject() as RenderBox?;
      // In the row's own units: a zoomed window scales the row, so a global rect from its local size would miss.
      if (row != null && row.hasSize && (Offset.zero & row.size).contains(row.globalToLocal(event.position))) {
        _panel.currentState?.controller.activateEntry(
          i,
          blink: true,
          blinkFor: blinkFor,
          onActivated: (item) => _picked(item, focus),
        );
        return;
      }
    }
  }
}

/// Whether [select] takes input.
bool _enabledOf<T>(ZsSelect<T> select) => select.onChanged != null && select.disabledReason == null;

/// The option [select] shows, or null.
ZsSelectOption<T>? _currentOf<T>(ZsSelect<T> select) {
  for (final ZsSelectEntry<T> entry in select.options) {
    if (entry is ZsSelectOption<T> && entry.value == select.value) {
      return entry;
    }
  }
  return null;
}

/// The index of the option [select] shows, or −1.
int _chosenIndexOf<T>(ZsSelect<T> select) =>
    select.options.indexWhere((entry) => entry is ZsSelectOption<T> && entry.value == select.value);

/// [select]'s options as menu rows; [customLabel] names a "Custom…" row without a label of its own.
List<ZsMenuEntry> _entriesOf<T>(ZsSelect<T> select, String customLabel) => <ZsMenuEntry>[
  for (final ZsSelectEntry<T> entry in select.options)
    switch (entry) {
      ZsSelectOption<T>() => ZsMenuItem(
        label: entry.label,
        text: entry.text,
        mono: select.mono || entry.mono,
        enabled: entry.enabled,
        checked: entry.value == select.value,
        radio: true,
        onSelected: () {
          if (entry.value != select.value) {
            select.onChanged?.call(entry.value);
          }
        },
      ),
      ZsSelectSeparator<T>() => const ZsMenuSeparator(),
      ZsSelectHeader<T>(:final String label) => ZsMenuHeader(label),
      ZsSelectCustom<T>(:final String? label) => ZsMenuItem(label: label ?? customLabel, onSelected: select.onCustom),
    },
];

/// [select]'s list content height and the chosen row's top inside it, from the menu's fixed geometry and its [row]
/// height.
(double, double) _geometryOf<T>(ZsSelect<T> select, double row) {
  double y = ZsSelect._inset;
  double rowTop = ZsSelect._inset;
  final int chosen = _chosenIndexOf(select);
  for (var i = 0; i < select.options.length; i++) {
    if (i > 0) {
      y += ZsSelect._gap;
    }
    if (i == chosen) {
      rowTop = y;
    }
    y += switch (select.options[i]) {
      ZsSelectOption<T>() || ZsSelectCustom<T>() => row,
      ZsSelectSeparator<T>() => ZsSelect._separator,
      // The caps line (`--type-caps`, 10.5 × 1.2) with `padding:7px … 3px` (the first 3 on top).
      ZsSelectHeader<T>() => (i == 0 ? 3 : 7) + 3 + ZsType.capsLabel.fontSize! * ZsType.capsLabel.height!,
    };
  }
  return (y + ZsSelect._inset, rowTop);
}

/// The top of a list [height] high laid over [trigger] with the chosen row (at [rowTop] in [content]) centred on it,
/// and how far the list scrolls when the window's top pushes it down.
(double, double) _overTop(
  Rect trigger,
  Size window, {
  required double rowTop,
  required double rowHeight,
  required double content,
  required double height,
}) {
  double top = trigger.top - rowTop + ((trigger.height - rowHeight) / 2).roundToDouble() - 1;
  var scroll = 0.0;
  if (top < ZsSelect._margin) {
    final double under = ZsSelect._margin - top;
    top += under;
    // The content is taller than the list exactly when the window caps the height.
    if (content > height) {
      scroll = math.min(under, content - height);
    }
  }
  if (top + height > window.height - ZsSelect._margin) {
    top -= top + height - (window.height - ZsSelect._margin);
  }
  return (top, scroll);
}

/// The top of a list [height] high below [trigger], lifted to stay inside the window.
double _belowTop(Rect trigger, Size window, double height) {
  final double top = trigger.bottom + ZsSelect._below;
  if (top + height > window.height - ZsSelect._margin) {
    return math.max(ZsSelect._margin, window.height - ZsSelect._margin - height);
  }
  return top;
}

/// The select's anchor: the trigger, and the list it opens.
class _SelectAnchor<T> extends StatelessWidget {
  const _SelectAnchor({required this.select, required this.controller});

  final ZsSelect<T> select;
  final _SelectController controller;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ZsSelectOption<T>? current = _currentOf(select);
    final String? label = select.label;
    final String valueText = current?.text ?? current?.label ?? '—';
    final FocusNode focus = controller.focusFor(select.focusNode);
    final bool enabled = _enabledOf(select);
    final int rows = select.options.length;
    final String customLabel = zsStrings(context).selectCustom;
    // Read here, not in the pointer-up callback: a release can reach the listener after the select left the tree.
    final Duration blinkFor = ZsMotion.of(context).durBlink;
    return RawMenuAnchor(
      controller: controller._menu,
      consumeOutsideTaps: true,
      onOpenRequested: controller._openRequested,
      onCloseRequested: controller._closeRequested,
      onClose: () => controller._closed(focus),
      overlayBuilder: (context, info) => _SelectList<T>(
        select: select,
        controller: controller,
        info: info,
        focus: focus,
        customLabel: customLabel,
        rowHeight: ZsSelect._row + metrics.rowStep,
      ),
      builder: (context, menu, child) => _SelectTriggerControl<T>(
        select: select,
        controller: controller,
        current: current,
        focus: focus,
        enabled: enabled,
        rows: rows,
        blinkFor: blinkFor,
        semanticLabel: label == null ? valueText : '$label: $valueText',
        ringRadius: metrics.radiusMd,
      ),
    );
  }
}

/// The trigger as a control: its pointer gestures, keys, focus and semantics.
class _SelectTriggerControl<T> extends StatelessWidget {
  const _SelectTriggerControl({
    required this.select,
    required this.controller,
    required this.current,
    required this.focus,
    required this.enabled,
    required this.rows,
    required this.blinkFor,
    required this.semanticLabel,
    required this.ringRadius,
  });

  final ZsSelect<T> select;
  final _SelectController controller;
  final ZsSelectOption<T>? current;
  final FocusNode focus;
  final bool enabled;
  final int rows;
  final Duration blinkFor;
  final String semanticLabel;
  final double ringRadius;

  @override
  Widget build(BuildContext context) {
    void open() => controller._open(enabled: enabled, rows: rows);
    return Listener(
      onPointerDown: (event) => controller._pointerDown(event, enabled: enabled, rows: rows),
      onPointerUp: (event) => controller._pointerUp(event, blinkFor: blinkFor, focus: focus),
      child: ZsControlCore(
        identifier: select.identifier,
        focusNode: focus,
        statesController: select.statesController,
        onActivate: open,
        activateOnTap: false,
        enabled: select.onChanged != null,
        disabledReason: select.disabledReason,
        shortcuts: <ShortcutActivator, Intent>{
          const SingleActivator(LogicalKeyboardKey.arrowDown): VoidCallbackIntent(open),
          const SingleActivator(LogicalKeyboardKey.arrowUp): VoidCallbackIntent(open),
        },
        actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
        semantics: SemanticsProperties(button: true, label: semanticLabel, expanded: controller._menu.isOpen),
        ring: ZsRingPlacement.outside,
        ringRadius: ringRadius,
        builder: (context, status) =>
            _SelectTrigger<T>(select: select, controller: controller, status: status, current: current),
      ),
    );
  }
}

/// The trigger's well, value and chevron.
class _SelectTrigger<T> extends StatelessWidget {
  const _SelectTrigger({required this.select, required this.controller, required this.status, required this.current});

  final ZsSelect<T> select;
  final _SelectController controller;
  final ZsControlStatus status;
  final ZsSelectOption<T>? current;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool open = controller._menu.isOpen && !controller._closing;
    const clear = Color(0x00000000);
    final _TriggerLook look = (
      fill: colors.fieldBg,
      veil: status.pressed ? colors.flHover : clear,
      border: status.hovered || open ? colors.borderStrong : colors.flBorder,
    );
    final ZsSelectOption<T>? current = this.current;
    final bool mono = select.mono || (current?.mono ?? false);
    final TextStyle style = mono
        ? zsMono(ZsType.fsMd, height: ZsType.lhSnug).copyWith(color: colors.text)
        : zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: colors.text);
    return ZsLerpBuilder<_TriggerLook>(
      value: look,
      lerp: _lerpTrigger,
      duration: status.pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, look, _) => CustomPaint(
        painter: _TriggerPainter(look: look, radius: metrics.radiusMd),
        child: _TriggerContent(
          text: current?.label ?? '—',
          style: style,
          height: metrics.controlMd,
          chevronColor: colors.textDim,
        ),
      ),
    );
  }
}

/// The trigger's value and chevron inside its well.
class _TriggerContent extends StatelessWidget {
  const _TriggerContent({required this.text, required this.style, required this.height, required this.chevronColor});

  final String text;
  final TextStyle style;
  final double height;
  final Color chevronColor;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: ZsSelect._minWidth),
    child: SizedBox(
      height: height,
      child: Padding(
        // `padding:0 5px 0 10px` inside the 1 px edge (DS components/forms/forms.css:112).
        padding: const EdgeInsets.fromLTRB(11, 0, 6, 0),
        // `justify-content:space-between`: the chevron keeps to the right edge (forms.css:112).
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: 8,
          children: <Widget>[
            Flexible(
              child: Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ZanshinIcon(ZI.updown, size: ZsIconSize.sm, color: chevronColor),
          ],
        ),
      ),
    ),
  );
}

/// The open list, placed over or below the trigger.
class _SelectList<T> extends StatelessWidget {
  const _SelectList({
    required this.select,
    required this.controller,
    required this.info,
    required this.focus,
    required this.customLabel,
    required this.rowHeight,
  });

  final ZsSelect<T> select;
  final _SelectController controller;
  final RawMenuOverlayInfo info;

  /// The trigger's focus, which a pick returns to.
  final FocusNode focus;

  /// The name of a "Custom…" row without a label of its own.
  final String customLabel;

  /// A menu row's height at the density (the menu's rows add `--row-step`).
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final Rect trigger = info.anchorRect;
    final Size window = info.overlaySize;
    final over = select.placement == ZsSelectPlacement.over;
    final (double content, double rowTop) = _geometryOf(select, rowHeight);
    final double maxHeight = math.max(0, window.height - 2 * ZsSelect._margin);
    final double height = math.min(content, maxHeight);
    final (double top, double scroll) = over
        ? _overTop(trigger, window, rowTop: rowTop, rowHeight: rowHeight, content: content, height: height)
        : (_belowTop(trigger, window, height), 0.0);
    final double minWidth = math.min(
      ZsSelect._maxWidth,
      over ? trigger.width + ZsSelect._extraWidth : trigger.width,
    );
    final double left = over ? trigger.left - ZsSelect._left : trigger.left;
    final int chosen = _chosenIndexOf(select);
    final double originY = over ? (rowTop - scroll + rowHeight / 2) : 0;
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _ListLayout(Offset(left, top)),
        child: ZsOverlayTapRegion(
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            // A root anchor closes only its submenus on an outside tap; the list closes itself, without refocusing.
            onTapOutside: (_) => controller._close(refocus: false),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height),
              child: ZsMenuPanel(
                key: controller._panel,
                entries: _entriesOf(select, customLabel),
                rowKeys: controller._rowKeys,
                highlight: chosen >= 0 ? chosen : null,
                minWidth: minWidth,
                maxWidth: math.max(minWidth, ZsSelect._maxWidth),
                scrollController: controller._scrollFor(scroll),
                origin: over
                    ? Alignment(-1 + 2 * ZsSelect._left / minWidth, -1 + 2 * originY / math.max(1, height))
                    : Alignment.topLeft,
                closing: controller._closing,
                onClosed: controller._exited,
                onActivated: (item) => controller._picked(item, focus),
                onDismiss: controller._dismiss,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Places the list at its computed top left, shifted to stay 8 inside the window on both axes.
class _ListLayout extends SingleChildLayoutDelegate {
  _ListLayout(this.at);

  final Offset at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const double m = ZsSelect._margin;
    return Offset(
      math.max(m, math.min(at.dx, size.width - m - childSize.width)),
      math.max(m, math.min(at.dy, size.height - m - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_ListLayout oldDelegate) => oldDelegate.at != at;
}

class _TriggerPainter extends CustomPainter {
  _TriggerPainter({required this.look, required this.radius});

  final _TriggerLook look;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(rrect, Paint()..color = look.fill);
    if (look.veil.a > 0) {
      canvas.drawRRect(rrect, Paint()..color = look.veil);
    }
    canvas.drawDRRect(rrect, rrect.deflate(1), Paint()..color = look.border);
  }

  @override
  bool shouldRepaint(_TriggerPainter oldDelegate) => oldDelegate.look != look || oldDelegate.radius != radius;
}
