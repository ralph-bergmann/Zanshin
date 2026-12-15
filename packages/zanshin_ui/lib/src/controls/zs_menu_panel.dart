// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../materials/zs_menu_material.dart';
import '../materials/zs_surface.dart';
import '../materials/zs_surface_transition.dart';
import 'zs_control_text.dart';
import 'zs_menu_anchor.dart';
import 'zs_overlay_tap_region.dart';
import 'zs_text_rung.dart';
import 'zs_tooltip.dart';

/// The menu panel itself: the material, the rows, the keys, the highlight, submenus and the blink. Shared by
/// [ZsMenuAnchor], the select's list and the text field's context menu; not exported.
// WHY: Flutter needs a State for the panel's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class ZsMenuPanel extends StatefulWidget {
  /// A panel of [entries].
  const ZsMenuPanel({
    required this.entries,
    required this.onActivated,
    required this.onDismiss,
    this.subject,
    this.semanticLabel,
    this.headLeading,
    this.blink = true,
    this.closing = false,
    this.onClosed,
    this.takeFocus = true,
    this.takeKeys = false,
    this.highlight,
    this.submenu = false,
    this.minWidth = defaultMinWidth,
    this.maxWidth = defaultMaxWidth,
    this.cmdMaxWidth,
    this.scrollController,
    this.rowKeys,
    this.origin,
    this.onPointerEnter,
    super.key,
  });

  /// `min-width:250px` (DS components/menus/menus.css:6).
  static const double defaultMinWidth = 250;

  /// `max-width:320px` (DS components/menus/menus.css:6).
  static const double defaultMaxWidth = 320;

  /// The first actionable entry after (or, for [direction] −1, before) [from], wrapping; [from] when none.
  static int _step(List<ZsMenuEntry> entries, int from, int direction) {
    final int count = entries.length;
    for (var k = 1; k <= count; k++) {
      final int j = ((from + direction * k) % count + count) % count;
      if (entries[j] case ZsMenuItem(actionable: true)) {
        return j;
      }
    }
    return from;
  }

  /// The rows.
  final List<ZsMenuEntry> entries;

  /// Runs once an item's blink is over.
  final ValueChanged<ZsMenuItem> onActivated;

  /// Esc (and ← in a submenu), or the window of a top-level panel stops being key: the owner closes the panel.
  final VoidCallback onDismiss;

  /// The head's subject, read as the panel's name unless [semanticLabel] gives one.
  final String? subject;

  /// The panel's VoiceOver name, read instead of [subject]; it draws nothing.
  final String? semanticLabel;

  /// A widget before the subject in the head.
  final Widget? headLeading;

  /// Whether activation blinks the row.
  final bool blink;

  /// Whether the panel leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  /// Whether focus moves into the panel (a command menu); false keeps it where it is (the text menu).
  final bool takeFocus;

  /// Whether the panel takes the keys while the focus stays elsewhere (the text menu opened by key). A panel may give
  /// the keys up while it is open, but takes them only from its start.
  final bool takeKeys;

  /// The entry highlighted at first (a select's chosen row, a keyboard-opened submenu's first row).
  final int? highlight;

  /// Whether this panel is a submenu: ← closes it.
  final bool submenu;

  /// `min-width` (DS components/menus/menus.css:6; the select's list is wider).
  final double minWidth;

  /// `max-width` (DS components/menus/menus.css:6; the select's list allows 360).
  final double maxWidth;

  /// The widest a row's command may be before it ends in an ellipsis, or null for no limit.
  final double? cmdMaxWidth;

  /// Scrolls a panel taller than the window (the select brings its chosen row to the trigger).
  final ScrollController? scrollController;

  /// One key per entry, so an owner can measure a row (the select's geometry).
  final List<GlobalKey>? rowKeys;

  /// The transform origin of the entrance; top left by default.
  final Alignment? origin;

  /// The pointer entered the panel (a parent menu cancels a pending submenu switch).
  final VoidCallback? onPointerEnter;

  @override
  State<ZsMenuPanel> createState() => ZsMenuPanelState();
}

/// Places a submenu right of its row (its first row level with it), flipped left without room, kept 8 inside.
class _SubmenuLayout extends SingleChildLayoutDelegate {
  _SubmenuLayout({required this.row});

  /// `left:calc(100% - 2px);top:-6px` (DS components/menus/menus.css:34).
  static const double _overlap = 2;
  static const double _lift = 6;
  static const double _margin = 8;

  final Rect row;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(
    Size(math.max(0, constraints.maxWidth - 2 * _margin), math.max(0, constraints.maxHeight - 2 * _margin)),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double x = row.right - _overlap;
    if (x + childSize.width > size.width - _margin) {
      x = row.left + _overlap - childSize.width;
    }
    x = math.max(_margin, math.min(x, size.width - _margin - childSize.width));
    double y = row.top - _lift;
    if (y + childSize.height > size.height - _margin) {
      y -= math.min(y - _margin, y + childSize.height - (size.height - _margin));
    }
    return Offset(x, math.max(_margin, y));
  }

  @override
  bool shouldRelayout(_SubmenuLayout oldDelegate) => oldDelegate.row != row;
}

/// The panel's state; an owner activates a row through its [controller] (the select's press – drag – release).
class ZsMenuPanelState extends State<ZsMenuPanel> {
  /// The panel's focus, highlight, submenus, typeahead and blink, which live and die with this state.
  // WHY: the select reads it through a GlobalKey to activate a row from its press – drag – release.
  // ignore: extra_lints/prefer_widget_private_members
  late final controller = ZsMenuPanelController._();

  /// The row keys and scroll controller when the owner gives none: a key move must still reach a hidden row.
  final _ownKeys = <GlobalKey>[];

  /// The handler of a panel that takes the keys without the focus; one object, to add and remove.
  late final OnKeyEventCallback _earlyKey;
  ScrollController? _ownScroll;

  /// Whether the window was inactive at the last look, or null before the first.
  bool? _inactive;

  ScrollController get _scroll => widget.scrollController ?? (_ownScroll ??= ScrollController());

  List<GlobalKey> get _rowKeys {
    if (widget.rowKeys case final List<GlobalKey> given) {
      return given;
    }
    while (_ownKeys.length < widget.entries.length) {
      _ownKeys.add(GlobalKey(debugLabel: 'ZsMenuPanel row ${_ownKeys.length}'));
    }
    return _ownKeys;
  }

  @override
  void initState() {
    super.initState();
    controller
      .._attach(
        entries: widget.entries,
        highlight: widget.highlight,
        closing: widget.closing,
        takeFocus: widget.takeFocus,
      )
      // After a key move, once the frame laid the row out.
      ..addListener(() {
        if (controller._takeReveal()) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _revealRow(_scroll, _rowKeys, controller._hi);
            }
          });
        }
      });
    _earlyKey = (event) => _earlyPanelKey(event, widget, controller, ZsMotion.of(context));
    if (widget.takeKeys) {
      // Before the focused field and its shortcuts, whatever keys they use.
      FocusManager.instance.addEarlyKeyEventHandler(_earlyKey);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool inactive = ZsAppearance.of(context).inactive;
    final bool? was = _inactive;
    _inactive = inactive;
    // A menu closes when its window stops being key, as a native one does; a submenu goes with its parent. Not during
    // the build: the owner rebuilds and moves focus.
    if (was == false && inactive && !widget.submenu && !widget.closing) {
      scheduleMicrotask(() {
        if (mounted && !widget.closing) {
          widget.onDismiss();
        }
      });
    }
  }

  @override
  void didUpdateWidget(ZsMenuPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    controller._follow(entries: widget.entries, closing: widget.closing);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_earlyKey);
    controller.dispose();
    _ownScroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _Panel(panel: widget, controller: controller, rowKeys: _rowKeys, scroll: _scroll),
  );
}

/// The keys of [panel], which [controller] handles.
KeyEventResult _panelKey(KeyEvent event, ZsMenuPanel panel, ZsMenuPanelController controller, ZsMotion motion) =>
    controller._handleKey(
      event,
      submenu: panel.submenu,
      onDismiss: panel.onDismiss,
      blink: panel.blink,
      onActivated: panel.onActivated,
      motion: motion,
    );

/// The keys of a [panel] without the focus. One it has no use for ends here too, or the field under the menu would
/// change its text (with ⌥ too, which types characters); a key held with ⌘ is the app's shortcut.
KeyEventResult _earlyPanelKey(KeyEvent event, ZsMenuPanel panel, ZsMenuPanelController controller, ZsMotion motion) {
  if (!panel.takeKeys || event is KeyUpEvent || HardwareKeyboard.instance.isMetaPressed) {
    return KeyEventResult.ignored;
  }
  _panelKey(event, panel, controller, motion);
  return KeyEventResult.handled;
}

/// Scrolls [scroll] just enough to show the row of [keys] at [index] whole; a row in view stays where it is. A list that
/// still rolls after a trackpad fling stops, or it would carry the row out of view.
void _revealRow(ScrollController scroll, List<GlobalKey> keys, int index) {
  final RenderObject? row = index >= 0 && index < keys.length ? keys[index].currentContext?.findRenderObject() : null;
  if (row == null || !scroll.hasClients) {
    return;
  }
  scroll.position
    ..jumpTo(scroll.offset)
    ..ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd)
    ..ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
}

/// What a [ZsMenuPanel] keeps: its focus, the highlight, the open submenu, typeahead and the blink, with the entries
/// and the closing flag its state last handed in for its timers. It notifies where the panel used to rebuild. An owner
/// activates a row through [activateEntry].
class ZsMenuPanelController extends ChangeNotifier {
  ZsMenuPanelController._();

  static bool _inTriangle(Offset p, Offset a, Offset b, Offset c) {
    double side(Offset u, Offset v, Offset w) => (u.dx - w.dx) * (v.dy - w.dy) - (v.dx - w.dx) * (u.dy - w.dy);
    final double d1 = side(p, a, b);
    final double d2 = side(p, b, c);
    final double d3 = side(p, c, a);
    final bool negative = d1 < 0 || d2 < 0 || d3 < 0;
    final bool positive = d1 > 0 || d2 > 0 || d3 > 0;
    return !(negative && positive);
  }

  final _focus = FocusNode(debugLabel: 'ZsMenuPanel');
  final _subControllers = <int, MenuController>{};

  /// The open submenu's panel, to measure the safe triangle; a new key per opening, so a submenu reopened by key
  /// takes focus and its first row.
  final _subKeys = <int, GlobalKey>{};
  final _blinkTimers = <Timer>[];
  var _hiValue = -1;
  var _entries = const <ZsMenuEntry>[];
  var _closing = false;

  /// The row whose `ZsMenuItem.onHighlight` last heard true, or −1.
  var _announced = -1;
  var _keyboard = false;

  /// A key moved the highlight: the panel's state scrolls the row into view.
  var _reveal = false;
  var _blinkAt = -1;
  var _busy = false;

  /// The open submenu's entry, or −1.
  var _sub = -1;

  /// Whether the open submenu took focus (opened by key) and highlights its first row.
  var _subByKey = false;
  Timer? _subTimer;
  Offset? _lastPointer;

  /// Where the pointer was last seen over the panel.
  Offset? _pointer;

  /// [_pointer] at the last key move, until the pointer moves: a scroll under a resting pointer sends enter events from
  /// this position, and they must not take the highlight from the key's row.
  Offset? _restingAt;

  var _typed = '';
  Timer? _typeTimer;

  // A microtask, a post-frame callback or a timer may still run after the panel is gone.
  var _disposed = false;

  int get _hi => _hiValue;

  set _hi(int value) {
    _hiValue = value;
    if (!_closing) {
      _announce(value);
    }
  }

  /// Activates the entry at [index] as a click does: the blink of [blinkFor] on and off when [blink], then
  /// [onActivated] (the panel's `ZsMenuPanel.onActivated`).
  void activateEntry(
    int index, {
    required bool blink,
    required Duration blinkFor,
    required ValueChanged<ZsMenuItem> onActivated,
  }) {
    if (_busy || index < 0 || index >= _entries.length) {
      return;
    }
    final ZsMenuEntry entry = _entries[index];
    if (entry is! ZsMenuItem || !entry.actionable) {
      return;
    }
    if (entry.submenu != null) {
      _openSub(index, byKey: _keyboard);
      return;
    }
    if (!blink) {
      onActivated(entry);
      return;
    }
    _busy = true;
    _hi = index;
    _blinkAt = index;
    notifyListeners();
    _blinkTimers.add(
      Timer(blinkFor, () {
        if (_disposed) {
          return;
        }
        _blinkAt = -1;
        notifyListeners();
        _blinkTimers.add(
          Timer(blinkFor, () {
            if (_disposed) {
              return;
            }
            _busy = false;
            onActivated(entry);
          }),
        );
      }),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _announceGone();
    _subTimer?.cancel();
    _typeTimer?.cancel();
    for (final Timer timer in _blinkTimers) {
      timer.cancel();
    }
    _focus.dispose();
    super.dispose();
  }

  /// Whether a key moved the highlight since the last call.
  bool _takeReveal() {
    final bool reveal = _reveal;
    _reveal = false;
    return reveal;
  }

  void _attach({
    required List<ZsMenuEntry> entries,
    required int? highlight,
    required bool closing,
    required bool takeFocus,
  }) {
    _entries = entries;
    _closing = closing;
    _hiValue = highlight ?? -1;
    if (highlight != null) {
      _keyboard = true;
      // The first highlight is set while the overlay builds: tell its row once that is over.
      scheduleMicrotask(() {
        if (!_disposed && !_closing && _announced == -1) {
          _announce(_hi);
        }
      });
    }
    if (takeFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && !_closing) {
          _focus.requestFocus();
        }
      });
    }
  }

  void _follow({required List<ZsMenuEntry> entries, required bool closing}) {
    final bool wasClosing = _closing;
    _entries = entries;
    _closing = closing;
    if (closing && !wasClosing) {
      _announceGone();
    }
  }

  ZsMenuItem? _itemAt(int index) => index >= 0 && index < _entries.length
      ? switch (_entries[index]) {
          final ZsMenuItem item => item,
          _ => null,
        }
      : null;

  /// Tells the rows' `onHighlight` that the highlight left the last one and entered [index].
  void _announce(int index) {
    if (index == _announced) {
      return;
    }
    final ZsMenuItem? left = _itemAt(_announced);
    _announced = index;
    left?.onHighlight?.call(false);
    _itemAt(index)?.onHighlight?.call(true);
  }

  /// The highlight is gone with the menu. Deferred: the panel closes and goes while the tree builds or is locked, and
  /// the listener may rebuild its own widgets.
  void _announceGone() {
    final ValueChanged<bool>? listener = _itemAt(_announced)?.onHighlight;
    _announced = -1;
    if (listener != null) {
      scheduleMicrotask(() => listener(false));
    }
  }

  MenuController _subController(int index) => _subControllers.putIfAbsent(index, MenuController.new);

  void _openSub(int index, {required bool byKey}) {
    _subTimer?.cancel();
    if (_sub == index && (_subByKey || !byKey)) {
      return;
    }
    _closeSub();
    _sub = index;
    _subByKey = byKey;
    _subKeys[index] = GlobalKey(debugLabel: 'ZsMenuPanel submenu $index');
    notifyListeners();
    _subController(index).open();
  }

  void _closeSub() {
    final int open = _sub;
    if (open < 0) {
      return;
    }
    _subControllers[open]?.close();
    if (!_disposed) {
      _sub = -1;
      notifyListeners();
    }
  }

  /// A submenu's ← or Esc: it closes, and focus comes back to this panel.
  void _dismissSub() {
    _closeSub();
    _focus.requestFocus();
  }

  void _tap(
    int index, {
    required bool blink,
    required Duration blinkFor,
    required ValueChanged<ZsMenuItem> onActivated,
  }) {
    _keyboard = false;
    activateEntry(index, blink: blink, blinkFor: blinkFor, onActivated: onActivated);
  }

  /// Whether [point] lies in the triangle from the pointer's last spot to the open submenu's near corners (DS
  /// components/menus/Menu.jsx:11, :48-53).
  bool _aiming(Offset point) {
    final box = _subKeys[_sub]?.currentContext?.findRenderObject() as RenderBox?;
    final Offset? last = _lastPointer;
    if (box == null || !box.hasSize || last == null) {
      return false;
    }
    // Through the transform: under a window zoom the global rect is the local size scaled.
    final Rect rect = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    final double nearX = rect.left >= last.dx ? rect.left : rect.right;
    return _inTriangle(point, last, Offset(nearX, rect.top), Offset(nearX, rect.bottom));
  }

  /// Records the pointer at [position]; whether it still rests where the last key move found it.
  bool _rests(Offset position) {
    _pointer = position;
    if (position == _restingAt) {
      return true;
    }
    if (_restingAt != null) {
      _restingAt = null;
      notifyListeners();
    }
    return false;
  }

  /// A key moved the highlight to [index]: its row scrolls into view and keeps the highlight while the pointer rests.
  /// What the pointer was waiting for, a submenu or the row it crossed, is off.
  void _moveTo(int index) {
    _subTimer?.cancel();
    _closeSub();
    _keyboard = true;
    _reveal = true;
    _restingAt = _pointer;
    _hi = index;
    notifyListeners();
  }

  /// The pointer entered the panel, perhaps beside a row, on the padding or a separator: [then] runs.
  void _enterPanel(Offset position, VoidCallback? then) {
    _rests(position);
    then?.call();
  }

  void _enter(int index, Offset position, ZsMotion motion) {
    if (_rests(position) || _busy) {
      return;
    }
    final ZsMenuEntry entry = _entries[index];
    if (entry is! ZsMenuItem || !entry.actionable) {
      return;
    }
    _subTimer?.cancel();
    if (_sub >= 0 && _sub != index && _aiming(position)) {
      _subTimer = Timer(motion.delaySubmenuOut, () => _enterAfterAim(index, entry));
      return;
    }
    _keyboard = false;
    _hi = index;
    notifyListeners();
    _scheduleSub(index, entry, motion);
  }

  /// The pointer reached [entry] while aiming at the open submenu, and the aim's grace is over.
  void _enterAfterAim(int index, ZsMenuItem entry) {
    if (_disposed) {
      return;
    }
    _hi = index;
    notifyListeners();
    if (entry.submenu != null) {
      _openSub(index, byKey: false);
    } else {
      _closeSub();
    }
  }

  /// Opens [entry]'s submenu after the hover delay, or closes the open one after its delay.
  void _scheduleSub(int index, ZsMenuItem entry, ZsMotion motion) {
    if (entry.submenu != null) {
      if (_sub != index) {
        _subTimer = Timer(motion.delaySubmenu, () {
          if (!_disposed) {
            _openSub(index, byKey: false);
          }
        });
      }
    } else if (_sub >= 0) {
      _subTimer = Timer(motion.delaySubmenuOut, _closeSub);
    }
  }

  /// The pointer's first move after a key move takes the highlight back to the row at [index], also where it stays
  /// inside the row and so enters none.
  void _hoverRow(int index, Offset position, ZsMotion motion) {
    if (_restingAt != null) {
      _enter(index, position, motion);
    }
  }

  void _hover(Offset position) {
    if (_rests(position)) {
      return;
    }
    if (_keyboard) {
      _keyboard = false;
      notifyListeners();
    }
    if (_sub < 0 || !_aiming(position)) {
      _lastPointer = position;
    }
  }

  void _leave() {
    if (!_keyboard && _sub < 0 && !_busy) {
      _hi = -1;
      notifyListeners();
    }
  }

  void _type(String character, Duration typeahead) {
    _typeTimer?.cancel();
    _typed += character.toLowerCase();
    _typeTimer = Timer(typeahead, () => _typed = '');
    final List<ZsMenuEntry> entries = _entries;
    final int from = math.max(0, _typed.length > 1 ? _hi : _hi + 1);
    for (var n = 0; n < entries.length; n++) {
      final int j = (from + n) % entries.length;
      if (entries[j] case final ZsMenuItem item
          when item.actionable && (item.text ?? item.label).toLowerCase().startsWith(_typed)) {
        _moveTo(j);
        return;
      }
    }
  }

  /// The panel's keys; [submenu], [onDismiss], [blink] and [onActivated] are the panel's, [motion] its tokens.
  KeyEventResult _handleKey(
    KeyEvent event, {
    required bool submenu,
    required VoidCallback onDismiss,
    required bool blink,
    required ValueChanged<ZsMenuItem> onActivated,
    required ZsMotion motion,
  }) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    if (_busy) {
      return KeyEventResult.handled;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    // The key groups are tried in this order; null means the key is not that group's.
    return _moveKey(key) ??
        _activateKey(event, key, blink: blink, blinkFor: motion.durBlink, onActivated: onActivated) ??
        _closeKey(key, submenu: submenu, onDismiss: onDismiss) ??
        _typeKey(event.character, motion.durTypeahead);
  }

  /// ↑ ↓ Home End move the highlight; null for another key.
  KeyEventResult? _moveKey(LogicalKeyboardKey key) {
    final List<ZsMenuEntry> entries = _entries;
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
      final down = key == LogicalKeyboardKey.arrowDown;
      _moveTo(ZsMenuPanel._step(entries, _hi < 0 && !down ? 0 : _hi, down ? 1 : -1));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
      _moveTo(
        key == LogicalKeyboardKey.home
            ? ZsMenuPanel._step(entries, -1, 1)
            : ZsMenuPanel._step(entries, entries.length, -1),
      );
      return KeyEventResult.handled;
    }
    return null;
  }

  /// Return, Space and → activate the highlighted row or open its submenu; null for another key.
  KeyEventResult? _activateKey(
    KeyEvent event,
    LogicalKeyboardKey key, {
    required bool blink,
    required Duration blinkFor,
    required ValueChanged<ZsMenuItem> onActivated,
  }) {
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter || key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        _keyboard = true;
        activateEntry(_hi, blink: blink, blinkFor: blinkFor, onActivated: onActivated);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final List<ZsMenuEntry> entries = _entries;
      final ZsMenuEntry? highlighted = _hi >= 0 && _hi < entries.length ? entries[_hi] : null;
      if (highlighted case ZsMenuItem(submenu: final List<ZsMenuEntry> _?, actionable: true)) {
        _keyboard = true;
        _openSub(_hi, byKey: true);
      }
      return KeyEventResult.handled;
    }
    return null;
  }

  /// ← (in a submenu) and Esc dismiss the panel, Tab stays in it; null for another key.
  KeyEventResult? _closeKey(LogicalKeyboardKey key, {required bool submenu, required VoidCallback onDismiss}) {
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (submenu) {
        onDismiss();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      onDismiss();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      return KeyEventResult.handled;
    }
    return null;
  }

  /// A printable [character] moves the highlight by typeahead; held with ⌘, ⌃ or ⌥ it is a shortcut and goes on to
  /// the app (macOS reports ⌘W as "w").
  KeyEventResult _typeKey(String? character, Duration typeahead) {
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isMetaPressed || keyboard.isControlPressed || keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (character != null && character.length == 1 && character.trim().isNotEmpty) {
      _type(character, typeahead);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

/// The panel's material, head and rows, with its keys and pointer tracking.
class _Panel extends StatelessWidget {
  const _Panel({required this.panel, required this.controller, required this.rowKeys, required this.scroll});

  /// `padding:5px` (DS components/menus/menus.css:6).
  static const double _padding = 5;

  final ZsMenuPanel panel;
  final ZsMenuPanelController controller;

  /// One key per entry: the owner's, else the state's.
  final List<GlobalKey> rowKeys;

  /// The rows' scroll controller: the owner's, else the state's.
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsMenuPanel widget = panel;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel ?? widget.subject,
      child: ZsSurfaceTransition(
        motion: ZsSurfaceMotion.menu,
        closing: widget.closing,
        onClosed: widget.onClosed,
        origin: widget.origin,
        child: Focus(
          focusNode: controller._focus,
          onKeyEvent: (node, event) => _panelKey(event, widget, controller, ZsMotion.of(context)),
          skipTraversal: true,
          includeSemantics: false,
          child: MouseRegion(
            onEnter: (event) => controller._enterPanel(event.position, widget.onPointerEnter),
            onHover: (event) => controller._hover(event.position),
            onExit: (_) => controller._leave(),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: colors.text),
              child: ZsMenuMaterial(
                padding: const EdgeInsets.all(_padding),
                child: _PanelBody(panel: panel, controller: controller, rowKeys: rowKeys, scroll: scroll),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel's head and rows in its width, scrolling when taller than the window.
class _PanelBody extends StatelessWidget {
  const _PanelBody({required this.panel, required this.controller, required this.rowKeys, required this.scroll});

  final ZsMenuPanel panel;
  final ZsMenuPanelController controller;
  final List<GlobalKey> rowKeys;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final ZsMenuPanel widget = panel;
    final children = <Widget>[];
    final String? subject = widget.subject;
    final Widget? leading = widget.headLeading;
    if (subject != null || leading != null) {
      children.add(_Head(subject: subject, leading: leading));
    }
    for (var i = 0; i < widget.entries.length; i++) {
      final Key? key = i < rowKeys.length ? rowKeys[i] : null;
      children.add(switch (widget.entries[i]) {
        ZsMenuSeparator() => _Separator(key: key),
        ZsMenuHeader(:final String label) => _Header(key: key, label: label, first: i == 0 && children.isEmpty),
        ZsMenuNote(:final String label, :final Widget? leading) => _Note(key: key, label: label, leading: leading),
        final ZsMenuItem item => _PanelRow(panel: panel, controller: controller, index: i, item: item, rowKey: key),
      });
    }
    // The widths hold for the border box (`box-sizing:border-box`, DS components/base.css:2): the material's border
    // and padding come off the content's.
    const double edges = 2 * (_Panel._padding + ZsSurface.borderWidth);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: math.max(0, widget.minWidth - edges),
        maxWidth: math.max(0, widget.maxWidth - edges),
      ),
      child: IntrinsicWidth(
        child: SingleChildScrollView(
          controller: scroll,
          // As in a native menu, the wheel and the trackpad do nothing after a key move until the pointer moves: the
          // key's row can neither scroll out of view nor lose the highlight to the row under the pointer.
          physics: controller._restingAt == null ? null : const NeverScrollableScrollPhysics(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 1, children: children),
        ),
      ),
    );
  }
}

/// An action row of the panel, with its submenu when it has one.
class _PanelRow extends StatelessWidget {
  const _PanelRow({
    required this.panel,
    required this.controller,
    required this.index,
    required this.item,
    required this.rowKey,
  });

  final ZsMenuPanel panel;
  final ZsMenuPanelController controller;
  final int index;
  final ZsMenuItem item;

  /// The owner's key for the row, so it can measure it.
  final Key? rowKey;

  @override
  Widget build(BuildContext context) {
    final List<ZsMenuEntry>? submenu = item.submenu;
    final Widget built = _Row(
      key: rowKey,
      item: item,
      cmdMaxWidth: panel.cmdMaxWidth,
      highlighted: index == controller._hi && controller._blinkAt != index && item.actionable,
      blinking: index == controller._blinkAt,
      submenuOpen: index == controller._sub,
      onEnter: (position) => controller._enter(index, position, ZsMotion.of(context)),
      onHover: (position) => controller._hoverRow(index, position, ZsMotion.of(context)),
      onTap: () => controller._tap(
        index,
        blink: panel.blink,
        blinkFor: ZsMotion.of(context).durBlink,
        onActivated: panel.onActivated,
      ),
    );
    final Widget row = item.wrap?.call(built) ?? built;
    if (submenu == null) {
      return row;
    }
    return RawMenuAnchor(
      controller: controller._subController(index),
      overlayBuilder: (context, info) => Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: _SubmenuLayout(row: info.anchorRect),
          child: ZsOverlayTapRegion(
            child: TapRegion(
              groupId: info.tapRegionGroupId,
              child: ZsMenuPanel(
                key: controller._subKeys[index],
                entries: submenu,
                blink: panel.blink,
                cmdMaxWidth: panel.cmdMaxWidth,
                submenu: true,
                takeFocus: controller._subByKey,
                highlight: controller._subByKey ? ZsMenuPanel._step(submenu, -1, 1) : null,
                onActivated: panel.onActivated,
                onPointerEnter: () => controller._subTimer?.cancel(),
                onDismiss: controller._dismissSub,
              ),
            ),
          ),
        ),
      ),
      child: row,
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.subject, required this.leading});

  final String? subject;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? text = subject;
    final Widget? lead = leading;
    // `padding:4px 8px 7px;margin-bottom:3px;border-bottom:1px solid var(--border)` (DS components/menus/menus.css:11).
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(
            spacing: 8,
            children: <Widget>[
              ?lead,
              if (text != null)
                Expanded(
                  child: Text(
                    text,
                    style: zsSans(ZsType.fsMd, height: ZsType.lhSnug).copyWith(color: colors.textDim),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.label, required this.first, super.key});

  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      // `padding:7px 8px 3px 34px` (the first one 3 on top; DS components/menus/menus.css:13-14).
      padding: EdgeInsets.fromLTRB(34, first ? 3 : 7, 8, 3),
      child: Text(ZsType.caps(label), style: ZsType.capsLabel.copyWith(color: ZsColors.of(context).textDim)),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.label, required this.leading, super.key});

  final String label;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
    // The rows' padding and 16 | label grid (DS components/menus/menus.css:15), 6 above and below the wrapped text.
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: Row(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(width: 16, child: Center(child: leading)),
        Expanded(
          child: Text(
            label,
            style: zsSans(ZsType.fsId, height: ZsType.lhSnug).copyWith(color: ZsColors.of(context).textDim),
          ),
        ),
      ],
    ),
  );
}

class _Separator extends StatelessWidget {
  const _Separator({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    // `height:1px;margin:4px 6px` (DS components/menus/menus.css:33).
    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
    child: SizedBox(height: 1, child: ColoredBox(color: ZsColors.of(context).border)),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.cmdMaxWidth,
    required this.highlighted,
    required this.blinking,
    required this.submenuOpen,
    required this.onEnter,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  /// `height:28px` (DS components/menus/menus.css:15), plus the density's `--row-step` (DS density.css .zs-menu-item).
  static const double _height = 28;

  final ZsMenuItem item;
  final double? cmdMaxWidth;
  final bool highlighted;
  final bool blinking;
  final bool submenuOpen;
  final ValueChanged<Offset> onEnter;
  final ValueChanged<Offset> onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final bool danger = item.danger;
    final Color fill = highlighted ? (danger ? colors.dangerHover : colors.accent) : const Color(0x00000000);
    final Color text = danger ? colors.rem : (highlighted ? colors.accentInk : colors.text);
    final String? note = item.note;
    final Widget line = _RowLine(
      item: item,
      cmdMaxWidth: cmdMaxWidth,
      highlighted: highlighted,
      blinking: blinking,
      text: text,
    );
    final double height = _height + metrics.rowStep;
    Widget row = DecoratedBox(
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(metrics.radiusMd)),
      child: note == null
          ? SizedBox(
              height: height,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: line),
            )
          : ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: _NotedLines(
                line: line,
                note: _RowNote(note: note, icon: item.noteIcon, highlighted: highlighted, text: text),
              ),
            ),
    );
    if (!item.enabled) {
      row = Opacity(opacity: metrics.disabledOpacity, child: row);
    }
    return _RowSemantics(
      item: item,
      highlighted: highlighted,
      submenuOpen: submenuOpen,
      onEnter: onEnter,
      onHover: onHover,
      onTap: onTap,
      child: row,
    );
  }
}

/// A row's [line] with its [note] under it.
class _NotedLines extends StatelessWidget {
  const _NotedLines({required this.line, required this.note});

  final Widget line;
  final Widget note;

  // The row grows to fit its second line, 1 under the first, padding 5 above and below (Inspector Extras Study
  // `.xs-mrow`, `.xs-msub`); the note starts under the label.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 1,
      children: <Widget>[line, note],
    ),
  );
}

/// A row's first line: the check or icon, the label and the trailing command, shortcut and chevron.
class _RowLine extends StatelessWidget {
  const _RowLine({
    required this.item,
    required this.cmdMaxWidth,
    required this.highlighted,
    required this.blinking,
    required this.text,
  });

  final ZsMenuItem item;
  final double? cmdMaxWidth;
  final bool highlighted;
  final bool blinking;
  final Color text;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: <Widget>[
      SizedBox(
        width: 16,
        child: Center(
          child: _RowLead(item: item, highlighted: highlighted, blinking: blinking),
        ),
      ),
      Expanded(
        child: _RowLabel(item: item, highlighted: highlighted, text: text),
      ),
      if (item.cmd != null || item.shortcut != null || item.submenu != null)
        _RowTrail(item: item, cmdMaxWidth: cmdMaxWidth, highlighted: highlighted, blinking: blinking),
    ],
  );
}

/// A row's check or icon in its 16 px column.
class _RowLead extends StatelessWidget {
  const _RowLead({required this.item, required this.highlighted, required this.blinking});

  final ZsMenuItem item;
  final bool highlighted;
  final bool blinking;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final bool danger = item.danger;
    final Color icon = danger ? colors.rem : (highlighted ? colors.accentInk : colors.textMuted);
    final Color check = highlighted && !danger ? colors.accentInk : (blinking ? colors.textMuted : colors.accentText);
    final bool? checked = item.checked;
    final String? glyph = item.icon;
    return checked != null
        ? (checked ? ZanshinIcon(ZI.check, size: ZsIconSize.sm, color: check) : const SizedBox.shrink())
        : (glyph != null ? ZanshinIcon(glyph, size: ZsIconSize.md, color: icon) : const SizedBox.shrink());
  }
}

/// A row's label in [text], with its status dot when it has one.
class _RowLabel extends StatelessWidget {
  const _RowLabel({required this.item, required this.highlighted, required this.text});

  final ZsMenuItem item;
  final bool highlighted;
  final Color text;

  @override
  Widget build(BuildContext context) {
    TextStyle labelStyle = item.mono
        ? zsMono(ZsType.fsMd, height: ZsType.lhSnug).copyWith(color: text)
        : zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: text);
    if (item.strong) {
      labelStyle = zsWeighted(labelStyle, ZsType.fwSemibold);
    }
    final Widget labelText = Text(item.label, style: labelStyle, maxLines: 1, overflow: TextOverflow.ellipsis);
    final Color? dot = item.dot;
    return dot == null
        ? labelText
        // `.zs-pm-l{display:flex;align-items:center;gap:8px;min-width:0}` (DS menus.css:58).
        : Row(
            spacing: 8,
            children: <Widget>[
              Flexible(child: labelText),
              _MenuDot(color: dot, ring: highlighted && !item.danger ? ZsColors.of(context).accentInk : null),
            ],
          );
  }
}

/// A row's command, shortcut and submenu chevron.
class _RowTrail extends StatelessWidget {
  const _RowTrail({required this.item, required this.cmdMaxWidth, required this.highlighted, required this.blinking});

  final ZsMenuItem item;
  final double? cmdMaxWidth;
  final bool highlighted;
  final bool blinking;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final rung = ZsTextRung.of(colors, hovered: true);
    final bool danger = item.danger;
    final Color side = danger && highlighted
        ? colors.rem
        : (highlighted ? colors.accentInk : (blinking ? colors.textMuted : rung.faint));
    final Color chevron = highlighted && !danger ? colors.accentInk : (blinking ? colors.textMuted : colors.textDim);
    final String? cmd = item.cmd;
    final String? shortcut = item.shortcut;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: <Widget>[
        if (cmd != null) _RowCommand(cmd: cmd, maxWidth: cmdMaxWidth, color: side),
        if (shortcut != null)
          Text(
            shortcut,
            style: zsSans(ZsType.fsMd).copyWith(color: side, letterSpacing: .02 * ZsType.fsMd),
            softWrap: false,
          ),
        if (item.submenu != null)
          Transform.translate(
            // `margin-right:-3px` (DS components/menus/menus.css:22).
            offset: const Offset(3, 0),
            child: ZanshinIcon(ZI.chevronRight, size: ZsIconSize.sm, color: chevron),
          ),
      ],
    );
  }
}

/// A row's command in mono, ending in an ellipsis beyond [maxWidth] when it has one.
class _RowCommand extends StatelessWidget {
  const _RowCommand({required this.cmd, required this.maxWidth, required this.color});

  final String cmd;
  final double? maxWidth;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final double? cmdMax = maxWidth;
    final Widget cmdText = Text(
      cmd,
      style: zsMono(ZsType.fsSm).copyWith(color: color),
      maxLines: 1,
      softWrap: false,
      overflow: cmdMax == null ? TextOverflow.clip : TextOverflow.ellipsis,
    );
    return cmdMax == null
        ? cmdText
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: cmdMax),
            child: cmdText,
          );
  }
}

/// A row's second line under its label: the note, with its icon when it has one.
class _RowNote extends StatelessWidget {
  const _RowNote({required this.note, required this.icon, required this.highlighted, required this.text});

  final String note;
  final String? icon;
  final bool highlighted;
  final Color text;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? noteIcon = icon;
    return Padding(
      padding: const EdgeInsets.only(left: 26),
      child: Row(
        spacing: 5,
        children: <Widget>[
          if (noteIcon != null)
            ZanshinIcon(
              noteIcon,
              size: ZsIconSize.xs,
              color: highlighted ? text : colors.textFaint,
            ),
          Flexible(
            child: Text(
              note,
              style: zsSans(ZsType.fsSm, height: ZsType.lhSnug).copyWith(
                color: highlighted ? text : colors.textDim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row's VoiceOver node, pointer handling and tooltip around its drawn [child].
class _RowSemantics extends StatelessWidget {
  const _RowSemantics({
    required this.item,
    required this.highlighted,
    required this.submenuOpen,
    required this.onEnter,
    required this.onHover,
    required this.onTap,
    required this.child,
  });

  final ZsMenuItem item;
  final bool highlighted;
  final bool submenuOpen;
  final ValueChanged<Offset> onEnter;
  final ValueChanged<Offset> onHover;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool? checked = item.checked;
    final Widget semantics = Semantics(
      container: true,
      identifier: item.identifier,
      button: true,
      enabled: item.enabled,
      label: <String>[item.label, ?item.dotLabel, ?item.note, ?item.cmd].join(', '),
      hint: item.tooltip,
      checked: checked,
      inMutuallyExclusiveGroup: checked != null && item.radio ? true : null,
      selected: highlighted,
      focused: highlighted,
      expanded: item.submenu != null ? submenuOpen : null,
      onTap: item.enabled ? onTap : null,
      child: ExcludeSemantics(
        child: MouseRegion(
          onEnter: (event) => onEnter(event.position),
          onHover: (event) => onHover(event.position),
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: item.enabled ? onTap : null, child: child),
        ),
      ),
    );
    final String? tooltip = item.tooltip;
    return tooltip == null
        ? semantics
        : ZsTooltip(message: tooltip, placement: ZsTooltipPlacement.right, child: semantics);
  }
}

/// A row's 6 px status dot (`.zs-pm-dot{width:6px;height:6px;border-radius:50%}`, DS components/menus/menus.css:61),
/// with a 1 px [ring] outside it while the row is highlighted (decision 16.42 h).
class _MenuDot extends LeafRenderObjectWidget {
  const _MenuDot({required this.color, required this.ring});

  final Color color;
  final Color? ring;

  @override
  _RenderMenuDot createRenderObject(BuildContext context) => _RenderMenuDot(color: color, ring: ring);

  @override
  void updateRenderObject(BuildContext context, _RenderMenuDot renderObject) {
    renderObject
      ..color = color
      ..ring = ring;
  }
}

class _RenderMenuDot extends RenderBox {
  _RenderMenuDot({required this._color, required this._ring});

  static const double _side = 6;
  static const double _ringWidth = 1;
  Color _color;
  Color? _ring;

  Color get color => _color;
  set color(Color value) {
    if (value != _color) {
      _color = value;
      markNeedsPaint();
    }
  }

  Color? get ring => _ring;
  set ring(Color? value) {
    if (value != _ring) {
      _ring = value;
      markNeedsPaint();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(const Size.square(_side));

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  double computeMinIntrinsicWidth(double height) => _side;

  @override
  double computeMaxIntrinsicWidth(double height) => _side;

  @override
  double computeMinIntrinsicHeight(double width) => _side;

  @override
  double computeMaxIntrinsicHeight(double width) => _side;

  @override
  void paint(PaintingContext context, Offset offset) {
    final Offset centre = offset + size.center(Offset.zero);
    final Color? ringColor = _ring;
    final Canvas canvas = context.canvas;
    if (ringColor != null) {
      canvas.drawCircle(
        centre,
        _side / 2 + _ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _ringWidth
          ..color = ringColor,
      );
    }
    canvas.drawCircle(centre, _side / 2, Paint()..color = _color);
  }
}
