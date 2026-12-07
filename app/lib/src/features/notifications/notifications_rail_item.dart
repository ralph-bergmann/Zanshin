// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_diagram.dart';
import '../../jj_message.dart';
import '../../l10n/strings.dart';
import '../projects/relative_time.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import '../shell/shell_toasts.dart';

/// The bell's rail id.
const _railId = 'notifications';

/// The bell bottom left (DS components/overlays/Notifications.prompt.md): the messages of one project's toasts as a
/// hover callout and a pinned list. Its badge counts the unseen jj warnings and failures no toast shows any more.
///
/// The item shows [ShellToasts.badge] and the number of messages as they are when it is made: the shell rebuilds it with
/// the toasts.
class NotificationsRailItem extends ShellRailItem {
  /// The item of [toasts]; [now] is the time the messages' ages count from, in milliseconds.
  NotificationsRailItem(AppLocalizations strings, ShellToasts toasts, {required ValueListenable<int> now})
    : super(
        id: _railId,
        label: strings.notificationsTitle,
        icon: ZI.bell,
        count: '${toasts.messages.length}',
        badge: toasts.badge,
        badgeTone: toasts.badgeTone,
        scrolls: true,
        preview: _NotificationsPreview(key: ObjectKey(toasts), toasts: toasts, now: now),
        // Keyed by the toasts: in an open panel a project switch closes the old project's list and opens the new one's.
        panel: _NotificationsPanel(key: ObjectKey(toasts), toasts: toasts, now: now),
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
  const _NotificationsPreview({required this.toasts, required this.now, super.key});

  static const _shown = 3;

  final ShellToasts toasts;
  final ValueListenable<int> now;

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
  const _NotificationsPanel({required this.toasts, required this.now, super.key});

  final ShellToasts toasts;
  final ValueListenable<int> now;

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
    super.key,
  });

  final ShellMessage message;
  final int index;
  final ShellToasts toasts;
  final ValueListenable<int> now;
  final _Unfolded unfolded;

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

/// The text of [toast], folded to two lines while it has more, and its footer.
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
    final InlineSpan message = toast.message;
    final FontWeight weight = row.message.isNew ? ZsType.fwSemibold : ZsType.fwRegular;
    final repeated = toast.tooltip == message.toPlainText();
    final TextStyle style = DefaultTextStyle.of(context).style.merge(
      // The row shows every line, so it needs no tooltip that repeats them, but jj's columns still need its mono.
      (repeated && toast.tooltipMono ? ZsType.id : ZsType.control).copyWith(
        color: ZsColors.of(context).text,
        height: 1.4,
        fontWeight: weight,
        fontVariations: <FontVariation>[FontVariation.weight(weight.value.toDouble())],
      ),
    );
    final bool? open = _exceeds(context, message, style: style, width: width) ? row.unfolded.has(row.message) : null;
    final folded = open == false;
    const key = ValueKey<String>('notification-text');
    Widget text = !folded && JjMessage(message.toPlainText()).hasDiagram
        ? _DiagramText(key: key, message: message as TextSpan, style: style)
        : Text.rich(
            message,
            key: key,
            style: style,
            maxLines: folded ? _foldedLines : null,
            overflow: folded ? TextOverflow.ellipsis : null,
          );
    if (toast.tooltip case final String tooltip when !repeated) {
      text = ZsTooltip(message: tooltip, mono: toast.tooltipMono, child: text);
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

/// All of a [message] in which jj drew a diagram: the diagram scrolls sideways, the words around it wrap. For VoiceOver
/// it stays one text.
class _DiagramText extends StatelessWidget {
  const _DiagramText({required this.message, required this.style, super.key});

  final TextSpan message;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final String plain = message.toPlainText();
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: plain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final JjMessagePart part in JjMessage(plain).parts)
            if (part.marker case final TextRange marker)
              JjDiagram(text: _slice(message, part), marker: marker, style: style)
            else
              ExcludeSemantics(child: Text.rich(_slice(message, part), style: style)),
        ],
      ),
    );
  }
}

/// The [part] of [message], each piece in the style it has there. A toast's message holds only [TextSpan]s.
TextSpan _slice(TextSpan message, JjMessagePart part) {
  var at = 0;
  TextSpan cut(TextSpan span) {
    final String text = span.text ?? '';
    final from = at;
    at += text.length;
    return TextSpan(
      text: text.substring((part.start - from).clamp(0, text.length), (part.end - from).clamp(0, text.length)),
      style: span.style,
      children: <InlineSpan>[
        for (final InlineSpan child in span.children ?? const <InlineSpan>[]) cut(child as TextSpan),
      ],
    );
  }

  return cut(message);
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
    final String when = lastOpenedLabel(strings, message.at, DateTime.fromMillisecondsSinceEpoch(row.now.value));
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: ZsMetrics.of(context).controlXs),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              times > 1 ? '$when · ${strings.notificationsTimesShort(times)}' : when,
              semanticsLabel: times > 1 ? '$when · ${strings.notificationsTimes(times)}' : null,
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
