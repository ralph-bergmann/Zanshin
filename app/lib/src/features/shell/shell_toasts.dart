// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinWarning;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';

/// The project window's toasts, no history (DS components/overlays/Toast.prompt.md:19-20). A toast that
/// [ShellToastEntry.staysOpen] joins the [stack], in show order, and stays until it is dismissed; one of the same
/// [ShellToastEntry.kind] replaces its earlier toast in place. Any other toast takes the one [slot] below the stack,
/// replacing the toast there. The view reports the end of the last exit through [exited]; [occupied] is true from a
/// show until then, which is while the shell's bottom slot belongs to the toasts.
class ShellToasts extends ChangeNotifier {
  /// How many stacked toasts show before the rest wait behind "N more".
  static const shownMax = 3;

  final _stack = <ShellToastEntry>[];
  // Every toast showing, oldest first: the last is [current].
  final _order = <ShellToastEntry>[];
  ShellToastEntry? _slot;
  var _expanded = false;
  var _leaving = false;
  var _disposed = false;

  /// The toasts that stay, oldest first.
  List<ShellToastEntry> get stack => List<ShellToastEntry>.unmodifiable(_stack);

  /// The stacked toasts that show: the newest [shownMax], or all of them once [expanded].
  List<ShellToastEntry> get shownStack =>
      _expanded || _stack.length <= shownMax ? stack : _stack.sublist(_stack.length - shownMax);

  /// The toast below the stack, which hides after the hold.
  ShellToastEntry? get slot => _slot;

  /// Whether every stacked toast shows ("N more" was pressed); it resets once [shownMax] or fewer stay.
  bool get expanded => _expanded;

  /// The newest toast still showing; null while none is, or while the last ones leave.
  ShellToastEntry? get current => _order.lastOrNull;

  /// Whether a toast shows or is leaving.
  bool get occupied => _order.isNotEmpty || _leaving;

  /// Whether [entry] still shows.
  bool shows(ShellToastEntry entry) => _order.contains(entry);

  /// Shows [entry]: in the stack when it stays — replacing one of its kind in place, or at the newest end when that
  /// one waits behind "N more" — else in the slot.
  void show(ShellToastEntry entry) {
    if (entry.staysOpen) {
      _showInStack(entry);
    } else {
      _showInSlot(entry);
    }
    _order
      ..remove(entry)
      ..add(entry);
    _notify();
  }

  /// Hides [entry] when it still shows, or [current] without one.
  void dismiss([ShellToastEntry? entry]) {
    final ShellToastEntry? target = entry ?? current;
    if (target == null || !_order.remove(target)) {
      return;
    }
    if (!_stack.remove(target)) {
      _slot = null;
    }
    _left();
  }

  /// Hides every stacked toast; the slot's toast hides on its own hold.
  void dismissAll() {
    if (_stack.isEmpty) {
      return;
    }
    _order.removeWhere(_stack.contains);
    _stack.clear();
    _left();
  }

  /// Shows every stacked toast.
  void expand() {
    if (!_expanded && _stack.length > shownMax) {
      _expanded = true;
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

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _left() {
    _leaving = true;
    if (_stack.length <= shownMax) {
      _expanded = false;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Puts [entry] in the slot, replacing the toast there.
  void _showInSlot(ShellToastEntry entry) {
    final ShellToastEntry? replaced = _slot;
    if (replaced != null) {
      _order.remove(replaced);
    }
    _slot = entry;
  }

  /// Puts [entry] in the stack: in place of one of its kind, or at the newest end when that one waits behind
  /// "N more".
  void _showInStack(ShellToastEntry entry) {
    final ShellToastKind? kind = entry.kind;
    final int at = _stack.indexWhere((shown) => identical(shown, entry) || (kind != null && shown.kind == kind));
    if (at >= 0) {
      _order.remove(_stack[at]);
    }
    if (at < 0 || !_expanded && at < _stack.length - shownMax) {
      // A new toast, or a repeat of one hidden behind "N more", which would stay hidden in its place.
      if (at >= 0) {
        _stack.removeAt(at);
      }
      _stack.add(entry);
    } else {
      _stack[at] = entry;
    }
  }
}

/// What a staying toast reports: a newer toast of the same kind replaces it in the stack ([ShellToastEntry.kind]).
///
/// Results carrying jj's warnings (fetched, pushed) have no kind, so a later one never removes an earlier one's.
enum ShellToastKind {
  /// Reading the repository after an operation failed.
  syncReloadReadFailed,

  /// A fetch failed.
  syncFetchFailed,

  /// A push failed.
  syncPushFailed,

  /// Tracking a project failed.
  projectTrackFailed,

  /// The project's file watcher did not start.
  filesStartFailed,

  /// Refreshing a stale graph failed.
  graphStaleFailure,
}

/// Builds a toast; [dismiss] closes it.
typedef ShellToastBuilder = ZsToast Function(BuildContext context, VoidCallback dismiss);

/// One toast a source shows through [ShellToasts.show] (Story 10.23): its [tone] and how to [build] its [ZsToast] —
/// rebuilt at each build and whenever [listenable] notifies, so ids and the Undo button follow their model without
/// showing it again. `dismiss` hides this entry.
@immutable
class ShellToastEntry {
  /// An entry of [tone].
  const ShellToastEntry({required this.tone, required this.build, this.listenable, this.stays = false, this.kind});

  /// Success and warn hide after the hold, unless the entry [stays]; error stays.
  final ZsToastTone tone;

  /// Whether the toast stays until × whatever its [tone]: one built with `toastWithWarnings` that carries jj
  /// warnings, so they are not missed.
  final bool stays;

  /// What the toast reports, such as a failed fetch: a staying toast replaces the stacked one of the same kind in
  /// place. Null for none.
  final ShellToastKind? kind;

  /// The toast.
  final ShellToastBuilder build;

  /// What the toast follows.
  final Listenable? listenable;

  /// Whether the toast stays in the stack until × ([stays], or an error).
  bool get staysOpen => stays || tone == ZsToastTone.error;
}

/// The shell's toast host (DS components/overlays/Toast.prompt.md:17-24; overlays.css:4-22), the bottom slot's
/// content while [ShellToasts.occupied]: a column, 8 apart, of the stack header ([ZsToastStackHeader]: "N more" while
/// stacked toasts wait, "Dismiss all" from two on), the shown stack, the newest lowest, and the slot's toast below.
/// Each toast moves on its own:
/// - **in**, a 10 px rise × `--motion` and a fade on `--dur-slide` / `--ease-glide`; **out**, 8 px down × `--motion`
///   and a fade on `--dur-exit-lg` / `--ease-exit`, keeping its place until it ends; a **replaced** toast (the slot's,
///   or a stacked one of the same kind) fades in place on `--dur-exit` under the new one. Glass fades only through
///   [ZsFade]. [ShellToasts.exited] follows once nothing shows or leaves.
/// - **hold:** the slot's toast hides after `--dur-toast-hold`, paused while the pointer is over it or focus is inside
///   the toasts; stacked toasts stay until × or their action.
/// - **keys:** the buttons are no Tab stops until focus is inside the toasts (the shell's F6 puts it there); then Tab
///   moves through every toast's buttons and the header's pills.
// WHY: Flutter needs a State for the focus region's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class ShellToastView extends StatefulWidget {
  /// The host of [toasts].
  const ShellToastView({required this.toasts, super.key});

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
  void didUpdateWidget(ShellToastView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _cells.follow(widget.toasts);
  }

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

  /// The stacked toast's kind, else the entry itself; the slot's place has a key of its own.
  final Object key;

  ShellToastEntry? entry;
}

/// The toast column's places, following [toasts]: the shown stack's (a leaving one kept at its index until its exit
/// ends) and the slot's, and the focus region around them.
class _ToastCells extends ChangeNotifier {
  _ToastCells(this.toasts) {
    toasts.addListener(_sync);
    region.addListener(notifyListeners);
    _sync();
  }

  /// The focus region around the column.
  final region = FocusNode(debugLabel: 'Toasts', canRequestFocus: false, skipTraversal: true);

  /// The toasts; the host swaps them when it gets others.
  ShellToasts toasts;

  /// The stack's places, oldest first.
  var stack = <_Cell>[];

  /// The slot's place.
  _Cell? slot;

  var _disposed = false;

  /// Follows [next] instead, when the host gets others.
  void follow(ShellToasts next) {
    if (next != toasts) {
      toasts.removeListener(_sync);
      toasts = next;
      next.addListener(_sync);
      _sync();
    }
  }

  /// [cell]'s exit ended.
  void gone(_Cell cell) {
    if (cell.entry != null) {
      // Refilled before the column rebuilt: the rebuild hands the place its new toast.
      return;
    }
    if (!stack.remove(cell) && identical(cell, slot)) {
      slot = null;
    }
    notifyListeners();
    if (stack.isEmpty && slot == null) {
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
    final List<ShellToastEntry> shown = toasts.shownStack;
    stack = _placed(
      stack,
      <Object, ShellToastEntry>{for (final ShellToastEntry entry in shown) entry.kind ?? entry: entry},
      // A toast pushed behind "N more" by a newer one is still there: it slips behind the header quietly.
      hidden: <Object>{
        for (final ShellToastEntry entry in toasts.stack)
          if (!shown.contains(entry)) entry.kind ?? entry,
      },
    );
    final ShellToastEntry? inSlot = toasts.slot;
    if (inSlot != null) {
      (slot ??= _Cell(_slotKey, inSlot)).entry = inSlot;
    } else {
      slot?.entry = null;
    }
    notifyListeners();
    if (stack.isEmpty && slot == null) {
      // Nothing to play out (a view mounted during an exit); not now, as this can run while the tree builds.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && stack.isEmpty && slot == null) {
          toasts.exited();
        }
      });
    }
  }
}

// No source's kind can equal it.
final _slotKey = Object();

/// The column: the stack header from two stacked toasts on, the stack's places, the slot's place.
class _ToastColumn extends StatelessWidget {
  const _ToastColumn({required this.cells});

  /// The share of the window's height an expanded stack takes at most before it scrolls.
  static const expandedShare = .5;

  final _ToastCells cells;

  @override
  Widget build(BuildContext context) {
    final ShellToasts toasts = cells.toasts;
    final bool focused = cells.region.hasFocus;
    final int stacked = toasts.stack.length;
    final _Cell? slot = cells.slot;
    final List<_Cell> stack = cells.stack;
    return Focus(
      focusNode: cells.region,
      includeSemantics: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: <Widget>[
          if (stacked >= 2)
            ZsToastStackHeader(
              more: stacked - toasts.shownStack.length,
              onMore: toasts.expand,
              onDismissAll: toasts.dismissAll,
              actionFocusSkip: !focused,
            ),
          // Claude's proposal: an expanded stack takes at most half the window and scrolls, the newest in view. The
          // places always sit in the scroll view, so expanding keeps their state; only an expanded stack clips, so the
          // shadows and the rise stay whole otherwise.
          if (stack.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * expandedShare),
              child: SingleChildScrollView(
                key: const ValueKey<String>('toast-stack-scroll'),
                reverse: true,
                clipBehavior: toasts.expanded ? Clip.hardEdge : Clip.none,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: <Widget>[
                    for (final _Cell cell in stack) _ToastCell.at(cell, cells: cells, focused: focused),
                  ],
                ),
              ),
            ),
          if (slot != null) _ToastCell.at(slot, cells: cells, focused: focused),
        ],
      ),
    );
  }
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
    _motion.update(entry: widget.entry, focused: widget.focused, toasts: widget.toasts, onGone: widget.onGone);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.start(ZsMotion.of(context));
  }

  @override
  void didUpdateWidget(_ToastCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.update(entry: widget.entry, focused: widget.focused, toasts: widget.toasts, onGone: widget.onGone);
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
      _hold = AnimationController(vsync: vsync) {
    inOut.addStatusListener(_inOutStatus);
    replace.addStatusListener(_replaceStatus);
    _hold.addStatusListener(_holdStatus);
  }

  /// The shown toast's entrance (forward) and exit (reverse).
  final AnimationController inOut;

  /// The replaced toast's fade.
  final AnimationController replace;

  final AnimationController _hold;

  /// The toasts, which the hold dismisses from.
  ShellToasts toasts;

  /// The toast showing or leaving.
  ShellToastEntry? shown;

  /// The toast fading under [shown].
  ShellToastEntry? replaced;

  /// Whether [shown] is leaving.
  var closing = false;

  ShellToastEntry? _next;
  VoidCallback? _onGone;
  var _gone = false;
  var _hovered = false;
  var _focused = false;
  var _started = false;
  var _disposed = false;

  bool get _paused => _hovered || _focused;

  /// Takes the durations of [tokens], and shows the place's toast the first time.
  void start(ZsMotion tokens) {
    inOut
      ..duration = tokens.durSlide
      ..reverseDuration = tokens.durExitLg;
    replace.duration = tokens.durExit;
    _hold.duration = tokens.durToastHold;
    if (!_started) {
      _started = true;
      _sync();
    }
  }

  /// The place now shows [entry] (null: its toast leaves), with focus inside the toasts while [focused]; [onGone]
  /// runs once the exit ended.
  void update({
    required ShellToastEntry? entry,
    required bool focused,
    required ShellToasts toasts,
    required VoidCallback onGone,
  }) {
    this.toasts = toasts;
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
      replace.forward(from: 0);
    }
    shown = next;
    closing = false;
    // The old keyed region unmounts without an exit; the new one hears its own enter.
    _hovered = false;
    notifyListeners();
    inOut.forward(from: 0);
    _hold.value = 0;
    _runHold();
  }

  void _runHold() {
    final ShellToastEntry? shown = this.shown;
    if (shown == null || shown.staysOpen || closing || _paused) {
      _hold.stop();
    } else {
      _hold.forward();
    }
  }

  void _holdStatus(AnimationStatus status) {
    // `dismiss` without an entry would hide the newest toast, another place's.
    if (status == AnimationStatus.completed && shown != null) {
      toasts.dismiss(shown);
    }
  }

  void _inOutStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && closing) {
      shown = null;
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
                  child: _Toast(entry: replaced, toasts: view.toasts, inTab: false),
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
            child: _Toast(entry: entry, toasts: view.toasts, inTab: inTab),
          ),
        ),
      ),
    );
  }
}

/// [entry]'s toast, rebuilt whenever the entry's listenable notifies; its buttons are Tab stops only while [inTab].
class _Toast extends StatelessWidget {
  const _Toast({required this.entry, required this.toasts, required this.inTab});

  final ShellToastEntry entry;
  final ShellToasts toasts;
  final bool inTab;

  @override
  Widget build(BuildContext context) {
    final Listenable? listenable = entry.listenable;
    // A new widget each time: an identical one would not rebuild when the listenable notifies.
    return listenable == null
        ? _ToastContent(entry: entry, toasts: toasts, inTab: inTab)
        : ListenableBuilder(
            listenable: listenable,
            builder: (context, _) => _ToastContent(entry: entry, toasts: toasts, inTab: inTab),
          );
  }
}

/// The toast [entry] builds; its × dismisses that entry.
class _ToastContent extends StatelessWidget {
  const _ToastContent({required this.entry, required this.toasts, required this.inTab});

  final ShellToastEntry entry;
  final ShellToasts toasts;
  final bool inTab;

  @override
  Widget build(BuildContext context) => entry.build(context, () => toasts.dismiss(entry)).withActionFocusSkip(!inTab);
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

/// [text] in mono, 600 `--fs-md` (DS components/overlays/overlays.css:16): a bookmark name, a jj command.
InlineSpan toastMono(ZsColors colors, String text) => TextSpan(
  text: text,
  style: ZsType.id.copyWith(
    fontSize: ZsType.fsMd,
    fontWeight: FontWeight.w600,
    fontVariations: const <FontVariation>[FontVariation.weight(600)],
    color: colors.text,
  ),
);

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

/// [text] followed by one " · " clause per warning text, verbatim in `--warn`; only the messages, joined " · ", without
/// [text]. A message of several lines is in mono, so the columns of a conflict list and a caret diagram line up.
///
/// [warnings] holds a text as often as the CLI prints it; here the repeats would only crowd out the others.
InlineSpan toastWithWarnings(ZsColors colors, InlineSpan? text, List<ZanshinWarning> warnings) {
  if (text != null && warnings.isEmpty) {
    return text;
  }
  final Color? color = text == null ? null : colors.warn;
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

/// The stack's places after [old] for the [shown] entries by key, in order: a place whose key still shows takes its
/// new entry, a new key gets a place at its index, and a place whose key no longer shows leaves at its index — or,
/// when its key is [hidden] (still stacked, behind "N more"), goes at once, without an exit.
List<_Cell> _placed(List<_Cell> old, Map<Object, ShellToastEntry> shown, {Set<Object> hidden = const <Object>{}}) {
  final byKey = <Object, _Cell>{for (final _Cell cell in old) cell.key: cell};
  final next = <_Cell>[];
  var i = 0;
  // The places before [stop] in [old] that no longer show stay where they were, leaving.
  void leaveUntil(_Cell? stop) {
    while (i < old.length && !identical(old[i], stop)) {
      final _Cell cell = old[i++];
      if (!shown.containsKey(cell.key) && !hidden.contains(cell.key)) {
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
