// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinWarning;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../clock.dart';
import '../../l10n/strings.dart';
import 'shell_ref.dart';

/// One project's toasts and the list that keeps every message of them (DS components/overlays/Toast.prompt.md).
///
/// **Toasts.** The newest [shownMax] show. One of the same [ShellToastEntry.kind] as a showing toast takes its place; a
/// toast too many sends the one shown longest ago away. The view reports the end of the last exit through [exited];
/// [occupied] is true from a show until then, which is while the shell's bottom slot belongs to the toasts.
///
/// **Messages.** Each [show] also puts a [ShellMessage] on top of [messages]; a repeat of a kind takes the earlier one
/// out and counts on. A message is unseen until its toast is closed with × or an action ([dismiss]), or until the list
/// opens ([listOpened]); a toast that goes by itself ([hide]) leaves it unseen. [badge] counts the unseen ones that
/// matter once their toast is gone: until then the toast says it.
///
/// **The project.** The list outlives the project's objects. [leave] takes the toasts away and ends every message
/// ([ShellMessage.live]), as the objects its actions run on go; a source that reports later only adds to the list.
/// [enter] lets toasts show again once the project has new objects.
class ShellToasts extends ChangeNotifier {
  /// No toasts and no messages; `now` tells a message its time.
  ShellToasts({this._now = DateTime.now});

  /// How many toasts show at once.
  static const shownMax = 3;

  final Clock _now;

  // By place in the column, the newest last, but for a repeat, which keeps the place of its kind.
  final _places = <ShellToastEntry>[];
  // The same toasts, the one shown longest ago first.
  final _order = <ShellToastEntry>[];
  final _messages = <ShellMessage>[];
  var _leaving = false;
  var _left = false;
  var _openLists = 0;
  var _disposed = false;

  /// The toasts that show, by place, the lowest last.
  List<ShellToastEntry> get shown => List<ShellToastEntry>.unmodifiable(_places);

  /// The newest toast still showing; null while none is, or while the last ones leave.
  ShellToastEntry? get current => _order.lastOrNull;

  /// Whether a toast shows or is leaving.
  bool get occupied => _order.isNotEmpty || _leaving;

  /// The messages since the app started or the last [clear], newest first.
  List<ShellMessage> get messages => List<ShellMessage>.unmodifiable(_messages);

  /// How many unseen messages with a jj warning or a failure no toast shows any more.
  int get badge => _counted.length;

  /// The tone of [badge]: error with a failure among them, else warn.
  ZsBadgeTone get badgeTone =>
      _counted.any((message) => message.entry.tone == ZsToastTone.error) ? ZsBadgeTone.error : ZsBadgeTone.warn;

  bool get _listOpen => _openLists > 0 && !_left;

  Iterable<ShellMessage> get _counted =>
      _messages.where((message) => message._unseen && message.entry.counts && !shows(message.entry));

  /// Whether [entry] still shows.
  bool shows(ShellToastEntry entry) => _order.contains(entry);

  /// Puts [entry] on top of [messages] and, while the project is open, shows its toast. A source that went with the
  /// project passes `live: false`: the project may be open again by now, with objects that are not the source's.
  void show(ShellToastEntry entry, {bool live = true}) {
    final bool toasts = live && !_left;
    final int earlier = _messages.indexWhere((message) => message.entry._repeats(entry));
    final int times = earlier < 0 ? 1 : _messages.removeAt(earlier).times + 1;
    _messages.insert(0, ShellMessage._(entry, at: _now(), times: times, live: toasts, unseen: !_listOpen));
    if (toasts) {
      _place(entry);
    }
    _notify();
  }

  /// × or an action of [entry], in its toast or in the list: the message is seen, and the toast goes if it still shows.
  /// Without [entry] it is [current]'s.
  void dismiss([ShellToastEntry? entry]) {
    final ShellToastEntry? target = entry ?? current;
    if (target == null) {
      return;
    }
    for (final ShellMessage message in _messages) {
      if (identical(message.entry, target)) {
        message._unseen = false;
      }
    }
    _hide(target);
    _notify();
  }

  /// [entry]'s toast goes without the user: its time is over, or its source takes it back. The message stays as it is.
  void hide(ShellToastEntry entry) {
    if (_hide(entry)) {
      _notify();
    }
  }

  /// The view's exits ended.
  void exited() {
    if (_order.isNotEmpty || !_leaving) {
      return;
    }
    _leaving = false;
    _notify();
  }

  /// The list came on screen, as a panel or as the flyout: every message is seen; those unseen until now stay
  /// [ShellMessage.isNew] until it goes.
  void listOpened() {
    _openLists++;
    _see();
  }

  /// The list, or one of its two places while they change over, left the screen.
  void listClosed() {
    _openLists--;
    if (_openLists == 0) {
      _endFresh();
      _notify();
    }
  }

  /// Empties the list. The toasts that show go on, uncounted.
  void clear() {
    _messages.clear();
    _notify();
  }

  /// The project is open with new objects: toasts show again.
  void enter() {
    _left = false;
    _see();
  }

  /// The project's objects are about to go: no toast shows any more, an open list counts as closed, and no message
  /// offers or follows anything from now on.
  void leave() {
    _left = true;
    _places.clear();
    _order.clear();
    _leaving = false;
    _endFresh();
    for (final ShellMessage message in _messages) {
      message._live = false;
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Shows [entry]'s toast in the place of the one it repeats, else lowest.
  void _place(ShellToastEntry entry) {
    final int at = _places.indexWhere((shown) => shown._repeats(entry));
    if (at < 0) {
      _places.add(entry);
    } else {
      _order.remove(_places[at]);
      _places[at] = entry;
    }
    _order.add(entry);
    if (_order.length > shownMax) {
      _places.remove(_order.removeAt(0));
    }
  }

  bool _hide(ShellToastEntry entry) {
    if (!_order.remove(entry)) {
      return false;
    }
    _places.remove(entry);
    _leaving = true;
    return true;
  }

  void _see() {
    if (!_listOpen) {
      return;
    }
    for (final ShellMessage message in _messages) {
      if (message._unseen) {
        message
          .._unseen = false
          .._fresh = true;
      }
    }
    _notify();
  }

  void _endFresh() {
    for (final ShellMessage message in _messages) {
      message._fresh = false;
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

/// One message in a project's list ([ShellToasts.messages]): what its toast said, when, and how often.
class ShellMessage {
  ShellMessage._(this.entry, {required this.at, required this.times, required this._live, required this._unseen});

  /// The toast it came with.
  final ShellToastEntry entry;

  /// When it came; a repeat's is the last time.
  final DateTime at;

  /// How often a message of its kind came since the list was last empty.
  final int times;

  bool _live;
  bool _unseen;
  var _fresh = false;

  /// Whether the project objects it came from are still there: only then may a row follow [ShellToastEntry.listenable]
  /// and offer the toast's actions.
  bool get live => _live;

  /// Whether it was not seen before the list opened.
  bool get isNew => _unseen || _fresh;
}

/// What a message reports: a newer one of the same kind replaces it, in its toast's place and in the list
/// ([ShellToastEntry.kind]).
///
/// Results carrying jj's warnings (fetched, pushed, a Reload that names changed refs) have no kind, so a later one never
/// removes an earlier one's.
enum ShellToastKind {
  /// Reload could not read the project or its remotes, or could not check a remote for changes, and names no changed
  /// ref.
  syncReloadReadFailed,

  /// A fetch failed.
  syncFetchFailed,

  /// A push failed.
  syncPushFailed,

  /// Tracking the remote bookmarks of a project just opened failed.
  projectTrackFailed,

  /// The editor, or another program for the project's files, did not start.
  filesStartFailed,

  /// Refreshing a stale graph failed.
  graphStaleFailure,
}

/// Builds a toast; [dismiss] closes it.
typedef ShellToastBuilder = ZsToast Function(BuildContext context, VoidCallback dismiss);

/// What the list shows of a message in place of its toast's text: the `message`, one line per name in mono, then what
/// comes `after` the names, such as jj's warnings; null for nothing after them. Without names the `message` is the whole
/// text, shown as a toast's is. The list makes each [ShellRefSpan] in it a link.
typedef ShellListText = ({InlineSpan message, List<InlineSpan> names, InlineSpan? after});

/// Builds a message's [ShellListText].
typedef ShellListTextBuilder = ShellListText Function(BuildContext context);

/// One message a source reports through [ShellToasts.show]: its [tone] and how to [build] its [ZsToast] — rebuilt at
/// each build and whenever [listenable] notifies while it stands, so ids and the Undo button follow their model without
/// showing it again. `dismiss` hides this entry. The list's row reads the same [ZsToast], and its text from [listText] when
/// that is set.
@immutable
class ShellToastEntry {
  /// An entry of [tone].
  const ShellToastEntry({
    required this.tone,
    required this.build,
    this.listenable,
    this.warned = false,
    this.kind,
    this.listText,
  });

  /// Success, warn (refused, or done with a warning) or error.
  final ZsToastTone tone;

  /// Whether the message carries a jj warning, or says that a read failed: the bell's badge then counts it while it is
  /// unseen, whatever its [tone].
  final bool warned;

  /// What the message reports, such as a failed fetch: it replaces an earlier one of the same kind. Null for none.
  final ShellToastKind? kind;

  /// The toast.
  final ShellToastBuilder build;

  /// What the toast follows.
  final Listenable? listenable;

  /// The list's text, where it has more to say than the toast: the refs a Fetch or a Reload found changed, or every
  /// warning of a push whose toast sums them up. What it says is fixed when the entry is made, so a later result or a
  /// closed project leaves it as it was. Null: the list shows the toast's text.
  final ShellListTextBuilder? listText;

  /// Whether the bell's badge counts the message while it is unseen: a jj warning or a failure.
  bool get counts => warned || tone == ZsToastTone.error;

  bool _repeats(ShellToastEntry other) => identical(this, other) || (kind != null && kind == other.kind);
}

/// The shell's toast host (DS components/overlays/Toast.prompt.md; overlays.css), the bottom slot's content while
/// [ShellToasts.occupied]: a column of the shown toasts, 8 apart, the newest lowest. It takes at most half the window
/// and scrolls then, the newest in view. Each toast moves on its own:
/// - **in**, a 10 px rise × `--motion` and a fade on `--dur-slide` / `--ease-glide`; **out**, 8 px down × `--motion`
///   and a fade on `--dur-exit-lg` / `--ease-exit`, keeping its place until it ends; a toast **replaced** by one of its
///   kind fades in place on `--dur-exit` under the new one. Both keep the buttons, text and width they had last,
///   whatever their model does. Glass fades only through [ZsFade]. [ShellToasts.exited] follows once nothing shows or
///   leaves.
/// - **hold:** every toast goes by itself after `--dur-toast-hold`, plus `--dur-toast-line` per further line it shows, at
///   most `--dur-toast-hold-max`. The pointer over it stops its time, focus inside the toasts stops everyone's.
/// - **keys:** the buttons are no Tab stops until focus is inside the toasts (the shell's F6 puts it there); then Tab
///   moves through every toast's buttons.
// WHY: Flutter needs a State for the focus region's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class ShellToastView extends StatefulWidget {
  /// The host of [toasts]; keyed by them, so another project's toasts start afresh.
  ShellToastView({required this.toasts}) : super(key: ObjectKey(toasts));

  /// The rise in, before × `--motion` (DS components/overlays/overlays.css:5).
  static const double rise = 10;

  /// The drop out, before × `--motion` (DS components/overlays/Toast.prompt.md:21).
  static const double drop = 8;

  /// The toasts.
  final ShellToasts toasts;

  @override
  State<ShellToastView> createState() => _ShellToastViewState();
}

class _ShellToastViewState extends State<ShellToastView> {
  late final _cells = _ToastCells(widget.toasts);

  @override
  void dispose() {
    _cells.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _cells,
    builder: (context, _) => _ToastColumn(cells: _cells),
  );
}

/// One place in the toast column: the toast that shows there, or null while its last toast leaves.
class _Cell {
  _Cell(this.key, this.entry);

  /// The toast's kind, else the entry itself.
  final Object key;

  ShellToastEntry? entry;
}

/// The toast column's places, following [toasts] (a leaving one kept at its index until its exit ends), and the focus
/// region around them.
class _ToastCells extends ChangeNotifier {
  _ToastCells(this.toasts) {
    toasts.addListener(_sync);
    region.addListener(notifyListeners);
    _sync();
  }

  /// The focus region around the column.
  final region = FocusNode(debugLabel: 'Toasts', canRequestFocus: false, skipTraversal: true);

  /// The toasts.
  final ShellToasts toasts;

  /// The places, the lowest last.
  var places = <_Cell>[];

  var _disposed = false;

  /// [cell]'s exit ended.
  void gone(_Cell cell) {
    if (cell.entry != null) {
      // Refilled before the column rebuilt: the rebuild hands the place its new toast.
      return;
    }
    places.remove(cell);
    notifyListeners();
    if (places.isEmpty) {
      toasts.exited();
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    toasts.removeListener(_sync);
    region.dispose();
    super.dispose();
  }

  void _sync() {
    places = _placed(places, <Object, ShellToastEntry>{
      for (final ShellToastEntry entry in toasts.shown) entry.kind ?? entry: entry,
    });
    notifyListeners();
    if (places.isEmpty) {
      // Nothing to play out (a view mounted during an exit); not now, as this can run while the tree builds.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && places.isEmpty) {
          toasts.exited();
        }
      });
    }
  }
}

/// The column of the places.
class _ToastColumn extends StatelessWidget {
  const _ToastColumn({required this.cells});

  /// The share of the window's height the column takes at most before it scrolls.
  static const share = .5;

  final _ToastCells cells;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: cells.region,
    includeSemantics: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * share),
      // It clips only a column higher than that, so the shadows and the rise stay whole otherwise.
      child: SingleChildScrollView(
        key: const ValueKey<String>('toast-stack-scroll'),
        reverse: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: <Widget>[
            for (final _Cell cell in cells.places) _ToastCell.at(cell, cells: cells, focused: cells.region.hasFocus),
          ],
        ),
      ),
    ),
  );
}

/// One place's toast: it rises in, drops out (then [onGone]) and, given another entry, fades the old one in place.
// WHY: Flutter needs a State for the toast's AnimationControllers (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _ToastCell extends StatefulWidget {
  /// The toast of [cell], one of [cells]' places, keyed by its place.
  _ToastCell.at(_Cell cell, {required _ToastCells cells, required this.focused})
    : entry = cell.entry,
      toasts = cells.toasts,
      onGone = (() => cells.gone(cell)),
      super(key: ValueKey<Object>(cell.key));

  final ShellToastEntry? entry;
  final ShellToasts toasts;
  final bool focused;
  final VoidCallback onGone;

  @override
  State<_ToastCell> createState() => _ToastCellState();
}

class _ToastCellState extends State<_ToastCell> with TickerProviderStateMixin {
  late final _motion = _ToastMotion(vsync: this, toasts: widget.toasts);

  @override
  void initState() {
    super.initState();
    _motion.update(entry: widget.entry, focused: widget.focused, onGone: widget.onGone);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.start(ZsMotion.of(context));
  }

  @override
  void didUpdateWidget(_ToastCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.update(entry: widget.entry, focused: widget.focused, onGone: widget.onGone);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _motion,
    builder: (context, _) => _ToastStack(view: _motion, inTab: widget.focused),
  );
}

/// What one place's toast owns: the in/out, replace and hold animations, the toast that shows, the one fading under
/// it and whether the pointer is over it. It notifies where the place rebuilds, and calls the place's `onGone` once
/// its exit ended.
class _ToastMotion extends ChangeNotifier {
  _ToastMotion({required TickerProvider vsync, required this.toasts})
    : inOut = AnimationController(vsync: vsync),
      replace = AnimationController(vsync: vsync),
      // A time, not a movement: it keeps its length when the system turns animations off.
      _hold = AnimationController(vsync: vsync, animationBehavior: AnimationBehavior.preserve) {
    inOut.addStatusListener(_inOutStatus);
    replace.addStatusListener(_replaceStatus);
    _hold.addStatusListener(_holdStatus);
  }

  /// The shown toast's entrance (forward) and exit (reverse).
  final AnimationController inOut;

  /// The replaced toast's fade.
  final AnimationController replace;

  // The time the shown toast has stood, 1 at the longest hold: how long it may stand can change while it does.
  final AnimationController _hold;

  /// The toasts, which the hold hides from.
  final ShellToasts toasts;

  /// The toast showing or leaving.
  ShellToastEntry? shown;

  /// The toast fading under [shown].
  ShellToastEntry? replaced;

  /// Whether [shown] is leaving.
  var closing = false;

  /// What [shown]'s entry built last while it stood: it keeps that look while it leaves, whatever its model does.
  ZsToast? shownLast;

  /// What [replaced]'s entry built last, its look while it fades.
  ZsToast? replacedLast;

  late ZsMotion _tokens;
  ShellToastEntry? _next;
  VoidCallback? _onGone;
  var _lines = 1;
  var _gone = false;
  var _hovered = false;
  var _focused = false;
  var _started = false;
  var _disposed = false;

  bool get _paused => _hovered || _focused;

  /// Takes the durations of [tokens], and shows the place's toast the first time.
  void start(ZsMotion tokens) {
    _tokens = tokens;
    inOut
      ..duration = tokens.durSlide
      ..reverseDuration = tokens.durExitLg;
    replace.duration = tokens.durExit;
    if (!_started) {
      _started = true;
      _sync();
    }
  }

  /// The place now shows [entry] (null: its toast leaves), with focus inside the toasts while [focused]; [onGone]
  /// runs once the exit ended.
  void update({required ShellToastEntry? entry, required bool focused, required VoidCallback onGone}) {
    _onGone = onGone;
    final focusChanged = focused != _focused;
    _focused = focused;
    if (!identical(entry, _next)) {
      _next = entry;
      if (entry != null) {
        // A place reused after its exit ended reports its next exit too.
        _gone = false;
      }
      if (_started) {
        _sync();
      }
    } else if (focusChanged && _started) {
      _runHold();
    }
  }

  /// The pointer entered the shown toast.
  void enter(PointerEnterEvent _) => _hover(true);

  /// The pointer left the shown toast.
  void exit(PointerExitEvent _) => _hover(false);

  /// [entry]'s toast shows [lines] lines: they say how long it stands.
  void measured(ShellToastEntry entry, int lines) {
    if (!_disposed && identical(entry, shown) && lines != _lines) {
      _lines = lines;
      _runHold();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    inOut.dispose();
    replace.dispose();
    _hold.dispose();
    super.dispose();
  }

  void _sync() {
    final ShellToastEntry? next = _next;
    final ShellToastEntry? current = shown;
    if (next == null) {
      if (current == null) {
        _finish();
      } else if (!closing) {
        closing = true;
        notifyListeners();
        _hold.stop();
        inOut.reverse();
      }
      return;
    }
    if (identical(next, current)) {
      if (closing) {
        // The same entry shown again during its exit comes back from where it is.
        closing = false;
        notifyListeners();
        inOut.forward();
        _runHold();
      }
      return;
    }
    // A toast already leaving is dropped; only one still showing fades in place.
    if (current != null && !closing) {
      replaced = current;
      replacedLast = shownLast;
      replace.forward(from: 0);
    }
    shown = next;
    shownLast = null;
    closing = false;
    // The old keyed region unmounts without an exit; the new one hears its own enter.
    _hovered = false;
    notifyListeners();
    inOut.forward(from: 0);
    _lines = 1;
    _hold.value = 0;
    _runHold();
  }

  void _runHold() {
    if (shown == null || closing || _paused) {
      _hold.stop();
      return;
    }
    final Duration most = _tokens.durToastHoldMax;
    final Duration wanted = _tokens.durToastHold + _tokens.durToastLine * (_lines - 1);
    final double end = wanted < most ? wanted.inMicroseconds / most.inMicroseconds : 1;
    // Fewer lines than before may end it at once.
    final double left = end > _hold.value ? end - _hold.value : 0;
    _hold.animateTo(end, duration: most * left);
  }

  void _holdStatus(AnimationStatus status) {
    final ShellToastEntry? shown = this.shown;
    if (status == AnimationStatus.completed && shown != null) {
      toasts.hide(shown);
    }
  }

  void _inOutStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && closing) {
      shown = null;
      shownLast = null;
      closing = false;
      _finish();
    }
  }

  void _finish() {
    // An exit from nothing ends at once, possibly while the column builds: the column then hears it after the frame.
    final WidgetsBinding binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => _finish());
      return;
    }
    if (!_disposed && !_gone && shown == null && _next == null) {
      _gone = true;
      _onGone?.call();
    }
  }

  void _replaceStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      replaced = null;
      replacedLast = null;
      notifyListeners();
    }
  }

  void _hover(bool hovered) {
    _hovered = hovered;
    _runHold();
  }
}

/// The replaced toast fading in place under the shown one, which rises in and drops out; its buttons are Tab stops
/// only while [inTab].
class _ToastStack extends StatelessWidget {
  const _ToastStack({required this.view, required this.inTab});

  final _ToastMotion view;
  final bool inTab;

  @override
  Widget build(BuildContext context) {
    final ShellToastEntry? shown = view.shown;
    final ShellToastEntry? replaced = view.replaced;
    final AnimationController replace = view.replace;
    final ZsMotion motion = ZsMotion.of(context);
    return Stack(
      // Toasts differ in height; the slot keeps its bottom edge.
      alignment: Alignment.bottomCenter,
      children: <Widget>[
        if (replaced != null)
          IgnorePointer(
            key: ObjectKey(replaced),
            child: ExcludeFocus(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: replace,
                  builder: (context, child) =>
                      ZsFade(opacity: (1 - motion.easeExit.transform(replace.value)).clamp(0, 1), child: child!),
                  child: _Toast(entry: replaced, toasts: view.toasts, inTab: false, last: view.replacedLast),
                ),
              ),
            ),
          ),
        if (shown != null) _Shown(key: ObjectKey(shown), view: view, entry: shown, inTab: inTab),
      ],
    );
  }
}

/// The shown toast [entry], rising in and dropping out; the pointer over it pauses the hold.
class _Shown extends StatelessWidget {
  const _Shown({required this.view, required this.entry, required this.inTab, super.key});

  final _ToastMotion view;
  final ShellToastEntry entry;
  final bool inTab;

  @override
  Widget build(BuildContext context) {
    final bool closing = view.closing;
    final AnimationController inOut = view.inOut;
    final ZsMotion motion = ZsMotion.of(context);
    return MouseRegion(
      onEnter: view.enter,
      onExit: view.exit,
      child: IgnorePointer(
        ignoring: closing,
        child: ExcludeFocus(
          excluding: closing,
          child: AnimatedBuilder(
            animation: inOut,
            builder: (context, child) {
              final double v = inOut.value;
              // Both run v toward its end: in 0 → 1 rising from below, out 1 → 0 dropping below.
              final double eased = closing ? motion.easeExit.flipped.transform(v) : motion.easeGlide.transform(v);
              final double distance = closing ? ShellToastView.drop : ShellToastView.rise;
              return Transform.translate(
                offset: Offset(0, distance * motion.motion * (1 - eased)),
                child: ZsFade(opacity: eased.clamp(0, 1), child: child!),
              );
            },
            child: _Toast(
              entry: entry,
              toasts: view.toasts,
              inTab: inTab,
              last: closing ? view.shownLast : null,
              onBuilt: (toast) => view.shownLast = toast,
              onLines: (lines) => view.measured(entry, lines),
            ),
          ),
        ),
      ),
    );
  }
}

/// [entry]'s toast, rebuilt whenever the entry's listenable notifies; with [last] it shows that one and follows nothing.
/// Its buttons are Tab stops only while [inTab].
class _Toast extends StatelessWidget {
  const _Toast({
    required this.entry,
    required this.toasts,
    required this.inTab,
    required this.last,
    this.onBuilt,
    this.onLines,
  });

  final ShellToastEntry entry;
  final ShellToasts toasts;
  final bool inTab;

  /// The toast built last, for one that leaves or fades; null while it stands.
  final ZsToast? last;

  /// Hears each toast the entry builds.
  final ValueSetter<ZsToast>? onBuilt;

  /// How many lines it shows ([ZsToast.onLines]).
  final ValueChanged<int>? onLines;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The same widgets with and without [last]: the toast's element lives on, so VoiceOver hears no new one.
    listenable: Listenable.merge(<Listenable?>[if (last == null) entry.listenable]),
    // A new widget each time: an identical one would not rebuild when the listenable notifies.
    builder: (context, _) => _ToastContent(toast: this),
  );
}

/// The [ZsToast] that [toast]'s entry builds, or its last one; its × dismisses that entry.
class _ToastContent extends StatelessWidget {
  // WHY: a const or cached instance would not rebuild when the entry's listenable notifies.
  // ignore: prefer_const_constructors_in_immutables
  _ToastContent({required this.toast});

  final _Toast toast;

  @override
  Widget build(BuildContext context) {
    ZsToast? shown = toast.last;
    if (shown == null) {
      shown = toast.entry.build(context, () => toast.toasts.dismiss(toast.entry));
      toast.onBuilt?.call(shown);
    }
    return shown.forHost(
      actionFocusSkip: !toast.inTab,
      onLines: toast.onLines,
      semanticsLabel: JjMessage(shown.message.toPlainText()).spoken,
    );
  }
}

/// [message] — a localized text whose placeholders were filled with [toastSlot]s — with each slot replaced by its
/// span in [parts].
InlineSpan toastSpan(String message, List<InlineSpan> parts) {
  final children = <InlineSpan>[];
  final text = StringBuffer();
  for (final int unit in message.runes) {
    final int slot = unit - _slotBase;
    if (slot >= 0 && slot < parts.length) {
      if (text.isNotEmpty) {
        children.add(TextSpan(text: text.toString()));
        text.clear();
      }
      children.add(parts[slot]);
    } else {
      text.writeCharCode(unit);
    }
  }
  if (text.isNotEmpty) {
    children.add(TextSpan(text: text.toString()));
  }
  return TextSpan(children: children);
}

// Private-use code points, never in a message.
const _slotBase = 0xE000;

/// The placeholder [toastSpan] replaces with its [i]th part.
String toastSlot(int i) => String.fromCharCode(_slotBase + i);

/// [text] in mono, 600 `--fs-md` (DS components/overlays/overlays.css:16): a bookmark name, a jj command. With [ref],
/// [text] is that ref's name.
InlineSpan toastMono(ZsColors colors, String text, {ShellRef? ref}) {
  final TextStyle style = ZsType.id.copyWith(
    fontSize: ZsType.fsMd,
    fontWeight: FontWeight.w600,
    fontVariations: const <FontVariation>[FontVariation.weight(600)],
    color: colors.text,
  );
  return ref == null ? TextSpan(text: text, style: style) : ShellRefSpan(ref, text: text, style: style);
}

/// [items] as a localized list: "a", "a and b", "a, b and c".
InlineSpan toastList(AppLocalizations strings, List<InlineSpan> items) {
  if (items.isEmpty) {
    return const TextSpan();
  }
  InlineSpan head = items.first;
  final String first = toastSlot(0);
  final String second = toastSlot(1);
  for (var i = 1; i < items.length; i++) {
    final String joined = i == items.length - 1
        ? strings.toastListAnd(first, second)
        : strings.toastListComma(first, second);
    head = toastSpan(joined, <InlineSpan>[head, items[i]]);
  }
  return head;
}

/// [items] as a localized list in plain text, as [toastList] joins them: "a", "a and b", "a, b and c".
String toastListText(AppLocalizations strings, List<String> items) {
  String head = items.firstOrNull ?? '';
  for (var i = 1; i < items.length; i++) {
    head = i == items.length - 1 ? strings.toastListAnd(head, items[i]) : strings.toastListComma(head, items[i]);
  }
  return head;
}

/// [text] followed by one " · " clause per warning text, verbatim in `--warn`; only the messages, joined " · ", without
/// [text], in `--warn` only when [warn] (the list's row, where they follow the names). A message of several lines is in
/// mono, so the columns of a conflict list and a caret diagram line up.
///
/// [warnings] holds a text as often as the CLI prints it; here the repeats would only crowd out the others.
InlineSpan toastWithWarnings(ZsColors colors, InlineSpan? text, List<ZanshinWarning> warnings, {bool warn = false}) {
  if (text != null && warnings.isEmpty) {
    return text;
  }
  final Color? color = text == null && !warn ? null : colors.warn;
  final messages = <String>{for (final ZanshinWarning warning in warnings) warning.message};
  return TextSpan(
    children: <InlineSpan>[
      ?text,
      for (final (int i, String message) in messages.indexed) ...<InlineSpan>[
        if (text != null || i > 0)
          TextSpan(
            text: ' · ', // l10n-ignore: separator
            style: TextStyle(color: color),
          ),
        TextSpan(
          text: message,
          style: message.contains('\n') ? ZsType.id.copyWith(color: color ?? colors.text) : TextStyle(color: color),
        ),
      ],
    ],
  );
}

/// The most lines a toast shows of a refusal, of jj's warnings, or of a text with a line break: room for a refusal's
/// caret diagram, its hints and lines that wrap, while a long `op_summary` cannot fill the window.
const toastMostLines = 12;

/// The [ZsToast.maxLines] and [ZsToast.lead] of a toast that says [text] and then [warnings] ([toastWithWarnings]): the
/// warnings may take several lines; [text] keeps to one, unless a warning has line breaks of its own.
({int maxLines, InlineSpan? lead}) toastLines(InlineSpan text, List<ZanshinWarning> warnings) => (
  maxLines: warnings.isEmpty ? 1 : toastMostLines,
  lead: warnings.any((w) => w.message.contains('\n')) ? null : text,
);

/// The column's places after [old] for the [shown] entries by key, in order: a place whose key still shows takes its
/// new entry, a new key gets a place at its index, and a place whose key no longer shows leaves at its index.
List<_Cell> _placed(List<_Cell> old, Map<Object, ShellToastEntry> shown) {
  final byKey = <Object, _Cell>{for (final _Cell cell in old) cell.key: cell};
  final next = <_Cell>[];
  var i = 0;
  // The places before [stop] in [old] that no longer show stay where they were, leaving.
  void leaveUntil(_Cell? stop) {
    while (i < old.length && !identical(old[i], stop)) {
      final _Cell cell = old[i++];
      if (!shown.containsKey(cell.key)) {
        next.add(cell..entry = null);
      }
    }
  }

  for (final MapEntry<Object, ShellToastEntry>(:key, :value) in shown.entries) {
    final _Cell? cell = byKey[key];
    if (cell == null) {
      next.add(_Cell(key, value));
    } else {
      leaveUntil(cell);
      i++;
      next.add(cell..entry = value);
    }
  }
  leaveUntil(null);
  return next;
}
