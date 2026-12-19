// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;
import 'graph_actions.dart';
import 'graph_backwards_line.dart';
import 'graph_card.dart' show graphRunKey;
import 'graph_card_menu.dart';
import 'graph_change_id.dart';
import 'graph_content.dart';
import 'graph_layout.dart';
import 'graph_popover_warning.dart';
import 'graph_ref_popover.dart';
import 'graph_search_highlight.dart';

final _log = Logger('zanshin.graph.move');

/// jj's mirror of the colocated Git refs: not a remote a tag is published on.
const _gitRemote = 'git'; // l10n-ignore: jj's remote name

const _allowMove = '--allow-move'; // l10n-ignore: jj's flag

/// The move picker's action (Story 10.46): `jj tag set <name> -r <id> --allow-move` for a [tag], else
/// `jj bookmark move <name> --to <id>`.
GraphAction graphMoveAction({required bool tag, required String name, required String id}) =>
    tag ? GraphTagSet(<String>[name], revision: id, allowMove: true) : GraphBookmarkMove(<String>[name], to: id);

/// A check per bookmark name, at one operation of the graph: `done` once the preview answered, `check` its answer
/// (null: unknown).
typedef _CheckState = ({bool done, GraphMoveCheck? check});

/// The move picker of "Move existing here…" (a [GraphRefPopover] 360 wide beside the card at [anchor]) with a mono field
/// that filters the existing local bookmarks (or tags when [tag]) read through [read], each row with its current
/// change; ↑ ↓ move the keyboard row, ↩ confirms; the first Esc detaches the list, the next one or a click outside
/// cancels. A bookmark row that is not a fast-forward ([drops]' preview, [graphBookmarkMoveCheck]) carries a backwards
/// or sideways pill (jj moves it and warns), and while the keyboard is on it a line below the list says what the move
/// leaves behind. Move is off until a row's direction is known; a confirm after that, but before the line could show,
/// shows it instead, and the next one moves; Move is busy while a confirm waits for that answer. A refused row shows
/// jj's reason in the footer. A tag on a remote warns that it is published. VoiceOver hears each row the keyboard moves
/// to. When [layout] is at another operation, the refs are read and checked again: until then the rows stay with Move
/// off, then the keyboard row is on the same ref, or on none when that is gone. [onConfirm] gets the action on
/// [targetKey]; the command shows it on [id].
// WHY: Flutter needs a State for the field's text controller and FocusNode and the list's ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class GraphMoveSheet extends StatefulWidget {
  /// The picker moving a bookmark (or a tag when [tag]) to [targetKey], at [anchor].
  const GraphMoveSheet({
    required this.tag,
    required this.anchor,
    required this.targetKey,
    required this.id,
    required this.onConfirm,
    required this.onCancel,
    this.subject,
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

  /// Where the popover hangs.
  final GraphRefAnchor anchor;

  /// The subject of the change the ref moves to, after the id in the head; null for none.
  final String? subject;

  /// The unsigned commits the picked tag would make immutable here (Story 11.30): a warn line, never a refusal. A
  /// confirm before the line could show reads first and shows it instead; the next confirm moves the tag.
  final GraphUnsignedRead? unsigned;

  /// The node key of the change the ref moves to.
  final String targetKey;

  /// That change's id, for the head and the shown command.
  final ZsChangeId id;

  /// The graph's layout, for the rows' current changes and the moves' direction.
  final GraphLayout? layout;

  /// The card content, for the rows' subjects.
  final GraphContent? content;

  /// The bookmark move preview; without it no move is checked.
  final GraphDrops? drops;

  /// `jj bookmark list --all-remotes` (or the tags in its shape); without it the list stays reading.
  final GraphRefsRead? read;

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
  late final _changes = Listenable.merge(<Listenable>[_sheet, _sheet.unsigned, _sheet.backwards]);

  @override
  void initState() {
    super.initState();
    // The field's first Esc detaches the list; the next one reaches the popover, which cancels.
    _sheet
      ..activations.addListener(
        () => _sheet.confirm(closing: () => widget.closing, read: widget.unsigned, onConfirm: widget.onConfirm),
      )
      // Focus stays in the field, so nothing else tells VoiceOver which row the keyboard is on.
      ..addListener(() {
        if (_sheet.takeUnspoken() case final Bookmark row) {
          final String words = _spokenRow(context.l10n, _sheet, row);
          unawaited(SemanticsService.sendAnnouncement(View.of(context), words, Directionality.of(context)));
        }
      })
      ..follow(targetKey: widget.targetKey, tag: widget.tag, layout: widget.layout, drops: widget.drops)
      ..start(widget.read);
  }

  @override
  void didUpdateWidget(GraphMoveSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A picker that leaves stays as it is: what landed may be its own move.
    if (!widget.closing &&
        _sheet.follow(targetKey: widget.targetKey, tag: widget.tag, layout: widget.layout, drops: widget.drops)) {
      _sheet.load(widget.read);
    }
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void confirm() => _sheet.confirm(closing: () => widget.closing, read: widget.unsigned, onConfirm: widget.onConfirm);
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) => _MoveSheetBody(sheet: _sheet, config: widget, confirm: confirm),
    );
  }
}

/// The move picker's popover as [sheet] stands: the field, the list, the tag's note, and the warn lines.
class _MoveSheetBody extends StatelessWidget {
  const _MoveSheetBody({required this.sheet, required this.config, required this.confirm});

  final _MoveSheetController sheet;
  final GraphMoveSheet config;
  final VoidCallback confirm;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final List<Bookmark> rows = sheet.matches();
    final Bookmark? picked = sheet.picked();
    final String? blocked = picked == null ? null : sheet.blocked(picked);
    final String title = config.tag ? strings.nameSheetMoveTagHereTitle : strings.nameSheetMoveHereTitle;
    final String label = config.tag ? strings.nameSheetTagNameLabel : strings.nameSheetNameLabel;
    final TextStyle note = ZsType.body.copyWith(fontSize: ZsType.fsSm, height: 1.4, color: colors.textDim);
    final int? unsigned = sheet.unsignedOf(picked, config.unsigned);
    final bool? leavesBehind = sheet.leavesBehindOf(picked);
    return GraphRefPopover(
      anchor: config.anchor,
      width: GraphRefPopover.moveWidth,
      title: title,
      id: config.id,
      subject: config.subject,
      command: picked == null ? '' : sheet.action(picked, config.id.short()).command,
      confirmLabel: strings.nameSheetMove,
      onConfirm: picked == null || blocked != null ? null : confirm,
      busy: sheet.confirming,
      // The blocking reason takes the hint's place; a pending check (no text yet) keeps the hint.
      note: blocked == null || blocked.isEmpty
          ? null
          : Text(
              blocked,
              key: const ValueKey<String>('move-sheet-reason'),
              style: note.copyWith(color: colors.rem),
            ),
      onCancel: config.onCancel,
      initialFocus: sheet.focus,
      closing: config.closing,
      onClosed: config.onClosed,
      identifier: 'move-sheet',
      children: <Widget>[
        _MoveField(sheet: sheet, label: label, confirm: confirm),
        _ListWell(sheet: sheet, rows: rows, tag: config.tag, layout: config.layout, content: config.content),
        if (config.tag) _TagNote(sheet: sheet, picked: picked, note: note, strings: strings, colors: colors),
        if (unsigned != null)
          _UnsignedLine(
            text: strings.moveSheetUnsigned(unsigned),
            style: note.copyWith(color: colors.warn),
          ),
        if (picked != null && leavesBehind != null)
          GraphBackwardsLine(
            key: ValueKey<String>('move-sheet-backwards-${picked.name}'),
            pushLeavesBehind: leavesBehind,
          ),
      ],
    );
  }
}

/// The mono field filtering the refs; ↩ confirms.
class _MoveField extends StatelessWidget {
  const _MoveField({required this.sheet, required this.label, required this.confirm});

  final _MoveSheetController sheet;
  final String label;
  final VoidCallback confirm;

  @override
  Widget build(BuildContext context) => ZsTextField(
    controller: sheet.text,
    focusNode: sheet.focus,
    mono: true,
    label: label,
    placeholder: label,
    fieldList: sheet.list,
    identifier: 'move-sheet-field',
    // The keyboard row starts on the first row after every query change.
    onChanged: (_) => sheet.attach(),
    onSubmitted: (_) => confirm(),
  );
}

/// The warn line naming the unsigned commits the picked tag would make immutable.
class _UnsignedLine extends StatelessWidget {
  const _UnsignedLine({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(text, key: const ValueKey<String>('move-sheet-unsigned'), style: style),
  );
}

/// Below a tag's list: the remote the tag is published on, or the note that a tag moves with `--allow-move`.
class _TagNote extends StatelessWidget {
  const _TagNote({
    required this.sheet,
    required this.picked,
    required this.note,
    required this.strings,
    required this.colors,
  });

  final _MoveSheetController sheet;
  final Bookmark? picked;
  final TextStyle note;
  final AppLocalizations strings;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final Bookmark? picked = this.picked;
    final String? publishedOn = picked != null ? sheet.publishedOn(picked.name) : null;
    if (picked != null && publishedOn != null) {
      return Text(
        strings.moveSheetPublished(picked.name, publishedOn),
        key: const ValueKey<String>('move-sheet-published'),
        style: note.copyWith(color: colors.warn),
      );
    }
    return Text(
      strings.moveSheetTagNote(_allowMove),
      key: const ValueKey<String>('move-sheet-note'),
      style: note,
    );
  }
}

/// What the move picker does beside showing itself: the field, its keyboard list and the list's scroll, the read refs,
/// the per-name move checks and the confirm. It keeps the target, the kind, the layout and the move preview it was last
/// handed, for the read's continuation, the checks, the post-frame scroll and the list's ↩, which ticks
/// [activations]. It notifies where the sheet used to rebuild.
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

  /// The warning of a tag that leaves commits unsigned, for the picked tag.
  final unsigned = GraphPopoverWarning<int>();

  /// The warning of a move that leaves commits behind, for the picked bookmark.
  final backwards = GraphPopoverWarning<bool>();

  final _checks = <String, _CheckState>{};

  /// Completes, per name, when its check in [_checks] is done.
  final _checkReads = <String, Future<void>>{};

  final _rowKeys = <String, GlobalKey>{};

  /// The newest read of the refs.
  var _loading = Future<void>.value();

  /// The refs read last, null until a read lands and after a failed one.
  List<Bookmark>? rows;

  /// Whether the last read failed.
  var failed = false;

  /// The operation the refs were read at.
  String? _rowsAt;

  /// The name of the row VoiceOver heard last, until the keyboard is on none or on one whose check is out.
  String? _spoken;

  /// The sheet's target, kind, layout and move preview, as last handed in.
  late String _targetKey;
  late bool _tag;
  GraphLayout? _layout;
  GraphDrops? _drops;

  // The read, a check and post-frame callbacks may come after the sheet is gone.
  var _disposed = false;

  /// Whether a confirm waits for jj's answer.
  bool get confirming => unsigned.confirming || backwards.confirming;

  /// The operation the graph shows; null without a layout.
  String? get operationId => _layout?.operationId;

  /// Whether the graph shows another operation than the one the refs were read at.
  bool get _outOfDate => _rowsAt != operationId;

  /// This change's change id: a ref already on it moves nowhere.
  String get _ownChangeId {
    final GraphLayout? layout = _layout;
    final int? node = layout?.indexOfKey(_targetKey);
    return layout == null || node == null ? _targetKey : layout.changeIdOf(node);
  }

  /// Takes the change the ref moves to ([targetKey]), whether it moves a [tag], the graph's [layout] and the move
  /// preview [drops]. Answers whether the layout is at another operation: the checks are dropped, and the caller reads
  /// the refs again ([load]).
  bool follow({
    required String targetKey,
    required bool tag,
    required GraphLayout? layout,
    required GraphDrops? drops,
  }) {
    final landed = layout?.operationId != operationId;
    _targetKey = targetKey;
    _tag = tag;
    _layout = layout;
    _drops = drops;
    if (landed) {
      _checks.clear();
      _checkReads.clear();
    }
    return landed;
  }

  /// Attaches the list, follows it and starts the read through [read].
  void start(GraphRefsRead? read) {
    attach();
    list.addListener(_listChanged);
    load(read);
  }

  /// Reads the refs through [read] at the operation the graph shows; a read that lands after another one does not
  /// count. The keyboard stays on its ref, or is on none when that is gone; it starts on the first row when there was
  /// none to be on. A list that Esc detached stays so.
  void load(GraphRefsRead? read) => _loading = _load(read);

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

  /// The bookmark [row]'s check, asked once per name and operation; null without [GraphMoveSheet.drops]. Out for every
  /// row, also a tag's, while the refs of the operation the graph shows are read.
  _CheckState? checkOf(Bookmark row) {
    const _CheckState pending = (done: false, check: null);
    if (_outOfDate) {
      return pending;
    }
    final GraphDrops? drops = _drops;
    if (_tag || drops == null) {
      return null;
    }
    final String name = row.name;
    final _CheckState? known = _checks[name];
    if (known != null) {
      return known;
    }
    _checks[name] = pending;
    _checkReads[name] = _check(drops, row);
    return pending;
  }

  /// Whether [row]'s check is out.
  bool checking(Bookmark row) => checkOf(row)?.done == false;

  /// The direction [row] shows and is warned of; null for a forward move, a refused or unknown one, and a tag.
  GraphMoveDirection? directionOf(Bookmark row) => graphWarnedDirection(checkOf(row)?.check);

  /// The picked row, once, when it is another one than VoiceOver heard last; the caller announces it. Null while no row
  /// is picked or the row's check is out, as its direction comes with its name.
  Bookmark? takeUnspoken() {
    final Bookmark? row = picked();
    if (row == null || checking(row)) {
      _spoken = null;
      return null;
    }
    if (row.name == _spoken) {
      return null;
    }
    _spoken = row.name;
    return row;
  }

  /// The read that tells which warning the [picked] row gets; null when it gets none. Each costs jj a search, so only
  /// that row asks.
  GraphPopoverRead<bool>? pushReadOf(Bookmark? picked) {
    final GraphDrops? drops = _drops;
    if (drops == null || picked == null || directionOf(picked) == null) {
      return null;
    }
    return (name) async {
      // A confirm that waits while the graph lands asks again, and the bookmark may go another way by then. Only the new
      // refs and their check tell.
      await _loading;
      final Bookmark? row = _disposed ? null : candidates().where((row) => row.name == name).firstOrNull;
      if (row == null) {
        return null;
      }
      checkOf(row);
      await _checkReads[name];
      return directionOf(row) == null ? null : graphPushLeavesBehind(drops, name, to: _targetKey);
    };
  }

  /// The unsigned commits the [picked] tag would make immutable, through [read]; null for none, and for a bookmark.
  int? unsignedOf(Bookmark? picked, GraphUnsignedRead? read) =>
      _tag && picked != null ? unsigned.answerFor(picked.name, _unsignedRead(read), operationId: operationId) : null;

  /// Which warning the [picked] bookmark's move gets: whether a push after it leaves commits behind; null for none.
  bool? leavesBehindOf(Bookmark? picked) =>
      backwards.answerFor(picked?.name ?? '', pushReadOf(picked), operationId: operationId);

  /// The action moving [row] to [id].
  GraphAction action(Bookmark row, String id) => graphMoveAction(tag: _tag, name: row.name, id: id);

  /// Why Move is off for [row]: jj's refusal, or empty while the check is out; null when it may run.
  String? blocked(Bookmark row) => checking(row) ? '' : checkOf(row)?.check?.refusal;

  /// Hands the picked move to [onConfirm] unless none is picked, the sheet is [closing] or Move is off — for a tag
  /// ([read]) and a move that leaves commits behind once the warning had its chance to show.
  void confirm({
    required ValueGetter<bool> closing,
    required GraphUnsignedRead? read,
    required ValueChanged<GraphAction> onConfirm,
  }) {
    if (closing()) {
      return;
    }
    final Bookmark? row = picked();
    if (row == null) {
      // ↩ without a keyboard row submits the field, which unfocuses it; ↓ must still reach the list.
      focus.requestFocus();
      return;
    }
    if (blocked(row) != null) {
      return;
    }
    // A divergent @ runs as `@`: jj resolves it after the pre-verb snapshot.
    String runKey({String? pressed}) => switch (_layout) {
      null => _targetKey,
      final GraphLayout layout => graphRunKey(layout, _targetKey, pressed: pressed),
    };
    final String pressed = runKey();
    void proceed() {
      // A held confirm drops when, by now, the keyboard is on another row or Move is off. It runs on the card as it is
      // by now.
      if (!closing() && picked()?.name == row.name && blocked(row) == null) {
        onConfirm(action(row, runKey(pressed: pressed)));
      }
    }

    final bool done = _tag
        ? unsigned.confirm(row.name, _unsignedRead(read), proceed)
        : backwards.confirm(row.name, pushReadOf(row), proceed);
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
    backwards.dispose();
    super.dispose();
  }

  Future<void> _load(GraphRefsRead? read) async {
    if (read == null) {
      return;
    }
    final String? readAt = operationId;
    failed = false;
    List<Bookmark>? landed;
    try {
      landed = await read();
    } on Object catch (error, stack) {
      final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
      _log.warning('${_tag ? 'tags' : 'bookmarks'} read for the move picker failed: $reason', error, stack);
    }
    if (_disposed || readAt != operationId) {
      return;
    }
    final bool none = matches().isEmpty;
    final String? kept = picked()?.name;
    rows = landed;
    failed = landed == null;
    _rowsAt = readAt;
    if (list.attached) {
      attach(active: none ? 0 : _indexOf(kept));
    } else {
      notifyListeners();
    }
  }

  Future<void> _check(GraphDrops drops, Bookmark row) async {
    final String? askedAt = operationId;
    final String name = row.name;
    final GraphMoveCheck? check = await graphBookmarkMoveCheck(
      drops,
      _layout,
      name: name,
      from: row.target!,
      to: _targetKey,
    );
    if (!_disposed && askedAt == operationId) {
      _checks[name] = (done: true, check: check);
      notifyListeners();
    }
  }

  /// [read] for a tag; null without it. It waits for the refs as [pushReadOf]'s does: Move is off until they are read.
  GraphUnsignedRead? _unsignedRead(GraphUnsignedRead? read) => read == null
      ? null
      : (name) async {
          await _loading;
          return _disposed ? null : read(name);
        };

  /// The row of the ref [name] in the list, or −1.
  int _indexOf(String? name) => matches().indexWhere((row) => row.name == name);

  void _listChanged() {
    notifyListeners();
    if (!list.attached) {
      // The first Esc detached the list: no keyboard row to scroll to.
      return;
    }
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
        // Not built (a wrap, Home / End, or a landing that put many refs before it). The rows have one height, so the
        // row's share of the way down puts it in view.
        scroll.jumpTo(active == 0 ? 0 : scroll.position.maxScrollExtent * active / (rows.length - 1));
      }
    });
  }
}

/// What VoiceOver hears for the [row] the keyboard moved to: its name, with the direction its pill shows or the reason
/// why Move is off.
String _spokenRow(AppLocalizations strings, _MoveSheetController sheet, Bookmark row) {
  final GraphMoveDirection? direction = sheet.directionOf(row);
  final String? note = direction == null ? sheet.blocked(row) : strings.moveSheetDirection(direction.name);
  return note == null ? row.name : strings.moveSheetRowSpoken(row.name, note);
}

/// The one line saying why [sheet] lists no [rows] (refs when [tag]); null when it lists some.
String? _emptyLine(AppLocalizations strings, _MoveSheetController sheet, List<Bookmark> rows, {required bool tag}) {
  final String query = sheet.text.text;
  if (rows.isNotEmpty) {
    return null;
  }
  if (sheet.failed) {
    return tag ? strings.tagMenuReadFailed : strings.bookmarkMenuReadFailed;
  }
  if (sheet.rows == null) {
    return tag ? strings.tagMenuReading : strings.bookmarkMenuReading;
  }
  return sheet.candidates().isEmpty
      ? strings.moveSheetNothing(tag ? 'tag' : 'bookmark') // l10n-ignore: select keys
      : (tag ? strings.tagsNoMatch(query) : strings.bookmarksNoMatch(query));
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
    final ZsColors colors = ZsColors.of(context);
    final String? empty = _emptyLine(context.l10n, sheet, rows, tag: tag);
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
    final GraphMoveDirection? direction = sheet.directionOf(row);
    final GraphLayout? layout = this.layout;
    final int? node = layout == null ? null : _nodeOf(layout, row);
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
            child: GraphSearchHighlight(
              row.name,
              at < 0 ? null : (at, at + query.length),
              ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.text),
            ),
          ),
          if (direction != null)
            ZsTooltip(
              message: strings.moveSheetDirectionTooltip,
              child: _WarnPill(strings.moveSheetDirection(direction.name)),
            ),
          // The 360-wide popover shares the row between the name and its change.
          Flexible(
            child: _NowOn(id: row.shownTarget!, subject: subject),
          ),
        ],
      ),
    );
  }
}

/// The card of [row]'s own commit in [layout] (a divergent change has a card per commit, keyed by commit id), else
/// its change's card.
int? _nodeOf(GraphLayout layout, Bookmark row) =>
    switch (row.targetCommitId) {
      final String commit => layout.indexOfCommitId(commit),
      null => null,
    } ??
    layout.indexOfKey(row.target!);

/// The change a row's ref is on now, at most 200 wide, one line.
class _NowOn extends StatelessWidget {
  const _NowOn({required this.id, required this.subject});

  final ZsChangeId id;
  final String subject;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final Color color = colors.textFaint;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 200),
      child: Text.rich(
        toastSpan(context.l10n.moveSheetNowOn(toastSlot(0), subject).trimRight(), <InlineSpan>[
          id.span(
            ZsType.id.copyWith(fontSize: ZsType.fsMd, color: color),
            strong: colors.text,
          ),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: color),
      ),
    );
  }
}

/// The search's small tag (DS search.css:72) in the warn colours: a move that is not a fast-forward.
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
