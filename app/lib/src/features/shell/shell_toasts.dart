// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinWarning;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';

/// The project window's one toast queue (Story 10.23): one toast at a time, no history. [show] replaces the current
/// one, [dismiss] hides it, and the view reports the end of its exit through [exited]; [occupied] is true from a show
/// until that exit ends, which is while the shell's bottom slot belongs to the toast.
class ShellToasts extends ChangeNotifier {
  ShellToastEntry? _current;
  var _exiting = false;
  var _disposed = false;

  /// The toast showing; null while none is, or while the last one leaves.
  ShellToastEntry? get current => _current;

  /// Whether a toast shows or is leaving.
  bool get occupied => _current != null || _exiting;

  /// Shows [entry] in place of the current toast.
  void show(ShellToastEntry entry) {
    _current = entry;
    _exiting = false;
    _notify();
  }

  /// Hides the current toast, or only [entry] when given and still current.
  void dismiss([ShellToastEntry? entry]) {
    if (_current == null || (entry != null && !identical(entry, _current))) {
      return;
    }
    _current = null;
    _exiting = true;
    _notify();
  }

  /// The view's exit ended.
  void exited() {
    if (_current != null || !_exiting) {
      return;
    }
    _exiting = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// One toast a source shows through [ShellToasts.show] (Story 10.23): its [tone] and how to [build] its [ZsToast] —
/// rebuilt at each build and whenever [listenable] notifies, so ids and the Undo button follow their model without
/// showing it again. `dismiss` hides this entry.
@immutable
class ShellToastEntry {
  /// An entry of [tone].
  const ShellToastEntry({required this.tone, required this.build, this.listenable, this.stays = false});

  /// Success and warn hide after the hold, unless the entry [stays]; error stays.
  final ZsToastTone tone;

  /// Whether the toast stays until × or a newer toast whatever its [tone] (Story 11.30): one built with
  /// `toastWithWarnings` that carries jj warnings, so they are not missed.
  final bool stays;

  /// The toast.
  final ZsToast Function(BuildContext context, VoidCallback dismiss) build;

  /// What the toast follows.
  final Listenable? listenable;
}

/// The shell's toast host (Story 10.23; DS components/overlays/Toast.prompt.md:10-15; overlays.css:4-5, :12-14), the
/// bottom slot's content while [ShellToasts.occupied]:
/// - **in**, a 10 px rise × `--motion` and a fade on `--dur-slide` / `--ease-glide`; **out**, 8 px down × `--motion`
///   and a fade on `--dur-exit-lg` / `--ease-exit`, then [ShellToasts.exited]; a **replaced** toast fades in place on
///   `--dur-exit` under the new one. Glass fades only through [ZsFade].
/// - **hold:** success and warn hide after `--dur-toast-hold`, paused while the pointer is over the toast or focus is
///   inside it (Claude's proposal for the focus); an error, and an entry that [ShellToastEntry.stays] (it carries jj
///   warnings, Story 11.30), stay until × or its action — or until a newer toast replaces them.
/// - **keys:** its buttons are no Tab stops until focus is inside the toast (the shell's F6 puts it there); then Tab
///   moves between them.
// WHY: Flutter needs a State for the toast's AnimationControllers (vsync) and its FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class ShellToastView extends StatefulWidget {
  /// The host of [toasts].
  const ShellToastView({required this.toasts, super.key});

  /// The rise in, before × `--motion` (DS components/overlays/overlays.css:5).
  static const double rise = 10;

  /// The drop out, before × `--motion` (DS components/overlays/Toast.prompt.md:12).
  static const double drop = 8;

  /// The queue.
  final ShellToasts toasts;

  @override
  State<ShellToastView> createState() => _ShellToastViewState();
}

class _ShellToastViewState extends State<ShellToastView> with TickerProviderStateMixin {
  late final _view = _ToastMotion(vsync: this, toasts: widget.toasts);

  @override
  void initState() {
    super.initState();
    _view.attach();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _view.start(ZsMotion.of(context));
  }

  @override
  void didUpdateWidget(ShellToastView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _view.follow(widget.toasts);
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => _ToastStack(view: _view),
  );
}

/// What the toast host owns beside its queue: the in/out, replace and hold animations, the focus region, the toast
/// that shows, the one fading under it and whether the pointer is over it. It notifies where the host used to rebuild.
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

  /// The focus region around the shown toast.
  final region = FocusNode(debugLabel: 'Toast', canRequestFocus: false, skipTraversal: true);

  final AnimationController _hold;

  /// The queue; the host swaps it when it gets another one.
  ShellToasts toasts;

  /// The toast showing or leaving.
  ShellToastEntry? shown;

  /// The toast fading under [shown].
  ShellToastEntry? replaced;

  /// Whether [shown] is leaving.
  var closing = false;

  var _hovered = false;
  var _started = false;

  bool get _paused => _hovered || region.hasFocus;

  /// Starts following the queue and the focus region.
  void attach() {
    toasts.addListener(_sync);
    region.addListener(_focusChanged);
  }

  /// Takes the durations of [tokens], and shows the queue's toast the first time.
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

  /// Follows [next] instead, when the host gets another queue.
  void follow(ShellToasts next) {
    if (next != toasts) {
      toasts.removeListener(_sync);
      toasts = next;
      next.addListener(_sync);
      _sync();
    }
  }

  /// The pointer entered the shown toast.
  void enter(PointerEnterEvent _) => _hover(true);

  /// The pointer left the shown toast.
  void exit(PointerExitEvent _) => _hover(false);

  void _sync() {
    final ShellToastEntry? next = toasts.current;
    final ShellToastEntry? current = shown;
    if (next == null) {
      if (current == null) {
        // Nothing to play out (a view mounted during an exit); not now, as this can run while the tree builds.
        WidgetsBinding.instance.addPostFrameCallback((_) => toasts.exited());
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
    if (shown?.tone == ZsToastTone.error || (shown?.stays ?? false) || closing || _paused) {
      _hold.stop();
    } else {
      _hold.forward();
    }
  }

  void _holdStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      toasts.dismiss(shown);
    }
  }

  void _inOutStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && closing) {
      shown = null;
      closing = false;
      notifyListeners();
      toasts.exited();
    }
  }

  void _replaceStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      replaced = null;
      notifyListeners();
    }
  }

  void _focusChanged() {
    notifyListeners();
    _runHold();
  }

  void _hover(bool hovered) {
    _hovered = hovered;
    _runHold();
  }

  @override
  void dispose() {
    toasts.removeListener(_sync);
    inOut.dispose();
    replace.dispose();
    _hold.dispose();
    region.dispose();
    super.dispose();
  }
}

/// The replaced toast fading in place under the shown one, which rises in and drops out.
class _ToastStack extends StatelessWidget {
  const _ToastStack({required this.view});

  final _ToastMotion view;

  @override
  Widget build(BuildContext context) {
    final ShellToastEntry? shown = view.shown;
    final ShellToastEntry? replaced = view.replaced;
    final bool closing = view.closing;
    final AnimationController replace = view.replace;
    final AnimationController inOut = view.inOut;
    final ZsMotion motion = ZsMotion.of(context);
    return Stack(
      alignment: Alignment.center,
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
        if (shown != null)
          MouseRegion(
            key: ObjectKey(shown),
            onEnter: view.enter,
            onExit: view.exit,
            child: Focus(
              focusNode: view.region,
              includeSemantics: false,
              child: IgnorePointer(
                ignoring: closing,
                child: ExcludeFocus(
                  excluding: closing,
                  child: AnimatedBuilder(
                    animation: inOut,
                    builder: (context, child) {
                      final double v = inOut.value;
                      // Both run v toward its end: in 0 → 1 rising from below, out 1 → 0 dropping below.
                      final double eased = closing
                          ? motion.easeExit.flipped.transform(v)
                          : motion.easeGlide.transform(v);
                      final double distance = closing ? ShellToastView.drop : ShellToastView.rise;
                      return Transform.translate(
                        offset: Offset(0, distance * motion.motion * (1 - eased)),
                        child: ZsFade(opacity: eased.clamp(0, 1), child: child!),
                      );
                    },
                    child: _Toast(entry: shown, toasts: view.toasts, inTab: view.region.hasFocus),
                  ),
                ),
              ),
            ),
          ),
      ],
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

/// [text] followed by one " · " clause per warning, its message verbatim in `--warn` (Story 10.23 item 6); only the
/// messages, joined " · ", without [text].
InlineSpan toastWithWarnings(ZsColors colors, InlineSpan? text, List<ZanshinWarning> warnings) {
  final String messages = warnings.map((w) => w.message).join(' · '); // l10n-ignore: separator
  if (text == null) {
    return TextSpan(text: messages);
  }
  if (warnings.isEmpty) {
    return text;
  }
  return TextSpan(
    children: <InlineSpan>[
      text,
      TextSpan(
        text: ' · $messages',
        style: TextStyle(color: colors.warn),
      ), // l10n-ignore: separator
    ],
  );
}
