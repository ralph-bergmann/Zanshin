// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_lines.dart';
import '../../jj_message_text.dart';
import '../../l10n/strings.dart';
import '../bookmarks/ref_links.dart';
import '../projects/relative_time.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import '../shell/shell_toasts.dart';
import 'linked_text.dart';

/// The bell's rail id.
const _railId = 'notifications';

/// The bell bottom left (DS components/overlays/Notifications.prompt.md): the messages of one project's toasts as a
/// hover callout and a pinned list. Its badge counts the unseen jj warnings and failures no toast shows any more.
///
/// The item shows [ShellToasts.badge] and the number of messages as they are when it is made: the shell rebuilds it with
/// the toasts.
class NotificationsRailItem extends ShellRailItem {
  /// The item of [toasts]; [now] is the time the messages' ages count from, in milliseconds. [links] says where the names
  /// of bookmarks and tags in the messages lead; without it they are plain text.
  NotificationsRailItem(
    AppLocalizations strings,
    ShellToasts toasts, {
    required ValueListenable<int> now,
    RefLinks? links,
  }) : super(
         id: _railId,
         label: strings.notificationsTitle,
         icon: ZI.bell,
         count: '${toasts.messages.length}',
         badge: toasts.badge,
         badgeTone: toasts.badgeTone,
         scrolls: true,
         preview: _NotificationsPreview(key: ObjectKey(toasts), toasts: toasts, now: now, links: links),
         // Keyed by the toasts: in an open panel a project switch closes the old project's list and opens the new one's.
         panel: _NotificationsPanel(key: ObjectKey(toasts), toasts: toasts, now: now, links: links),
         panelAction: toasts.messages.isEmpty
             ? null
             : _TextButton(
                 label: strings.notificationsClear,
                 look: _ButtonLook.header,
                 identifier: 'notifications-clear',
                 onPressed: toasts.clear,
               ),
       );
}

/// Which messages show all their lines. The list is lazy, so a row cannot keep this itself.
class _Unfolded extends ChangeNotifier {
  final _messages = Set<ShellMessage>.identity();

  /// Whether [message] shows all its lines.
  bool has(ShellMessage message) => _messages.contains(message);

  /// Unfolds [message], or folds it again.
  void toggle(ShellMessage message) {
    if (!_messages.remove(message)) {
      _messages.add(message);
    }
    notifyListeners();
  }
}

/// The bell's callout: the newest [_shown] messages and "+N more", which pins the list. A look at it marks nothing seen.
// WHY: Flutter needs a State for the ChangeNotifier of the unfolded messages.
// ignore: extra_lints/avoid_stateful_widget
class _NotificationsPreview extends StatefulWidget {
  const _NotificationsPreview({required this.toasts, required this.now, required this.links, super.key});

  static const _shown = 3;

  final ShellToasts toasts;
  final ValueListenable<int> now;
  final RefLinks? links;

  @override
  State<_NotificationsPreview> createState() => _NotificationsPreviewState();
}

class _NotificationsPreviewState extends State<_NotificationsPreview> {
  final _unfolded = _Unfolded();

  @override
  void dispose() {
    _unfolded.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    // Hover opened it: Tab must not move into what the next pointer move closes.
    child: ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[widget.toasts, widget.now, _unfolded]),
      builder: (context, _) {
        final List<ShellMessage> messages = widget.toasts.messages;
        final int more = messages.length - _NotificationsPreview._shown;
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (messages.isEmpty) const _EmptyNote(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  children: <Widget>[
                    for (final (int i, ShellMessage message) in messages.take(_NotificationsPreview._shown).indexed)
                      _Row(
                        key: ObjectKey(message),
                        message: message,
                        index: i,
                        toasts: widget.toasts,
                        now: widget.now,
                        unfolded: _unfolded,
                        links: widget.links,
                        onFollow: () => ShellScope.maybeOf(context)?.closePreview(),
                      ),
                  ],
                ),
              ),
              if (more > 0) _More(count: more),
            ],
          ),
        );
      },
    ),
  );
}

/// "+[count] more" under the callout's rows; a click pins the list.
class _More extends StatelessWidget {
  const _More({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => ShellScope.maybeOf(context)?.activate(_railId),
      // `.zk-co-more`: padding 2 14 4, 11.5 in `--text-dim` (DS ui_kits/desktop/kit.css).
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
        child: Text(
          context.l10n.notificationsMore(count),
          style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: ZsColors.of(context).textDim),
        ),
      ),
    ),
  );
}

/// The pinned list: every message, newest first, as a lazy list in the panel's scroll area. It is open while it is
/// mounted, pinned or as the flyout, and tells its toasts so.
// WHY: Flutter needs a State to tell the toasts when the list comes on screen and when it goes.
// ignore: extra_lints/avoid_stateful_widget
class _NotificationsPanel extends StatefulWidget {
  const _NotificationsPanel({required this.toasts, required this.now, required this.links, super.key});

  final ShellToasts toasts;
  final ValueListenable<int> now;
  final RefLinks? links;

  @override
  State<_NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<_NotificationsPanel> {
  final _unfolded = _Unfolded();

  @override
  void initState() {
    super.initState();
    // Later: the toasts notify the shell, which is building now. Not after the frame: the last one may have been drawn.
    scheduleMicrotask(widget.toasts.listOpened);
  }

  @override
  void dispose() {
    scheduleMicrotask(widget.toasts.listClosed);
    _unfolded.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[widget.toasts, widget.now, _unfolded]),
    builder: (context, _) {
      final List<ShellMessage> messages = widget.toasts.messages;
      return ListView.builder(
        primary: true,
        padding: messages.isEmpty ? EdgeInsets.zero : const EdgeInsets.fromLTRB(6, 0, 6, 6),
        itemCount: messages.isEmpty ? 1 : messages.length,
        findChildIndexCallback: (key) => _indexOf(messages, key),
        itemBuilder: (context, i) => messages.isEmpty
            ? const _EmptyNote()
            : _Row(
                key: ObjectKey(messages[i]),
                message: messages[i],
                index: i,
                toasts: widget.toasts,
                now: widget.now,
                unfolded: _unfolded,
                links: widget.links,
              ),
      );
    },
  );
}

/// Where the row of [key] is in [messages]. A new message moves every row down by one: each keeps its element, and a
/// focused button its focus.
int? _indexOf(List<ShellMessage> messages, Key key) {
  final int at = key is ObjectKey ? messages.indexWhere((message) => identical(message, key.value)) : -1;
  return at < 0 ? null : at;
}

/// What shows without a message.
class _EmptyNote extends StatelessWidget {
  const _EmptyNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Text(
      context.l10n.notificationsEmpty,
      style: ZsType.secondary.copyWith(fontSize: ZsType.fsControl, color: ZsColors.of(context).textDim),
    ),
  );
}

/// One [message]: the glyph of its tone, its text and its footer. It reads the toast the message came with, and follows
/// it while the project's objects are there.
class _Row extends StatelessWidget {
  const _Row({
    required this.message,
    required this.index,
    required this.toasts,
    required this.now,
    required this.unfolded,
    required this.links,
    this.onFollow,
    super.key,
  });

  final ShellMessage message;
  final int index;
  final ShellToasts toasts;
  final ValueListenable<int> now;
  final _Unfolded unfolded;
  final RefLinks? links;

  /// Runs before a link in the message goes where it leads.
  final VoidCallback? onFollow;

  /// Where the names in the message lead: nowhere once its project was closed, whose lists are gone.
  RefLinks? get _liveLinks => message.live ? links : null;

  /// What the message's links are found by.
  String get _linkIdentifier => 'notification-$index-link';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable?>[if (message.live) message.entry.listenable]),
    builder: (context, _) {
      final ShellToastEntry entry = message.entry;
      final ZsToast toast = entry.build(context, () => toasts.dismiss(entry));
      final ZsColors colors = ZsColors.of(context);
      final bool inactive = ZsAppearance.of(context).inactive;
      final (String glyph, Color color) = switch (toast.tone) {
        ZsToastTone.success => (ZI.check, colors.textDim),
        ZsToastTone.warn => (ZI.conflict, colors.warn),
        ZsToastTone.error => (ZI.alert, colors.rem),
      };
      // The footer's last button reaches into the row's padding, so its label ends where the text does.
      final double reach = _ButtonLook.row.padding;
      return Semantics(
        container: true,
        explicitChildNodes: true,
        identifier: 'notification-$index',
        child: ZsHoverPressBuilder(
          builder: (context, {required hovered, required pressed}) => DecoratedBox(
            decoration: BoxDecoration(
              color: hovered && !inactive ? colors.flHover : null,
              borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(10, 9, 10 - reach, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: <Widget>[
                  SizedBox(
                    height: 18,
                    child: ZanshinIcon(glyph, size: ZsIconSize.md, color: color),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => _RowBody(row: this, toast: toast, width: box.maxWidth - reach),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The text of [toast], folded to two lines while it has more, and its footer. A message with a text of its own for the
/// list ([ShellToastEntry.listText]) shows that instead: with names folded to the message and the first name, without
/// names to two lines.
class _RowBody extends StatelessWidget {
  const _RowBody({required this.row, required this.toast, required this.width});

  /// How many lines a folded message shows.
  static const _foldedLines = 2;

  final _Row row;
  final ZsToast toast;

  /// The text's width.
  final double width;

  @override
  Widget build(BuildContext context) {
    const key = ValueKey<String>('notification-text');
    final ShellListText? list = row.message.entry.listText?.call(context);
    final int named = list?.names.length ?? 0;
    final bool? open;
    final Widget text;
    if (list != null && named > 0) {
      open = named > 1 || list.after != null ? row.unfolded.has(row.message) : null;
      // Unfolded it shows everything, so it keeps no tooltip.
      text = _NamesText(
        key: key,
        row: row,
        list: list,
        style: _rowStyle(context, row, mono: false),
        folded: open == false,
      );
    } else {
      final _RowText shows = _toastText(context, toast, list?.message ?? toast.message, row, width);
      open = shows.open;
      text = _MessageText(textKey: key, row: row, shows: shows, tooltipMono: toast.tooltipMono);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(right: _ButtonLook.row.padding),
          child: text,
        ),
        _RowFooter(row: row, toast: toast, open: open),
      ],
    );
  }
}

/// The text of a message without names, as [shows] says; [textKey] is the text's own key.
class _MessageText extends StatelessWidget {
  const _MessageText({required this.textKey, required this.row, required this.shows, required this.tooltipMono});

  final Key textKey;
  final _Row row;
  final _RowText shows;
  final bool tooltipMono;

  @override
  Widget build(BuildContext context) {
    final _RowText(:InlineSpan message, :TextStyle style, :int? maxLines, :bool? open, :String? tooltip) = shows;
    final String plain = message.toPlainText();
    final jj = JjMessage(plain);
    final Widget text = open != false && jj.hasDiagram
        // A toast's message, and the list's text in its place, hold only TextSpans.
        ? JjMessageText(
            plain,
            key: textKey,
            span: message as TextSpan,
            style: style,
            words: (words) => LinkedText(
              words,
              style: style,
              links: row._liveLinks,
              identifier: row._linkIdentifier,
              onFollow: row.onFollow,
              silent: true,
            ),
          )
        : LinkedText(
            message,
            key: textKey,
            style: style,
            links: row._liveLinks,
            identifier: row._linkIdentifier,
            onFollow: row.onFollow,
            semanticsLabel: jj.hasDiagram ? jj.spoken : null,
            maxLines: maxLines,
          );
    return tooltip == null ? text : ZsTooltip(message: tooltip, mono: tooltipMono, child: text);
  }
}

/// The text of a message with names, in [style]: its message, then the first [_mostNames] names in mono, each whole on
/// one line and scrolling sideways together, "… and n more" and what comes after them. [folded]: the message and the
/// first name, cut at the right edge.
///
/// VoiceOver reads all of it, folded too, and each name whole wherever the names are scrolled.
class _NamesText extends StatelessWidget {
  const _NamesText({
    required this.row,
    required this.list,
    required this.style,
    required this.folded,
    super.key,
  });

  /// How many names an unfolded message shows; about 320 px, under half the panel on a laptop.
  static const _mostNames = 20;

  final _Row row;
  final ShellListText list;
  final TextStyle style;
  final bool folded;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ShellListText(:InlineSpan message, names: List<InlineSpan> all, :InlineSpan? after) = list;
    final lines = TextSpan(
      children: <InlineSpan>[
        for (final (int i, InlineSpan name) in all.take(_mostNames).indexed) ...<InlineSpan>[
          if (i > 0) const TextSpan(text: '\n'), // l10n-ignore: separator
          name,
        ],
      ],
    );
    final String names = lines.toPlainText();
    final int left = all.length - _mostNames;
    final String? more = left > 0 ? strings.notificationsMoreNames(left) : null;
    final String? afterText = after?.toPlainText();
    final TextStyle mono = style.merge(ZsType.id);
    if (folded) {
      final String spoken = <String>[
        message.toPlainText(),
        names,
        ?more,
        if (afterText != null) JjMessage(afterText).spoken,
      ].join('\n');
      return _FoldedNames(
        row: row,
        message: Text.rich(message, style: style),
        first: all.first,
        mono: mono,
        spoken: spoken,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text.rich(message, style: style),
        _NameLines(row: row, lines: lines, mono: mono, spoken: names),
        if (more != null) Text(more, style: style),
        // What follows the names holds only TextSpans.
        if (afterText != null) JjMessageText(afterText, span: after! as TextSpan, style: style),
      ],
    );
  }
}

/// The [message] of a folded [row] above its [first] name in [mono]. VoiceOver reads the two as [spoken]; with a link in
/// the name the message alone says it, so the link is a button beside it and not inside.
class _FoldedNames extends StatelessWidget {
  const _FoldedNames({
    required this.row,
    required this.message,
    required this.first,
    required this.mono,
    required this.spoken,
  });

  final _Row row;
  final Widget message;
  final InlineSpan first;
  final TextStyle mono;
  final String spoken;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable?>[row._liveLinks?.changes]),
    builder: (context, _) {
      final RefLinks? links = row._liveLinks;
      final bool linked = hasLinks(first, links);
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (linked) _SaidAs(spoken, child: message) else message,
          LinkedText(
            first,
            style: mono,
            links: links,
            identifier: row._linkIdentifier,
            onFollow: row.onFollow,
            softWrap: false,
            silent: true,
          ),
        ],
      );
      return linked ? text : _SaidAs(spoken, child: text);
    },
  );
}

/// [child], which VoiceOver reads as [label].
class _SaidAs extends StatelessWidget {
  const _SaidAs(this.label, {required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: ExcludeSemantics(child: child),
  );
}

/// The names of an unfolded [row], one of the [lines] each, in [mono]. VoiceOver reads them as [spoken]; with a link in
/// them the text says it itself, so the links are buttons beside it and not inside.
class _NameLines extends StatelessWidget {
  const _NameLines({required this.row, required this.lines, required this.mono, required this.spoken});

  final _Row row;
  final InlineSpan lines;
  final TextStyle mono;
  final String spoken;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable?>[row._liveLinks?.changes]),
    builder: (context, _) {
      final RefLinks? links = row._liveLinks;
      final bool linked = hasLinks(lines, links);
      return Semantics(
        label: linked ? null : spoken,
        child: JjLines(
          text: lines,
          style: mono,
          label: context.l10n.notificationsNames,
          child: linked
              ? LinkedText(
                  lines,
                  style: mono,
                  links: links,
                  identifier: row._linkIdentifier,
                  onFollow: row.onFollow,
                  softWrap: false,
                  // The box cuts what reaches out of it.
                  ring: ZsRingPlacement.inside,
                )
              : null,
        ),
      );
    },
  );
}

/// What the row of a message without names shows: `message` in `style`, cut to `maxLines`; `open` says whether it shows
/// all (null: nothing to fold), and `tooltip` is the one it keeps.
typedef _RowText = ({InlineSpan message, TextStyle style, int? maxLines, bool? open, String? tooltip});

/// The [message] of [row], [toast]'s or the list's own, folded to two lines while it has more at [width].
_RowText _toastText(BuildContext context, ZsToast toast, InlineSpan message, _Row row, double width) {
  // The row shows every line, so it needs no tooltip that repeats them, but jj's columns still need its mono.
  final repeated = toast.tooltip == message.toPlainText();
  final TextStyle style = _rowStyle(context, row, mono: repeated && toast.tooltipMono);
  final bool? open = _exceeds(context, message, style: style, width: width) ? row.unfolded.has(row.message) : null;
  return (
    message: message,
    style: style,
    maxLines: open == false ? _RowBody._foldedLines : null,
    open: open,
    tooltip: repeated ? null : toast.tooltip,
  );
}

/// The style of [row]'s text: semibold while it is new, in mono for jj's columns.
TextStyle _rowStyle(BuildContext context, _Row row, {required bool mono}) {
  final FontWeight weight = row.message.isNew ? ZsType.fwSemibold : ZsType.fwRegular;
  return DefaultTextStyle.of(context).style.merge(
    (mono ? ZsType.id : ZsType.control).copyWith(
      color: ZsColors.of(context).text,
      height: 1.4,
      fontWeight: weight,
      fontVariations: <FontVariation>[FontVariation.weight(weight.value.toDouble())],
    ),
  );
}

/// Under a message's text: its time, "Show more" and the actions of [toast].
class _RowFooter extends StatelessWidget {
  const _RowFooter({required this.row, required this.toast, required this.open});

  final _Row row;
  final ZsToast toast;

  /// Whether the text shows all its lines; null for one that needs no folding.
  final bool? open;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final _Row(:ShellMessage message, :int index) = row;
    final int times = message.times;
    final now = DateTime.fromMillisecondsSinceEpoch(row.now.value);
    final String when = lastOpenedLabel(strings, message.at, now);
    final String spoken = spokenLastOpenedLabel(strings, message.at, now);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: ZsMetrics.of(context).controlXs),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              times > 1 ? '$when · ${strings.notificationsTimesShort(times)}' : when,
              semanticsLabel: times > 1 ? '$spoken · ${strings.notificationsTimes(times)}' : spoken,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: ZsColors.of(context).textDim),
            ),
          ),
          if (open case final bool open)
            _TextButton(
              label: open ? strings.notificationsShowLess : strings.notificationsShowMore,
              look: _ButtonLook.row,
              expanded: open,
              identifier: 'notification-fold-$index',
              onPressed: () => row.unfolded.toggle(message),
            ),
          if (message.live)
            for (final ZsToastAction action in toast.actions)
              ZsTooltip(
                message: action.tooltip,
                cmd: action.cmd,
                child: _TextButton(
                  label: action.label,
                  look: _ButtonLook.row,
                  // The toast may still show the same button.
                  identifier: 'notification-$index-${action.identifier}',
                  onPressed: action.onPressed,
                ),
              ),
        ],
      ),
    );
  }
}

/// Whether [message] in [style] takes more lines of [width] than a folded row shows.
bool _exceeds(BuildContext context, InlineSpan message, {required TextStyle style, required double width}) {
  final painter = TextPainter(
    text: TextSpan(style: style, children: <InlineSpan>[message]),
    maxLines: _RowBody._foldedLines,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width);
  final bool exceeds = painter.didExceedMaxLines;
  painter.dispose();
  return exceeds;
}

/// The two text buttons of the list.
enum _ButtonLook {
  /// In a row's footer. Narrow, so the time and the count fit beside two of them in the narrowest panel.
  row(padding: 6, size: ZsType.fsId),

  /// "Clear", in the panel's header.
  header(padding: 10, size: ZsType.fsMd);

  const _ButtonLook({required this.padding, required this.size});

  final double padding;

  /// The text's size.
  final double size;
}

/// A text button without a fill at rest, lower than a `ZsButton` so a row stays as high as its text needs.
class _TextButton extends StatelessWidget {
  const _TextButton({
    required this.label,
    required this.look,
    required this.identifier,
    required this.onPressed,
    this.expanded,
  });

  final String label;
  final _ButtonLook look;
  final String identifier;
  final VoidCallback onPressed;

  /// Whether what it folds is open; null for a button that folds nothing.
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final (double height, double radius) = switch (look) {
      _ButtonLook.row => (metrics.controlXs, metrics.radiusChip),
      _ButtonLook.header => (metrics.controlSm, metrics.radiusBtn),
    };
    return ZsControlCore(
      identifier: identifier,
      onActivate: onPressed,
      semantics: SemanticsProperties(button: true, label: label, expanded: expanded),
      ring: ZsRingPlacement.outside,
      ringRadius: radius,
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        final bool lit = status.hovered || status.pressed;
        // A row is already filled while the pointer is in it, so its buttons take the next step.
        final (Color hover, Color press, Color rest) = switch (look) {
          _ButtonLook.row => (colors.flOn, colors.flPress, colors.text),
          _ButtonLook.header => (colors.flHover, colors.flOn, colors.textDim),
        };
        return Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: look.padding),
          decoration: BoxDecoration(
            color: status.pressed ? press : (status.hovered ? hover : null),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              softWrap: false,
              style: ZsType.control.copyWith(fontSize: look.size, color: lit ? colors.text : rest),
            ),
          ),
        );
      },
    );
  }
}
