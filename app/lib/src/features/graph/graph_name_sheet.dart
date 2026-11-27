// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_card_menu.dart';
import 'graph_ref_name.dart';
import 'graph_unsigned_notice.dart';

/// The name sheet (Story 10.15): a [ZsSheet] with the [request]'s title, one mono field focused at open, the live jj
/// command on [id] in a mono line, Cancel and the gold confirm (disabled while the field is empty); ↩ confirms, Esc
/// cancels. A ref name (Story 10.46) has git's refused characters replaced by `_` with a note, and a broken whole-name
/// rule as the field's error, which disables the confirm and ↩. With [unsigned] (a tag, Story 11.30) a valid name that
/// would make unsigned commits immutable gets a warn line; the confirm still sets the tag, but a confirm before the
/// line could show reads first and shows it instead, so the next confirm sets the tag.
// WHY: Flutter needs a State for the field's text controller and FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class GraphNameSheet extends StatefulWidget {
  /// The sheet of [request].
  const GraphNameSheet({
    required this.request,
    required this.id,
    required this.onConfirm,
    required this.onCancel,
    this.initialText = '',
    this.unsigned,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// The unsigned commits a tag of the typed name would make immutable; null when the sheet sets no tag.
  final GraphUnsignedRead? unsigned;

  /// What the sheet asks for.
  final GraphNameRequest request;

  /// The field's text at open, as if typed (the catalogue's states).
  final String initialText;

  /// The change id the shown command names (the short id).
  final String id;

  /// Runs with the typed text.
  final ValueChanged<String> onConfirm;

  /// Runs on Cancel and Esc.
  final VoidCallback onCancel;

  /// Whether the sheet leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  State<GraphNameSheet> createState() => _GraphNameSheetState();
}

class _GraphNameSheetState extends State<GraphNameSheet> {
  late final _sheet = _NameSheetController(
    refName: widget.request.refName,
    initialText: widget.initialText,
    selectedText: widget.request.initialText,
  );
  late final _changes = Listenable.merge(<Listenable>[_sheet, _sheet.unsigned]);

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
      final String text = _sheet.text.text.trim();
      final bool refName = widget.request.refName;
      final String? error = _sheet.error(strings, text, refName: refName);
      final String title = widget.request.title;
      final int? unsigned = text.isEmpty || error != null ? null : _sheet.unsigned.countFor(text, widget.unsigned);
      final TextStyle note = ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim);
      return ZsSheet(
        semanticLabel: title,
        onCancel: widget.onCancel,
        closing: widget.closing,
        onClosed: widget.onClosed,
        initialFocus: _sheet.focus,
        width: 420,
        child: Semantics(
          identifier: 'name-sheet',
          child: Padding(
            // ConfirmDialog's padding and rhythm (DS components/controls/controls.css:127).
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
                  label: widget.request.label,
                  identifier: 'name-sheet-field',
                  error: error,
                  inputFormatters: refName ? <TextInputFormatter>[_sheet.clean] : null,
                  onChanged: _sheet.changed,
                  onSubmitted: (_) => _sheet.confirm(
                    closing: () => widget.closing,
                    refName: refName,
                    strings: strings,
                    read: widget.unsigned,
                    onConfirm: widget.onConfirm,
                  ),
                ),
                if (_sheet.replaced && error == null)
                  Text(
                    strings.nameSheetReplaced,
                    key: const ValueKey<String>('name-sheet-replaced'),
                    style: note,
                  ),
                if (unsigned != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      strings.nameSheetUnsigned(unsigned),
                      key: const ValueKey<String>('name-sheet-unsigned'),
                      style: note.copyWith(height: 1.4, color: colors.warn),
                    ),
                  ),
                Text(
                  text.isEmpty ? ' ' : widget.request.action(text, widget.id).command,
                  key: const ValueKey<String>('name-sheet-command'),
                  style: ZsType.id.copyWith(color: colors.textMuted),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: <Widget>[
                      ZsButton(
                        label: strings.nameSheetCancel,
                        size: ZsButtonSize.md,
                        identifier: 'name-sheet-cancel',
                        onPressed: widget.onCancel,
                      ),
                      ZsButton(
                        label: widget.request.confirm,
                        size: ZsButtonSize.md,
                        variant: ZsButtonVariant.primary,
                        identifier: 'name-sheet-confirm',
                        onPressed: text.isEmpty || error != null || _sheet.unchanged(text)
                            ? null
                            : () => _sheet.confirm(
                                closing: () => widget.closing,
                                refName: refName,
                                strings: strings,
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

/// What the name sheet does beside showing itself: the field's text and focus, the ref-name cleaning, whether
/// characters were replaced, the error and the confirm. It notifies where the sheet used to rebuild.
class _NameSheetController extends ChangeNotifier {
  /// The field starts on [initialText], cleaned when it is a [refName]; while that is empty, on [selectedText] fully
  /// selected, so typing replaces it.
  _NameSheetController({required bool refName, required String initialText, required String selectedText})
    : text = ZsTextEditingController(text: refName ? graphCleanRefName(initialText) : initialText),
      _selectedText = selectedText {
    replaced = text.text != initialText;
    if (initialText.isEmpty && selectedText.isNotEmpty) {
      text.value = TextEditingValue(
        text: selectedText,
        selection: TextSelection(baseOffset: 0, extentOffset: selectedText.length),
      );
    }
  }

  /// The field's text.
  final ZsTextEditingController text;

  final String _selectedText;

  /// Whether [text] is still the name the field started on: Rename… to the same name, which jj refuses.
  bool unchanged(String text) => _selectedText.isNotEmpty && text == _selectedText;

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'name sheet');

  /// Whether characters were replaced since the field was last empty (Story 10.46).
  var replaced = false;

  /// Typing and paste take the same path: every edit is cleaned before it lands.
  late final clean = TextInputFormatter.withFunction(_clean);

  /// The broken whole-name rule of [text], for a [refName].
  String? error(AppLocalizations strings, String text, {required bool refName}) =>
      refName ? graphRefNameError(strings, text) : null;

  /// The field changed to [value]; an empty field forgets the replacement note.
  void changed(String value) {
    if (value.isEmpty) {
      replaced = false;
    }
    notifyListeners();
  }

  /// The tag notice (Story 11.30), for the name typed.
  final unsigned = GraphUnsignedNotice();

  /// The field's trimmed text, read afresh on each call.
  String get _typed => text.text.trim();

  /// Hands the trimmed text to [onConfirm] unless it is empty, [unchanged], broken (for a [refName]) or the sheet is
  /// [closing] —
  /// for a tag ([read]) once its notice had its chance to show.
  void confirm({
    required ValueGetter<bool> closing,
    required bool refName,
    required AppLocalizations strings,
    required GraphUnsignedRead? read,
    required ValueChanged<String> onConfirm,
  }) {
    final String text = _typed;
    if (text.isEmpty || closing() || unchanged(text) || error(strings, text, refName: refName) != null) {
      return;
    }
    final bool done = unsigned.confirm(text, read, () {
      // A held confirm drops when the name changed while the read was out.
      if (!closing() && _typed == text) {
        onConfirm(text);
      }
    });
    if (!done) {
      // ↩ unfocused the field; the held confirm keeps it, so the next ↩ confirms.
      focus.requestFocus();
    }
  }

  TextEditingValue _clean(TextEditingValue oldValue, TextEditingValue newValue) {
    final String cleaned = graphCleanRefName(newValue.text);
    if (cleaned == newValue.text) {
      return newValue;
    }
    // Through a notify: a replacement that leaves the text as it was (a space over a selected `_`) fires no onChanged.
    if (!replaced) {
      replaced = true;
      notifyListeners();
    }
    return newValue.copyWith(text: cleaned);
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    unsigned.dispose();
    super.dispose();
  }
}
