// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import '../materials/zs_menu_material.dart';
import '../materials/zs_surface.dart';
import '../materials/zs_surface_transition.dart';
import 'zs_control.dart';
import 'zs_control_text.dart';
import 'zs_text_rung.dart';
import 'zs_tooltip.dart';

/// One entry of a command menu (DS components/menus/Menu.d.ts).
sealed class ZsMenuEntry {
  const ZsMenuEntry();
}

/// An action row: 28 high, the leading 16 px column (an icon, or the check of a check item), the label, and the right
/// column (the jj [cmd] in mono, a plain-text [shortcut], › for a submenu).
final class ZsMenuItem extends ZsMenuEntry {
  /// A row labelled [label].
  const ZsMenuItem({
    required this.label,
    this.text,
    this.icon,
    this.cmd,
    this.shortcut,
    this.danger = false,
    this.enabled = true,
    this.checked,
    this.radio = false,
    this.mono = false,
    this.strong = false,
    this.dot,
    this.dotLabel,
    this.submenu,
    this.onSelected,
    this.identifier,
    this.tooltip,
    this.wrap,
    this.note,
    this.noteIcon,
    this.onHighlight,
  });

  /// A quiet second line under the label (e.g. where a verb leaves the bookmarks): 11 px `--text-dim`,
  /// wrapping; the row grows to fit it.
  final String? note;

  /// A `ZI` glyph before the [note], 10 px in `--text-faint`.
  final String? noteIcon;

  /// Called with true when the menu's highlight (pointer or keys) enters the row, with false when it leaves it or the
  /// menu closes.
  final ValueChanged<bool>? onHighlight;

  /// Wraps the built row (Story 10.10: a bookmark row that is also a drag source); null shows the row as it is.
  final Widget Function(Widget row)? wrap;

  /// The action's name.
  final String label;

  /// What typeahead matches, when it differs from [label].
  final String? text;

  /// A `ZI` glyph in the leading column.
  final String? icon;

  /// The jj command, right column, mono.
  final String? cmd;

  /// A shortcut, right column, plain text ("⌘C").
  final String? shortcut;

  /// Whether the row is destructive: red at rest, a red tint when highlighted.
  final bool danger;

  /// Whether the row can be activated; a disabled row shows at .4 and is skipped.
  final bool enabled;

  /// Makes the row a check item: the check replaces the icon column; null for an action row.
  final bool? checked;

  /// With [checked]: one of many.
  final bool radio;

  /// Whether the label is set in JetBrains Mono (bookmarks, remotes).
  final bool mono;

  /// Whether the label is semibold: the open project in the Project menu (DS components/menus/menus.css:60).
  final bool strong;

  /// A 6 px status dot 8 px after the label (DS components/menus/menus.css:58, :61), or null for none. On the
  /// highlight's solid accent it carries a 1 px `--accent-ink` ring outside it, which the DS's ink list leaves out
  /// (decision 16.42 h).
  final Color? dot;

  /// What the [dot] means; VoiceOver reads it after the label, before the command ("MyApp, uncommitted changes,
  /// feature/new-ui").
  final String? dotLabel;

  /// Nested entries; the row shows › and opens them beside the menu.
  final List<ZsMenuEntry>? submenu;

  /// Runs after the activation blink, once focus is back on the opener.
  final VoidCallback? onSelected;

  /// The row's `Semantics(identifier:)`.
  final String? identifier;

  /// A tooltip the row shows on hover, also while disabled (a disabled row's reason); VoiceOver reads it as the row's
  /// hint.
  final String? tooltip;

  /// Whether the row takes the highlight and activation.
  bool get actionable => enabled;

  String get _match => (text ?? label).toLowerCase();
}

/// A 1 px `--border` hairline, margin 4 6 (DS components/menus/menus.css:33).
final class ZsMenuSeparator extends ZsMenuEntry {
  /// A separator.
  const ZsMenuSeparator();
}

/// A section heading in caps, aligned with the labels (DS components/menus/menus.css:13-14); not actionable.
final class ZsMenuHeader extends ZsMenuEntry {
  /// A heading reading [label].
  const ZsMenuHeader(this.label);

  /// The heading.
  final String label;
}

/// A note in the menu (Epic 10's "Immutable" row): `--fs-id` in `--text-dim`, wrapping, an optional [leading] widget
/// in the rows' 16 px column; not actionable, so keys, typeahead and the highlight pass it by.
final class ZsMenuNote extends ZsMenuEntry {
  /// A note reading [label].
  const ZsMenuNote(this.label, {this.leading});

  /// The text.
  final String label;

  /// A widget in the leading column (a swatch, a glyph).
  final Widget? leading;
}

/// Opens and closes a [ZsMenuAnchor]'s menu and holds the menu's session: the anchor's `RawMenuAnchor` controller, the
/// opener and whether the menu leaves.
///
/// Its owner creates it, hands it to one anchor at a time and disposes it. It notifies when the menu opens, when it
/// starts to leave and when it is gone, so [isOpen] listeners hear the close. An anchor that leaves the tree while its
/// menu is open ends the session there: its `ZsMenuAnchor.onClose` runs and listeners hear it in a microtask, unless
/// the owner has disposed the controller by then.
class ZsMenuController extends ChangeNotifier {
  final _menu = MenuController();
  FocusNode? _opener;
  var _closing = false;
  var _refocus = false;
  VoidCallback? _hide;

  /// The link of the anchor that shows this controller's menu; an anchor moved in the tree attaches its new link
  /// before its old one goes.
  _RenderMenuAnchorLink? _link;

  /// Whether the menu opened and has not reported its close yet.
  var _session = false;

  // Guards the microtask that reports a session ended by the anchor leaving the tree.
  var _disposed = false;

  /// Whether the menu shows (also while it leaves).
  bool get isOpen => _menu.isOpen;

  /// Opens the menu at [position] in the anchor's coordinates (a context menu at the pointer), or below the anchor.
  /// Focus moves into the menu; the node that had it is the opener. Without an anchor it does nothing.
  void open({Offset? position}) {
    if (_link == null) {
      return;
    }
    // Opened again while open (a caller's `open` while the menu shows; clicks in the anchor area only close it): focus
    // is in the menu, and the opener stays the one it came from.
    if (!_menu.isOpen) {
      _opener = FocusManager.instance.primaryFocus;
    }
    _menu.open(position: position);
  }

  /// Closes the menu with its exit and returns focus to the opener.
  void close() => _close(refocus: true);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _close({required bool refocus}) {
    if (!_menu.isOpen) {
      return;
    }
    _refocus = refocus;
    _menu.close();
  }

  void _dismiss() => _close(refocus: true);

  void _refocusOpener() {
    final FocusNode? opener = _opener;
    if (opener != null && opener != FocusManager.instance.rootScope && (opener.context?.mounted ?? false)) {
      opener.requestFocus();
    }
  }

  void _activated(ZsMenuItem item) {
    _refocusOpener();
    item.onSelected?.call();
    _close(refocus: false);
  }

  void _openRequested(Offset? position, VoidCallback show) {
    _hide = null;
    _closing = false;
    show();
    notifyListeners();
  }

  void _closeRequested(VoidCallback hide) {
    if (_closing) {
      return;
    }
    _hide = hide;
    _closing = true;
    notifyListeners();
  }

  void _opened(VoidCallback? onOpen) {
    _session = true;
    onOpen?.call();
  }

  void _closed(VoidCallback? onClose) {
    if (_refocus) {
      _refocusOpener();
    }
    _refocus = false;
    // A session the anchor's leaving already ended reports nothing twice.
    if (!_session) {
      return;
    }
    _session = false;
    onClose?.call();
    notifyListeners();
  }

  /// The panel's exit is over: the overlay goes.
  void _exited() {
    final VoidCallback? hide = _hide;
    _hide = null;
    hide?.call();
  }

  /// The anchor of [link] left the tree; its `RawMenuAnchor` closed without an `onClose`. An open session ends here:
  /// [onClose] and the listeners run after the frame, never while the tree unmounts.
  void _detach(_RenderMenuAnchorLink link, VoidCallback? onClose) {
    if (_link == link) {
      _link = null;
    }
    _opener = null;
    _closing = false;
    _refocus = false;
    _hide = null;
    if (!_session) {
      return;
    }
    _session = false;
    scheduleMicrotask(() {
      if (_disposed) {
        return;
      }
      onClose?.call();
      notifyListeners();
    });
  }
}

/// A command menu over its anchor (DS components/menus/Menu.{d.ts,jsx,prompt.md}; menus.css:1-36), on
/// `RawMenuAnchor`, the menu material and the menu's entrance and exit (`ZsSurfaceTransition`, `--dur-menu` in,
/// `--dur-exit` out).
///
/// **Panel.** 250–320 wide, or exactly [width] (the Project menu's 300, DS components/menus/menus.css:57), padding 5,
/// rows 1 apart; a command longer than [cmdMaxWidth] ends in an ellipsis (the Project menu's 130, menus.css:62); an
/// optional head names the [subject] (padding 4 8 7, a 1 px
/// `--border` below); rows 28 high on a 16 | label | auto grid with gap 10, padding 0 8, radius `--radius-md`,
/// `--fs-control`. The highlight is solid `--accent` with `--accent-ink` — icon, command, shortcut, check and chevron
/// turn ink — and moves between rows without a fade; danger rows are `--rem` with a `--danger-hover` tint as their
/// highlight; a check is `--accent-text`. The right column's faint text reads as dim on the menu's sheen (decision
/// 16.41). One highlight for mouse and keyboard; while the keyboard drives, hover does not move it.
///
/// **Keys.** ↑ ↓ move and wrap, Home End, typing jumps to the next row starting with the letters (letters within
/// `--dur-typeahead` extend the match, on `ZsMenuItem.text` else the label), ↩ / Space activate, → opens a submenu
/// with its first row highlighted, ← and Esc close only a submenu, and Esc on the top level closes the menu and
/// returns focus to its opener (r4out a11y KVS-7).
///
/// **Submenus** open after `--delay-submenu` on hover (→, ↩ and a click at once). While the pointer travels toward
/// an open submenu — inside the triangle from where it was to the submenu's near corners — other rows take no
/// highlight; reaching the submenu cancels a pending switch; leaving row and triangle closes it after
/// `--delay-submenu-out`. A submenu opens right of its row, flips left without room and stays 8 px inside the
/// window.
///
/// **Activation** (story 11.11 I3): the row blinks — highlight off `--dur-blink`, on `--dur-blink`, input ignored —
/// then focus goes back to the opener, then `ZsMenuItem.onSelected` runs, then the menu fades out. Focus changes apply
/// in a microtask, before the frame that builds whatever the command shows, so a `ZsSheet` it opens records the
/// opener as the node to return to. An opener that is gone by then gets no focus request.
///
/// **Placement** (Claude's proposal, Story 11.11; 11.3 places menus against islands): at the position [ZsMenuController.open]
/// was given, else 4 below the anchor's left edge, flipped above without room, clamped 8 px inside the window.
///
/// VoiceOver: the menu is a container named by [semanticLabel], else by [subject]; each row a button named by its
/// label, its dot's meaning and its command (the Project menu's bookmark; checked for a check item, in a mutually
/// exclusive group for a radio item), the highlighted one selected and focused.
class ZsMenuAnchor extends StatelessWidget implements ZsControl {
  /// A menu of [entries] over the widget [builder] builds, opened and closed through [controller].
  const ZsMenuAnchor({
    required this.entries,
    required this.builder,
    required this.controller,
    this.subject,
    this.semanticLabel,
    this.headLeading,
    this.blink = true,
    this.width,
    this.maxWidth = ZsMenuPanel.defaultMaxWidth,
    this.cmdMaxWidth,
    this.onOpen,
    this.onClose,
    this.identifier,
    super.key,
  });

  /// The rows.
  final List<ZsMenuEntry> entries;

  /// The menu's fixed width (border box), or null for 250 up to [maxWidth] by its content (DS components/menus/menus.css:6).
  final double? width;

  /// The widest the menu grows by its content when [width] is null (DS 320; Epic 10's card menu takes more for its
  /// commands with ids).
  final double maxWidth;

  /// The widest a row's command may be before it ends in an ellipsis, or null for no limit.
  final double? cmdMaxWidth;

  /// Builds the anchor (typically a button that calls `controller.open`).
  final Widget Function(BuildContext context, ZsMenuController controller) builder;

  /// The menu's controller, which its owner creates and disposes.
  final ZsMenuController controller;

  /// What the menu acts on, shown in its head and read as its name unless [semanticLabel] gives one.
  final String? subject;

  /// The menu's VoiceOver name, read instead of [subject]; it draws nothing.
  final String? semanticLabel;

  /// A widget before the subject in the head (Epic 10's change id and @ badge).
  final Widget? headLeading;

  /// Whether activation blinks the row first.
  final bool blink;

  /// Called when the menu opens.
  final VoidCallback? onOpen;

  /// Called when the menu is gone, also when the anchor leaves the tree while its menu is open.
  final VoidCallback? onClose;

  /// The open menu's `Semantics(identifier:)`.
  @override
  final String? identifier;

  // RawMenuAnchor puts its builder's child in the menu's tap group, so a click there would count as inside. The
  // anchor wraps an empty, never-hit box of the content's rect instead: a click anywhere outside the panel (the content
  // too, the menu button itself) closes the menu and is consumed, while placement keeps the content's rect.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        builder(context, controller),
        Positioned.fill(
          // A new controller gets a new RawMenuAnchor: the old one closes with the old controller's session.
          child: _MenuAnchorLink(
            key: ObjectKey(controller),
            controller: controller,
            onClose: onClose,
            child: _MenuAnchorOverlay(anchor: this),
          ),
        ),
      ],
    ),
  );
}

/// The anchor's RawMenuAnchor and the menu it shows.
class _MenuAnchorOverlay extends StatelessWidget {
  const _MenuAnchorOverlay({required this.anchor});

  final ZsMenuAnchor anchor;

  @override
  Widget build(BuildContext context) {
    final ZsMenuController controller = anchor.controller;
    return RawMenuAnchor(
      controller: controller._menu,
      consumeOutsideTaps: true,
      onOpenRequested: controller._openRequested,
      onCloseRequested: controller._closeRequested,
      onOpen: () => controller._opened(anchor.onOpen),
      onClose: () => controller._closed(anchor.onClose),
      overlayBuilder: (context, info) => Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: _MenuLayout(anchor: info.anchorRect, position: info.position),
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            // A root anchor closes only its submenus on an outside tap; the menu closes itself. A click in the anchor's
            // own area is consumed, so the opener gets focus back there (a list keeps taking its keys).
            onTapOutside: (event) => controller._close(refocus: info.anchorRect.contains(event.position)),
            child: Semantics(
              identifier: anchor.identifier,
              child: ZsMenuPanel(
                entries: anchor.entries,
                subject: anchor.subject,
                semanticLabel: anchor.semanticLabel,
                headLeading: anchor.headLeading,
                blink: anchor.blink,
                minWidth: anchor.width ?? ZsMenuPanel.defaultMinWidth,
                maxWidth: anchor.width ?? anchor.maxWidth,
                cmdMaxWidth: anchor.cmdMaxWidth,
                closing: controller._closing,
                onClosed: controller._exited,
                onActivated: controller._activated,
                onDismiss: controller._dismiss,
              ),
            ),
          ),
        ),
      ),
      builder: (context, menu, child) => const SizedBox.expand(),
    );
  }
}

/// Attaches [controller] to its anchor for as long as this widget's render object lives, and ends an open session
/// with the anchor's latest [onClose] when the anchor leaves the tree.
class _MenuAnchorLink extends SingleChildRenderObjectWidget {
  const _MenuAnchorLink({required this.controller, required this.onClose, required super.child, super.key});

  final ZsMenuController controller;
  final VoidCallback? onClose;

  @override
  _RenderMenuAnchorLink createRenderObject(BuildContext context) =>
      _RenderMenuAnchorLink(controller: controller, onClose: onClose);

  @override
  void updateRenderObject(BuildContext context, _RenderMenuAnchorLink renderObject) {
    renderObject.onClose = onClose;
  }
}

class _RenderMenuAnchorLink extends RenderProxyBox {
  _RenderMenuAnchorLink({required this.controller, required this.onClose}) {
    controller._link = this;
  }

  /// Fixed for this render object's life: the link is keyed by it.
  final ZsMenuController controller;

  /// The anchor's `onClose` of its latest build.
  VoidCallback? onClose;

  @override
  void dispose() {
    controller._detach(this, onClose);
    super.dispose();
  }
}

/// Places a top-level menu at its position, else 4 below the anchor; flips above without room; clamps 8 inside.
class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout({required this.anchor, required this.position});

  static const double _margin = 8;
  static const double _gap = 4;

  final Rect anchor;
  final Offset? position;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(
    Size(math.max(0, constraints.maxWidth - 2 * _margin), math.max(0, constraints.maxHeight - 2 * _margin)),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final Offset? at = position;
    double x;
    double y;
    if (at != null) {
      x = anchor.left + at.dx;
      y = anchor.top + at.dy;
    } else {
      x = anchor.left;
      y = anchor.bottom + _gap;
      if (y + childSize.height > size.height - _margin && anchor.top - _gap - childSize.height >= _margin) {
        y = anchor.top - _gap - childSize.height;
      }
    }
    x = math.max(_margin, math.min(x, size.width - _margin - childSize.width));
    y = math.max(_margin, math.min(y, size.height - _margin - childSize.height));
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_MenuLayout oldDelegate) => oldDelegate.anchor != anchor || oldDelegate.position != position;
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

/// The menu panel itself: the material, the rows, the keys, the highlight, submenus and the blink. Shared by
/// [ZsMenuAnchor], the select's list and the text field's context menu; not exported.
// WHY: Flutter needs a State for the panel's FocusNode.
// ignore: inject_lints/avoid_stateful_widget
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
  static int step(List<ZsMenuEntry> entries, int from, int direction) {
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

  /// Esc (and ← in a submenu): the owner closes the panel.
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

/// The panel's state; an owner activates a row through its [controller] (the select's press – drag – release).
class ZsMenuPanelState extends State<ZsMenuPanel> {
  /// The panel's focus, highlight, submenus, typeahead and blink, which live and die with this state.
  late final controller = ZsMenuPanelController._();

  @override
  void initState() {
    super.initState();
    controller._attach(
      entries: widget.entries,
      highlight: widget.highlight,
      closing: widget.closing,
      takeFocus: widget.takeFocus,
    );
  }

  @override
  void didUpdateWidget(ZsMenuPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    controller._follow(entries: widget.entries, closing: widget.closing);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _Panel(panel: widget, controller: controller),
  );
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
  var _hiValue = -1;
  var _entries = const <ZsMenuEntry>[];
  var _closing = false;

  /// The row whose `ZsMenuItem.onHighlight` last heard true, or −1.
  var _announced = -1;
  var _keyboard = false;
  var _blinkAt = -1;
  var _busy = false;

  /// The open submenu's entry, or −1.
  var _sub = -1;

  /// Whether the open submenu took focus (opened by key) and highlights its first row.
  var _subByKey = false;
  final _subControllers = <int, MenuController>{};

  /// The open submenu's panel, to measure the safe triangle; a new key per opening, so a submenu reopened by key
  /// takes focus and its first row.
  final _subKeys = <int, GlobalKey>{};
  Timer? _subTimer;
  Offset? _lastPointer;

  var _typed = '';
  Timer? _typeTimer;
  final _blinkTimers = <Timer>[];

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

  void _enter(int index, Offset position, ZsMotion motion) {
    if (_busy) {
      return;
    }
    final ZsMenuEntry entry = _entries[index];
    if (entry is! ZsMenuItem || !entry.actionable) {
      return;
    }
    _subTimer?.cancel();
    if (_sub >= 0 && _sub != index && _aiming(position)) {
      _subTimer = Timer(motion.delaySubmenuOut, () {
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
      });
      return;
    }
    _keyboard = false;
    _hi = index;
    notifyListeners();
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

  void _hover(Offset position) {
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
      if (entries[j] case final ZsMenuItem item when item.actionable && item._match.startsWith(_typed)) {
        _keyboard = true;
        _hi = j;
        notifyListeners();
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
    final List<ZsMenuEntry> entries = _entries;
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
      final down = key == LogicalKeyboardKey.arrowDown;
      _closeSub();
      _keyboard = true;
      _hi = ZsMenuPanel.step(entries, _hi < 0 && !down ? 0 : _hi, down ? 1 : -1);
      notifyListeners();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
      _keyboard = true;
      _hi = key == LogicalKeyboardKey.home
          ? ZsMenuPanel.step(entries, -1, 1)
          : ZsMenuPanel.step(entries, entries.length, -1);
      notifyListeners();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter || key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        _keyboard = true;
        activateEntry(_hi, blink: blink, blinkFor: motion.durBlink, onActivated: onActivated);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final ZsMenuEntry? highlighted = _hi >= 0 && _hi < entries.length ? entries[_hi] : null;
      if (highlighted case ZsMenuItem(submenu: final List<ZsMenuEntry> _?, actionable: true)) {
        _keyboard = true;
        _openSub(_hi, byKey: true);
      }
      return KeyEventResult.handled;
    }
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
    final String? character = event.character;
    if (character != null && character.length == 1 && character.trim().isNotEmpty) {
      _type(character, motion.durTypeahead);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

/// The panel's material, head and rows, with its keys and pointer tracking.
class _Panel extends StatelessWidget {
  const _Panel({required this.panel, required this.controller});

  /// `padding:5px` (DS components/menus/menus.css:6).
  static const double _padding = 5;

  final ZsMenuPanel panel;
  final ZsMenuPanelController controller;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsMenuPanel widget = panel;
    final children = <Widget>[];
    final String? subject = widget.subject;
    final Widget? leading = widget.headLeading;
    if (subject != null || leading != null) {
      children.add(_Head(subject: subject, leading: leading));
    }
    for (var i = 0; i < widget.entries.length; i++) {
      final Key? key = widget.rowKeys != null && i < widget.rowKeys!.length ? widget.rowKeys![i] : null;
      children.add(switch (widget.entries[i]) {
        ZsMenuSeparator() => _Separator(key: key),
        ZsMenuHeader(:final String label) => _Header(key: key, label: label, first: i == 0 && children.isEmpty),
        ZsMenuNote(:final String label, :final Widget? leading) => _Note(key: key, label: label, leading: leading),
        final ZsMenuItem item => _PanelRow(panel: panel, controller: controller, index: i, item: item, rowKey: key),
      });
    }
    // The widths hold for the border box (`box-sizing:border-box`, DS components/base.css:2): the material's border
    // and padding come off the content's.
    const double edges = 2 * (_padding + ZsSurface.borderWidth);
    final Widget body = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: math.max(0, widget.minWidth - edges),
        maxWidth: math.max(0, widget.maxWidth - edges),
      ),
      child: IntrinsicWidth(
        child: SingleChildScrollView(
          controller: widget.scrollController,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 1, children: children),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel ?? subject,
      child: ZsSurfaceTransition(
        motion: ZsSurfaceMotion.menu,
        closing: widget.closing,
        onClosed: widget.onClosed,
        origin: widget.origin,
        child: Focus(
          focusNode: controller._focus,
          onKeyEvent: (node, event) => controller._handleKey(
            event,
            submenu: widget.submenu,
            onDismiss: widget.onDismiss,
            blink: widget.blink,
            onActivated: widget.onActivated,
            motion: ZsMotion.of(context),
          ),
          skipTraversal: true,
          includeSemantics: false,
          child: MouseRegion(
            onEnter: (_) => widget.onPointerEnter?.call(),
            onHover: (event) => controller._hover(event.position),
            onExit: (_) => controller._leave(),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: colors.text),
              child: ZsMenuMaterial(padding: const EdgeInsets.all(_padding), child: body),
            ),
          ),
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
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            child: ZsMenuPanel(
              key: controller._subKeys[index],
              entries: submenu,
              blink: panel.blink,
              cmdMaxWidth: panel.cmdMaxWidth,
              submenu: true,
              takeFocus: controller._subByKey,
              highlight: controller._subByKey ? ZsMenuPanel.step(submenu, -1, 1) : null,
              onActivated: panel.onActivated,
              onPointerEnter: () => controller._subTimer?.cancel(),
              onDismiss: controller._dismissSub,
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final rung = ZsTextRung.of(colors, hovered: true);
    final bool danger = item.danger;
    final Color fill = highlighted ? (danger ? colors.dangerHover : colors.accent) : const Color(0x00000000);
    final Color text = danger ? colors.rem : (highlighted ? colors.accentInk : colors.text);
    final Color icon = danger ? colors.rem : (highlighted ? colors.accentInk : colors.textMuted);
    final Color side = danger && highlighted
        ? colors.rem
        : (highlighted ? colors.accentInk : (blinking ? colors.textMuted : rung.faint));
    final Color check = highlighted && !danger ? colors.accentInk : (blinking ? colors.textMuted : colors.accentText);
    final Color chevron = highlighted && !danger ? colors.accentInk : (blinking ? colors.textMuted : colors.textDim);
    final bool? checked = item.checked;
    final String? glyph = item.icon;
    final Widget lead = checked != null
        ? (checked ? ZanshinIcon(ZI.check, size: ZsIconSize.sm, color: check) : const SizedBox.shrink())
        : (glyph != null ? ZanshinIcon(glyph, size: ZsIconSize.md, color: icon) : const SizedBox.shrink());
    final String? cmd = item.cmd;
    final String? shortcut = item.shortcut;
    TextStyle labelStyle = item.mono
        ? zsMono(ZsType.fsMd, height: ZsType.lhSnug).copyWith(color: text)
        : zsSans(ZsType.fsControl, height: ZsType.lhSnug).copyWith(color: text);
    if (item.strong) {
      labelStyle = zsWeighted(labelStyle, ZsType.fwSemibold);
    }
    final Widget labelText = Text(item.label, style: labelStyle, maxLines: 1, overflow: TextOverflow.ellipsis);
    final Color? dot = item.dot;
    final double? cmdMax = cmdMaxWidth;
    Widget? cmdText = cmd == null
        ? null
        : Text(
            cmd,
            style: zsMono(ZsType.fsSm).copyWith(color: side),
            maxLines: 1,
            softWrap: false,
            overflow: cmdMax == null ? TextOverflow.clip : TextOverflow.ellipsis,
          );
    if (cmdText != null && cmdMax != null) {
      cmdText = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: cmdMax),
        child: cmdText,
      );
    }
    final String? note = item.note;
    final String? noteIcon = item.noteIcon;
    final Widget line = Row(
      spacing: 10,
      children: <Widget>[
        SizedBox(width: 16, child: Center(child: lead)),
        Expanded(
          child: dot == null
              ? labelText
              // `.zs-pm-l{display:flex;align-items:center;gap:8px;min-width:0}` (DS menus.css:58).
              : Row(
                  spacing: 8,
                  children: <Widget>[
                    Flexible(child: labelText),
                    _MenuDot(color: dot, ring: highlighted && !danger ? colors.accentInk : null),
                  ],
                ),
        ),
        if (cmdText != null || shortcut != null || item.submenu != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: <Widget>[
              ?cmdText,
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
          ),
      ],
    );
    final double height = _height + metrics.rowStep;
    Widget row = DecoratedBox(
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(metrics.radiusMd)),
      child: note == null
          ? SizedBox(
              height: height,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: line),
            )
          // The row grows to fit its second line, 1 under the first, padding 5 above and below (Inspector Extras
          // Study `.xs-mrow`, `.xs-msub`); the note starts under the label.
          : ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 1,
                  children: <Widget>[
                    line,
                    Padding(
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
                    ),
                  ],
                ),
              ),
            ),
    );
    if (!item.enabled) {
      row = Opacity(opacity: metrics.disabledOpacity, child: row);
    }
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
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: item.enabled ? onTap : null, child: row),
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
    if (ringColor != null) {
      context.canvas.drawCircle(
        centre,
        _side / 2 + _ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _ringWidth
          ..color = ringColor,
      );
    }
    context.canvas.drawCircle(centre, _side / 2, Paint()..color = _color);
  }
}
