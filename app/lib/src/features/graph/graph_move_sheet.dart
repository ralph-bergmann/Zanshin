// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_actions.dart';
import 'graph_card_menu.dart';
import 'graph_content.dart';
import 'graph_inspector.dart' show graphShortId;
import 'graph_layout.dart';
import 'graph_search_field.dart' show graphSearchHighlight;
import 'graph_unsigned_notice.dart';

final _log = Logger('zanshin.graph.move');

/// jj's mirror of the colocated Git refs: not a remote a tag is published on.
const _gitRemote = 'git'; // l10n-ignore: jj's remote name

const _allowBackwards = '--allow-backwards'; // l10n-ignore: jj's flag
const _allowMove = '--allow-move'; // l10n-ignore: jj's flag

/// The move picker's action (Story 10.46): `jj tag set <name> -r <id> --allow-move` for a [tag], else
/// `jj bookmark move <name> --to <id> [--allow-backwards]`.
GraphAction graphMoveAction({
  required bool tag,
  required String name,
  required String id,
  bool allowBackwards = false,
}) => tag
    ? GraphTagSet(<String>[name], revision: id, allowMove: true)
    : GraphBookmarkMove(<String>[name], to: id, allowBackwards: allowBackwards);

/// A check per bookmark name: `done` once the preview answered, `check` its answer (null: unknown).
typedef _CheckState = ({bool done, GraphMoveCheck? check});

/// The move picker of "Move existing here…" (Story 10.46): a [ZsSheet] 500 wide with a mono field that filters the
/// existing local bookmarks (or tags when [tag]) read through [read], each row with its current change; ↑ ↓ move the
/// keyboard row, ↩ confirms. A bookmark row that is not a fast-forward ([drops]' preview, [graphBookmarkMoveCheck])
/// carries a backwards or sideways pill and needs the `--allow-backwards` switch; a refused one shows jj's reason. A tag
/// on a remote warns that it is published. [onConfirm] gets the action on [targetKey]; the command line shows it on
/// [short].
// WHY: Flutter needs a State for the field's text controller and FocusNode and the list's ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class GraphMoveSheet extends StatefulWidget {
  /// The picker moving a bookmark (or a tag when [tag]) to [targetKey].
  const GraphMoveSheet({
    required this.tag,
    required this.targetKey,
    required this.short,
    required this.onConfirm,
    required this.onCancel,
    this.layout,
    this.content,
    this.drops,
    this.read,
    this.unsigned,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// Whether it moves a tag.
  final bool tag;

  /// The unsigned commits the picked tag would make immutable here (Story 11.30): a warn line, never a refusal. A
  /// confirm before the line could show reads first and shows it instead; the next confirm moves the tag.
  final GraphUnsignedRead? unsigned;

  /// The node key of the change the ref moves to.
  final String targetKey;

  /// That change's id as a command shows it.
  final String short;

  /// The graph's layout, for the rows' current changes and the moves' direction.
  final GraphLayout? layout;

  /// The card content, for the rows' subjects.
  final GraphContent? content;

  /// The bookmark move preview; without it no move is checked.
  final GraphDrops? drops;

  /// `jj bookmark list --all-remotes` (or the tags in its shape); without it the list stays reading.
  final Future<List<Bookmark>> Function()? read;

  /// Runs with the picked move.
  final ValueChanged<GraphAction> onConfirm;

  /// Runs on Cancel and Esc.
  final VoidCallback onCancel;

  /// Whether the sheet leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  State<GraphMoveSheet> createState() => _GraphMoveSheetState();
}

class _GraphMoveSheetState extends State<GraphMoveSheet> {
  final _sheet = _MoveSheetController();
  late final _changes = Listenable.merge(<Listenable>[_sheet, _sheet.unsigned]);

  @override
  void initState() {
    super.initState();
    _sheet
      ..activations.addListener(
        () => _sheet.confirm(closing: () => widget.closing, read: widget.unsigned, onConfirm: widget.onConfirm),
      )
      ..list.addListener(() {
        // The field's first Esc detaches the list; for a sheet it is the cancel.
        if (!_sheet.list.attached) {
          widget.onCancel();
        }
      })
      ..follow(targetKey: widget.targetKey, tag: widget.tag, layout: widget.layout, drops: widget.drops)
      ..start(widget.read);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sheet.strings = context.l10n;
  }

  @override
  void didUpdateWidget(GraphMoveSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sheet.follow(targetKey: widget.targetKey, tag: widget.tag, layout: widget.layout, drops: widget.drops);
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final ZsColors colors = ZsColors.of(context);
      final List<Bookmark> rows = _sheet.matches();
      final Bookmark? picked = _sheet.picked();
      final ({String text, bool warn})? blocked = picked == null ? null : _sheet.blocked(strings, picked);
      final String title = widget.tag ? strings.nameSheetMoveTagHereTitle : strings.nameSheetMoveHereTitle;
      final String label = widget.tag ? strings.nameSheetTagNameLabel : strings.nameSheetNameLabel;
      final TextStyle note = ZsType.body.copyWith(fontSize: ZsType.fsSm, height: 1.4, color: colors.textDim);
      final TextStyle mutedId = ZsType.id.copyWith(color: colors.textMuted);
      final String? publishedOn = widget.tag && picked != null ? _sheet.publishedOn(picked.name) : null;
      final int? unsigned = widget.tag && picked != null
          ? _sheet.unsigned.countFor(picked.name, widget.unsigned)
          : null;
      return ZsSheet(
        semanticLabel: title,
        onCancel: widget.onCancel,
        closing: widget.closing,
        onClosed: widget.onClosed,
        initialFocus: _sheet.focus,
        width: 500,
        child: Semantics(
          identifier: 'move-sheet',
          child: Padding(
            // The name sheet's padding and rhythm.
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: <Widget>[
                Text(
                  title,
                  style: ZsType.control.copyWith(
                    fontSize: ZsType.fsLg,
                    fontWeight: FontWeight.w600,
                    fontVariations: const <FontVariation>[FontVariation.weight(600)],
                    color: colors.text,
                  ),
                ),
                ZsTextField(
                  controller: _sheet.text,
                  focusNode: _sheet.focus,
                  mono: true,
                  label: label,
                  placeholder: label,
                  fieldList: _sheet.list,
                  identifier: 'move-sheet-field',
                  // The keyboard row starts on the first row after every query change.
                  onChanged: (_) => _sheet.attach(),
                  onSubmitted: (_) =>
                      _sheet.confirm(closing: () => widget.closing, read: widget.unsigned, onConfirm: widget.onConfirm),
                ),
                _ListWell(sheet: _sheet, rows: rows, tag: widget.tag, layout: widget.layout, content: widget.content),
                if (!widget.tag)
                  Row(
                    spacing: 10,
                    children: <Widget>[
                      ZsSwitch(
                        value: _sheet.allow,
                        label: strings.moveSheetAllowBackwards,
                        identifier: 'move-sheet-allow',
                        onChanged: _sheet.allowChanged,
                      ),
                      // The switch's visible label: a click toggles it; VoiceOver reads the switch's own label.
                      Flexible(
                        child: ExcludeSemantics(
                          child: GestureDetector(
                            key: const ValueKey<String>('move-sheet-allow-label'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _sheet.toggleAllow,
                            child: Row(
                              spacing: 10,
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    strings.moveSheetAllowBackwards,
                                    style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.textMuted),
                                  ),
                                ),
                                Text(_allowBackwards, style: mutedId),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (picked != null && publishedOn != null)
                  Text(
                    strings.moveSheetPublished(picked.name, publishedOn),
                    key: const ValueKey<String>('move-sheet-published'),
                    style: note.copyWith(color: colors.warn),
                  )
                else
                  Text(
                    strings.moveSheetTagNote(_allowMove),
                    key: const ValueKey<String>('move-sheet-note'),
                    style: note,
                  ),
                if (unsigned != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      strings.moveSheetUnsigned(unsigned),
                      key: const ValueKey<String>('move-sheet-unsigned'),
                      style: note.copyWith(color: colors.warn),
                    ),
                  ),
                Text(
                  picked == null ? ' ' : _sheet.action(picked, widget.short).command,
                  key: const ValueKey<String>('move-sheet-command'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mutedId,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    spacing: 8,
                    children: <Widget>[
                      Expanded(
                        child: blocked == null || blocked.text.isEmpty
                            ? const SizedBox.shrink()
                            : Text(
                                blocked.text,
                                key: const ValueKey<String>('move-sheet-reason'),
                                style: note.copyWith(color: blocked.warn ? colors.warn : colors.rem),
                              ),
                      ),
                      ZsButton(
                        label: strings.nameSheetCancel,
                        size: ZsButtonSize.md,
                        identifier: 'move-sheet-cancel',
                        onPressed: widget.onCancel,
                      ),
                      ZsButton(
                        label: strings.nameSheetMove,
                        size: ZsButtonSize.md,
                        variant: ZsButtonVariant.primary,
                        identifier: 'move-sheet-confirm',
                        onPressed: picked == null || blocked != null
                            ? null
                            : () => _sheet.confirm(
                                closing: () => widget.closing,
                                read: widget.unsigned,
                                onConfirm: widget.onConfirm,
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
    },
  );
}

/// What the move picker does beside showing itself: the field, its keyboard list and the list's scroll, the read refs,
/// the per-name move checks, the `--allow-backwards` switch and the confirm. It keeps the target, the kind, the layout
/// and the move preview it was last handed, and the sheet's strings, for the read's continuation, the checks, the
/// post-frame scroll and the list's ↩, which ticks [activations]. It notifies where the sheet used to rebuild.
class _MoveSheetController extends ChangeNotifier {
  /// The field's text.
  final text = ZsTextEditingController();

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'move sheet');

  /// The field's keyboard list over the rows.
  final list = ZsFieldListController();

  /// The rows' scroll.
  final scroll = ScrollController();

  /// Ticks each time ↩ activates the keyboard row.
  final activations = ValueNotifier<int>(0);

  /// The tag notice (Story 11.30), for the picked tag.
  final unsigned = GraphUnsignedNotice();

  final _checks = <String, _CheckState>{};
  final _rowKeys = <String, GlobalKey>{};

  /// The read refs, null until the read lands.
  List<Bookmark>? rows;

  /// Whether the read failed.
  var failed = false;

  /// Whether the `--allow-backwards` switch is on.
  var allow = false;

  /// The sheet's target, kind, layout and move preview, as last handed in.
  late String _targetKey;
  late bool _tag;
  GraphLayout? _layout;
  GraphDrops? _drops;

  /// The sheet's strings, for the confirm's check, as the State last looked them up.
  late AppLocalizations strings;

  // The read, a check and post-frame callbacks may come after the sheet is gone.
  var _disposed = false;

  /// This change's change id: a ref already on it moves nowhere.
  String get _ownChangeId {
    final GraphLayout? layout = _layout;
    final int? node = layout?.indexOfKey(_targetKey);
    return layout == null || node == null ? _targetKey : layout.changeIdOf(node);
  }

  /// Takes the change the ref moves to ([targetKey]), whether it moves a [tag], the graph's [layout] and the move
  /// preview [drops].
  void follow({
    required String targetKey,
    required bool tag,
    required GraphLayout? layout,
    required GraphDrops? drops,
  }) {
    _targetKey = targetKey;
    _tag = tag;
    _layout = layout;
    _drops = drops;
  }

  /// Attaches the list, follows it and starts the read through [read].
  void start(Future<List<Bookmark>> Function()? read) {
    attach();
    list.addListener(_listChanged);
    unawaited(_load(read));
  }

  /// The switch turned [value].
  void allowChanged(bool value) {
    allow = value;
    notifyListeners();
  }

  /// A click on the switch's label toggles it.
  void toggleAllow() {
    allow = !allow;
    notifyListeners();
  }

  /// The key of the row of the ref [name], kept for the sheet's life.
  GlobalKey rowKey(String name) => _rowKeys.putIfAbsent(name, GlobalKey.new);

  /// (Re)attaches the list with the keyboard row on [active] (the first row by default).
  void attach({int active = 0}) {
    final int count = matches().length;
    list.attach(count: count, active: count == 0 ? -1 : active, onActivate: (_) => activations.value++);
  }

  /// The local refs that could move here, in the read's order.
  List<Bookmark> candidates() {
    final String own = _ownChangeId;
    return <Bookmark>[
      for (final Bookmark row in rows ?? const <Bookmark>[])
        if (row.kind is LocalBookmark && row.target != null && row.target != own) row,
    ];
  }

  /// The candidates whose name holds the field's text.
  List<Bookmark> matches() {
    final String query = text.text.toLowerCase();
    return <Bookmark>[
      for (final Bookmark row in candidates())
        if (row.name.toLowerCase().contains(query)) row,
    ];
  }

  /// The row under the keyboard, if any.
  Bookmark? picked() {
    final List<Bookmark> rows = matches();
    final int active = list.active;
    return active >= 0 && active < rows.length ? rows[active] : null;
  }

  /// The bookmark [row]'s check, asked once per name for the sheet's life; null without [GraphMoveSheet.drops].
  _CheckState? checkOf(Bookmark row) {
    final GraphDrops? drops = _drops;
    if (_tag || drops == null) {
      return null;
    }
    final String name = row.name;
    final _CheckState? known = _checks[name];
    if (known != null) {
      return known;
    }
    const _CheckState pending = (done: false, check: null);
    _checks[name] = pending;
    unawaited(
      graphBookmarkMoveCheck(drops, _layout, name: name, from: row.target!, to: _targetKey).then((check) {
        if (!_disposed) {
          _checks[name] = (done: true, check: check);
          notifyListeners();
        }
      }),
    );
    return pending;
  }

  /// The action moving [row] to [id].
  GraphAction action(Bookmark row, String id) => graphMoveAction(
    tag: _tag,
    name: row.name,
    id: id,
    allowBackwards: !_tag && _needed(checkOf(row)) && allow,
  );

  /// Why Move is off for [row], as `(text, warn)`; null when it may run.
  ({String text, bool warn})? blocked(AppLocalizations strings, Bookmark row) {
    if (_tag) {
      return null;
    }
    final _CheckState? state = checkOf(row);
    if (state == null) {
      return null;
    }
    if (!state.done) {
      return (text: '', warn: false);
    }
    final GraphMoveCheck? check = state.check;
    if (check?.refusal case final String refusal) {
      return (text: refusal, warn: false);
    }
    if (_needed(state) && !allow) {
      return (text: strings.moveSheetBlocked(strings.moveSheetDirection(check!.direction.name)), warn: true);
    }
    return null;
  }

  /// Hands the picked move to [onConfirm] unless none is picked, the sheet is [closing] or Move is off — for a tag
  /// ([read]) once its notice had its chance to show (Story 11.30).
  void confirm({
    required ValueGetter<bool> closing,
    required GraphUnsignedRead? read,
    required ValueChanged<GraphAction> onConfirm,
  }) {
    final Bookmark? row = picked();
    if (row == null || closing() || blocked(strings, row) != null) {
      return;
    }
    final GraphAction move = action(row, _targetKey);
    final bool done = unsigned.confirm(row.name, _tag ? read : null, () {
      // A held confirm drops when another row was picked while the read was out.
      if (!closing() && picked()?.name == row.name) {
        onConfirm(move);
      }
    });
    if (!done) {
      // A submit unfocuses the field; the held confirm keeps it, so the next ↩ confirms.
      focus.requestFocus();
    }
  }

  /// The first remote (not `git`) that holds the tag [name].
  String? publishedOn(String name) {
    for (final Bookmark row in rows ?? const <Bookmark>[]) {
      if (row.kind case RemoteBookmark(:final String remoteName)
          when row.name == name && remoteName != _gitRemote && row.target != null) {
        return remoteName;
      }
    }
    return null;
  }

  Future<void> _load(Future<List<Bookmark>> Function()? read) async {
    if (read == null) {
      return;
    }
    try {
      final List<Bookmark> rows = await read();
      if (!_disposed) {
        this.rows = rows;
        notifyListeners();
        attach();
      }
    } on Object catch (error, stack) {
      final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
      _log.warning('${_tag ? 'tags' : 'bookmarks'} read for the move picker failed: $reason', error, stack);
      if (!_disposed) {
        failed = true;
        notifyListeners();
      }
    }
  }

  void _listChanged() {
    if (!list.attached) {
      // A detached list is the sheet's cancel: nothing to show or scroll.
      return;
    }
    notifyListeners();
    final int active = list.active;
    final List<Bookmark> rows = matches();
    if (active < 0 || active >= rows.length) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !scroll.hasClients) {
        return;
      }
      final BuildContext? row = _rowKeys[rows[active].name]?.currentContext;
      if (row != null) {
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      } else {
        // Not built (a wrap or Home / End far away): the list's ends are the only rows that far.
        scroll.jumpTo(active == 0 ? 0 : scroll.position.maxScrollExtent);
      }
    });
  }

  /// Whether the move a check [state] answered needs `--allow-backwards`.
  bool _needed(_CheckState? state) {
    final GraphMoveCheck? check = state?.check;
    return check != null && check.refusal == null && check.direction != GraphMoveDirection.forward;
  }

  @override
  void dispose() {
    _disposed = true;
    list.removeListener(_listChanged);
    list.dispose();
    activations.dispose();
    scroll.dispose();
    text.dispose();
    focus.dispose();
    unsigned.dispose();
    super.dispose();
  }
}

/// The rows in a quiet well (DS search rows; the study's `.rs-plist`), or the one line saying why there are none.
class _ListWell extends StatelessWidget {
  const _ListWell({
    required this.sheet,
    required this.rows,
    required this.tag,
    required this.layout,
    required this.content,
  });

  final _MoveSheetController sheet;
  final List<Bookmark> rows;
  final bool tag;
  final GraphLayout? layout;
  final GraphContent? content;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String query = sheet.text.text;
    final String? empty = rows.isNotEmpty
        ? null
        : sheet.failed
        ? (tag ? strings.tagMenuReadFailed : strings.bookmarkMenuReadFailed)
        : sheet.rows == null
        ? (tag ? strings.tagMenuReading : strings.bookmarkMenuReading)
        : sheet.candidates().isEmpty
        ? strings.moveSheetNothing(tag ? 'tag' : 'bookmark') // l10n-ignore: select keys
        : (tag ? strings.tagsNoMatch(query) : strings.bookmarksNoMatch(query));
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.flHover, borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: empty != null
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Text(
                  empty,
                  key: const ValueKey<String>('move-sheet-empty'),
                  style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.textDim),
                ),
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.builder(
                  controller: sheet.scroll,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: rows.length,
                  itemBuilder: (context, i) => _MoveRow(
                    sheet: sheet,
                    row: rows[i],
                    active: i == sheet.list.active,
                    index: i,
                    tag: tag,
                    layout: layout,
                    content: content,
                  ),
                ),
              ),
      ),
    );
  }
}

/// One ref of the list: its name with the query marked, a backwards or sideways pill, and the change it is on now.
class _MoveRow extends StatelessWidget {
  const _MoveRow({
    required this.sheet,
    required this.row,
    required this.active,
    required this.index,
    required this.tag,
    required this.layout,
    required this.content,
  });

  final _MoveSheetController sheet;
  final Bookmark row;
  final bool active;
  final int index;
  final bool tag;
  final GraphLayout? layout;
  final GraphContent? content;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String query = sheet.text.text;
    final int at = query.isEmpty ? -1 : row.name.toLowerCase().indexOf(query.toLowerCase());
    final GraphMoveCheck? check = sheet.checkOf(row)?.check;
    final GraphLayout? layout = this.layout;
    final String target = row.target!;
    final int? node = layout?.indexOfKey(target);
    final String id = layout != null && node != null
        ? graphShortId(layout, node)
        : target.substring(0, target.length < 8 ? target.length : 8);
    final String subject = layout != null && node != null
        ? (content?.of(layout, node) ?? layout.contentOf(node))?.subject ?? ''
        : '';
    return ZsFieldListRow(
      key: sheet.rowKey(row.name),
      active: active,
      icon: tag ? ZI.tag : ZI.bookmark,
      identifier: 'move-sheet-row-${row.name}',
      onPressed: () => sheet.attach(active: index),
      child: Row(
        spacing: 10,
        children: <Widget>[
          Expanded(
            child: graphSearchHighlight(
              colors,
              row.name,
              at < 0 ? null : (at, at + query.length),
              ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.text),
            ),
          ),
          if (check != null && check.refusal == null && check.direction != GraphMoveDirection.forward)
            ZsTooltip(
              message: strings.moveSheetDirectionTooltip(_allowBackwards),
              child: _WarnPill(strings.moveSheetDirection(check.direction.name)),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(
              strings.moveSheetNowOn(id, subject).trimRight(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.textFaint),
            ),
          ),
        ],
      ),
    );
  }
}

/// The search's small tag (DS search.css:72) in the warn colours: a move that needs `--allow-backwards`.
class _WarnPill extends StatelessWidget {
  const _WarnPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.warnBg,
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusTag),
      ),
      child: SizedBox(
        height: 18,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: ZsType.body.copyWith(fontSize: ZsType.fsSm, height: 1, color: colors.warn),
            ),
          ),
        ),
      ),
    );
  }
}
