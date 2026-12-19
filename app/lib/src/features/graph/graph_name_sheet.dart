// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_backwards_line.dart';
import 'graph_card_menu.dart';
import 'graph_popover_warning.dart';
import 'graph_ref_name.dart';
import 'graph_ref_popover.dart';

/// The name popover (a [GraphRefPopover] beside the card at [anchor], nothing dimmed): the [request]'s title over
/// "on ‹[id]› ‹[subject]›", one mono field focused at open, the live jj command on [id], and the small confirm (disabled
/// while the field is empty); ↩ confirms, Esc or a click outside cancels. A ref name has git's refused characters
/// replaced by `_` with a note, and a broken whole-name rule as the field's error, which disables the confirm and ↩.
/// With [unsigned] (a tag) a valid name that would make unsigned commits immutable gets a warn line; the confirm still
/// sets the tag, but a confirm before the line could show reads first and shows it instead, so the next confirm sets
/// the tag. With [backwards] (Move to…) a revision the bookmark moves back or across to gets the line in the same way.
/// The confirm button is busy while a confirm waits for that read. At another [operationId] the line goes, and jj is
/// asked again.
// WHY: Flutter needs a State for the field's text controller and FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class GraphNameSheet extends StatefulWidget {
  /// The popover of [request] at [anchor].
  const GraphNameSheet({
    required this.request,
    required this.anchor,
    required this.id,
    required this.onConfirm,
    required this.onCancel,
    this.subject,
    this.initialText = '',
    this.unsigned,
    this.backwards,
    this.operationId,
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// Where the popover hangs.
  final GraphRefAnchor anchor;

  /// The subject of the change it acts on, after the id in its head; null for none.
  final String? subject;

  /// The unsigned commits a tag of the typed name would make immutable; null when the sheet sets no tag.
  final GraphUnsignedRead? unsigned;

  /// What the bookmark leaves behind when it moves to the typed revision, as [graphTypedMoveLeavesBehind] answers; null
  /// when the popover moves no bookmark.
  final GraphPopoverRead<bool>? backwards;

  /// The operation the graph shows, which the answers of [unsigned] and [backwards] belong to; null outside the graph.
  final String? operationId;

  /// What the sheet asks for.
  final GraphNameRequest request;

  /// The field's text at open, as if typed (the catalogue's states).
  final String initialText;

  /// The change id the head and the shown command name; null when the sheet names none.
  final ZsChangeId? id;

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
    proposed: widget.request.proposed,
  );
  late final _changes = Listenable.merge(<Listenable>[_sheet, _sheet.unsigned, _sheet.backwards]);

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    // A held confirm outlives its build: it must read the widget that shows when the answer lands.
    builder: (context, _) => _NameSheetBody(sheet: _sheet, config: widget, closing: () => widget.closing),
  );
}

/// The name popover as [sheet] stands: the field, the replacement note and the warn lines.
class _NameSheetBody extends StatelessWidget {
  const _NameSheetBody({required this.sheet, required this.config, required this.closing});

  final _NameSheetController sheet;
  final GraphNameSheet config;

  /// Whether the popover leaves now.
  final ValueGetter<bool> closing;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String text = sheet.text.text.trim();
    final GraphNameRequest request = config.request;
    final bool refName = request.refName;
    final String? error = sheet.error(strings, text, refName: refName);
    final String shown = config.id?.short() ?? '';
    final bool ask = text.isNotEmpty && error == null;
    // A popover that leaves stays as it is: what landed may be its own action.
    final String? at = config.closing ? sheet.askedAt : config.operationId;
    final int? unsigned = sheet.unsigned.answerFor(text, ask ? config.unsigned : null, operationId: at);
    final bool? leavesBehind = sheet.backwards.answerFor(text, ask ? config.backwards : null, operationId: at);
    final TextStyle note = ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim);
    void confirm() => sheet.confirm(
      closing: closing,
      refName: refName,
      strings: strings,
      unsignedRead: config.unsigned,
      backwardsRead: config.backwards,
      onConfirm: config.onConfirm,
    );
    return GraphRefPopover(
      anchor: config.anchor,
      width: GraphRefPopover.nameWidth,
      title: request.title,
      id: config.id,
      subject: config.subject,
      command: text.isEmpty ? _emptyCommand(request, shown) : request.action(text, shown).command,
      confirmLabel: request.confirm,
      onConfirm: text.isEmpty || error != null || sheet.unchanged(text) ? null : confirm,
      busy: sheet.confirming,
      onCancel: config.onCancel,
      initialFocus: sheet.focus,
      closing: config.closing,
      onClosed: config.onClosed,
      identifier: 'name-sheet',
      children: <Widget>[
        _NameField(sheet: sheet, label: request.label, error: error, refName: refName, confirm: confirm),
        if (sheet.replaced && error == null)
          Text(strings.nameSheetReplaced, key: const ValueKey<String>('name-sheet-replaced'), style: note),
        if (unsigned != null)
          _UnsignedLine(
            text: strings.nameSheetUnsigned(unsigned),
            style: note.copyWith(height: 1.4, color: colors.warn),
          ),
        if (leavesBehind != null)
          GraphBackwardsLine(key: ValueKey<String>('name-sheet-backwards-$text'), pushLeavesBehind: leavesBehind),
      ],
    );
  }
}

/// The mono name field, cleaned for a [refName]; ↩ confirms.
class _NameField extends StatelessWidget {
  const _NameField({
    required this.sheet,
    required this.label,
    required this.error,
    required this.refName,
    required this.confirm,
  });

  final _NameSheetController sheet;
  final String label;
  final String? error;
  final bool refName;
  final VoidCallback confirm;

  @override
  Widget build(BuildContext context) => ZsTextField(
    controller: sheet.text,
    focusNode: sheet.focus,
    mono: true,
    label: label,
    placeholder: label,
    identifier: 'name-sheet-field',
    error: error,
    inputFormatters: refName ? <TextInputFormatter>[sheet.clean] : null,
    onChanged: sheet.changed,
    onSubmitted: (_) => confirm(),
  );
}

/// The warn line naming the unsigned commits a tag of the typed name would make immutable.
class _UnsignedLine extends StatelessWidget {
  const _UnsignedLine({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(text, key: const ValueKey<String>('name-sheet-unsigned'), style: style),
  );
}

/// A shell-safe stand-in for the name, so quoting leaves it bare and it can become "…".
const _nameSlot = '__name__';

/// [request]'s command on [id] while the field is empty: "…" where the name goes, so the line never sits blank.
String _emptyCommand(GraphNameRequest request, String id) =>
    request.action(_nameSlot, id).command.replaceAll(_nameSlot, '…'); // l10n-ignore: placeholder in a jj command

/// What the name sheet does beside showing itself: the field's text and focus, the ref-name cleaning, whether
/// characters were replaced, the error and the confirm. It notifies where the sheet used to rebuild.
class _NameSheetController extends ChangeNotifier {
  /// The field starts on [initialText], cleaned when it is a [refName]; while that is empty, on [selectedText] fully
  /// selected, so typing replaces it. A proposed [selectedText] confirms as it stands.
  _NameSheetController({
    required bool refName,
    required String initialText,
    required String selectedText,
    required this._proposed,
  }) : text = ZsTextEditingController(text: refName ? graphCleanRefName(initialText) : initialText),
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
  final bool _proposed;

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'name sheet');

  /// Typing and paste take the same path: every edit is cleaned before it lands.
  late final clean = TextInputFormatter.withFunction(_clean);

  /// The warning of a tag that leaves commits unsigned, for the name typed.
  final unsigned = GraphPopoverWarning<int>();

  /// The warning of a move that leaves commits behind, for the revision typed.
  final backwards = GraphPopoverWarning<bool>();

  /// Whether characters were replaced since the field was last empty (Story 10.46).
  var replaced = false;

  /// Whether a confirm waits for jj's answer.
  bool get confirming => unsigned.confirming || backwards.confirming;

  /// The operation the warnings were last asked at.
  String? get askedAt => unsigned.operationId;

  /// The field's trimmed text, read afresh on each call.
  String get _typed => text.text.trim();

  /// Whether [text] is still the name the field started on: Rename… to the same name, which jj refuses.
  bool unchanged(String text) => !_proposed && _selectedText.isNotEmpty && text == _selectedText;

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

  /// Hands the trimmed text to [onConfirm] unless it is empty, [unchanged], broken (for a [refName]) or the popover is
  /// [closing] — for a tag ([unsignedRead]) and a move ([backwardsRead]) once the warning had its chance to show. A
  /// popover has one of the two at most.
  void confirm({
    required ValueGetter<bool> closing,
    required bool refName,
    required AppLocalizations strings,
    required GraphUnsignedRead? unsignedRead,
    required GraphPopoverRead<bool>? backwardsRead,
    required ValueChanged<String> onConfirm,
  }) {
    final String text = _typed;
    if (text.isEmpty || closing() || unchanged(text) || error(strings, text, refName: refName) != null) {
      return;
    }
    void proceed() {
      // A held confirm drops when the name changed while the read was out.
      if (!closing() && _typed == text) {
        onConfirm(text);
      }
    }

    final bool done = backwardsRead == null
        ? unsigned.confirm(text, unsignedRead, proceed)
        : backwards.confirm(text, backwardsRead, proceed);
    if (!done) {
      // ↩ unfocused the field; the held confirm keeps it, so the next ↩ confirms.
      focus.requestFocus();
    }
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    unsigned.dispose();
    backwards.dispose();
    super.dispose();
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
}
