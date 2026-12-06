// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show FileMask, SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/calm_controller.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'file_mask_matcher.dart';

/// Builds the file masks anchor; [open] is true while the popover shows.
typedef FileMasksAnchorBuilder = Widget Function(BuildContext context, bool open);

/// Hosts the masks popover on the widget [builder] returns (the host pattern of the graph's View options):
/// a [RawMenuAnchor] on [controller] — anyone holding it opens the popover here — 6 below the anchor, left edges
/// aligned, kept 8 inside the window. Esc and a click outside close it; Esc gives the focus back to what had it when
/// it opened. The popover counts each entry's matches among [paths] (the shown change's files).
// WHY: Flutter needs a State for the popover's FocusScopeNode.
// ignore: extra_lints/avoid_stateful_widget
class FileMasksAnchor extends StatefulWidget {
  /// The host of the popover on [settings]' masks.
  const FileMasksAnchor({
    required this.settings,
    required this.paths,
    required this.controller,
    required this.builder,
    super.key,
  });

  /// The app settings holding the masks.
  final SettingsStore settings;

  /// The files the popover counts matches in.
  final List<String> paths;

  /// Opens and closes the popover.
  final MenuController controller;

  /// The anchor; its `open` is true while the popover shows.
  final FileMasksAnchorBuilder builder;

  @override
  State<FileMasksAnchor> createState() => _FileMasksAnchorState();
}

class _FileMasksAnchorState extends State<FileMasksAnchor> {
  final _masks = _MasksAnchorController();

  @override
  void dispose() {
    _masks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _masks,
    builder: (context, _) => RawMenuAnchor(
      controller: widget.controller,
      consumeOutsideTaps: true,
      onOpenRequested: _masks.openRequested,
      onCloseRequested: _masks.closeRequested,
      onOpen: () => _masks.opened(ShellScope.maybeOf(context)),
      onClose: _masks.closed,
      overlayBuilder: (context, info) => Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: _MasksLayout(info.anchorRect),
          child: ZsOverlayTapRegion(
            child: TapRegion(
              groupId: info.tapRegionGroupId,
              onTapOutside: (_) => _masks.close(widget.controller, refocus: false),
              child: FocusScope(
                node: _masks.popover,
                onKeyEvent: (_, event) => _masks.onKey(event, widget.controller),
                child: ListenableBuilder(
                  listenable: widget.settings,
                  builder: (context, _) => _FileMasksPopover(
                    settings: widget.settings,
                    paths: widget.paths,
                    closing: _masks.closing,
                    onClosed: _masks.popoverClosed,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      builder: (context, controller, child) => widget.builder(context, _masks.open),
    ),
  );
}

/// What a [FileMasksAnchor] does beside showing the popover: whether it shows or leaves, the focus to give back on
/// Esc, and the shell's calm hold while it is open. It notifies where the anchor used to rebuild.
class _MasksAnchorController extends ChangeNotifier {
  /// The popover's focus scope.
  final popover = FocusScopeNode(debugLabel: 'File masks popover');

  /// Whether the popover shows.
  var open = false;

  /// Whether the popover leaves.
  var closing = false;

  var _refocus = false;
  FocusNode? _opener;
  VoidCallback? _hide;
  CalmHold? _hold;

  /// The menu asks to open: remember what has the focus, then show the popover.
  void openRequested(Offset? position, VoidCallback show) {
    _hide = null;
    _opener = FocusManager.instance.primaryFocus;
    open = true;
    closing = false;
    notifyListeners();
    show();
  }

  /// The menu asks to close: the popover plays its exit, and [popoverClosed] hides the overlay after it.
  void closeRequested(VoidCallback hide) {
    if (closing) {
      return;
    }
    _hide = hide;
    open = false;
    closing = true;
    notifyListeners();
  }

  /// The popover's exit completed: the overlay hides.
  void popoverClosed() {
    final VoidCallback? hide = _hide;
    _hide = null;
    hide?.call();
  }

  /// Closes the popover through [menu]; with [refocus] the focus goes back to what had it when it opened.
  void close(MenuController menu, {required bool refocus}) {
    if (menu.isOpen) {
      _refocus = refocus;
      menu.close();
    }
  }

  /// The popover opened: [shell] stays calm while it shows.
  void opened(ShellController? shell) {
    _hold?.release();
    _hold = shell?.openSurface();
  }

  /// The popover closed: the calm hold ends and, after Esc, the focus goes back.
  void closed() {
    _hold?.release();
    _hold = null;
    final FocusNode? opener = _opener;
    if (_refocus && opener != null && opener.context != null) {
      opener.requestFocus();
    }
    _refocus = false;
    _opener = null;
  }

  /// Esc in the popover closes it through [menu] and gives the focus back.
  KeyEventResult onKey(KeyEvent event, MenuController menu) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      close(menu, refocus: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _hold?.release();
    popover.dispose();
    super.dispose();
  }
}

/// Places the popover 6 below its anchor with the left edges aligned, kept 8 inside the window.
class _MasksLayout extends SingleChildLayoutDelegate {
  _MasksLayout(this.anchor);

  static const double _gap = 6;
  static const double _margin = 8;

  final Rect anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(
    Size(math.max(0, constraints.maxWidth - 2 * _margin), math.max(0, constraints.maxHeight - 2 * _margin)),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    math.max(_margin, math.min(anchor.left, size.width - _margin - childSize.width)),
    math.max(_margin, math.min(anchor.bottom + _gap, size.height - _margin - childSize.height)),
  );

  @override
  bool shouldRelayout(_MasksLayout oldDelegate) => oldDelegate.anchor != anchor;
}

/// The masks popover (design extras-study.jsx `MaskPopover`): a [ZsPopover] 360 wide — the title "Hide
/// files matching", a mono field (focused on open; ↩ adds its text and clears it), one 28-high row per entry (its
/// checkbox, the entry in mono, how many of [paths] it matches, a × on hover or keyboard focus; a click on the row
/// toggles it) and the syntax footer.
// WHY: Flutter needs a State for the field's text controller and FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class _FileMasksPopover extends StatefulWidget {
  /// The popover editing [settings]' masks.
  const _FileMasksPopover({
    required this.settings,
    required this.paths,
    this.closing = false,
    this.onClosed,
  });

  /// The app settings holding the masks.
  final SettingsStore settings;

  /// The files whose matches each row counts.
  final List<String> paths;

  /// Whether the popover leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  State<_FileMasksPopover> createState() => _FileMasksPopoverState();
}

class _FileMasksPopoverState extends State<_FileMasksPopover> {
  final _field = _MaskField();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.closing) {
        _field.focus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final matcher = FileMaskMatcher(widget.settings.value.general.fileMasks);
    return ZsPopover(
      width: 360,
      label: strings.fileMasksPopoverLabel,
      closing: widget.closing,
      onClosed: widget.onClosed,
      identifier: 'file-masks-popover',
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _PopoverTitle(title: strings.fileMasksTitle, color: colors.textDim),
            ZsTextField(
              controller: _field.text,
              focusNode: _field.focus,
              mono: true,
              placeholder: strings.fileMasksPlaceholder,
              label: strings.fileMasksFieldLabel,
              onSubmitted: (text) => _field.add(text, widget.settings),
              identifier: 'file-masks-field',
            ),
            // Only the entries scroll: the title, the field and the footer stay put in a short window.
            Flexible(
              child: _MaskList(matcher: matcher, settings: widget.settings, paths: widget.paths),
            ),
            _PopoverFooter(footer: strings.fileMasksFooter, colors: colors),
          ],
        ),
      ),
    );
  }
}

/// The popover's title, "Hide files matching".
class _PopoverTitle extends StatelessWidget {
  const _PopoverTitle({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: ZsType.secondary.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          fontVariations: const <FontVariation>[FontVariation.weight(600)],
          color: color,
        ),
      ),
    ),
  );
}

/// The popover's entries, one row per mask of [matcher], each counting its matches among [paths].
class _MaskList extends StatelessWidget {
  const _MaskList({required this.matcher, required this.settings, required this.paths});

  final FileMaskMatcher matcher;
  final SettingsStore settings;
  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    final List<FileMask> masks = matcher.masks;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var i = 0; i < masks.length; i++)
              _MaskRow(
                // The index too: a hand-edited file may hold two equal entries.
                key: ValueKey<String>('file-mask $i ${masks[i].mask}'),
                index: i,
                mask: masks[i],
                count: matcher.count(i, paths),
                onToggle: () => settings.toggleFileMask(i),
                onRemove: () => settings.removeFileMask(i),
              ),
          ],
        ),
      ),
    );
  }
}

/// The popover's syntax footer below a 1 px line.
class _PopoverFooter extends StatelessWidget {
  const _PopoverFooter({required this.footer, required this.colors});

  final String footer;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: colors.flBorder)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
      child: Text(
        footer,
        style: ZsType.secondary.copyWith(fontSize: ZsType.fsSm, height: 1.45, color: colors.textFaint),
      ),
    ),
  );
}

/// The popover's new-mask field: its text and focus, and ↩ that adds the text as a mask.
class _MaskField {
  /// The field's text.
  final text = ZsTextEditingController();

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'New file mask');

  /// Adds [text] as a mask to [settings], clears the field and keeps the focus in it.
  void add(String text, SettingsStore settings) {
    settings.addFileMask(text);
    this.text.clear();
    focus.requestFocus();
  }

  /// Frees the text controller and the focus node.
  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

/// One entry of the popover: radius 6, hover `--fl-hover`; the × shows on hover or keyboard focus in the row.
class _MaskRow extends StatelessWidget {
  const _MaskRow({
    required this.index,
    required this.mask,
    required this.count,
    required this.onToggle,
    required this.onRemove,
    super.key,
  });

  final int index;
  final FileMask mask;
  final int count;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return ZsHoverPressBuilder(
      builder: (context, {required hovered, required pressed}) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        // Rebuilds when focus moves into or out of the row, to show or hide the ×.
        child: Builder(
          builder: (context) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Semantics(
              identifier: 'file-mask-$index',
              container: true,
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: hovered ? colors.flHover : colors.flHover.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: _MaskRowContent(
                  row: this,
                  removeShown: hovered || Focus.of(context).hasFocus,
                  strings: strings,
                  colors: colors,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A mask row's checkbox, entry, match count and ×, the × shown while [removeShown].
class _MaskRowContent extends StatelessWidget {
  const _MaskRowContent({required this.row, required this.removeShown, required this.strings, required this.colors});

  final _MaskRow row;
  final bool removeShown;
  final AppLocalizations strings;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final FileMask mask = row.mask;
    final int count = row.count;
    return Row(
      spacing: 9,
      children: <Widget>[
        ZsCheckbox(
          value: mask.active,
          onChanged: (_) => row.onToggle(),
          label: mask.active ? strings.fileMasksStopHiding(mask.mask) : strings.fileMasksHideMask(mask.mask),
          size: ZsCheckboxSize.sm,
        ),
        Expanded(
          child: Text(
            mask.mask,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: ZsType.id.copyWith(color: colors.text),
          ),
        ),
        Text(
          count == 0 ? '' : '$count',
          style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textFaint),
        ),
        Opacity(
          opacity: removeShown ? 1 : 0,
          child: ZsTooltip(
            message: strings.fileMasksRemoveTooltip,
            child: ZsControlCore(
              identifier: 'file-mask-${row.index}-remove',
              onActivate: row.onRemove,
              ring: ZsRingPlacement.inside,
              ringRadius: 5,
              semantics: SemanticsProperties(button: true, label: strings.fileMasksRemove(mask.mask)),
              builder: (context, status) => _RemoveGlyph(hovered: status.hovered, colors: colors),
            ),
          ),
        ),
      ],
    );
  }
}

/// The ×: 20 square, radius 5, `--fl-on` behind it while [hovered].
class _RemoveGlyph extends StatelessWidget {
  const _RemoveGlyph({required this.hovered, required this.colors});

  final bool hovered;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: hovered ? colors.flOn : colors.flOn.withValues(alpha: 0),
      borderRadius: BorderRadius.circular(5),
    ),
    child: ZanshinIcon(
      ZI.close,
      size: ZsIconSize.sm,
      color: hovered ? colors.text : colors.textFaint,
    ),
  );
}
