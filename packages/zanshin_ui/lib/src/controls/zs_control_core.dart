// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_metrics.dart';
import '../materials/zs_fade.dart';
import '../zs_strings.dart';
import 'zs_default_button_scope.dart';
import 'zs_focus_ring.dart';
import 'zs_tooltip.dart';

/// Builds the painted control for its current [status].
typedef ZsControlStatusBuilder = Widget Function(BuildContext context, ZsControlStatus status);

/// The one state core every Zs control takes its states from (story 11.11 item 1; RC §4): a
/// `FocusableActionDetector`, a `WidgetStatesController`, a `MouseRegion` and one `Semantics` node, about the 40
/// lines Material's `WidgetStateMixin` would be, but in the widgets layer.
///
/// **States** (DS readme.md:116-145):
/// - hovered while the pointer is over the control, dropped in an inactive window and while busy — from the core's own
///   `MouseRegion`: the detector's hover highlight is off in Flutter's touch highlight mode, which
///   [zsRingFollowsInput] sets on every press to hide focus rings;
/// - pressed from the pointer's down to its up or cancel, and from Space (or ↩, where the control takes it) down to
///   up — set at once (the press is instant, DS components/base.css:43);
/// - focused only when focus is visible. macOS's highlight mode is always "traditional", so the core never takes
///   focus on a pointer press, and focus that arrives comes from the keyboard (`:focus-visible`, RC §4);
/// - disabled, selected and error from the widget, set when they change.
/// The core only adds and removes what changes, so a [statesController] the caller forces (the catalogue's state
/// matrix) wins until a real event changes that state.
///
/// **Disabled with a reason** (DS components/base.css:33-40; readme.md:136): the control at `--disabled-opacity`,
/// wrapped in `ZsTooltip(message: reason)` around `IgnorePointer`: the wrapper keeps the hover for the tooltip, the
/// control takes no pointer and no key; its own semantics node reads enabled false with the reason as hint, "dimmed"
/// for VoiceOver. The control keeps its elements and state while the wrapper comes and goes.
///
/// **Disabled and focus:** a control disabled while it has the keyboard focus keeps the focus and its ring, so Tab
/// moves on from it, but takes no key and no activation; enabled again it acts at once. A disabled control without the
/// focus takes none: Tab skips it.
///
/// **Keys:** Space activates the focused control. ↩ activates it too, unless [activateOnReturn] is false or a
/// `ZsDefaultButtonScope` lies around it: then ↩ passes on to the default button of the sheet, dialog or form, as
/// macOS does. ⌘, ⌃ or ⌥ with either key passes on as well.
///
/// **Busy:** activation is ignored, the cursor is `progress` and the semantics value reads "busy" (Claude's proposal:
/// the DS's `aria-busy`).
///
/// **Semantics:** one container node with [identifier], the control's [semantics], enabled, the reason as hint, the
/// text of an enclosing `ZsTooltip` as tooltip (unless it repeats the label or hint), and a tap action that
/// activates; the painted child's own semantics are excluded unless [excludeChildSemantics] is false.
// WHY: Flutter needs a State for the FocusNode the core owns when the caller gives none.
// ignore: extra_lints/avoid_stateful_widget
class ZsControlCore extends StatefulWidget {
  /// Builds a control from its [ZsControlStatus].
  const ZsControlCore({
    required this.builder,
    required this.semantics,
    this.onActivate,
    this.enabled = true,
    this.disabledReason,
    this.busy = false,
    this.selected = false,
    this.error = false,
    this.focusNode,
    this.statesController,
    this.shortcuts,
    this.actions,
    this.activateOnKeys = true,
    this.activateOnReturn = true,
    this.activateOnTap = true,
    this.cursor = SystemMouseCursors.basic,
    this.ring,
    this.ringRadius = 0,
    this.identifier,
    this.excludeChildSemantics = true,
    this.dimWhenDisabled = true,
    this.dimThroughFade = false,
    super.key,
  });

  /// Builds the painted control for the current status.
  final ZsControlStatusBuilder builder;

  /// The control's role, label, value and flags; the core adds enabled, the reason, the tooltip and the tap.
  final SemanticsProperties semantics;

  /// Runs on a click, on Space (and ↩ where the control takes it) and on VoiceOver's press; null for a control nothing
  /// activates.
  final VoidCallback? onActivate;

  /// Whether the control takes input at all.
  final bool enabled;

  /// Why the control is disabled; implies disabled.
  final String? disabledReason;

  /// Whether the control runs.
  final bool busy;

  /// Whether the control is on.
  final bool selected;

  /// Whether the control is invalid.
  final bool error;

  /// The control's focus node; the core keeps its own when null.
  final FocusNode? focusNode;

  /// The caller's states controller; the core keeps its own when null.
  final WidgetStatesController? statesController;

  /// Shortcuts besides Space and ↩ (inside a sheet, dialog or form with a default button ↩ runs that default).
  final Map<ShortcutActivator, Intent>? shortcuts;

  /// Actions for [shortcuts].
  final Map<Type, Action<Intent>>? actions;

  /// Whether Space and ↩ activate (and show the press while held).
  final bool activateOnKeys;

  /// Whether ↩ activates outside a `ZsDefaultButtonScope`; false for a toggle (checkbox, switch, chip), which takes
  /// Space only. Inside a scope no control takes ↩.
  final bool activateOnReturn;

  /// Whether a click activates; false for a control that acts on the press itself (the select).
  final bool activateOnTap;

  /// The cursor over the control; `progress` replaces it while busy.
  final MouseCursor cursor;

  /// Where the focus ring sits, or null when the control draws its own (the slider) or none (text entry).
  final ZsRingPlacement? ring;

  /// The control's corner radius, for the ring.
  final double ringRadius;

  /// The node's `Semantics(identifier:)`.
  final String? identifier;

  /// Whether the painted child's semantics are dropped, so the label is not read twice.
  final bool excludeChildSemantics;

  /// Whether the core lays `--disabled-opacity` over a disabled control; false for a control that dims only a part.
  final bool dimWhenDisabled;

  /// Whether a disabled control dims through a `ZsFade` and a dimmed focus ring instead of an `Opacity`: for a control
  /// that paints glass, whose blur an `Opacity` above it would drop (the large primary button).
  final bool dimThroughFade;

  @override
  State<ZsControlCore> createState() => _ZsControlCoreState();
}

/// What a control shows at the moment: its [WidgetState]s as the core keeps them (or as a forced
/// `WidgetStatesController` says), plus busy and the inactive window.
@immutable
class ZsControlStatus {
  /// A status of [states].
  const ZsControlStatus({required this.states, this.busy = false, this.inactive = false});

  /// The states; a forced `focused` counts as focus-visible.
  final Set<WidgetState> states;

  /// Whether the control runs (a spinner shows, presses are ignored).
  final bool busy;

  /// Whether the window is not key.
  final bool inactive;

  /// The pointer is over the control (never in an inactive window).
  bool get hovered => states.contains(WidgetState.hovered);

  /// The pointer, Space, or ↩ where the control takes it, is down on the control.
  bool get pressed => states.contains(WidgetState.pressed);

  /// The control has keyboard focus: the ring shows.
  bool get focusVisible => states.contains(WidgetState.focused);

  /// The control is disabled, with or without a reason.
  bool get disabled => states.contains(WidgetState.disabled);

  /// The control is on (a toggled switch, a checked box, the chosen segment).
  bool get selected => states.contains(WidgetState.selected);

  /// The control is invalid.
  bool get error => states.contains(WidgetState.error);
}

class _ZsControlCoreState extends State<ZsControlCore> {
  final _core = _CoreController();

  @override
  void initState() {
    super.initState();
    _core.attach(
      states: widget.statesController,
      disabled: _disabledOf(widget),
      selected: widget.selected,
      error: widget.error,
      busy: widget.busy,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _core.followAppearance(inactive: ZsAppearance.of(context).inactive);
  }

  @override
  void didUpdateWidget(ZsControlCore oldWidget) {
    super.didUpdateWidget(oldWidget);
    _core.follow(
      states: widget.statesController,
      disabled: _disabledOf(widget),
      selected: widget.selected,
      error: widget.error,
      busy: widget.busy,
    );
  }

  @override
  void dispose() {
    _core.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _core,
    builder: (context, _) => _CoreBody(core: _core, control: widget),
  );
}

bool _disabledOf(ZsControlCore control) => !control.enabled || control.disabledReason != null;

/// What the core keeps beside its widget: the states controller and focus node it owns when the caller gives none,
/// the hover, the held key, the inactive window and the flags last handed in by [attach] and [follow]. It notifies
/// where the core used to rebuild.
class _CoreController extends ChangeNotifier {
  static bool _isReturn(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter;

  /// ⌘, ⌃ or ⌥ is held: ⌘↩ belongs to the sheet or form around a control (the destructive confirm, the inspector's
  /// describe form, Squash form and composer), not to the control.
  static bool get _modified {
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    return keyboard.isMetaPressed || keyboard.isControlPressed || keyboard.isAltPressed;
  }

  /// The focus sits on the root scope: where the focus manager parks it while the app is inactive.
  static bool get _suspended {
    final FocusManager manager = FocusManager.instance;
    return manager.primaryFocus == manager.rootScope;
  }

  /// Carries the control's elements, its focus and its painted content's state across the reason's tooltip coming
  /// and going.
  final GlobalKey _body = GlobalKey(debugLabel: 'ZsControlCore');

  WidgetStatesController? _ownStates;
  FocusNode? _ownFocus;

  /// The states controller the caller gave last, and the one followed (it, or the own one).
  WidgetStatesController? _given;
  late WidgetStatesController _states;

  var _disabled = false;
  var _selected = false;
  var _error = false;
  var _busy = false;

  var _hovering = false;
  var _keyDown = false;
  var _inactive = false;

  /// Whether the control has the focus, or had it when the focus manager parked it on the root scope while the app is
  /// inactive (it restores it on resume): a disabled control stays focusable while this holds.
  var _keptFocus = false;
  var _focused = false;

  // The pointer's hit path outlives a control removed mid-press.
  var _disposed = false;

  bool get _interactive => !_disabled && !_busy;

  /// Starts following [states] (or an own controller) and adds the states the flags drive.
  void attach({
    required WidgetStatesController? states,
    required bool disabled,
    required bool selected,
    required bool error,
    required bool busy,
  }) {
    _disabled = disabled;
    _selected = selected;
    _error = error;
    _busy = busy;
    _given = states;
    _states = states ?? (_ownStates ??= WidgetStatesController());
    _states.addListener(_changed);
    _seed();
  }

  /// Takes the window's key state.
  void followAppearance({required bool inactive}) {
    if (inactive != _inactive) {
      _inactive = inactive;
      _syncHover();
    }
  }

  /// Follows another states controller, and the flags that changed against the ones last handed in.
  void follow({
    required WidgetStatesController? states,
    required bool disabled,
    required bool selected,
    required bool error,
    required bool busy,
  }) {
    final bool wasDisabled = _disabled;
    final bool wasSelected = _selected;
    final bool wasError = _error;
    final bool wasBusy = _busy;
    _disabled = disabled;
    _selected = selected;
    _error = error;
    _busy = busy;
    if (states != _given) {
      _states.removeListener(_changed);
      _given = states;
      _states = states ?? (_ownStates ??= WidgetStatesController());
      _states.addListener(_changed);
      _seed();
    }
    if (wasDisabled != disabled) {
      _states.update(WidgetState.disabled, disabled);
      if (disabled) {
        _keyDown = false;
        _states.update(WidgetState.pressed, false);
      }
      // Enabled under a resting pointer, the control shows its hover again: no pointer event will tell it.
      _syncHover();
    }
    if (wasSelected != selected) {
      _states.update(WidgetState.selected, selected);
    }
    if (wasError != error) {
      _states.update(WidgetState.error, error);
    }
    if (wasBusy != busy) {
      _syncHover();
    }
  }

  /// The control's focus node: [given], else the one the core owns.
  FocusNode focusFor(FocusNode? given) => given ?? (_ownFocus ??= FocusNode(debugLabel: 'ZsControlCore'));

  @override
  void dispose() {
    _disposed = true;
    FocusManager.instance.removeListener(_focusMoved);
    _states.removeListener(_changed);
    _ownStates?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  /// Adds the states the flags drive to a new controller, keeping whatever it was forced to.
  void _seed() {
    if (_disabled) {
      _states.update(WidgetState.disabled, true);
    }
    if (_selected) {
      _states.update(WidgetState.selected, true);
    }
    if (_error) {
      _states.update(WidgetState.error, true);
    }
  }

  void _changed() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _syncHover() => _states.update(WidgetState.hovered, _hovering && !_inactive && _interactive);

  void _handleHover(bool hovering) {
    _hovering = hovering;
    _syncHover();
  }

  void _handleFocusHighlight(bool visible) => _states.update(WidgetState.focused, visible);

  /// A key press whose activation moved focus away (a menu, a select's list, a sheet) never sees its key-up here:
  /// the press ends with the focus. A disabled control that loses the focus it kept rebuilds, so it is no Tab stop.
  void _handleFocusChange(bool focused) {
    if (!focused && _keyDown) {
      _keyDown = false;
      _states.update(WidgetState.pressed, false);
    }
    _focused = focused;
    _keptFocus = focused || _suspended;
    if (_keptFocus && !focused) {
      FocusManager.instance.addListener(_focusMoved);
    } else if (!_keptFocus && _disabled) {
      _changed();
    }
  }

  /// The parked focus moved on: back to this control, or elsewhere, which ends the kept focus.
  void _focusMoved() {
    if (_suspended) {
      return;
    }
    FocusManager.instance.removeListener(_focusMoved);
    if (!_focused) {
      _handleFocusChange(false);
    }
  }

  void _activate(VoidCallback? onActivate) {
    if (_interactive) {
      onActivate?.call();
    }
  }

  void _pointerDown(PointerDownEvent event) {
    if (_interactive && event.buttons & kPrimaryButton != 0) {
      _states.update(WidgetState.pressed, true);
    }
  }

  void _pointerUp(PointerEvent event) {
    // The pointer's hit path outlives a control removed mid-press (the inspector's edge closing during a drag).
    if (!_disposed && !_keyDown) {
      _states.update(WidgetState.pressed, false);
    }
  }

  KeyEventResult _handleKey(
    KeyEvent event, {
    required FocusNode focus,
    required bool activateOnKeys,
    required bool takesReturn,
    required VoidCallback? onActivate,
  }) {
    final LogicalKeyboardKey key = event.logicalKey;
    final bool activation = key == LogicalKeyboardKey.space || (takesReturn && _isReturn(key));
    // A ↩ the control does not take bubbles up to the default button of the sheet, dialog or form around it.
    if (!activateOnKeys || !focus.hasPrimaryFocus || !activation) {
      return KeyEventResult.ignored;
    }
    if (event is KeyUpEvent) {
      return _keyDown ? _release() : KeyEventResult.ignored;
    }
    if (!_interactive || _modified) {
      return KeyEventResult.ignored;
    }
    return event is KeyDownEvent ? _press(onActivate) : KeyEventResult.handled;
  }

  KeyEventResult _press(VoidCallback? onActivate) {
    _keyDown = true;
    _states.update(WidgetState.pressed, true);
    _activate(onActivate);
    return KeyEventResult.handled;
  }

  KeyEventResult _release() {
    _keyDown = false;
    _states.update(WidgetState.pressed, false);
    return KeyEventResult.handled;
  }
}

/// The core's tree for [control] in the current states of [core].
class _CoreBody extends StatelessWidget {
  const _CoreBody({required this.core, required this.control});

  final _CoreController core;
  final ZsControlCore control;

  @override
  Widget build(BuildContext context) {
    final ZsControlCore widget = control;
    final bool disabled = _disabledOf(widget);
    final String? reason = widget.disabledReason;
    final SemanticsProperties s = widget.semantics;
    final status = ZsControlStatus(
      states: Set<WidgetState>.of(core._states.value),
      busy: widget.busy,
      inactive: core._inactive,
    );
    // The builder and the enclosing tooltip are read from this context, above the core's own Focus and tooltip.
    final Widget visual = _CoreVisual(
      control: widget,
      status: status,
      disabled: disabled,
      child: widget.builder(context, status),
    );
    final String? hint = reason ?? s.hint;
    final Widget input = KeyedSubtree(
      key: core._body,
      child: _CoreInput(core: core, control: widget, disabled: disabled, child: visual),
    );
    // The node stays the outermost: the reason's tooltip adds a node of its own (its overlay's), which would otherwise
    // stand between the control and its parent (a tab bar holds only tabs). No ExcludeFocus: a control disabled while
    // it has the focus keeps it; the core makes an unfocused one no Tab stop.
    return _CoreSemantics(
      core: core,
      control: widget,
      disabled: disabled,
      value: widget.busy ? zsStrings(context).busyValue : s.value,
      hint: hint,
      tooltip: _tooltipFor(context, s.label, hint),
      child: reason == null
          ? input
          : ZsTooltip(
              message: reason,
              child: IgnorePointer(child: input),
            ),
    );
  }
}

/// [child], the control's look, with [control]'s focus ring, the disabled dimming and the excluded child semantics.
class _CoreVisual extends StatelessWidget {
  const _CoreVisual({required this.control, required this.status, required this.disabled, required this.child});

  final ZsControlCore control;
  final ZsControlStatus status;
  final bool disabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget visual = child;
    final double dim = disabled && control.dimWhenDisabled ? ZsMetrics.of(context).disabledOpacity : 1;
    final bool fade = control.dimThroughFade;
    final ZsRingPlacement? ring = control.ring;
    if (ring != null) {
      visual = ZsFocusRing(
        visible: status.focusVisible,
        placement: ring,
        radius: control.ringRadius,
        opacity: fade ? dim : 1,
        child: visual,
      );
    }
    // In the tree also while enabled, so disabling keeps the painted content's state; at 1 the Opacity is still a
    // repaint boundary with an opacity layer at full alpha.
    if (fade) {
      visual = ZsFade(opacity: dim, child: visual);
    } else if (control.dimWhenDisabled) {
      visual = Opacity(opacity: dim, child: visual);
    }
    if (control.excludeChildSemantics) {
      visual = ExcludeSemantics(child: visual);
    }
    return visual;
  }
}

/// The keys, focus, hover, pointer and tap handling of [control] around [child].
class _CoreInput extends StatelessWidget {
  const _CoreInput({required this.core, required this.control, required this.disabled, required this.child});

  final _CoreController core;
  final ZsControlCore control;
  final bool disabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onActivate = control.onActivate;
    final FocusNode focus = core.focusFor(control.focusNode);
    final Map<Type, Action<Intent>>? actions = control.actions;
    final bool takesReturn = control.activateOnReturn && !ZsDefaultButtonScope.encloses(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (node, event) => core._handleKey(
        event,
        focus: focus,
        activateOnKeys: control.activateOnKeys,
        takesReturn: takesReturn,
        onActivate: onActivate,
      ),
      // A disabled control keeps a focus it has (the node would drop it once it may not take focus); it rebuilds when
      // that focus leaves, and is then no Tab stop. Its shortcuts stay so the detector keeps its tree, and each takes
      // its key and does nothing.
      child: FocusableActionDetector(
        enabled: !disabled || focus.hasFocus || core._keptFocus,
        focusNode: focus,
        shortcuts: control.shortcuts,
        actions: disabled && actions != null
            ? <Type, Action<Intent>>{for (final Type type in actions.keys) type: _Inert()}
            : actions,
        mouseCursor: control.busy ? SystemMouseCursors.progress : control.cursor,
        onShowFocusHighlight: core._handleFocusHighlight,
        onFocusChange: core._handleFocusChange,
        child: MouseRegion(
          onEnter: (_) => core._handleHover(true),
          onExit: (_) => core._handleHover(false),
          child: Listener(
            onPointerDown: core._pointerDown,
            onPointerUp: core._pointerUp,
            onPointerCancel: core._pointerUp,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: onActivate == null || !control.activateOnTap ? null : () => core._activate(onActivate),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// [control]'s semantics node around [child], with the [value], [hint] and [tooltip] the core worked out.
class _CoreSemantics extends StatelessWidget {
  const _CoreSemantics({
    required this.core,
    required this.control,
    required this.disabled,
    required this.value,
    required this.hint,
    required this.tooltip,
    required this.child,
  });

  final _CoreController core;
  final ZsControlCore control;
  final bool disabled;
  final String? value;
  final String? hint;
  final String? tooltip;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final SemanticsProperties s = control.semantics;
    final VoidCallback? onActivate = control.onActivate;
    final bool interactive = !disabled && !control.busy;
    return Semantics(
      container: true,
      identifier: control.identifier,
      enabled: !disabled,
      label: s.label,
      value: value,
      hint: hint,
      tooltip: tooltip,
      button: s.button,
      link: s.link,
      toggled: s.toggled,
      checked: s.checked,
      mixed: s.mixed,
      selected: s.selected,
      inMutuallyExclusiveGroup: s.inMutuallyExclusiveGroup,
      slider: s.slider,
      textField: s.textField,
      readOnly: s.readOnly,
      expanded: s.expanded,
      header: s.header,
      role: s.role,
      sortKey: s.sortKey,
      increasedValue: s.increasedValue,
      decreasedValue: s.decreasedValue,
      onIncrease: disabled ? null : s.onIncrease,
      onDecrease: disabled ? null : s.onDecrease,
      customSemanticsActions: disabled ? null : s.customSemanticsActions,
      onTap: interactive ? (s.onTap ?? (onActivate == null ? null : () => core._activate(onActivate))) : null,
      child: child,
    );
  }
}

/// A disabled control's stand-in for each of its actions: it takes the key and does nothing, so the key reaches no
/// shortcut of the app around it (an arrow would move the focus away).
class _Inert extends Action<Intent> {
  @override
  Object? invoke(Intent intent) => null;
}

/// The enclosing `ZsTooltip`'s text as the node's tooltip, unless it repeats [label] or [hint].
String? _tooltipFor(BuildContext context, String? label, String? hint) {
  final String? text = ZsTooltip.semanticsOf(context);
  return text == null || text == label || text == hint ? null : text;
}
