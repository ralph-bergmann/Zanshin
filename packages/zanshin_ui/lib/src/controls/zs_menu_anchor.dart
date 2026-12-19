// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'zs_control.dart';
import 'zs_menu_panel.dart';
import 'zs_overlay_tap_region.dart';

/// The keyboard's right-click, which opens a control's menu: the context-menu key, or ⇧F10 with no other modifier.
///
/// ⌃↩ is not in the list: AppKit sends an unhandled one as the context-menu key (macOS 15 and later), so a handler must
/// leave it unhandled.
const zsMenuKeys = <SingleActivator>[
  SingleActivator(LogicalKeyboardKey.contextMenu),
  SingleActivator(LogicalKeyboardKey.f10, shift: true),
];

/// Builds a menu's anchor, typically a button that calls `controller.open`.
typedef ZsMenuAnchorBuilder = Widget Function(BuildContext context, ZsMenuController controller);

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
  final ZsMenuAnchorBuilder builder;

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

/// One entry of a command menu (DS components/menus/Menu.d.ts).
sealed class ZsMenuEntry {
  const ZsMenuEntry();
}

/// Wraps a built menu [row], for example in a drag source.
typedef ZsMenuRowWrap = Widget Function(Widget row);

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
  final ZsMenuRowWrap? wrap;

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
          child: ZsOverlayTapRegion(
            child: TapRegion(
              groupId: info.tapRegionGroupId,
              // A root anchor closes only its submenus on an outside tap; the menu closes itself. A click in the
              // anchor's own area is consumed, so the opener gets focus back there (a list keeps taking its keys).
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
