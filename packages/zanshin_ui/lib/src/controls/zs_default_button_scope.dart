// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A sheet, dialog or form that has a default button, as macOS has one: ↩ runs [onDefault] wherever the focus is
/// inside [child], and Space stays with the focused control.
///
/// Inside the scope no Zs control takes ↩ (see [encloses]), so ↩ bubbles up to this scope. It runs [onDefault] on an
/// unmodified ↩ or numpad ↩ and takes the key's down and repeat; a null [onDefault] is a disabled default, which takes
/// ↩ and runs nothing. ⌘↩, ⌃↩ and ⌥↩ pass on to the sheet or form around: ⌘↩ is the destructive confirm of a sheet,
/// and saves or runs the inspector's describe form, Squash form and composer. Only a control whose own key handler takes
/// ↩ (a field's completion list, a menu, a list) keeps it. A single-line text field's submit comes through the platform
/// text input, which never sees a ↩ the scope took, so it gives way to the default (the macOS rule). Two cases pass ↩ on
/// to the focused text field instead: while it holds an input method's composition (↩ commits it, the next ↩ runs the
/// default) and while it is multi-line (↩ makes a new line).
class ZsDefaultButtonScope extends StatelessWidget {
  /// A scope whose ↩ runs [onDefault].
  const ZsDefaultButtonScope({required this.onDefault, required this.child, super.key});

  /// Whether a default-button scope lies around [context]: a control there leaves ↩ to the scope.
  // WHY: a lookup read by other libraries (the control core and the radio).
  // ignore: extra_lints/prefer_widget_private_members
  static bool encloses(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DefaultButtonMarker>() != null;

  /// The default button's action; null while the default button is disabled or busy.
  final VoidCallback? onDefault;

  /// The content of the sheet, dialog or form.
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: (node, event) => _handleKey(event, onDefault),
    child: _DefaultButtonMarker(child: child),
  );
}

/// Marks the subtree of a [ZsDefaultButtonScope].
class _DefaultButtonMarker extends InheritedWidget {
  const _DefaultButtonMarker({required super.child});

  @override
  bool updateShouldNotify(_DefaultButtonMarker oldWidget) => false;
}

KeyEventResult _handleKey(KeyEvent event, VoidCallback? onDefault) {
  final LogicalKeyboardKey key = event.logicalKey;
  final HardwareKeyboard keyboard = HardwareKeyboard.instance;
  if ((key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) ||
      event is KeyUpEvent ||
      keyboard.isMetaPressed ||
      keyboard.isControlPressed ||
      keyboard.isAltPressed) {
    return KeyEventResult.ignored;
  }
  if (_fieldTakesReturn()) {
    return KeyEventResult.ignored;
  }
  if (event is KeyDownEvent) {
    onDefault?.call();
  }
  return KeyEventResult.handled;
}

/// Whether the focused text field needs ↩ itself: an input method commits its composition, a multi-line field makes
/// a new line.
bool _fieldTakesReturn() {
  final EditableTextState? field = FocusManager.instance.primaryFocus?.context
      ?.findAncestorStateOfType<EditableTextState>();
  if (field == null) {
    return false;
  }
  final TextEditingValue value = field.textEditingValue;
  return field.widget.maxLines != 1 || (value.isComposingRangeValid && !value.composing.isCollapsed);
}
