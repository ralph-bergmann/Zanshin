// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_message.dart';
import 'settings_view_model.dart' show SettingsFlush;

/// Writes [text]; true when it landed.
typedef SettingsTextCommit = Future<bool> Function(String text);

/// The error of [text], or null when it may be written.
typedef SettingsTextValidate = Future<String?> Function(String text);

/// Registers [owner]'s pending write, [flush], for the window's close.
typedef SettingsFlushRegister = void Function(Object owner, SettingsFlush flush);

/// A Settings text field (I1): it writes on ↩ or when it loses focus — only when its text differs from [value], the
/// last value read, or the last it wrote. [validate] may refuse the text (its error shows, nothing is written). Its
/// pending write is registered with [register] for the window's close, which writes a valid one and drops an invalid
/// one.
// WHY: Flutter needs a State for the field's text controller and FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class SettingsTextField extends StatefulWidget {
  /// A field showing [value] that writes through [onCommit].
  const SettingsTextField({
    required this.value,
    required this.onCommit,
    required this.label,
    required this.register,
    required this.unregister,
    this.validate,
    this.error,
    this.mono = false,
    this.placeholder,
    this.identifier,
    super.key,
  });

  /// The value read, or null when there is none.
  final String? value;

  /// Writes the text; true when it landed.
  final SettingsTextCommit onCommit;

  /// The text's error, or null when it may be written.
  final SettingsTextValidate? validate;

  /// The last failed write's error.
  final String? error;

  /// The field's VoiceOver name.
  final String label;

  /// Registers the pending write for the window's close.
  final SettingsFlushRegister register;

  /// Removes it again.
  final ValueChanged<Object> unregister;

  /// Whether the text is mono.
  final bool mono;

  /// The empty field's placeholder.
  final String? placeholder;

  /// The Semantics identifier.
  final String? identifier;

  @override
  State<SettingsTextField> createState() => _SettingsTextFieldState();
}

class _SettingsTextFieldState extends State<SettingsTextField> {
  late final _field = _SettingsTextFieldController(value: widget.value);

  @override
  void initState() {
    super.initState();
    // The write reads the widget's validate when it starts and its onCommit once the text is valid.
    Future<void> commit() => _field.commit(validate: widget.validate, onCommit: (text) => widget.onCommit(text));
    _field
      ..blurs.addListener(() => unawaited(commit()))
      ..attach();
    widget.register(_field, commit);
  }

  @override
  void didUpdateWidget(SettingsTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _field.showRead(widget.value);
  }

  @override
  void dispose() {
    widget.unregister(_field);
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _field,
    builder: (context, _) {
      final String? error = _field.invalid ?? widget.error;
      return ZsTextField(
        controller: _field.text,
        focusNode: _field.focus,
        mono: widget.mono,
        label: widget.label,
        placeholder: widget.placeholder,
        // In words: the line under the field can neither scroll jj's diagram nor line it up.
        error: error == null ? null : JjMessage(error).spoken,
        identifier: widget.identifier,
        onSubmitted: (_) =>
            unawaited(_field.commit(validate: widget.validate, onCommit: (text) => widget.onCommit(text))),
      );
    },
  );
}

/// What the field owns beside its widget: the text, the focus, the last value read or written and the refusal of the
/// last text; [commit] is its write. It notifies where the field used to rebuild.
class _SettingsTextFieldController extends ChangeNotifier {
  /// A field showing [value], the value read (null when there is none).
  _SettingsTextFieldController({required String? value}) : _last = value ?? '' {
    text = ZsTextEditingController(text: _last);
  }

  /// The field's text.
  late final ZsTextEditingController text;

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'settings field');

  /// Ticks when the field loses focus, which writes the text; its State runs the write.
  final blurs = ValueNotifier<int>(0);

  /// The refusal of the last text, or null.
  String? invalid;

  String _last;
  var _committing = false;

  // A commit may still finish after the controller is disposed.
  var _disposed = false;

  /// Starts ticking [blurs] when the field loses focus.
  void attach() => focus.addListener(_focusChanged);

  /// Shows [value], a new read (null when there is none), unless the field holds an edit.
  void showRead(String? value) {
    final String read = value ?? '';
    if (read != _last && text.text == _last && !focus.hasFocus) {
      _last = read;
      text.text = read;
    }
  }

  /// Writes the text through [onCommit] when it differs from the last value read or written and [validate] (if any)
  /// does not refuse it.
  Future<void> commit({
    required SettingsTextValidate? validate,
    required SettingsTextCommit onCommit,
  }) async {
    final String draft = text.text;
    if (draft == _last || _committing) {
      return;
    }
    _committing = true;
    try {
      final String? refusal = await validate?.call(draft);
      if (refusal != null) {
        if (!_disposed) {
          invalid = refusal;
          notifyListeners();
        }
        return;
      }
      if (await onCommit(draft)) {
        _last = draft;
      }
      if (!_disposed) {
        invalid = null;
        notifyListeners();
      }
    } finally {
      _committing = false;
    }
  }

  @override
  void dispose() {
    focus
      ..removeListener(_focusChanged)
      ..dispose();
    blurs.dispose();
    text.dispose();
    _disposed = true;
    super.dispose();
  }

  void _focusChanged() {
    if (!focus.hasFocus) {
      blurs.value++;
    }
  }
}
