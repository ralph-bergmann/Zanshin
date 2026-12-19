// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../../l10n/strings.dart';
import '../../../links.dart' show OpenUrl, jjDocumentationUrl;
import '../../window/app_windows.dart';
import '../active_graph.dart' show ActiveGraph, GraphMenuBinding;
import '../graph_actions.dart' show jjLogCommand;
import '../graph_search_controller.dart';
import '../graph_shown_view.dart';
import '../graph_view_model.dart';
import 'revset_config_expression.dart';
import 'revset_configs_draft.dart';

part 'revset_configs_window.factory.dart';

final _log = Logger('zanshin.graph.configurations');

TextStyle _sans(double size, {double height = 1.3, bool medium = false}) => ZsType.body.copyWith(
  fontSize: size,
  height: height,
  fontWeight: medium ? FontWeight.w500 : null,
  fontVariations: medium ? const <FontVariation>[FontVariation.weight(500)] : null,
);

TextStyle _mono(double size, {double height = 1.3}) => ZsType.id.copyWith(fontSize: size, height: height);

/// jj's revset reference at the pinned jj-lib version, beside Help's documentation.
final Uri revsetReferenceUrl = jjDocumentationUrl.resolve('revsets/'); // l10n-ignore: a URL path

/// The jj log Configurations window (Story 10.22; DS components/search/RevsetDialog.{jsx,prompt.md}, search.css:111-203):
/// the list (Built-in `jj log` and `all()`, the custom configurations), the editor of the selected entry (name, the
/// Default configuration switch, the rules), the command preview with its count, and the footer (Revset reference,
/// Cancel, Apply, OK).
///
/// - **Which project:** count, `mine()`'s email, Apply and OK go through the project window's graph in [graph] (the
///   menu bar's binding), so they follow a project switch; without one the preview shows no count and Apply / OK only
///   save.
/// - **Saving** writes [settings]' `graph` (the configurations and the default search, global) — never jj config. Apply
///   saves (the search redraws a shown entry whose expression changed); OK saves and shows the selected entry in one
///   request, then closes.
/// - **Leaving:** Esc, ⌘W and the red button ([AppWindows.setCloseHandler]) cancel, asking "Discard your edits?"
///   first while the draft is dirty; while dirty the window also guards closing the project, switching it, closing the
///   Projects window when the app ends with it, and quitting ([AppWindows.addCloseGuard]) and shows unsaved edits
///   ([AppWindows.setEdited]). ↩ outside a text field = OK, a focused Cancel or Apply included (OK is the default
///   button); Space presses the focused control.
// WHY: Flutter needs a State for the name and rule fields' text controllers, the name field's and the window's
// FocusNodes and the editor's ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class RevsetConfigsWindow extends StatefulWidget {
  /// The window [windowKey] (default [revsetConfigsWindowKey]) of [windows] over [settings] and the project window's
  /// [graph].
  @assistedInject
  const RevsetConfigsWindow({
    required this.settings,
    required this.graph,
    required this.windows,
    required this.openUrl,
    @assisted String? windowKey,
    @assisted super.key,
  }) : windowKey = windowKey ?? revsetConfigsWindowKey;

  /// The list's width (DS search.css:120).
  static const double listWidth = 240;

  /// The settings the configurations live in.
  final SettingsStore settings;

  /// The project window's graph, which holds no binding without an open project.
  final ActiveGraph graph;

  /// The app's windows: the close handler, the close guard, closing and bringing this window forward.
  final AppWindows windows;

  /// This window's key in [windows].
  final String windowKey;

  /// Opens the revset reference in the browser.
  final OpenUrl openUrl;

  @override
  State<RevsetConfigsWindow> createState() => RevsetConfigsWindowState();
}

/// One "Discard your edits?" question: [result] completes once its sheet has gone, true for Discard.
class _Discard {
  final result = Completer<bool>();
  var closing = false;
  var confirmed = false;
}

/// The window's state; [draft] is open for the catalogue and tests, and its `_controller` holds Apply, OK and Cancel.
class RevsetConfigsWindowState extends State<RevsetConfigsWindow> {
  /// The window's logic and the objects its fields need, which live and die with this state.
  late final _controller = RevsetConfigsWindowController._(
    settings: widget.settings,
    graph: widget.graph,
    windows: widget.windows,
    windowKey: widget.windowKey,
  );

  /// The configurations being edited.
  @visibleForTesting
  RevsetConfigsDraft get draft => _controller.draft;

  @override
  void initState() {
    super.initState();
    _controller._attach();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => _Window(controller: _controller, openUrl: widget.openUrl),
  );
}

/// The jj log Configurations window's logic: the draft, the fields that follow it, the project window's graph it
/// counts at, the close guard, the "Discard your edits?" question and the copied note. It is built with the window's
/// settings, graph, windows and key, and notifies where the window used to rebuild. [apply], [ok] and [cancel] are the
/// footer's Apply, OK and Cancel.
class RevsetConfigsWindowController extends ChangeNotifier {
  RevsetConfigsWindowController._({
    required this._settings,
    required this._graph,
    required this._windows,
    required this._windowKey,
  });

  static bool get _inTextField =>
      FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;

  final SettingsStore _settings;
  final ActiveGraph _graph;
  final AppWindows _windows;
  final String _windowKey;

  /// The configurations being edited.
  late final RevsetConfigsDraft draft;
  final _name = ZsTextEditingController();
  final _nameFocus = FocusNode(debugLabel: 'configuration name');
  final _root = FocusNode(debugLabel: 'jj log Configurations');
  final _editorScroll = ScrollController();
  var _values = <ZsTextEditingController>[];
  ({String? id, int rules}) _valuesOf = (id: null, rules: -1);
  _Discard? _asking;
  VoidCallback? _removeGuard;
  GraphMenuBinding? _bound;
  Timer? _copiedTimer;

  /// The command that Copy copied, while its note shows; another command in the preview shows no note.
  String? _copied;

  /// The entry that takes the window's first focus (the selection it opened with; DS: focus starts there).
  String? _initialFocus;

  // A listener, a post-frame callback or the copied timer may still run after the controller is disposed.
  var _disposed = false;

  GraphSearchController? get _search => _bound?.search;

  GraphViewModel? get _model => _bound?.model;

  @override
  void dispose() {
    _disposed = true;
    _graph.removeListener(_graphChanged);
    _unbind();
    _windows.setCloseHandler(_windowKey, null);
    _removeGuard?.call();
    if (_asking case _Discard(:final result) when !result.isCompleted) {
      result.complete(true);
    }
    _copiedTimer?.cancel();
    draft.dispose();
    _name.dispose();
    _nameFocus.dispose();
    _root.dispose();
    _editorScroll.dispose();
    for (final ZsTextEditingController c in _values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Apply: saves; the search redraws what it shows when its expression changed.
  void apply() {
    if (draft.dirty) {
      _save();
    }
  }

  /// OK: saves, shows the selected entry (the default as the default search) and closes.
  void ok() {
    final String? selected = draft.selected;
    final GraphShownView view = selected == null || selected == draft.home
        ? GraphShownView.defaultSearch
        : switch (selected) {
            revsetDefaultLog => const GraphLogView(),
            revsetDefaultAll => const GraphAllView(),
            _ => GraphConfigView(selected),
          };
    if (_search case final GraphSearchController search) {
      search.showSaving(view, _save);
    } else {
      _save();
    }
    _windows.close(_windowKey);
  }

  /// Cancel (Esc, ⌘W, the red button): closes, asking first while the draft is dirty.
  Future<void> cancel() async {
    if (draft.dirty && !await _ask()) {
      return;
    }
    _windows.close(_windowKey);
  }

  void _attach() {
    _bind();
    draft = RevsetConfigsDraft(_settings.value.graph, selected: _shownEntry())..addListener(_draftChanged);
    _initialFocus = draft.selected;
    _syncFields();
    _graph.addListener(_graphChanged);
    _windows.setCloseHandler(_windowKey, () async => cancel());
  }

  void _bind() {
    _bound = _graph.value;
    _bound?.search
      ?..addListener(_rebuild)
      ..selectConfiguration = _select;
    _bound?.model.addListener(_modelChanged);
    _modelChanged();
  }

  void _unbind() {
    final GraphSearchController? search = _search;
    search?.removeListener(_rebuild);
    if (search?.selectConfiguration == _select) {
      search?.selectConfiguration = null;
    }
    _bound?.model.removeListener(_modelChanged);
    _bound = null;
  }

  // A method, not `draft.select`: the first [_bind] runs before there is a draft.
  void _select(String id) => draft.select(id);

  /// A layout landed: `user.email` is read once per operation (the search guards it), and the preview counts at it.
  void _modelChanged() {
    if (_bound?.search case final GraphSearchController search) {
      unawaited(search.prepare());
    }
    _rebuild();
  }

  void _graphChanged() {
    _unbind();
    _bind();
    _rebuild();
  }

  void _rebuild() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// The entry the graph shows, for the first selection; null for a filter (the default is selected then).
  String? _shownEntry() {
    final GraphSearchController? search = _search;
    return switch (search?.view) {
      GraphDefaultSearch() => search!.defaultSearch,
      GraphLogView() => revsetDefaultLog,
      GraphAllView() => revsetDefaultAll,
      GraphConfigView(:final String id) => id,
      _ => null,
    };
  }

  void _draftChanged() {
    final bool dirty = draft.dirty;
    if (dirty && _removeGuard == null) {
      _removeGuard = _windows.addCloseGuard(_guard, window: _windowKey);
    } else if (!dirty) {
      _removeGuard?.call();
      _removeGuard = null;
    }
    _windows.setEdited(_windowKey, edited: dirty);
    _syncFields();
    _rebuild();
  }

  /// The name field and the value fields follow the selection; an edit in them is the draft's already.
  void _syncFields() {
    final RevsetConfiguration? current = draft.current;
    if (current != null && _name.text != current.name) {
      _name.text = current.name;
    }
    final ({String? id, int rules}) of = (id: current?.id, rules: current?.rules.length ?? -1);
    if (of != _valuesOf) {
      for (final ZsTextEditingController c in _values) {
        c.dispose();
      }
      _values = <ZsTextEditingController>[
        for (final RevsetRule r in current?.rules ?? const <RevsetRule>[]) ZsTextEditingController(text: r.value),
      ];
      _valuesOf = of;
    }
    // A function round trip or a reset changes a value without the field typing it.
    final List<RevsetRule> rules = current?.rules ?? const <RevsetRule>[];
    for (var i = 0; i < _values.length && i < rules.length; i++) {
      if (_values[i].text != rules[i].value) {
        _values[i].text = rules[i].value;
      }
    }
  }

  /// Adds a configuration named [newName] and puts the focus in its name field, the name selected.
  void _add(String newName) {
    draft.add(newName);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        _nameFocus.requestFocus();
        _name.selection = TextSelection(baseOffset: 0, extentOffset: _name.text.length);
      }
    });
  }

  /// Duplicates the selected configuration, named after [name] in [s].
  void _duplicate(String name, AppLocalizations s) {
    draft.duplicate(s.revsetConfigsCopyName(name.isEmpty ? s.revsetConfigsUnnamed : name));
  }

  void _save() {
    final GraphSettings saved = draft.applyTo(_settings.value.graph);
    unawaited(
      _settings
          .update((s) => s.copyWith(graph: draft.applyTo(s.graph)))
          .catchError(
            (Object error, StackTrace stack) => _log.warning('saving the configurations failed', error, stack),
          ),
    );
    draft.saved(saved);
  }

  /// The close guard while dirty: the window comes forward and asks; Discard drops the edits and lets the close on.
  Future<bool> _guard() async {
    _windows.activate(_windowKey);
    return _ask();
  }

  /// Shows "Discard your edits?" (or joins the one showing); true once Discard dropped the edits.
  Future<bool> _ask() {
    final _Discard asking = _asking ??= _Discard();
    _rebuild();
    return asking.result.future;
  }

  void _answered(_Discard asking, {required bool discard}) {
    asking
      ..confirmed = discard
      ..closing = true;
    notifyListeners();
  }

  void _askClosed(_Discard asking) {
    if (identical(_asking, asking)) {
      _asking = null;
      notifyListeners();
    }
    if (asking.confirmed) {
      draft.reset(_settings.value.graph);
    }
    final Completer<bool> result = asking.result;
    if (!result.isCompleted) {
      result.complete(asking.confirmed);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_asking != null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      unawaited(cancel());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// ↩ wherever the focus is, a focused Cancel or Apply included: OK, but not from a text field or while the window asks.
  void _default() {
    if (_asking == null && !_inTextField) {
      ok();
    }
  }

  /// The selected entry's command and the expression its count asks for (null: none to count).
  ({String command, String? expression, ({String text, List<({int start, int end})?> ranges})? built}) _preview() {
    final String? selected = draft.selected;
    if (draft.current case final RevsetConfiguration c) {
      final ({List<({int end, int start})?> ranges, String text}) built = revsetConfigExpression(c);
      return (command: jjLogCommand(built.text), expression: built.text, built: built);
    }
    return switch (selected) {
      revsetDefaultLog => (command: 'jj log', expression: _model?.logDefaults?.log, built: null), // l10n-ignore: jj
      revsetDefaultAll => (
        command: jjLogCommand(GraphAllView.expression),
        expression: GraphAllView.expression,
        built: null,
      ),
      _ => (command: '', expression: null, built: null),
    };
  }

  /// Copies [command] and shows the copied note for [copiedFor].
  void _copy(String command, Duration copiedFor) {
    unawaited(Clipboard.setData(ClipboardData(text: command)));
    _copiedTimer?.cancel();
    _copied = command;
    notifyListeners();
    _copiedTimer = Timer(copiedFor, () {
      if (!_disposed) {
        _copied = null;
        notifyListeners();
      }
    });
  }
}

/// The window's content: the list beside the editor over the footer, and the "Discard your edits?" sheet while it asks.
/// It asks the search for the preview's count and marks the rule (and the span in a raw rule's field) the count's
/// error points at.
class _Window extends StatelessWidget {
  const _Window({required this.controller, required this.openUrl});

  final RevsetConfigsWindowController controller;
  final OpenUrl openUrl;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final RevsetConfigsDraft draft = controller.draft;
    final ({({List<({int end, int start})?> ranges, String text})? built, String command, String? expression}) preview =
        controller._preview();
    final String? expression = preview.expression;
    final GraphSearchController? search = controller._search;
    RevsetCount? count;
    if (search != null && expression != null) {
      search.wantCounts(<String>[expression]);
      count = search.countOf(expression);
    }
    final ZanshinFfiException? error = count?.error;
    final RevsetSpan? span = error?.revsetError?.span;
    final List<RevsetRule>? rules = draft.current?.rules;
    final int? marked = _markedRule(preview.built, error, span, rules);
    final _Discard? asking = controller._asking;
    return Semantics(
      identifier: 'revset-configs-window',
      container: true,
      explicitChildNodes: true,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: _WindowFrame(
              controller: controller,
              openUrl: openUrl,
              command: preview.command,
              count: count,
              marked: marked,
              fieldSpan: _markedFieldSpan(preview.built, marked, span, rules),
            ),
          ),
          if (asking != null)
            Positioned.fill(
              child: ZsConfirmDialog(
                title: s.revsetConfigsDiscardTitle,
                confirmLabel: s.revsetConfigsDiscard,
                body: Text(s.revsetConfigsDiscardBody),
                closing: asking.closing,
                onConfirm: () => controller._answered(asking, discard: true),
                onCancel: () => controller._answered(asking, discard: false),
                onClosed: () => controller._askClosed(asking),
                identifier: 'revset-configs-discard',
              ),
            ),
        ],
      ),
    );
  }
}

/// The rule whose term holds the count [error]'s [span] in the [built] expression. A spanless error (every resolution
/// error) goes to the raw rule naming its symbol, else to the only raw rule.
int? _markedRule(
  ({String text, List<({int start, int end})?> ranges})? built,
  ZanshinFfiException? error,
  RevsetSpan? span,
  List<RevsetRule>? rules,
) {
  int? marked;
  if (built case (:final String text, :final List<({int start, int end})?> ranges) when span != null) {
    marked = _ruleAtSpan(text, ranges, span);
  }
  if (built case (:final List<({int start, int end})?> ranges, text: _)
      when marked == null && error != null && span == null && rules != null) {
    marked = _rawRuleNaming(ranges, rules, error);
  }
  return marked;
}

/// The index of the term in [ranges] of [text] that holds [span], or null.
int? _ruleAtSpan(String text, List<({int start, int end})?> ranges, RevsetSpan span) {
  final (:int start, :int end) = revsetSpanUtf16(text, span);
  final int stop = math.max(end, start + 1);
  for (var i = 0; i < ranges.length; i++) {
    final ({int start, int end})? r = ranges[i];
    // A position at the very end of the text (an end-of-input parse error) belongs to the term ending there.
    if (r != null && r.start < stop && (start < r.end || (start == text.length && r.end == text.length))) {
      return i;
    }
  }
  return null;
}

/// The raw rule in [rules] whose value names [error]'s symbol, else the only raw rule, else null.
int? _rawRuleNaming(List<({int start, int end})?> ranges, List<RevsetRule> rules, ZanshinFfiException error) {
  final raw = <int>[
    for (var i = 0; i < rules.length && i < ranges.length; i++)
      if (ranges[i] != null && rules[i].fn == RevsetRuleFunction.revset) i,
  ];
  final String? symbol = error.revsetError?.symbol;
  final int? marked = symbol == null ? null : raw.where((i) => rules[i].value.contains(symbol)).firstOrNull;
  return marked ?? (raw.length == 1 ? raw.single : null);
}

/// The [span] in the field of the raw rule [marked], in its own text: the term is the value, maybe grouped or negated.
TextRange? _markedFieldSpan(
  ({String text, List<({int start, int end})?> ranges})? built,
  int? marked,
  RevsetSpan? span,
  List<RevsetRule>? rules,
) {
  if (built case (:final String text, :final List<({int start, int end})?> ranges)
      when marked != null && span != null && rules != null && rules[marked].fn == RevsetRuleFunction.revset) {
    final ({int start, int end})? r = ranges[marked];
    final String value = rules[marked].value;
    final int index = r == null ? -1 : text.substring(r.start, r.end).indexOf(value);
    final int at = r == null ? 0 : r.start + index;
    final (:int start, :int end) = revsetSpanUtf16(text, span);
    return _valueSpan(start: start, end: end, at: at, index: index, value: value);
  }
  return null;
}

/// The span [start]..[end] of the expression inside [value], which starts at [at] ([index] in its term, -1 when the
/// term doesn't hold it); null unless the span lies on the value's own text (a position may sit at its end).
TextRange? _valueSpan({
  required int start,
  required int end,
  required int at,
  required int index,
  required String value,
}) {
  final bool inside = start == end ? start >= at && start <= at + value.length : start < at + value.length && end > at;
  if (value.isNotEmpty && index >= 0 && inside) {
    int from = (start - at).clamp(0, value.length);
    int to = (end - at).clamp(from, value.length);
    if (to == from) {
      // A position (an end-of-input error) marks the char at it, or the last one.
      from = math.min(from, value.length - 1);
      to = from + 1;
    }
    return TextRange(start: from, end: to);
  }
  return null;
}

/// The window's frame, which takes its keys: the list beside the editor over the footer.
class _WindowFrame extends StatelessWidget {
  const _WindowFrame({
    required this.controller,
    required this.openUrl,
    required this.command,
    required this.count,
    required this.marked,
    required this.fieldSpan,
  });

  final RevsetConfigsWindowController controller;
  final OpenUrl openUrl;
  final String command;
  final RevsetCount? count;
  final int? marked;
  final TextRange? fieldSpan;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    // The scope lies around the window's own focus, so ↩ runs OK while the window itself holds the focus too.
    return ZsDefaultButtonScope(
      onDefault: controller._default,
      child: Focus(
        focusNode: controller._root,
        onKeyEvent: controller._onKey,
        child: ZsWindowScaffold(
          title: s.revsetConfigsTitle,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(right: BorderSide(color: colors.flBorder)),
                      ),
                      child: SizedBox(
                        width: RevsetConfigsWindow.listWidth,
                        child: _List(controller: controller),
                      ),
                    ),
                    Expanded(
                      child: _Editor(
                        controller: controller,
                        command: command,
                        count: count,
                        marked: marked,
                        fieldSpan: fieldSpan,
                      ),
                    ),
                  ],
                ),
              ),
              _Footer(controller: controller, openUrl: openUrl),
            ],
          ),
        ),
      ),
    );
  }
}

/// The list: its toolbar (Add, Remove, Duplicate, Move up, Move down) over the built-in and the custom entries.
class _List extends StatelessWidget {
  const _List({required this.controller});

  final RevsetConfigsWindowController controller;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.flBorder)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: _ListToolbar(controller: controller),
          ),
        ),
        Expanded(child: _ListEntries(controller: controller)),
      ],
    );
  }
}

/// The list's toolbar buttons: Add, Remove, Duplicate, Move up, Move down.
class _ListToolbar extends StatelessWidget {
  const _ListToolbar({required this.controller});

  final RevsetConfigsWindowController controller;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final RevsetConfigsDraft draft = controller.draft;
    final int index = draft.currentIndex;
    final List<RevsetConfiguration> configs = draft.configs;
    return Row(
      spacing: 2,
      children: <Widget>[
        ZsIconButton(
          icon: ZI.plus,
          label: s.revsetConfigsAdd,
          size: ZsIconButtonSize.sm,
          onPressed: () => controller._add(s.revsetConfigsNewName),
          identifier: 'revset-configs-add',
        ),
        ZsIconButton(
          icon: ZI.minus,
          label: s.revsetConfigsRemove,
          size: ZsIconButtonSize.sm,
          onPressed: index < 0 ? null : draft.remove,
          identifier: 'revset-configs-remove',
        ),
        ZsIconButton(
          icon: ZI.copy,
          label: s.revsetConfigsDuplicate,
          size: ZsIconButtonSize.sm,
          onPressed: index < 0 ? null : () => controller._duplicate(configs[index].name, s),
          identifier: 'revset-configs-duplicate',
        ),
        const _ToolbarDivider(),
        ZsIconButton(
          icon: ZI.chevronUp,
          label: s.revsetConfigsMoveUp,
          size: ZsIconButtonSize.sm,
          onPressed: index <= 0 ? null : () => draft.move(-1),
          identifier: 'revset-configs-up',
        ),
        ZsIconButton(
          icon: ZI.chevronDown,
          label: s.revsetConfigsMoveDown,
          size: ZsIconButtonSize.sm,
          onPressed: index < 0 || index >= configs.length - 1 ? null : () => draft.move(1),
          identifier: 'revset-configs-down',
        ),
      ],
    );
  }
}

/// The 1 px rule between the toolbar's edit and move buttons.
class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(width: 1, height: 16, child: ColoredBox(color: colors.flBorder)),
    );
  }
}

/// The list's entries: the built-in ones, then the custom ones (or an Add button while there are none).
class _ListEntries extends StatelessWidget {
  const _ListEntries({required this.controller});

  final RevsetConfigsWindowController controller;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final RevsetConfigsDraft draft = controller.draft;
    final String? initialFocus = controller._initialFocus;
    final List<RevsetConfiguration> configs = draft.configs;
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
      children: <Widget>[
        _Section(s.revsetConfigsBuiltIn),
        _ListItem(
          on: draft.selected == revsetDefaultLog,
          onPressed: () => draft.select(revsetDefaultLog),
          identifier: 'revset-configs-item-log',
          autofocus: initialFocus == revsetDefaultLog,
          name: const _Code('jj log', builtIn: true), // l10n-ignore: jj command
          tag: _HomeTag(on: draft.home == revsetDefaultLog),
        ),
        _ListItem(
          on: draft.selected == revsetDefaultAll,
          onPressed: () => draft.select(revsetDefaultAll),
          identifier: 'revset-configs-item-all',
          autofocus: initialFocus == revsetDefaultAll,
          name: _Code(jjLogCommand(GraphAllView.expression), builtIn: true),
          tag: _HomeTag(on: draft.home == revsetDefaultAll),
        ),
        _Section(s.revsetConfigsCustom),
        for (final RevsetConfiguration c in configs) _ConfigItem(draft: draft, config: c, initialFocus: initialFocus),
        if (configs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ZsButton(
                label: s.revsetConfigsAdd,
                icon: ZI.plus,
                variant: ZsButtonVariant.ghost,
                onPressed: () => controller._add(s.revsetConfigsNewName),
                identifier: 'revset-configs-list-add',
              ),
            ),
          ),
      ],
    );
  }
}

/// The list entry of the custom configuration [config]: its name over its expression; [initialFocus] is the entry
/// that takes the window's first focus.
class _ConfigItem extends StatelessWidget {
  const _ConfigItem({required this.draft, required this.config, required this.initialFocus});

  final RevsetConfigsDraft draft;
  final RevsetConfiguration config;
  final String? initialFocus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final RevsetConfiguration c = config;
    return _ListItem(
      on: draft.selected == c.id,
      onPressed: () => draft.select(c.id),
      identifier: 'revset-configs-item-${c.id}',
      autofocus: initialFocus == c.id,
      name: Text(
        c.name.isEmpty ? s.revsetConfigsUnnamed : c.name,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: _sans(ZsType.fsBase).copyWith(color: colors.text),
      ),
      tag: _HomeTag(on: draft.home == c.id),
      detail: Text(
        revsetConfigText(c),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: _mono(ZsType.fsSm).copyWith(color: colors.textDim),
      ),
    );
  }
}

/// A built-in entry's command in the list, in mono; [builtIn] draws it a step larger.
class _Code extends StatelessWidget {
  const _Code(this.text, {this.builtIn = false});

  final String text;
  final bool builtIn;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: _mono(builtIn ? ZsType.fsMd : ZsType.fsSm).copyWith(color: colors.textMuted),
    );
  }
}

/// The editor of the selected entry: its name, the Default configuration switch, the rules of a custom one and the
/// command preview with [count]; [marked] is the rule the count's error points at and [fieldSpan] the span in its
/// field.
class _Editor extends StatelessWidget {
  const _Editor({
    required this.controller,
    required this.command,
    required this.count,
    required this.marked,
    required this.fieldSpan,
  });

  final RevsetConfigsWindowController controller;
  final String command;
  final RevsetCount? count;
  final int? marked;
  final TextRange? fieldSpan;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final RevsetConfigsDraft draft = controller.draft;
    final String? selected = draft.selected;
    final RevsetConfiguration? current = draft.current;
    if (selected == null) {
      return _EditorEmpty(controller: controller);
    }
    final TextStyle label = _sans(ZsType.fsMd).copyWith(color: colors.textMuted);
    return ZsScrollArea(
      controller: controller._editorScroll,
      child: SingleChildScrollView(
        controller: controller._editorScroll,
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 22,
          children: <Widget>[
            _NameRow(controller: controller, selected: selected, custom: current != null, label: label),
            _HomeRow(draft: draft),
            if (current != null)
              _Filters(
                controller: controller,
                current: current,
                marked: marked,
                fieldSpan: fieldSpan,
                error: count?.error,
              ),
            _PreviewBlock(controller: controller, command: command, count: count, label: label),
          ],
        ),
      ),
    );
  }
}

/// The editor while nothing is selected: the hint and an Add button.
class _EditorEmpty extends StatelessWidget {
  const _EditorEmpty({required this.controller});

  final RevsetConfigsWindowController controller;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: <Widget>[
          Text(s.revsetConfigsEmpty, style: _sans(ZsType.fsBase).copyWith(color: colors.textDim)),
          ZsButton(
            label: s.revsetConfigsAdd,
            icon: ZI.plus,
            size: ZsButtonSize.md,
            onPressed: () => controller._add(s.revsetConfigsNewName),
            identifier: 'revset-configs-empty-add',
          ),
        ],
      ),
    );
  }
}

/// The editor's Name row: the name field of a [custom] configuration, else the built-in entry [selected]'s name;
/// [label] is the editor's label style.
class _NameRow extends StatelessWidget {
  const _NameRow({required this.controller, required this.selected, required this.custom, required this.label});

  final RevsetConfigsWindowController controller;
  final String selected;
  final bool custom;
  final TextStyle label;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final RevsetConfigsDraft draft = controller.draft;
    return Row(
      spacing: 12,
      children: <Widget>[
        Text(s.revsetConfigsName, style: label),
        Expanded(
          child: custom
              ? ZsTextField(
                  controller: controller._name,
                  focusNode: controller._nameFocus,
                  size: ZsTextFieldSize.md,
                  label: s.revsetConfigsName,
                  onChanged: (name) => draft.edit((c) => c.copyWith(name: name)),
                  identifier: 'revset-configs-name',
                )
              : _BuiltInName(selected),
        ),
      ],
    );
  }
}

/// A built-in entry's name in the editor: its command beside what it shows.
class _BuiltInName extends StatelessWidget {
  const _BuiltInName(this.selected);

  final String selected;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final log = selected == revsetDefaultLog;
    return Row(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        Text(
          log ? 'jj log' : jjLogCommand(GraphAllView.expression), // l10n-ignore: jj command
          style: _mono(ZsType.fsBase).copyWith(color: colors.text),
        ),
        Expanded(
          child: Text(
            s.revsetConfigsBuiltInDetail(log ? s.graphSearchLogDetail : s.graphSearchAllDetail),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: _sans(ZsType.fsMd).copyWith(color: colors.textDim),
          ),
        ),
      ],
    );
  }
}

/// The Default configuration row: its hint and the switch that makes the selected entry the default.
class _HomeRow extends StatelessWidget {
  const _HomeRow({required this.draft});

  final RevsetConfigsDraft draft;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final bool locked = draft.homeLocked;
    final isHome = draft.selected == draft.home;
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.flHover, borderRadius: BorderRadius.circular(metrics.radiusWell)),
      // `.zs-rsd-opt` at the density (DS density.css .zs-rsd-opt).
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 46 + metrics.rowStep),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8 + metrics.rowStep / 2),
          child: Row(
            spacing: 16,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text(
                      s.revsetConfigsDefaultSearch,
                      style: _sans(ZsType.fsBase).copyWith(color: colors.text),
                    ),
                    Text(
                      locked ? s.revsetConfigsDefaultLockedHint : s.revsetConfigsDefaultHint,
                      style: _sans(ZsType.fsId, height: 1.4).copyWith(color: colors.textDim),
                    ),
                  ],
                ),
              ),
              ZsSwitch(
                value: isHome,
                label: s.revsetConfigsDefaultSearch,
                onChanged: locked ? null : (on) => draft.setHome(on: on),
                identifier: 'revset-configs-default',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rules of the custom configuration [current]: Match all / any, the rules (rule [marked] with the count's
/// [error] and the [fieldSpan] in its field), and a chip per function that adds a rule.
class _Filters extends StatelessWidget {
  const _Filters({
    required this.controller,
    required this.current,
    required this.marked,
    required this.fieldSpan,
    required this.error,
  });

  final RevsetConfigsWindowController controller;
  final RevsetConfiguration current;
  final int? marked;
  final TextRange? fieldSpan;
  final ZanshinFfiException? error;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final RevsetConfigsDraft draft = controller.draft;
    final List<RevsetRule> rules = current.rules;
    final TextStyle sansMd = _sans(ZsType.fsMd);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: <Widget>[
        _FiltersHeader(draft: draft, current: current),
        if (rules.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              s.revsetConfigsNoFilters(GraphAllView.expression),
              style: sansMd.copyWith(color: colors.textDim),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: <Widget>[
              for (var i = 0; i < rules.length; i++)
                _Rule(
                  controller: controller,
                  index: i,
                  rule: rules[i],
                  marked: marked == i,
                  error: marked == i ? error : null,
                  errorSpan: marked == i ? fieldSpan : null,
                ),
            ],
          ),
        _AddRuleChips(draft: draft),
      ],
    );
  }
}

/// The rules' heading, with Match all / any while [current] has more than one rule.
class _FiltersHeader extends StatelessWidget {
  const _FiltersHeader({required this.draft, required this.current});

  final RevsetConfigsDraft draft;
  final RevsetConfiguration current;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 26),
      child: Row(
        spacing: 12,
        children: <Widget>[
          Expanded(
            child: Text(
              s.revsetConfigsFilters,
              style: _sans(ZsType.fsMd).copyWith(color: colors.textMuted),
            ),
          ),
          if (current.rules.length > 1)
            ZsSegmented<RevsetCombine>(
              label: s.revsetConfigsCombine,
              size: ZsSegmentedSize.sm,
              value: current.op,
              segments: <ZsSegment<RevsetCombine>>[
                ZsSegment<RevsetCombine>(value: RevsetCombine.and, label: s.revsetConfigsMatchAll),
                ZsSegment<RevsetCombine>(value: RevsetCombine.or, label: s.revsetConfigsMatchAny),
              ],
              onChanged: (op) => draft.edit((c) => c.copyWith(op: op)),
              identifier: 'revset-configs-combine',
            ),
        ],
      ),
    );
  }
}

/// A chip per rule function that adds a rule of it.
class _AddRuleChips extends StatelessWidget {
  const _AddRuleChips({required this.draft});

  final RevsetConfigsDraft draft;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final RevsetRuleFunction fn in RevsetRuleFunction.values)
          ZsTooltip(
            message: s.revsetConfigsHint(fn.name),
            child: ZsChip(
              label: fn.name,
              kind: ZsChipKind.add,
              mono: true,
              onPressed: () => draft.addRule(fn),
              identifier: 'revset-configs-add-${fn.name}',
            ),
          ),
      ],
    );
  }
}

/// Rule [index] of the selected configuration: not, function, the match mode and value (or `mine()`'s email), case,
/// remove. A [marked] raw rule shows the count's [error] in its field, with [errorSpan] marked.
class _Rule extends StatelessWidget {
  const _Rule({
    required this.controller,
    required this.index,
    required this.rule,
    required this.marked,
    this.error,
    this.errorSpan,
  });

  static const _textModes = <RevsetRuleMode>[
    RevsetRuleMode.substring,
    RevsetRuleMode.exact,
    RevsetRuleMode.glob,
    RevsetRuleMode.regex,
  ];

  static const _pathModes = <RevsetRuleMode>[RevsetRuleMode.prefix, RevsetRuleMode.file, RevsetRuleMode.glob];

  final RevsetConfigsWindowController controller;
  final int index;
  final RevsetRule rule;
  final bool marked;
  final ZanshinFfiException? error;
  final TextRange? errorSpan;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final RevsetConfigsDraft draft = controller.draft;
    final int i = index;
    final ZanshinFfiException? error = this.error;
    final raw = rule.fn == RevsetRuleFunction.revset;
    final String hint = s.revsetConfigsHint(rule.fn.name);
    // A raw rule shows jj's one-line message and its similar names; a structured rule is only marked (Story 10.22).
    final List<String> candidates = error?.revsetError?.candidates ?? const <String>[];
    final String? errorText = !marked
        ? null
        : !raw || error == null
        ? ''
        : <String>[
            _countError(error),
            if (candidates.isNotEmpty)
              s.revsetConfigsDidYouMean(candidates.map((c) => '`$c`').join(', ')), // l10n-ignore: jj's quoting
          ].join('\n');
    return Semantics(
      identifier: 'revset-configs-rule-$i',
      container: true,
      child: Row(
        spacing: 6,
        children: <Widget>[
          _NotChip(draft: draft, index: i, rule: rule),
          _FunctionSelect(draft: draft, index: i, rule: rule, hint: hint),
          Expanded(
            child: rule.fn == RevsetRuleFunction.mine
                ? _MineValue(email: controller._search?.userEmail, marked: marked)
                : _MatchValue(
                    controller: controller,
                    index: i,
                    rule: rule,
                    hint: hint,
                    errorText: errorText,
                    errorSpan: errorSpan,
                  ),
          ),
          ZsIconButton(
            icon: ZI.close,
            label: s.revsetConfigsRemoveFilter,
            size: ZsIconButtonSize.sm,
            onPressed: () => draft.removeRule(i),
            identifier: 'revset-configs-rule-$i-remove',
          ),
        ],
      ),
    );
  }
}

/// The text of a count's [error]: jj's one-line message, else its context, with a diagram in words, because neither the
/// field nor the preview can scroll it.
String _countError(ZanshinFfiException error) =>
    error.revsetError?.message ?? JjMessage(error.context ?? error.code).spoken;

/// Rule [index]'s not chip: `~ not` while [rule] is negated, else `is`.
class _NotChip extends StatelessWidget {
  const _NotChip({required this.draft, required this.index, required this.rule});

  final RevsetConfigsDraft draft;
  final int index;
  final RevsetRule rule;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final int i = index;
    // The DS's 52 px column as a minimum: "~ not" may be wider in some fonts.
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 52),
      child: ZsTooltip(
        message: rule.not ? s.revsetConfigsNotOnTooltip : s.revsetConfigsNotOffTooltip,
        child: ZsChip(
          label: rule.not ? s.revsetConfigsNot : s.revsetConfigsIs,
          kind: ZsChipKind.not,
          mono: true,
          on: rule.not,
          onChanged: (not) => draft.setRule(i, rule.copyWith(not: not)),
          identifier: 'revset-configs-rule-$i-not',
        ),
      ),
    );
  }
}

/// Rule [index]'s function select, with the function's [hint] as its tooltip.
class _FunctionSelect extends StatelessWidget {
  const _FunctionSelect({required this.draft, required this.index, required this.rule, required this.hint});

  final RevsetConfigsDraft draft;
  final int index;
  final RevsetRule rule;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final int i = index;
    return SizedBox(
      width: 124,
      child: ZsTooltip(
        message: hint,
        child: ZsSelect<RevsetRuleFunction>(
          label: s.revsetConfigsFunction,
          mono: true,
          value: rule.fn,
          options: <ZsSelectEntry<RevsetRuleFunction>>[
            for (final RevsetRuleFunction fn in RevsetRuleFunction.values)
              ZsSelectOption<RevsetRuleFunction>(
                value: fn,
                label: fn == RevsetRuleFunction.revset ? fn.name : '${fn.name}()', // l10n-ignore: jj revset function
                text: fn.name,
                mono: true,
              ),
          ],
          onChanged: (fn) => draft.setRuleFunction(i, fn),
          identifier: 'revset-configs-rule-$i-fn',
        ),
      ),
    );
  }
}

/// A `mine()` rule's value: the author's [email] (`user.email`), in the error colour while the rule is [marked].
class _MineValue extends StatelessWidget {
  const _MineValue({required this.email, required this.marked});

  final String? email;
  final bool marked;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: '${s.revsetConfigsAuthoredBy} '),
            TextSpan(
              text: email ?? '…', // l10n-ignore: a symbol
              style: TextStyle(color: marked ? colors.rem : colors.text, fontWeight: FontWeight.w500),
            ),
            TextSpan(
              text: ' · user.email', // l10n-ignore: jj's config key
              style: TextStyle(color: colors.textFaint),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _sans(ZsType.fsMd).copyWith(color: colors.textMuted),
      ),
    );
  }
}

/// Rule [index]'s match mode, value field (with [errorText] and [errorSpan]) and case switch; [hint] is the
/// function's hint, the field's placeholder where no example fits.
class _MatchValue extends StatelessWidget {
  const _MatchValue({
    required this.controller,
    required this.index,
    required this.rule,
    required this.hint,
    required this.errorText,
    required this.errorSpan,
  });

  final RevsetConfigsWindowController controller;
  final int index;
  final RevsetRule rule;
  final String hint;
  final String? errorText;
  final TextRange? errorSpan;

  @override
  Widget build(BuildContext context) {
    final RevsetConfigsDraft draft = controller.draft;
    final int i = index;
    final files = rule.fn == RevsetRuleFunction.files;
    final raw = rule.fn == RevsetRuleFunction.revset;
    final ZsTextEditingController? value = i < controller._values.length ? controller._values[i] : null;
    final String placeholder = raw
        ? 'trunk()..@' // l10n-ignore: an example revset
        : files
        ? (rule.mode == RevsetRuleMode.glob ? 'lib/**/*.dart' : 'app/lib/main.dart') // l10n-ignore: example paths
        : hint;
    return Row(
      spacing: 6,
      children: <Widget>[
        if (!raw) _ModeSelect(draft: draft, index: i, rule: rule, files: files),
        Expanded(
          child: ZsTextField(
            controller: value,
            mono: true,
            size: ZsTextFieldSize.md,
            placeholder: placeholder,
            error: errorText,
            errorRange: errorSpan,
            onChanged: (v) => draft.setRule(i, rule.copyWith(value: v)),
            identifier: 'revset-configs-rule-$i-value',
          ),
        ),
        if (!files && !raw) _CaseChip(draft: draft, index: i, rule: rule),
      ],
    );
  }
}

/// Rule [index]'s match mode: a path mode for a [files] rule, else a text mode.
class _ModeSelect extends StatelessWidget {
  const _ModeSelect({required this.draft, required this.index, required this.rule, required this.files});

  final RevsetConfigsDraft draft;
  final int index;
  final RevsetRule rule;
  final bool files;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final int i = index;
    return SizedBox(
      width: 128,
      child: ZsSelect<RevsetRuleMode>(
        label: s.revsetConfigsMatch,
        value: rule.mode,
        options: <ZsSelectEntry<RevsetRuleMode>>[
          for (final RevsetRuleMode m in files ? _Rule._pathModes : _Rule._textModes)
            ZsSelectOption<RevsetRuleMode>(
              value: m,
              label: s.revsetConfigsMode(files && m == RevsetRuleMode.glob ? 'fileGlob' : m.name),
            ),
        ],
        onChanged: (m) => draft.setRule(i, rule.copyWith(mode: m)),
        identifier: 'revset-configs-rule-$i-mode',
      ),
    );
  }
}

/// Rule [index]'s case-insensitive switch.
class _CaseChip extends StatelessWidget {
  const _CaseChip({required this.draft, required this.index, required this.rule});

  final RevsetConfigsDraft draft;
  final int index;
  final RevsetRule rule;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final int i = index;
    return ZsTooltip(
      message: s.revsetConfigsCaseInsensitive,
      child: ZsChip(
        label: 'Aa', // l10n-ignore: a symbol
        mono: true,
        size: ZsChipSize.sm,
        on: rule.ci,
        onChanged: (ci) => draft.setRule(i, rule.copyWith(ci: ci)),
        identifier: 'revset-configs-rule-$i-ci',
      ),
    );
  }
}

/// The command preview: [command] with Copy, over [count] of the project's commits (or the count's error); [label]
/// is the editor's label style.
class _PreviewBlock extends StatelessWidget {
  const _PreviewBlock({required this.controller, required this.command, required this.count, required this.label});

  final RevsetConfigsWindowController controller;
  final String command;
  final RevsetCount? count;
  final TextStyle label;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: <Widget>[
        Text(s.revsetConfigsCommand, style: label),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.codeBg,
            border: Border.all(color: colors.flBorder),
            borderRadius: BorderRadius.circular(metrics.radiusWell),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _CommandLine(command: command),
              _CountRow(controller: controller, command: command, count: count),
            ],
          ),
        ),
      ],
    );
  }
}

/// The preview's [command] after its prompt.
class _CommandLine extends StatelessWidget {
  const _CommandLine({required this.command});

  final String command;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Semantics(
        identifier: 'revset-configs-command',
        child: Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(
                text: '❯ ', // l10n-ignore: a prompt symbol
                style: _mono(ZsType.fsMd, height: 1.55).copyWith(color: colors.textFaint),
              ),
              TextSpan(text: command),
            ],
          ),
          style: _mono(ZsType.fsControl, height: 1.55).copyWith(color: colors.text),
        ),
      ),
    );
  }
}

/// The preview's bottom row: [count] of the project's commits (or the count's error) beside Copy for [command].
class _CountRow extends StatelessWidget {
  const _CountRow({required this.controller, required this.command, required this.count});

  final RevsetConfigsWindowController controller;
  final String command;
  final RevsetCount? count;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.flBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        child: Row(
          spacing: 10,
          children: <Widget>[
            Expanded(
              child: Semantics(
                identifier: 'revset-configs-count',
                child: DefaultTextStyle.merge(
                  style: _sans(ZsType.fsMd).copyWith(color: colors.textDim),
                  child: _CountStatus(count: count, total: controller._model?.total, colors: colors),
                ),
              ),
            ),
            ZsLink(
              label: controller._copied == command ? s.revsetConfigsCopied : s.revsetConfigsCopy,
              quiet: true,
              onPressed: command.isEmpty ? null : () => controller._copy(command, ZsMotion.of(context).durCopied),
              identifier: 'revset-configs-copy',
            ),
          ],
        ),
      ),
    );
  }
}

/// [count] of the [total] commits, or the count's error; nothing while either is unknown. [colors] are read above
/// the count's text style.
class _CountStatus extends StatelessWidget {
  const _CountStatus({required this.count, required this.total, required this.colors});

  final RevsetCount? count;
  final int? total;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZanshinFfiException? error = count?.error;
    final int? total = this.total;
    final number = NumberFormat.decimalPattern(s.localeName);
    return switch (count) {
      _ when error != null => Text(
        _countError(error),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: colors.rem),
      ),
      RevsetCount(:final int n, :final bool capped) when total != null => Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(
              text: capped ? '${number.format(n)}+' : number.format(n),
              style: TextStyle(color: colors.text, fontWeight: FontWeight.w500),
            ),
            TextSpan(text: s.revsetConfigsMatchesOf(number.format(total))),
          ],
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// The footer: Revset reference, Cancel, Apply (while there is something to save) and OK.
class _Footer extends StatelessWidget {
  const _Footer({required this.controller, required this.openUrl});

  final RevsetConfigsWindowController controller;
  final OpenUrl openUrl;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.flBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 14, 14),
        child: Row(
          spacing: 8,
          children: <Widget>[
            ZsLink(
              label: s.revsetConfigsReference,
              quiet: true,
              onPressed: () => unawaited(openUrl(revsetReferenceUrl)),
              identifier: 'revset-configs-reference',
            ),
            const Spacer(),
            ZsButton(
              label: s.revsetConfigsCancel,
              size: ZsButtonSize.md,
              onPressed: () => unawaited(controller.cancel()),
              identifier: 'revset-configs-cancel',
            ),
            ZsButton(
              label: s.revsetConfigsApply,
              size: ZsButtonSize.md,
              onPressed: controller.draft.dirty ? controller.apply : null,
              identifier: 'revset-configs-apply',
            ),
            ZsButton(
              label: s.revsetConfigsOk,
              size: ZsButtonSize.md,
              variant: ZsButtonVariant.primary,
              onPressed: controller.ok,
              identifier: 'revset-configs-ok',
            ),
          ],
        ),
      ),
    );
  }
}

/// A list section heading (`.zs-rsd-sec`, DS search.css:125).
class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      child: Text(label, style: ZsType.capsLabel.copyWith(color: colors.textDim)),
    );
  }
}

/// The `Default` tag (DS search.css:136): 16 high, outlined in `--border-strong`, no fill.
class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: colors.borderStrong),
        borderRadius: BorderRadius.circular(metrics.radiusXs),
      ),
      child: SizedBox(
        height: 16,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: _sans(ZsType.fsXs, height: 1, medium: true).copyWith(color: colors.textDim),
            ),
          ),
        ),
      ),
    );
  }
}

/// A list entry's [_Tag] while it is the home configuration ([on]), else nothing.
class _HomeTag extends StatelessWidget {
  const _HomeTag({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => on ? _Tag(context.l10n.graphSearchDefaultTag) : const SizedBox.shrink();
}

/// A list entry (`.zs-rsd-item`, DS search.css:126-135): [name] (and [tag]) over an optional [detail]; hover
/// `--fl-hover`, pressed `--fl-on` (it follows the tap, so a pointer dragged off ends it), selected `--accent-soft`.
class _ListItem extends StatelessWidget {
  const _ListItem({
    required this.on,
    required this.onPressed,
    required this.identifier,
    required this.name,
    required this.tag,
    this.detail,
    this.autofocus = false,
  });

  // Space selects the focused entry; ↩ goes on to the window's OK, which confirms the selection, not the entry the
  // arrow keys moved the focus to.
  static const _keys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  final bool on;
  final VoidCallback onPressed;
  final String identifier;
  final Widget name;
  final Widget tag;
  final Widget? detail;

  /// Whether the entry takes the window's first focus (the selected one).
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final bool inactive = ZsAppearance.of(context).inactive;
    final Widget? detail = this.detail;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: on,
        identifier: identifier,
        onTap: onPressed,
        child: FocusableActionDetector(
          autofocus: autofocus,
          shortcuts: _keys,
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onPressed()),
          },
          // A context below the detector, so a click can focus the entry.
          child: Builder(
            builder: (context) => ZsHoverPressBuilder(
              onTap: () => _focusAndPress(context, onPressed),
              // The ring the detector would report: focused while the highlight mode is traditional, which a pointer
              // press ends (`zsRingFollowsInput`); the builder rebuilds on focus changes.
              builder: (context, {required hovered, required pressed}) => ZsFocusRing(
                visible:
                    Focus.of(context).hasFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional,
                radius: metrics.radiusMd,
                child: _ListItemFill(
                  on: on,
                  hovered: hovered,
                  pressed: pressed,
                  inactive: inactive,
                  colors: colors,
                  radius: metrics.radiusMd,
                  name: name,
                  tag: tag,
                  detail: detail,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A list entry's fill for its state ([on], [hovered], [pressed]; no hover while the window is [inactive]) around
/// [name] and [tag] over an optional [detail]. [colors] and [radius] are the entry's.
class _ListItemFill extends StatelessWidget {
  const _ListItemFill({
    required this.on,
    required this.hovered,
    required this.pressed,
    required this.inactive,
    required this.colors,
    required this.radius,
    required this.name,
    required this.tag,
    required this.detail,
  });

  final bool on;
  final bool hovered;
  final bool pressed;
  final bool inactive;
  final ZsColors colors;
  final double radius;
  final Widget name;
  final Widget tag;
  final Widget? detail;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: on
          ? (pressed ? colors.accentSoftHi : colors.accentSoft)
          : pressed
          ? colors.flOn
          : hovered && !inactive
          ? colors.flHover
          : const Color(0x00000000),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: <Widget>[
          Row(
            spacing: 6,
            children: <Widget>[
              Flexible(child: name),
              tag,
            ],
          ),
          ?detail,
        ],
      ),
    ),
  );
}

/// A click on a list entry focuses it, so the arrow keys continue from it, then presses it. [context] lies below the
/// entry's own focus node.
void _focusAndPress(BuildContext context, VoidCallback onPressed) {
  Focus.of(context, createDependency: false).requestFocus();
  onPressed();
}
