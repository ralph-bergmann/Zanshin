// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// A pane whose pick boxes show on demand (Story 10.42; design calm-study.css:21-23): while the pointer is over it or
/// the keyboard moved focus inside it, every [InspectorCheck] below shows; otherwise only the picked and half-picked
/// ones do. Focus a click left inside counts again only after the next key. Each pane is its own scope, so hovering one reveals only its boxes.
// WHY: the HardwareKeyboard handler must be removed when the scope's element goes, and the hover must end with it (a
// MouseRegion that leaves the tree reports no exit); only a State sees that; no accepted reason, for Ralph.
// ignore: inject_lints/avoid_stateful_widget
class InspectorCheckReveal extends StatefulWidget {
  /// The scope over [child].
  const InspectorCheckReveal({required this.child, super.key});

  /// Whether the scope above [context] is revealed (Story 10.43): its on-demand controls show. Outside any scope they
  /// always show, as an [InspectorCheck] does.
  static bool revealedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>()?.revealed ?? true;

  /// The pane.
  final Widget child;

  @override
  State<InspectorCheckReveal> createState() => _InspectorCheckRevealState();
}

class _InspectorCheckRevealState extends State<InspectorCheckReveal> {
  final _reveal = _RevealController();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_reveal.onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_reveal.onKey);
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reveal,
    builder: (context, _) => Listener(
      onPointerDown: _reveal.pointerDown,
      child: MouseRegion(
        onEnter: _reveal.enter,
        onExit: _reveal.exit,
        child: Focus(
          // Only listens: focus anywhere below reports here, the scope itself never takes it.
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onFocusChange: _reveal.focusChanged,
          child: _RevealScope(
            revealed: _reveal.hovered || (_reveal.focusInside && _reveal.keyboard) || InspectorChecksShown.of(context),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

/// Whether a reveal scope is hovered, holds focus, and whether the last input was a key. It notifies where the scope
/// used to rebuild.
class _RevealController extends ChangeNotifier {
  /// Whether the pointer is over the pane.
  var hovered = false;

  /// Whether focus is anywhere inside the pane.
  var focusInside = false;

  // Focus reveals only when the keyboard put it there (Ralph, 2026-11-15): a click in the pane keeps focus inside, and
  // the boxes would stay after the pointer leaves. Flutter's highlight mode cannot tell, it counts a mouse as keyboard.
  /// Whether the last input was a key.
  var keyboard = false;

  /// A press in the pane: focus it leaves inside no longer counts.
  void pointerDown(PointerDownEvent _) {
    if (keyboard) {
      keyboard = false;
      notifyListeners();
    }
  }

  /// The pointer entered the pane.
  void enter(PointerEnterEvent _) {
    hovered = true;
    notifyListeners();
  }

  /// The pointer left the pane.
  void exit(PointerExitEvent _) {
    hovered = false;
    notifyListeners();
  }

  /// Focus moved into or out of the pane.
  void focusChanged(bool inside) {
    focusInside = inside;
    notifyListeners();
  }

  /// Any key down counts as keyboard input; the key itself goes on.
  bool onKey(KeyEvent event) {
    if (event is KeyDownEvent && !keyboard) {
      keyboard = true;
      notifyListeners();
    }
    return false;
  }
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.revealed, required super.child});

  final bool revealed;

  @override
  bool updateShouldNotify(_RevealScope oldWidget) => revealed != oldWidget.revealed;
}

/// Forces every [InspectorCheckReveal] below revealed — for the catalogue, where Marionette cannot hover.
class InspectorChecksShown extends InheritedWidget {
  /// Shows every pick box in [child].
  const InspectorChecksShown({required super.child, super.key});

  /// Whether one sits above [context].
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InspectorChecksShown>() != null;

  @override
  bool updateShouldNotify(InspectorChecksShown oldWidget) => false;
}

/// One pick box: shown while its [InspectorCheckReveal] is revealed or its [value] is not `false` (picked or
/// half-picked). Hidden, only its opacity changes: it keeps its size, focus, semantics and hit target, so no row shifts
/// and VoiceOver and Tab still reach it. Outside any scope it always shows.
class InspectorCheck extends StatelessWidget {
  /// The wrapper of [child], the box of [value].
  const InspectorCheck({required this.value, required this.child, super.key});

  /// The box's value: picked, not picked, or null for half-picked.
  final bool? value;

  /// The box.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final _RevealScope? scope = context.dependOnInheritedWidgetOfExactType<_RevealScope>();
    return AnimatedOpacity(
      opacity: scope == null || scope.revealed || value != false ? 1 : 0,
      duration: ZsMotion.of(context).durHover,
      alwaysIncludeSemantics: true,
      child: child,
    );
  }
}
