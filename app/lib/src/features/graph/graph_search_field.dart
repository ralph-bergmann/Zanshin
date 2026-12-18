// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart' show Material, MaterialType, TextField;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart'
    show GraphSettings, RevsetConfiguration, revsetDefaultAll, revsetDefaultLog;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/calm_controller.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'graph_actions.dart' show GraphAction, GraphNew, jjLogCommand;
import 'graph_card.dart' show graphAuthorShort, graphRelativeDate, graphSpokenRelativeDate;
import 'graph_inspector.dart' show graphBlockedReason;
import 'graph_outcome_names.dart' show graphFullCommitId;
import 'graph_search_controller.dart';
import 'graph_search_highlight.dart';
import 'graph_search_index.dart';
import 'graph_shown_view.dart';
import 'graph_view_model.dart';
import 'ref_action_tooltips.dart';
import 'revset_configs/revset_config_expression.dart';

// The graph search field (Story 10.21 item 2; DS components/search/search.css; design/graph-search.jsx:470-491): the
// well [pill ▾ | input | ✕ or ⌘F], and one field-attached list below it — the menu or the suggestions — whose keyboard
// row the field drives while focus stays in the field.

/// At or below this window width the input is 250 wide (`is-medium`, DS search.css:35).
const double graphSearchMediumWidth = 1180;

/// At or below this window width the pill drops its label (`is-compact`, DS search.css:38).
const double graphSearchCompactWidth = 1100;

/// At or below this window width the input is 170 wide, the `⌘F` hint goes and the placeholders shorten
/// (`is-narrow`, DS search.css:36).
const double graphSearchNarrowWidth = 980;

/// The input's width at the window width [window].
double graphSearchInputWidth(double window) => window > graphSearchMediumWidth
    ? 320
    : window > graphSearchNarrowWidth
    ? 250
    : 170;

/// The built-in `jj log` variant's name.
const _jjLog = 'jj log'; // l10n-ignore: jj command

/// jj's builtin `revsets.log` (cli/src/config/revsets.toml @ v0.46.0).
const _builtinLog = 'builtin_log()'; // l10n-ignore: jj revset

enum _Popup { none, menu, suggestions }

/// What a menu row is (item 3): a jj log variant, a scope, or Edit Configurations….
enum _MenuKind { variant, change, bookmark, tag, author, file, description, edit }

/// A menu row; a variant row names its variant (`log`, `all` or a configuration id, Story 10.22).
@immutable
class _MenuRow {
  const _MenuRow(this.kind) : variant = null;

  const _MenuRow.variant(String this.variant) : kind = _MenuKind.variant;

  static const scopes = <_MenuRow>[
    _MenuRow(_MenuKind.change),
    _MenuRow(_MenuKind.bookmark),
    _MenuRow(_MenuKind.tag),
    _MenuRow(_MenuKind.author),
    _MenuRow(_MenuKind.file),
    _MenuRow(_MenuKind.description),
  ];

  static const edit = _MenuRow(_MenuKind.edit);

  final _MenuKind kind;
  final String? variant;

  /// The row's identifier suffix: `log`, `all`, `config-<id>` or the kind's name.
  String get name => switch (variant) {
    revsetDefaultLog || revsetDefaultAll => variant!,
    final String id => 'config-$id',
    null => kind.name,
  };

  @override
  int get hashCode => Object.hash(kind, variant);

  @override
  bool operator ==(Object other) => other is _MenuRow && other.kind == kind && other.variant == variant;
}

/// The graph search field (Story 10.21). It shows what [search] shows the graph — the default search (empty, calm
/// pill, placeholder and `⌘F`), a typed filter (the scope's icon and label, the value, a ✕ back to the default search)
/// or another jj log variant (`$` and the name) — and opens one field-attached list: the menu (the pill) or the
/// suggestions (typing, and Recent on an empty field). While either is open it holds the shell's calm.
///
/// The menu lists the default search first, tagged Default, then the other variants — `jj log`, `all()` and the jj log
/// configurations in order (Story 10.22). [onEditConfigurations] opens the configurations window; null disables the
/// row.
// WHY: Flutter needs a State for the field's text controller, FocusNode and ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class GraphSearchField extends StatefulWidget {
  /// The field of [search].
  const GraphSearchField({required this.search, this.onEditConfigurations, super.key});

  /// The lists' gap below the field (`top:calc(100% + 12px)`, DS search.css:42).
  static const double popoverGap = 12;

  /// The menu's width (DS search.css:84).
  static const double menuWidth = 420;

  /// The suggestions' least width (DS search.css:43).
  static const double suggestionsWidth = 540;

  /// The search.
  final GraphSearchController search;

  /// "Edit Configurations…"; null disables the row.
  final VoidCallback? onEditConfigurations;

  @override
  State<GraphSearchField> createState() => _GraphSearchFieldState();
}

class _GraphSearchFieldState extends State<GraphSearchField> {
  final _field = _SearchFieldController();

  @override
  void initState() {
    super.initState();
    _field
      ..editRequests.addListener(() => widget.onEditConfigurations?.call())
      ..attach(widget.search, canEdit: widget.onEditConfigurations != null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _field.shell = ShellScope.maybeOf(context);
  }

  @override
  void didUpdateWidget(GraphSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _field
      ..follow(widget.search, canEdit: widget.onEditConfigurations != null)
      // The shell lookup adds no dependency: a parent rebuild is when it can change.
      ..shell = ShellScope.maybeOf(context);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _field,
    builder: (context, _) => _SearchWell(field: _field),
  );
}

/// What the search field owns beside its search: the text, focus, list and scroll controllers, the open list and its
/// rows, the hover and press looks. It keeps the search, whether Edit Configurations… is enabled and the shell as
/// last handed in, for its listeners and the shortcut, and notifies where the field used to rebuild.
class _SearchFieldController extends ChangeNotifier {
  final _text = ZsTextEditingController();
  final _undo = UndoHistoryController();
  final _focus = FocusNode(debugLabel: 'Graph search');
  final _list = ZsFieldListController();
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _scroll = ScrollController();
  final _tapGroup = Object();
  final GlobalKey<State<StatefulWidget>> _fieldKey = GlobalKey();

  /// Counts the picks of Edit Configurations…; the field's State calls its callback on each.
  final editRequests = ValueNotifier<int>(0);
  var _rowKeys = <GlobalKey>[];

  GraphSearchScope _scope = GraphSearchScope.any;
  _Popup _popup = _Popup.none;
  CalmHold? _hold;
  var _quiet = false;
  var _hovered = false;
  var _pillHovered = false;
  var _pillPressed = false;

  // The suggestion row under the pointer, or −1; it shows a ref row's buttons until the keyboard row moves (Story
  // 10.47). [_seenActive] tells a move of the keyboard row from a refresh that keeps it.
  var _hoverRow = -1;
  var _seenActive = -1;

  // What the open list shows: menu rows, or suggestion rows (with the Recent entries they stand for).
  var _menu = const <_MenuRow>[];
  var _rows = const <GraphSearchRow>[];
  var _recents = const <GraphRecent>[];

  /// The suggestions the open list shows; null for Recent or no list.
  GraphSuggestions? suggestions;

  late GraphSearchController _search;

  /// Whether Edit Configurations… is enabled.
  var _canEdit = false;

  /// The shell whose calm an open list holds; the State keeps it current.
  ShellController? shell;

  // A listener or the shortcut may still call after the controller is disposed.
  var _disposed = false;

  GraphViewModel get _model => _search.model;

  GraphShownView get _view => _search.view;

  /// The scope and value the shown view puts in the field.
  (GraphSearchScope, String) get _shown => switch (_view) {
    GraphFilterView(:final GraphFilter filter) => (filter.scope, filter.value),
    _ => (GraphSearchScope.any, ''),
  };

  _MenuRow get _currentMenuRow => switch (_view) {
    GraphFilterView(:final GraphFilter filter) => _MenuRow(switch (filter.scope) {
      GraphSearchScope.file => _MenuKind.file,
      GraphSearchScope.description => _MenuKind.description,
      _ => _MenuKind.author,
    }),
    _ => _MenuRow.variant(_currentVariant!),
  };

  /// The jj log variants in menu order (Story 10.22): the default search first, then `jj log`, `all()` and the
  /// configurations.
  List<String> get _variants {
    final GraphSettings settings = _search.configurations;
    final String home = settings.effectiveRevsetDefault;
    return <String>[
      home,
      for (final String v in <String>[
        revsetDefaultLog,
        revsetDefaultAll,
        for (final RevsetConfiguration c in settings.revsetConfigs) c.id,
      ])
        if (v != home) v,
    ];
  }

  /// The variant the shown view is; null for a filter.
  String? get _currentVariant => switch (_view) {
    GraphDefaultSearch() => _search.defaultSearch,
    GraphLogView() => revsetDefaultLog,
    GraphAllView() => revsetDefaultAll,
    // The controller falls a vanished configuration back to the default search.
    GraphConfigView(:final String id) => _config(id) == null ? _search.defaultSearch : id,
    GraphFilterView() => null,
  };

  /// Whether the field shows the default search: the default, or the variant the default is.
  bool get _atDefault => _view is GraphDefaultSearch || _currentVariant == _search.defaultSearch;

  /// The keyboard row's "New change here", or null.
  GraphNew? get _activeNewAction {
    final int active = _list.active;
    if (_popup != _Popup.suggestions || active < 0 || active >= _rows.length) {
      return null;
    }
    return switch (_rows[active]) {
      final GraphBookmarkRow row => row.newAction,
      _ => null,
    };
  }

  /// The row showing a ref row's buttons: the hovered one, else the keyboard row.
  int get _buttonRow => _hoverRow >= 0 ? _hoverRow : _list.active;

  /// Shows [search]'s shown view and starts following the focus, [search], its model and the keyboard row;
  /// [canEdit] enables Edit Configurations….
  void attach(GraphSearchController search, {required bool canEdit}) {
    _search = search;
    _canEdit = canEdit;
    _revert();
    _focus.addListener(_focusChanged);
    _search.addListener(_changed);
    _model.addListener(_changed);
    _list.addListener(_activeChanged);
    _search.fieldFocus = _focusFromShortcut;
  }

  /// Follows [search] when it is another one than the kept one; [canEdit] enables Edit Configurations….
  void follow(GraphSearchController search, {required bool canEdit}) {
    _canEdit = canEdit;
    if (search != _search) {
      _search
        ..removeListener(_changed)
        ..fieldFocus = null;
      _model.removeListener(_changed);
      _search = search
        ..addListener(_changed)
        ..fieldFocus = _focusFromShortcut;
      _model.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _search.removeListener(_changed);
    if (_search.fieldFocus == _focusFromShortcut) {
      _search.fieldFocus = null;
    }
    _model.removeListener(_changed);
    _hold?.release();
    _focus.dispose();
    _text.dispose();
    _undo.dispose();
    _list.dispose();
    _scroll.dispose();
    editRequests.dispose();
    super.dispose();
  }

  void _revert() {
    final (GraphSearchScope scope, String value) = _shown;
    _scope = scope;
    _setText(value);
  }

  void _setText(String text) => _text.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  void _changed() {
    if (_disposed) {
      return;
    }
    if (!_focus.hasFocus && _popup == _Popup.none) {
      _revert();
    }
    // An operation landed while a list is open: the candidates of the new one (prepare guards per operation).
    if (_popup != _Popup.none) {
      unawaited(_search.prepare());
    }
    _refresh();
  }

  void _focusChanged() {
    if (_focus.hasFocus) {
      unawaited(_search.prepare());
      if (!_quiet) {
        _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
        _open(_Popup.suggestions);
      }
      _quiet = false;
      notifyListeners();
      return;
    }
    _quiet = false;
    _close();
    _revert();
    notifyListeners();
  }

  /// Focuses the field without selecting its text or opening the suggestions; the focus change arrives later, so
  /// [_focusChanged] consumes the flag.
  void _focusQuietly() {
    if (!_focus.hasFocus) {
      _quiet = true;
      _focus.requestFocus();
    }
  }

  bool _focusFromShortcut() {
    if (_model.stale != null || _disposed) {
      return false;
    }
    // Already focused, the focus listener does not fire: open the suggestions here.
    final bool focused = _focus.hasFocus;
    _focus.requestFocus();
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    if (focused && _popup == _Popup.none) {
      _open(_Popup.suggestions);
    }
    return true;
  }

  void _open(_Popup popup) {
    final opening = _popup == _Popup.none;
    _popup = popup;
    if (opening) {
      _portal.show();
    }
    _refresh(reset: true);
  }

  void _close() {
    if (_popup == _Popup.none) {
      return;
    }
    _popup = _Popup.none;
    _hoverRow = -1;
    _hold?.release();
    _hold = null;
    _list.detach();
    _portal.hide();
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _leave() {
    _close();
    _focus.unfocus();
  }

  /// Recomputes the open list; [reset] puts the keyboard row on its start (the menu's current row, the first
  /// suggestion).
  void _refresh({bool reset = false}) {
    if (_disposed) {
      return;
    }
    int keep = _list.active;
    final GraphRecent? kept = keep < 0 ? null : _recents.elementAtOrNull(keep);
    _recents = const <GraphRecent>[];
    var start = -1;
    var count = 0;
    ZsRowEnabled? enabled;
    switch (_popup) {
      case _Popup.none:
        _menu = const <_MenuRow>[];
        _rows = const <GraphSearchRow>[];
        suggestions = null;
      case _Popup.menu:
        _menu = <_MenuRow>[for (final String v in _variants) _MenuRow.variant(v), ..._MenuRow.scopes, _MenuRow.edit];
        count = _menu.length;
        start = _menu.indexOf(_currentMenuRow);
        enabled = (i) => _menu[i] != _MenuRow.edit || _canEdit;
      case _Popup.suggestions:
        _fillSuggestions();
        // A Recent row whose change jj found late moves the rows below it.
        if (kept != null && suggestions == null) {
          keep = _recents.indexOf(kept);
        }
        count = _rows.length;
        enabled = (i) => _rows[i] is! GraphRefusalRow;
        start = _rows.indexWhere((r) => r is! GraphRefusalRow);
        _wantCounts(-1);
    }
    // A row that unmounts under a still pointer sends no exit: a new list drops the hover claim.
    if (reset || _popup != _Popup.suggestions || _hoverRow >= count) {
      _hoverRow = -1;
    }
    if (_popup != _Popup.none) {
      _attachList(count, start: start, enabled: enabled, keep: keep, reset: reset);
    }
    _holdCalm();
    notifyListeners();
  }

  /// Fills the suggestion rows: Recent on an empty field, else the suggestions for the typed text.
  void _fillSuggestions() {
    final String q = _text.text.trim();
    if (q.isEmpty) {
      suggestions = null;
      _search.lookupRecent();
      final GraphSearchIndex index = _search.index(_scope, '');
      final shown = <(GraphRecent, GraphSearchRow)>[
        for (final GraphRecent r in _search.recentFor(_scope))
          if (_recentRow(index, r, _search) case final GraphSearchRow row) (r, row),
      ];
      _recents = <GraphRecent>[for (final (GraphRecent r, _) in shown) r];
      _rows = <GraphSearchRow>[for (final (_, GraphSearchRow row) in shown) row];
    } else {
      _search.lookup(_scope, q);
      final GraphSearchFinds? finds = _search.finds(_scope, q);
      suggestions = suggestGraphSearch(_search.index(_scope, q), _scope, q, refusal: finds?.refusal);
      _rows = suggestions!.rows;
    }
  }

  /// Hands the open list's [count] rows to the list controller; the keyboard row stays at [keep] unless [reset] or
  /// out of range, then goes to [start].
  void _attachList(
    int count, {
    required int start,
    required ZsRowEnabled? enabled,
    required int keep,
    required bool reset,
  }) {
    _list.attach(
      count: count,
      enabled: enabled,
      onActivate: _activate,
      active: reset || keep < 0 || keep >= count ? (count == 0 ? -1 : start) : keep,
    );
    if (_rowKeys.length != count) {
      _rowKeys = <GlobalKey>[for (var i = 0; i < count; i++) GlobalKey()];
    }
  }

  /// Holds the shell's calm while a list shows, and releases it when none does.
  void _holdCalm() {
    // The calm is held while a list shows (I3) — an empty Recent shows none.
    final bool visible =
        _popup == _Popup.menu ||
        (_popup == _Popup.suggestions && (suggestions != null || _rows.isNotEmpty || _model.revsetError != null));
    if (visible && _hold == null) {
      _hold = shell?.openSurface();
    } else if (!visible) {
      _hold?.release();
      _hold = null;
    }
  }

  /// Counts the filter rows: author and description rows always, a File row only as the keyboard row (I2: one
  /// `files()` count diffs every commit).
  void _wantCounts(int active) {
    _search.wantCounts(<String>[
      for (var i = 0; i < _rows.length; i++)
        if (_rows[i] case GraphFilterRow(:final filter))
          if (filter.scope != GraphSearchScope.file || i == active) filter.revset,
    ]);
  }

  void _activeChanged() {
    final int active = _list.active;
    if (active != _seenActive) {
      _seenActive = active;
      _hoverRow = -1;
    }
    if (_popup == _Popup.suggestions && active >= 0 && active < _rows.length) {
      if (_rows[active] case GraphFilterRow(:final filter) when filter.scope == GraphSearchScope.file) {
        _search.wantCounts(<String>[filter.revset]);
      }
    }
    if (active >= 0 && active < _rowKeys.length) {
      final BuildContext? row = _rowKeys[active].currentContext;
      if (row != null) {
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      }
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  RevsetConfiguration? _config(String id) => _search.configurations.revsetConfigs.where((c) => c.id == id).firstOrNull;

  /// [variant]'s name: `jj log`, `all()` or the configuration's name ("Unnamed" when empty).
  String _variantName(AppLocalizations s, String variant) => switch (variant) {
    revsetDefaultLog => _jjLog,
    revsetDefaultAll => GraphAllView.expression,
    _ => switch (_config(variant)?.name) {
      final String name when name.isNotEmpty => name,
      _ => s.revsetConfigsUnnamed,
    },
  };

  /// The configuration [id]'s expression.
  String _configText(String id) => switch (_config(id)) {
    final RevsetConfiguration c => revsetConfigText(c),
    null => GraphAllView.expression,
  };

  /// The revset the variant [v] runs (the effective `revsets.log` for `jj log`).
  String _variantRevset(String v) => switch (v) {
    revsetDefaultLog => _model.logDefaults?.log ?? _builtinLog,
    revsetDefaultAll => GraphAllView.expression,
    _ => _configText(v),
  };

  /// What VoiceOver reads for the keyboard row; null without one.
  String? _activeLabel(AppLocalizations s) {
    final int active = _list.active;
    if (_popup == _Popup.menu && active >= 0 && active < _menu.length) {
      final _MenuRow row = _menu[active];
      return switch (row.kind) {
        _MenuKind.variant => _variantName(s, row.variant!),
        _MenuKind.change => s.graphSearchScope(GraphSearchScope.change.name),
        _MenuKind.bookmark => s.graphSearchScope(GraphSearchScope.bookmark.name),
        _MenuKind.tag => s.graphSearchScope(GraphSearchScope.tag.name),
        _MenuKind.author => s.graphSearchScope(GraphSearchScope.author.name),
        _MenuKind.file => s.graphSearchScope(GraphSearchScope.file.name),
        _MenuKind.description => s.graphSearchScope(GraphSearchScope.description.name),
        _MenuKind.edit => s.graphSearchEditConfigurations,
      };
    }
    if (_popup == _Popup.suggestions && active >= 0 && active < _rows.length) {
      return switch (_rows[active]) {
        GraphChangeRow(:final GraphSearchChange change) => '${change.changeId.short()} ${change.subject ?? ''}'.trim(),
        GraphBookmarkRow(:final String name) => name,
        GraphFilterRow(:final GraphFilter filter) => filter.command,
        GraphMoreRow(:final GraphSearchScope scope, :final int count) => s.graphSearchMore(
          count,
          s.graphSearchScope(scope.name),
        ),
        GraphRefusalRow(:final String message) => message,
      };
    }
    return null;
  }

  void _activate(int index) {
    if (_popup == _Popup.menu) {
      _pickMenu(_menu[index]);
    } else if (index < _rows.length) {
      _pick(_rows[index]);
    }
  }

  void _pickMenu(_MenuRow row) {
    switch (row.kind) {
      case _MenuKind.variant:
        _scope = GraphSearchScope.any;
        _setText('');
        switch (row.variant!) {
          case final String v when v == _search.defaultSearch:
            _search.showDefault();
          case revsetDefaultLog:
            _search.showLog();
          case revsetDefaultAll:
            _search.showAll();
          case final String id:
            _search.showConfig(id);
        }
        _leave();
      case _MenuKind.change:
        _pickScope(GraphSearchScope.change);
      case _MenuKind.bookmark:
        _pickScope(GraphSearchScope.bookmark);
      case _MenuKind.tag:
        _pickScope(GraphSearchScope.tag);
      case _MenuKind.author:
        _pickScope(GraphSearchScope.author);
      case _MenuKind.file:
        _pickScope(GraphSearchScope.file);
      case _MenuKind.description:
        _pickScope(GraphSearchScope.description);
      case _MenuKind.edit:
        _leave();
        editRequests.value++;
    }
  }

  /// A scope keeps what was being typed; the shown filter's value makes room for a new one.
  void _pickScope(GraphSearchScope scope) {
    final draft = _text.text != _shown.$2;
    _scope = scope;
    if (!draft) {
      _setText('');
    }
    _focusQuietly();
    _open(_Popup.suggestions);
  }

  void _pick(GraphSearchRow row) {
    switch (row) {
      case GraphMoreRow(:final GraphSearchScope scope):
        _scope = scope;
        _refresh(reset: true);
      case GraphChangeRow(:final GraphSearchChange change):
        _goTo(change.key, otherKey: change.changeId.id);
      case GraphBookmarkRow(:final String name, :final String key, :final bool tag, :final ZsChangeId changeId):
        _goTo(key, bookmark: name, tag: tag, otherKey: changeId.id);
      case GraphFilterRow(:final GraphFilter filter):
        _search.apply(filter);
        _scope = filter.scope;
        _setText(filter.value);
        _leave();
      case GraphRefusalRow():
        break;
    }
  }

  void _goTo(String key, {required String otherKey, String? bookmark, bool tag = false}) {
    _search.goTo(key, bookmark: bookmark, tag: tag, otherKey: otherKey);
    _close();
    _revert();
    _focus.unfocus();
  }

  /// Runs a ref row's [action] (Story 10.47) and leaves the field as a pick does; the runner's card, toast and
  /// selection follow do the rest.
  void _run(GraphAction action) {
    unawaited(_model.run(action));
    _close();
    _revert();
    _focus.unfocus();
  }

  void _hoverAt(int i) {
    if (_hoverRow != i) {
      _hoverRow = i;
      notifyListeners();
    }
  }

  /// The pointer left the suggestion row [i]; it drops the hover claim only if the row still holds it.
  void _unhoverAt(int i) {
    if (_hoverRow == i) {
      _hoverRow = -1;
      notifyListeners();
    }
  }

  void _clear() {
    _scope = GraphSearchScope.any;
    _setText('');
    if (!_atDefault) {
      _search.showDefault();
    }
    if (_focus.hasFocus) {
      _open(_Popup.suggestions);
    } else {
      _close();
    }
  }

  void _togglePill() {
    if (_popup == _Popup.menu) {
      _close();
      _revert();
      return;
    }
    _focusQuietly();
    _open(_Popup.menu);
  }

  void _onChanged(String value) {
    if (parseGraphSearchPrefix(value) case (:final scope, :final rest)) {
      _scope = scope;
      _setText(rest);
    }
    _open(_Popup.suggestions);
  }

  /// A press outside the field and its list closes an open list; without focus the field shows the shown view again.
  void _tapOutside(PointerDownEvent _) {
    if (_popup != _Popup.none) {
      _close();
      if (!_focus.hasFocus) {
        _revert();
      }
    }
  }

  void _wellEntered(PointerEnterEvent _) {
    _hovered = true;
    notifyListeners();
  }

  void _wellExited(PointerExitEvent _) {
    _hovered = false;
    notifyListeners();
  }

  void _pillEntered(PointerEnterEvent _) {
    _pillHovered = true;
    notifyListeners();
  }

  void _pillExited(PointerExitEvent _) {
    _pillHovered = false;
    notifyListeners();
  }

  void _pillDown(TapDownDetails _) {
    _pillPressed = true;
    notifyListeners();
  }

  void _pillUp(TapUpDetails _) {
    _pillPressed = false;
    notifyListeners();
  }

  void _pillCancelled() {
    _pillPressed = false;
    notifyListeners();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (zsTextMenuKey(event) case final KeyEventResult result) {
      return result;
    }
    // An input method's composition owns its keys (Enter commits the candidate).
    final TextEditingValue value = _text.value;
    if (event is KeyUpEvent || (value.isComposingRangeValid && !value.composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final String text = value.text;
    final LogicalKeyboardKey key = event.logicalKey;
    // The key groups are tried in this order; null means the key is not that group's.
    return _arrowKey(key) ??
        _homeEndKey(key) ??
        _enterKey(event, key, text) ??
        _escapeKey(event, key) ??
        _backspaceKey(key, text) ??
        KeyEventResult.ignored;
  }

  /// ↑ ↓ open the suggestions or move the keyboard row; null for another key.
  KeyEventResult? _arrowKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
      if (_popup == _Popup.none) {
        _open(_Popup.suggestions);
      } else if (key == LogicalKeyboardKey.arrowDown) {
        _list.next();
      } else {
        _list.previous();
      }
      return KeyEventResult.handled;
    }
    return null;
  }

  /// Home and End move the menu's keyboard row to its ends; null for another key or without the menu.
  KeyEventResult? _homeEndKey(LogicalKeyboardKey key) {
    if (_popup == _Popup.menu && (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end)) {
      key == LogicalKeyboardKey.home ? _list.first() : _list.last();
      return KeyEventResult.handled;
    }
    return null;
  }

  /// Return runs the keyboard row or opens the suggestions, ⌘↩ the row's "New change here"; null for another key.
  KeyEventResult? _enterKey(KeyEvent event, LogicalKeyboardKey key, String text) {
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (event is! KeyDownEvent) {
        // A held Enter runs its row once.
        return KeyEventResult.handled;
      }
      if (HardwareKeyboard.instance.isMetaPressed) {
        // ⌘↩: the keyboard row's "New change here"; on any other row, or while busy, nothing.
        if (_activeNewAction case final GraphNew action when _model.actionsEnabled) {
          _run(action);
        }
        return KeyEventResult.handled;
      }
      if (_popup != _Popup.none) {
        _list.activate();
      } else if (text.trim().isNotEmpty) {
        _open(_Popup.suggestions);
      }
      return KeyEventResult.handled;
    }
    return null;
  }

  /// Esc closes the open list, or leaves the field without one; null for another key.
  KeyEventResult? _escapeKey(KeyEvent event, LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.escape) {
      if (event is! KeyDownEvent) {
        return KeyEventResult.handled;
      }
      if (_popup == _Popup.menu) {
        _close();
        _revert();
        notifyListeners();
      } else if (_popup != _Popup.none) {
        _close();
      } else {
        _revert();
        _focus.unfocus();
      }
      return KeyEventResult.handled;
    }
    return null;
  }

  /// ⌫ in an empty field drops the scope; null for another key or with text or no scope.
  KeyEventResult? _backspaceKey(LogicalKeyboardKey key, String text) {
    if (key == LogicalKeyboardKey.backspace && text.isEmpty && _scope != GraphSearchScope.any) {
      _scope = GraphSearchScope.any;
      _refresh(reset: true);
      return KeyEventResult.handled;
    }
    return null;
  }
}

/// The field's well — pill, input and ✕ or `⌘F` — and the portal of its list, as [field] says.
class _SearchWell extends StatelessWidget {
  const _SearchWell({required this.field});

  final _SearchFieldController field;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final metrics = ZsMetrics.of(context);
    final GraphStale? stale = field._model.stale;
    Widget well = MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: field._wellEntered,
      onExit: field._wellExited,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: field._onKey,
        child: Semantics(
          container: true,
          identifier: 'graph-search',
          textField: true,
          label: s.graphSearchLabel,
          expanded: field._popup != _Popup.none,
          // The keyboard row, read as the field's hint: SemanticsRole.comboBox has no active descendant here.
          hint: field._activeLabel(s),
          child: _WellBox(field: field),
        ),
      ),
    );
    well = TapRegion(
      groupId: field._tapGroup,
      onTapOutside: field._tapOutside,
      child: CompositedTransformTarget(link: field._link, child: well),
    );
    if (stale != null) {
      final String reason = stale.message ?? s.staleTitle;
      well = ZsTooltip(
        message: reason,
        cmd: stale.command.isEmpty ? null : stale.command,
        child: Semantics(
          hint: reason,
          child: IgnorePointer(
            child: ExcludeFocus(
              child: Opacity(opacity: metrics.disabledOpacity, child: well),
            ),
          ),
        ),
      );
    }
    return OverlayPortal(
      controller: field._portal,
      overlayChildBuilder: (context) => _SearchOverlay(field: field),
      child: well,
    );
  }
}

/// The painted well and its row: pill, input and ✕ or `⌘F`.
class _WellBox extends StatelessWidget {
  const _WellBox({required this.field});

  final _SearchFieldController field;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final double window = MediaQuery.sizeOf(context).width;
    final bool hasFocus = field._focus.hasFocus;
    final bool focused = hasFocus && !ZsAppearance.of(context).inactive;
    final bool showView = !hasFocus && field._currentVariant != null && !field._atDefault;
    return CustomPaint(
      key: field._fieldKey,
      painter: _WellPainter(
        fill: colors.flHover,
        border: focused ? colors.accentLine : const Color(0x00000000),
        halo: focused ? colors.accentRing : const Color(0x00000000),
        radius: metrics.radiusCard,
        haloWidth: metrics.fieldHalo,
      ),
      child: SizedBox(
        height: metrics.controlLg,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          // The input's width is a flex basis, as in `.zs-gs-in` (DS search.css:29-30): it shrinks when the VIEW island
          // gets less room, between the 980 and 1040 window-width steps.
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: <Widget>[
              _Pill(field: field, showView: showView, compact: window <= graphSearchCompactWidth),
              Flexible(
                child: _SearchInput(field: field, showView: showView, window: window),
              ),
              _WellEnd(field: field, narrow: window <= graphSearchNarrowWidth),
            ],
          ),
        ),
      ),
    );
  }
}

/// The well's input over its placeholder; [showView] names the shown jj log variant in the placeholder.
class _SearchInput extends StatelessWidget {
  const _SearchInput({required this.field, required this.showView, required this.window});

  final _SearchFieldController field;
  final bool showView;
  final double window;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final bool inactive = ZsAppearance.of(context).inactive;
    final GraphSearchScope scope = field._scope;
    final String? variant = field._currentVariant;
    final bool builtIn = variant == revsetDefaultLog || variant == revsetDefaultAll;
    final bool mono = (showView && builtIn) || scope == GraphSearchScope.change || scope == GraphSearchScope.file;
    final String placeholder = showView
        ? field._variantName(s, variant!)
        : window <= graphSearchNarrowWidth
        ? s.graphSearchScopePlaceholderShort(scope.name)
        : s.graphSearchScopePlaceholder(scope.name);
    final TextStyle inputStyle =
        (mono ? ZsType.id.copyWith(fontSize: ZsType.fsControl) : ZsType.body.copyWith(fontSize: ZsType.fsBase))
            .copyWith(height: ZsType.lhSnug, color: colors.text);
    final TextStyle inputMedium = _weight(inputStyle, 500);
    final valueStyle = !field._atDefault && !field._focus.hasFocus ? inputMedium : inputStyle;
    return SizedBox(
      width: graphSearchInputWidth(window),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, 0, 6, 0),
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: <Widget>[
            if (field._text.text.isEmpty)
              _InputPlaceholder(
                text: placeholder,
                style: showView
                    ? inputMedium
                    : inputStyle.copyWith(color: ZsTextRung.of(colors, hovered: field._hovered && !inactive).dim),
              ),
            _InputText(field: field, style: valueStyle),
          ],
        ),
      ),
    );
  }
}

/// The input's editable text in [style].
class _InputText extends StatelessWidget {
  const _InputText({required this.field, required this.style});

  final _SearchFieldController field;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: TextField(
      controller: field._text,
      focusNode: field._focus,
      undoController: field._undo,
      groupId: field._tapGroup,
      decoration: null,
      style: style,
      cursorColor: ZsAppearance.of(context).inactive ? const Color(0x00000000) : ZsColors.of(context).accentLine,
      onChanged: field._onChanged,
      contextMenuBuilder: (context, state) => zsTextContextMenu(context, state, field._undo),
    ),
  );
}

/// The input's placeholder [text] in [style], on one line; VoiceOver reads the field's label instead.
class _InputPlaceholder extends StatelessWidget {
  const _InputPlaceholder({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(text, style: style, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
  );
}

/// The well's end: ✕ with a query or another view than the default search, else `⌘F` (none when [narrow] or
/// focused).
class _WellEnd extends StatelessWidget {
  const _WellEnd({required this.field, required this.narrow});

  final _SearchFieldController field;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final bool atDefault = field._atDefault;
    if (field._text.text.isNotEmpty || !atDefault) {
      return _ClearButton(
        tooltip: atDefault
            ? s.graphSearchClear
            : s.graphSearchBackToDefault(field._variantName(s, field._search.defaultSearch)),
        onPressed: field._clear,
      );
    }
    return !field._focus.hasFocus && !narrow
        ? Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 6, 0),
            child: ExcludeSemantics(
              child: Text(
                '⌘F', // l10n-ignore: a key shortcut
                style: ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1, color: colors.textFaint),
              ),
            ),
          )
        : const SizedBox(width: 22);
  }
}

/// The well's pill: the scope's icon or `$`, the scope's label at a scope, and ▾; it opens the menu.
class _Pill extends StatelessWidget {
  const _Pill({required this.field, required this.showView, required this.compact});

  final _SearchFieldController field;
  final bool showView;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final open = field._popup == _Popup.menu;
    final bool any = showView || field._scope == GraphSearchScope.any;
    // An inactive window paints no hover (decision 16.42 (i)). No tint at any view (Story 10.30).
    final bool lit = (field._pillHovered && !ZsAppearance.of(context).inactive) || open;
    final Color fill = field._pillPressed ? colors.flPress : (lit ? colors.flOn : const Color(0x00000000));
    final Color text = lit || field._pillPressed ? colors.text : (any ? colors.textDim : colors.textMuted);
    final String scopeName = s.graphSearchScope(field._scope.name);
    return ZsTooltip(
      message: _pillTooltip(s, field, scopeName),
      child: Semantics(
        button: true,
        identifier: 'graph-search-pill',
        label: s.graphSearchMenu,
        expanded: open,
        onTap: field._togglePill,
        child: MouseRegion(
          cursor: SystemMouseCursors.basic,
          onEnter: field._pillEntered,
          onExit: field._pillExited,
          child: GestureDetector(
            excludeFromSemantics: true,
            onTapDown: field._pillDown,
            onTapUp: field._pillUp,
            onTapCancel: field._pillCancelled,
            onTap: field._togglePill,
            child: _PillFace(
              fill: fill,
              text: text,
              scope: field._scope,
              scopeName: scopeName,
              showView: showView,
              any: any,
              compact: compact,
            ),
          ),
        ),
      ),
    );
  }
}

/// The pill's painted face in [fill]: `$` when [showView], else [scope]'s icon, then [scopeName] unless [any] or
/// [compact], and ▾.
class _PillFace extends StatelessWidget {
  const _PillFace({
    required this.fill,
    required this.text,
    required this.scope,
    required this.scopeName,
    required this.showView,
    required this.any,
    required this.compact,
  });

  final Color fill;
  final Color text;
  final GraphSearchScope scope;
  final String scopeName;
  final bool showView;
  final bool any;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color chevron = ZsColors.of(context).textFaint;
    final TextStyle label = _weight(ZsType.control, 500).copyWith(color: text, height: 1);
    return DecoratedBox(
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusChip)),
      child: SizedBox(
        height: 28,
        child: Padding(
          padding: any || compact ? const EdgeInsets.fromLTRB(7, 0, 5, 0) : const EdgeInsets.fromLTRB(8, 0, 7, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: any || compact ? 3 : 6,
            children: <Widget>[
              if (showView) _Dollar(color: text) else ZanshinIcon(_scopeIcon(scope), size: ZsIconSize.md, color: text),
              if (!showView && !any && !compact) Text(scopeName, style: label),
              ZanshinIcon(ZI.chevronDown, size: ZsIconSize.sm, color: chevron),
            ],
          ),
        ),
      ),
    );
  }
}

/// The open list under the field — the menu or the suggestions — or nothing when the list shows nothing.
class _SearchOverlay extends StatelessWidget {
  const _SearchOverlay({required this.field});

  final _SearchFieldController field;

  @override
  Widget build(BuildContext context) {
    if (field._popup == _Popup.none) {
      return const SizedBox.shrink();
    }
    final Size window = MediaQuery.sizeOf(context);
    final double fieldWidth = (field._fieldKey.currentContext?.findRenderObject() as RenderBox?)?.size.width ?? 0;
    final menu = field._popup == _Popup.menu;
    final double width = math.min(
      menu ? GraphSearchField.menuWidth : math.max(fieldWidth + 10, GraphSearchField.suggestionsWidth),
      window.width - 24,
    );
    final double maxHeight = menu ? math.min(window.height * .72, 640) : math.min(window.height * .66, 560);
    // The suggestions without a suggestion, a Recent row or a revset error show no list.
    if (!menu && field.suggestions == null && field._rows.isEmpty && field._model.revsetError == null) {
      return const SizedBox.shrink();
    }
    final Widget body = menu ? _MenuList(field: field) : _SuggestionList(field: field);
    return Positioned(
      left: 0,
      top: 0,
      width: width,
      child: CompositedTransformFollower(
        link: field._link,
        showWhenUnlinked: false,
        targetAnchor: Alignment.bottomLeft,
        offset: const Offset(-5, GraphSearchField.popoverGap),
        child: TapRegion(
          groupId: field._tapGroup,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: ZsMenuMaterial(child: body),
          ),
        ),
      ),
    );
  }
}

/// A list's scrolling part, named [label] and [identifier] for VoiceOver.
class _ScrollingList extends StatelessWidget {
  const _ScrollingList({required this.controller, required this.label, required this.identifier, required this.child});

  final ScrollController controller;
  final String label;
  final String identifier;
  final Widget child;

  @override
  Widget build(BuildContext context) => Flexible(
    child: Semantics(
      container: true,
      identifier: identifier,
      label: label,
      child: ZsScrollArea(
        controller: controller,
        child: SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(6),
          child: child,
        ),
      ),
    ),
  );
}

/// The menu: the jj log variants, the scopes and Edit Configurations…, and the revset error under them.
class _MenuList extends StatelessWidget {
  const _MenuList({required this.field});

  final _SearchFieldController field;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final GraphViewModel model = field._model;
    final ZanshinFfiException? revsetError = model.revsetError;
    final List<_MenuRow> menu = field._menu;
    final int scopes = menu.indexOf(_MenuRow.scopes.first);
    final int filters = menu.indexOf(const _MenuRow(_MenuKind.author));
    final int edit = menu.indexOf(_MenuRow.edit);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _ScrollingList(
          controller: field._scroll,
          label: s.graphSearchMenu,
          identifier: 'graph-search-menu',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 1,
            children: <Widget>[
              for (var i = 0; i < menu.length; i++) ...<Widget>[
                if (i == scopes) ...<Widget>[
                  const _Separator(),
                  _Header(s.graphSearchGoTo, note: s.graphSearchGoToHint),
                ],
                if (i == filters) _Header(s.graphSearchFilterBy, note: s.graphSearchFilterByHint),
                if (i == edit) const _Separator(),
                _MenuListRow(field: field, index: i),
              ],
            ],
          ),
        ),
        if (revsetError != null) _ErrorFooter(error: revsetError, expression: model.request?.revset ?? ''),
      ],
    );
  }
}

/// The menu's row at [index]: its icon, its label, and the jj log command of a variant as its tooltip.
class _MenuListRow extends StatelessWidget {
  const _MenuListRow({required this.field, required this.index});

  final _SearchFieldController field;
  final int index;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final _MenuRow r = field._menu[index];
    final shown = r == field._currentMenuRow;
    final String? icon = switch (r.kind) {
      _MenuKind.variant => null,
      _MenuKind.change => _scopeIcon(GraphSearchScope.change),
      _MenuKind.bookmark => _scopeIcon(GraphSearchScope.bookmark),
      _MenuKind.tag => _scopeIcon(GraphSearchScope.tag),
      _MenuKind.author => _scopeIcon(GraphSearchScope.author),
      _MenuKind.file => _scopeIcon(GraphSearchScope.file),
      _MenuKind.description => _scopeIcon(GraphSearchScope.description),
      _MenuKind.edit => ZI.settings,
    };
    final bool disabled = r == _MenuRow.edit && !field._canEdit;
    final Widget built = ZsFieldListRow(
      key: field._rowKeys.length > index ? field._rowKeys[index] : null,
      active: field._list.active == index,
      shown: shown,
      icon: icon,
      onPressed: disabled ? null : () => field._pickMenu(r),
      identifier: 'graph-search-menu-${r.name}',
      child: _MenuRowLabel(field: field, row: r, shown: shown),
    );
    return switch (r.variant) {
      revsetDefaultLog => ZsTooltip(message: s.tipLogVariant, cmd: _jjLog, child: built),
      final String v => ZsTooltip(
        message: s.tipLogVariant,
        cmd: jjLogCommand(field._variantRevset(v)),
        child: built,
      ),
      null when disabled => Opacity(opacity: ZsMetrics.of(context).disabledOpacity, child: built),
      null => built,
    };
  }
}

/// The label of the menu's [row]; [shown] while it is the shown variant.
class _MenuRowLabel extends StatelessWidget {
  const _MenuRowLabel({required this.field, required this.row, required this.shown});

  final _SearchFieldController field;
  final _MenuRow row;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return switch (row.kind) {
      _MenuKind.variant => _MenuVariantRow(field: field, variant: row.variant!, shown: shown),
      _MenuKind.change => _ScopeRow(field: field, scope: GraphSearchScope.change, detail: s.graphSearchChangeDetail),
      _MenuKind.bookmark => _ScopeRow(
        field: field,
        scope: GraphSearchScope.bookmark,
        detail: s.graphSearchBookmarkDetail,
      ),
      _MenuKind.tag => _ScopeRow(field: field, scope: GraphSearchScope.tag, detail: s.graphSearchTagDetail),
      _MenuKind.author => _ScopeRow(
        field: field,
        scope: GraphSearchScope.author,
        detail: 'author()', // l10n-ignore: jj revset
      ),
      _MenuKind.file => _ScopeRow(
        field: field,
        scope: GraphSearchScope.file,
        detail: 'files()', // l10n-ignore: jj revset
      ),
      _MenuKind.description => _ScopeRow(
        field: field,
        scope: GraphSearchScope.description,
        detail: 'description()', // l10n-ignore: jj revset
      ),
      _MenuKind.edit => Text(s.graphSearchEditConfigurations, style: TextStyle(color: ZsColors.of(context).textMuted)),
    };
  }
}

/// A jj log [variant]'s row in the menu; while [shown], a failed request says why in it.
class _MenuVariantRow extends StatelessWidget {
  const _MenuVariantRow({required this.field, required this.variant, required this.shown});

  final _SearchFieldController field;
  final String variant;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final GraphViewModel model = field._model;
    final LogDefaults? defaults = model.logDefaults;
    // The shown variant's request failed: its row says why.
    final ZanshinFfiException? error = shown ? model.revsetError : null;
    final String? tag = variant == field._search.defaultSearch ? s.graphSearchDefaultTag : null;
    final String? failure = error == null
        ? null
        : s.graphSearchBroken(error.revsetError?.message ?? error.context ?? error.code);
    return switch (variant) {
      revsetDefaultLog => _VariantRow(
        name: _jjLog,
        detail: failure ?? (defaults == null || defaults.log == _builtinLog ? s.graphSearchLogDetail : defaults.log),
        mono: !(defaults == null || defaults.log == _builtinLog) && error == null,
        tag: tag,
        danger: error != null,
      ),
      revsetDefaultAll => _VariantRow(
        name: GraphAllView.expression,
        detail: failure ?? s.graphSearchAllDetail,
        tag: tag,
        danger: error != null,
      ),
      _ => _VariantRow(
        name: field._variantName(s, variant),
        detail: failure ?? field._configText(variant),
        nameMono: false,
        mono: error == null,
        tag: tag,
        danger: error != null,
      ),
    };
  }
}

/// A jj log variant's menu row: `$`, [name], [detail] and an optional [tag].
class _VariantRow extends StatelessWidget {
  const _VariantRow({
    required this.name,
    required this.detail,
    this.mono = false,
    this.nameMono = true,
    this.tag,
    this.danger = false,
  });

  final String name;
  final String detail;
  final bool mono;
  final bool nameMono;
  final String? tag;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? tag = this.tag;
    return Row(
      spacing: 10,
      children: <Widget>[
        _Dollar(color: colors.textDim),
        Text(
          name,
          style: nameMono
              ? ZsType.id.copyWith(fontSize: ZsType.fsControl, color: colors.text)
              : _weight(ZsType.body, 500).copyWith(height: 1.2, color: colors.text),
        ),
        Expanded(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (mono ? ZsType.id : ZsType.body.copyWith(fontSize: ZsType.fsMd)).copyWith(
              height: 1.2,
              color: danger ? colors.rem : colors.textDim,
            ),
          ),
        ),
        if (tag != null) _Tag(tag),
      ],
    );
  }
}

/// A scope's menu row: its name, the shown filter's value or [detail], and its prefix key.
class _ScopeRow extends StatelessWidget {
  const _ScopeRow({required this.field, required this.scope, required this.detail});

  final _SearchFieldController field;
  final GraphSearchScope scope;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphShownView view = field._view;
    final bool on = view is GraphFilterView && view.filter.scope == scope;
    final String? prefix = scope.prefix;
    return Row(
      spacing: 10,
      children: <Widget>[
        Text(
          s.graphSearchScope(scope.name),
          style: _weight(ZsType.body, 500).copyWith(height: 1.2, color: colors.text),
        ),
        Expanded(
          child: Text(
            on ? field._shown.$2 : detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (scope.isFilter && !on ? ZsType.id : ZsType.body.copyWith(fontSize: ZsType.fsMd)).copyWith(
              height: 1.2,
              color: on ? colors.textMuted : colors.textDim,
            ),
          ),
        ),
        if (prefix != null) ZsKbd(prefix),
      ],
    );
  }
}

/// The suggestions: Recent or the grouped suggestion rows, the keyboard row's footer and the revset error.
class _SuggestionList extends StatelessWidget {
  const _SuggestionList({required this.field});

  final _SearchFieldController field;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final List<GraphSearchRow> rows = field._rows;
    final GraphViewModel model = field._model;
    final ZanshinFfiException? error = model.revsetError;
    final List<(_Slot, int)> slots = _suggestionSlots(field.suggestions, rows.length, field._scope);
    final int active = field._list.active;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (slots.isNotEmpty)
          _ScrollingList(
            controller: field._scroll,
            label: s.graphSearchSuggestions,
            identifier: 'graph-search-suggestions',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 1,
              children: <Widget>[
                for (final (_Slot slot, int value) in slots) _SuggestionSlot(field: field, slot: slot, value: value),
              ],
            ),
          ),
        if (active >= 0 && active < rows.length) _SuggestionFooter(field: field, row: rows[active]),
        if (error != null) _ErrorFooter(error: error, expression: model.request?.revset ?? ''),
      ],
    );
  }
}

/// One place of the suggestion list (see [_suggestionSlots]): Recent's header, the fallback note, a group's header,
/// a row, or the nothing-found note.
class _SuggestionSlot extends StatelessWidget {
  const _SuggestionSlot({required this.field, required this.slot, required this.value});

  final _SearchFieldController field;
  final _Slot slot;

  /// The row's index for a row, the group's index for a group header.
  final int value;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphSearchScope scope = field._scope;
    final String q = field._text.text.trim();
    return switch (slot) {
      _Slot.recentHeader => _Header(
        scope == GraphSearchScope.any
            ? s.graphSearchRecent
            : s.graphSearchRecentIn(s.graphSearchScopePlural(scope.name)),
        action: s.graphSearchClear,
        onAction: field._search.clearRecent,
      ),
      _Slot.fallback => Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
        child: Text(
          s.graphSearchFallback(scope.name, q),
          style: ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1.3, color: colors.textDim),
        ),
      ),
      _Slot.groupHeader => _Header(s.graphSearchScopeGroup(field.suggestions!.groups[value].scope.name)),
      _Slot.row => _SuggestionRow(field: field, index: value),
      _Slot.nothing => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Text(
          scope == GraphSearchScope.any ? s.graphSearchNothing(q) : s.graphSearchNothingAnywhere(q),
          style: ZsType.body.copyWith(fontSize: ZsType.fsControl, height: 1.3, color: colors.textDim),
        ),
      ),
    };
  }
}

/// The suggestion row [index]: its icon, text and meta; the field tracks its hover.
class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.field, required this.index});

  final _SearchFieldController field;
  final int index;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final int i = index;
    final GraphSearchRow row = field._rows[i];
    final active = field._list.active == i;
    final TextStyle base = ZsType.body.copyWith(fontSize: ZsType.fsBase, height: 1.2, color: colors.textMuted);
    final TextStyle meta = ZsType.body.copyWith(
      fontSize: ZsType.fsMd,
      height: 1.2,
      color: colors.textDim,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final RevsetCount? count = row is GraphFilterRow ? field._search.countOf(row.filter.revset) : null;
    final bool dim = count != null && count.error == null && count.n == 0;
    final Widget built = ZsFieldListRow(
      key: field._rowKeys.length > i ? field._rowKeys[i] : null,
      active: active,
      icon: _suggestionIcon(row),
      leading: row is GraphFilterRow && row.kind == GraphFilterRowKind.author
          ? _Avatar(name: row.text, active: active)
          : null,
      onPressed: row is GraphRefusalRow ? null : () => field._pick(row),
      identifier: 'graph-search-row-$i',
      child: switch (row) {
        final GraphChangeRow row => _ChangeRowContent(field: field, row: row, base: base, meta: meta),
        final GraphBookmarkRow row => _BookmarkRowContent(field: field, row: row, index: i, base: base),
        final GraphFilterRow row => _FilterRowContent(row: row, count: count, base: base, meta: meta),
        final GraphMoreRow row => _MoreRowContent(row: row, active: active),
        GraphRefusalRow(:final String message) => _SuggestionContent(
          main: _PlainText(message, base.copyWith(color: colors.textDim)),
        ),
      },
    );
    // The field tracks the hovered row itself: the row's hover never moves the keyboard row. Only pointer motion
    // claims it (onHover), not onEnter, which also fires when a keyboard move scrolls a row under a still pointer.
    return MouseRegion(
      onHover: (_) => field._hoverAt(i),
      onExit: (_) => field._unhoverAt(i),
      child: dim ? Opacity(opacity: .5, child: built) : built,
    );
  }
}

/// A suggestion row's content: [main], and the [meta] parts at its end.
class _SuggestionContent extends StatelessWidget {
  const _SuggestionContent({required this.main, this.meta = const <Widget>[]});

  final Widget main;
  final List<Widget> meta;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: <Widget>[
      Expanded(child: main),
      if (meta.isNotEmpty) Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: meta),
    ],
  );
}

/// A change row's content: @, the change id, the hash on a hash match and the subject; "not in the graph" and the
/// byline.
class _ChangeRowContent extends StatelessWidget {
  const _ChangeRowContent({required this.field, required this.row, required this.base, required this.meta});

  final _SearchFieldController field;
  final GraphChangeRow row;
  final TextStyle base;
  final TextStyle meta;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final GraphSearchChange change = row.change;
    // DS search-suggestions.card.html: "Lena · 2d".
    final int? ts = change.timestampMs;
    final GraphViewModel model = field._model;
    final int now = model.now.value;
    final int offset = model.layout?.utcOffsetMinutes ?? 0;
    final String? author = graphAuthorShort(change.authorName);
    final String byline = <String>[
      ?author,
      if (ts != null) graphRelativeDate(s, ts, nowMs: now, utcOffsetMinutes: offset),
    ].join(' · ');
    final String spoken = <String>[
      ?author,
      if (ts != null) graphSpokenRelativeDate(s, ts, nowMs: now, utcOffsetMinutes: offset),
    ].join(' · ');
    return _SuggestionContent(
      main: _ChangeRowMain(row: row, base: base),
      meta: <Widget>[
        if (!change.inView) _Tag(s.graphSearchNotInView),
        if (byline.isNotEmpty) Text(byline, semanticsLabel: spoken, style: meta),
      ],
    );
  }
}

/// A change row's text: @ on the working copy, the change id, the hash on a hash match and the subject.
class _ChangeRowMain extends StatelessWidget {
  const _ChangeRowMain({required this.row, required this.base});

  final GraphChangeRow row;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphChangeRow(:GraphSearchChange change, :GraphChangeMatch how, :(int, int)? match) = row;
    final String subject = change.subject ?? '';
    return Row(
      spacing: 9,
      children: <Widget>[
        if (change.workingCopy)
          Text('@', style: _weight(ZsType.id, 600).copyWith(color: colors.text)), // l10n-ignore: jj symbol
        if (change.key.isNotEmpty)
          ZsChangeIdText(
            change.changeId,
            style: ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textMuted),
          ),
        if (how == GraphChangeMatch.hash)
          Text.rich(
            ZsCommitId(
              change.commitId,
              prefix: change.commitPrefixLength,
            ).span(
              ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textFaint),
              strong: colors.text,
            ),
          ),
        Flexible(
          child: subject.isEmpty && change.subject != null
              ? Text(
                  s.inspectorNoDescription,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: base.copyWith(color: colors.textDim, fontStyle: FontStyle.italic),
                )
              : GraphSearchHighlight(
                  subject,
                  how == GraphChangeMatch.subject ? match : null,
                  base.copyWith(color: colors.text),
                ),
        ),
      ],
    );
  }
}

/// A bookmark or tag row's content: its name ("untracked" on an untracked remote ref); "not in the graph", its
/// buttons on the button row, the warn tag glyph when a tag shares a bookmark's name, and its target's change id.
class _BookmarkRowContent extends StatelessWidget {
  const _BookmarkRowContent({required this.field, required this.row, required this.index, required this.base});

  final _SearchFieldController field;
  final GraphBookmarkRow row;
  final int index;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphBookmarkRow(
      :String name,
      :GraphSearchRef? ref,
      :GraphSearchChange? change,
      :(int, int)? match,
    ) = row;
    final int i = index;
    final ZsChangeId? twin = ref?.tagTwin?.changeId;
    final String twinText = twin == null ? '' : s.bookmarksTagTwin(name, twin.short());
    final Widget label = GraphSearchHighlight(name, match, base.copyWith(color: colors.text));
    return _SuggestionContent(
      main: ref != null && !ref.tracked
          ? Row(
              spacing: 9,
              children: <Widget>[
                Flexible(child: label),
                _Tag(s.graphSearchUntracked),
              ],
            )
          : label,
      meta: <Widget>[
        if (change == null || !change.inView) _Tag(s.graphSearchNotInView),
        if (i == field._buttonRow && (row.trackAction != null || row.newAction != null))
          _RefButtons(field: field, row: row, index: i),
        if (twin != null)
          ZsTooltip(
            message: twinText,
            changeId: twin,
            // The row's VoiceOver label reads the sentence, not the glyph.
            child: Semantics(
              label: twinText,
              child: ExcludeSemantics(
                child: ZanshinIcon(
                  ZI.tag,
                  size: ZsIconSize.sm,
                  color: colors.warn,
                  key: ValueKey<String>('graph-search-tag-$i'),
                ),
              ),
            ),
          ),
        ZsChangeIdText(row.changeId, style: ZsType.id.copyWith(color: colors.textMuted)),
      ],
    );
  }
}

/// A filter row's content: its text by kind, and its row count once counted.
class _FilterRowContent extends StatelessWidget {
  const _FilterRowContent({required this.row, required this.count, required this.base, required this.meta});

  final GraphFilterRow row;
  final RevsetCount? count;
  final TextStyle base;
  final TextStyle meta;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final RevsetCount? count = this.count;
    return _SuggestionContent(
      main: _FilterRowMain(row: row, base: base),
      meta: <Widget>[
        if (count != null && count.error == null) Text(_countText(s, count), style: meta),
      ],
    );
  }
}

/// A filter row's text: the author (and "you · mine()"), the typed value, the path, the glob or a Recent filter.
class _FilterRowMain extends StatelessWidget {
  const _FilterRowMain({required this.row, required this.base});

  final GraphFilterRow row;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphFilterRow(
      :GraphFilter filter,
      :GraphFilterRowKind kind,
      :String text,
      :(int, int)? match,
      :int split,
    ) = row;
    final TextStyle path = ZsType.id.copyWith(fontSize: ZsType.fsControl, height: 1.2, color: colors.text);
    return switch (kind) {
      GraphFilterRowKind.author => Row(
        spacing: 9,
        children: <Widget>[
          Flexible(child: GraphSearchHighlight(text, match, base.copyWith(color: colors.text))),
          if (filter.isMine) _Tag('${s.graphSearchYou} · mine()'), // l10n-ignore: jj revset
        ],
      ),
      GraphFilterRowKind.contains => _PlainText(s.graphSearchAuthorsContaining(s.graphSearchQuoted(text)), base),
      GraphFilterRowKind.dir ||
      GraphFilterRowKind.path => GraphSearchHighlight(text, match, path, split: split, dimColor: colors.textDim),
      GraphFilterRowKind.glob => Row(
        spacing: 9,
        children: <Widget>[
          Flexible(child: _PlainText(text, path)),
          const _Tag('glob'), // l10n-ignore: jj's pattern kind
        ],
      ),
      GraphFilterRowKind.description => _PlainText(
        s.graphSearchDescriptionsContaining(s.graphSearchQuoted(text)),
        base,
      ),
      GraphFilterRowKind.recent => _RecentFilterMain(filter: filter, base: base),
    };
  }
}

/// A Recent filter's text: its value and its revset.
class _RecentFilterMain extends StatelessWidget {
  const _RecentFilterMain({required this.filter, required this.base});

  final GraphFilter filter;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Row(
      spacing: 9,
      children: <Widget>[
        Text(
          filter.value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: base.copyWith(color: colors.text),
        ),
        Flexible(
          child: Text(
            filter.revset,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ZsType.id.copyWith(color: colors.textDim),
          ),
        ),
      ],
    );
  }
}

/// A more row's content: "N more in scope", brighter while [active], and ›.
class _MoreRowContent extends StatelessWidget {
  const _MoreRowContent({required this.row, required this.active});

  final GraphMoreRow row;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return _SuggestionContent(
      main: Text(
        s.graphSearchMore(row.count, s.graphSearchScope(row.scope.name)),
        style: ZsType.body.copyWith(
          fontSize: ZsType.fsControl,
          height: 1.2,
          color: active ? colors.text : colors.textDim,
        ),
      ),
      meta: <Widget>[ZanshinIcon(ZI.chevronRight, size: ZsIconSize.sm, color: colors.textDim)],
    );
  }
}

/// A ref row's buttons: Track on an untracked remote ref, then New change here; each tooltip carries its command, and
/// while nothing can run both are disabled with the reason. The row shows them only with either action.
class _RefButtons extends StatelessWidget {
  const _RefButtons({required this.field, required this.row, required this.index});

  final _SearchFieldController field;
  final GraphBookmarkRow row;
  final int index;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final GraphAction? track = row.trackAction;
    final GraphNew? add = row.newAction;
    final int i = index;
    final String? reason = graphBlockedReason(s, field._model);
    // A click on a disabled button must not reach the row's pick.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {},
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: <Widget>[
          if (track != null)
            ZsTooltip(
              message: reason ?? refActionTooltip(s, track),
              cmd: track.command,
              child: ZsButton(
                label: s.bookmarksTrack,
                onPressed: reason == null ? () => field._run(track) : null,
                disabledReason: reason,
                identifier: 'graph-search-track-$i',
              ),
            ),
          if (add != null)
            ZsTooltip(
              message: reason ?? s.tipNewHere,
              cmd: add.command,
              child: ZsIconButton(
                icon: ZI.plus,
                label: s.refsNewHere,
                size: ZsIconButtonSize.sm,
                tooltip: false,
                onPressed: reason == null ? () => field._run(add) : null,
                disabledReason: reason,
                identifier: 'graph-search-new-$i',
              ),
            ),
        ],
      ),
    );
  }
}

/// The keyboard row's footer: what ↩ does on [row], and ⌘↩ on a ref row that can take a new change.
class _SuggestionFooter extends StatelessWidget {
  const _SuggestionFooter({required this.field, required this.row});

  final _SearchFieldController field;
  final GraphSearchRow row;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphSearchRow row = this.row;
    final TextStyle text = ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1.2, color: colors.textDim);
    final TextStyle code = ZsType.id.copyWith(color: colors.textMuted);
    final Widget lead;
    String? key;
    switch (row) {
      case GraphMoreRow(:final GraphSearchScope scope):
        lead = _PlainText(s.graphSearchNarrows(s.graphSearchScopePlural(scope.name)), text);
        key = s.graphSearchKeyShow;
      case GraphChangeRow(change: GraphSearchChange(:final bool inView)) ||
          GraphBookmarkRow(change: GraphSearchChange(:final bool inView)):
        lead = _PlainText(inView ? s.graphSearchSelects : s.graphSearchSwitches(GraphAllView.expression), text);
        key = inView ? s.graphSearchKeySelect : s.graphSearchKeyShow;
      case GraphBookmarkRow():
        lead = _PlainText(s.graphSearchSwitches(GraphAllView.expression), text);
        key = s.graphSearchKeyShow;
      case GraphFilterRow(:final GraphFilter filter):
        lead = ZsTooltip(message: s.tipFilter, cmd: filter.command, child: _PlainText(filter.command, code));
        key = s.graphSearchKeyFilter;
      case GraphRefusalRow(:final String message):
        lead = _PlainText(message, text);
    }
    final TextStyle keyStyle = _weight(text, 500).copyWith(color: colors.textMuted);
    // A ref row's second key: ⌘↩ runs New change here (Story 10.47).
    final bool alt = row is GraphBookmarkRow && row.newAction != null && field._model.actionsEnabled;
    return _FooterBox(
      child: Row(
        spacing: 16,
        children: <Widget>[
          Expanded(child: lead),
          if (key != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 7,
              children: <Widget>[
                Text(key, style: keyStyle),
                const ZsKbd('↵'), // l10n-ignore: a key glyph
              ],
            ),
          if (alt) _NewHereKey(style: keyStyle),
        ],
      ),
    );
  }
}

/// The footer's second key on a ref row: ⌘↵ runs New change here.
class _NewHereKey extends StatelessWidget {
  const _NewHereKey({required this.style});

  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 7,
    children: <Widget>[
      Text(context.l10n.refsNewHere, style: style),
      const ZsKbd('⌘↵'), // l10n-ignore: a key glyph
    ],
  );
}

/// A revset error of the last request (item 8): jj's message, and the expression with its span underlined.
class _ErrorFooter extends StatelessWidget {
  const _ErrorFooter({required this.error, required this.expression});

  final ZanshinFfiException error;
  final String expression;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final RevsetErrorDetail? detail = error.revsetError;
    final RevsetSpan? span = detail?.span;
    final TextStyle code = ZsType.id.copyWith(color: colors.textMuted);
    final List<InlineSpan> parts;
    if (span == null || expression.isEmpty) {
      parts = <InlineSpan>[TextSpan(text: expression, style: code)];
    } else {
      final (:int start, :int end) = revsetSpanUtf16(expression, span);
      final int stop = math.min(expression.length, math.max(end, start + 1));
      parts = <InlineSpan>[
        // change-id-ignore: the revset up to its error.
        TextSpan(text: expression.substring(0, start), style: code),
        TextSpan(
          text: expression.substring(start, stop),
          style: code.copyWith(
            color: colors.rem,
            decoration: TextDecoration.underline,
            decorationColor: colors.rem,
            decorationThickness: 1.5,
          ),
        ),
        TextSpan(text: expression.substring(stop), style: code),
      ];
    }
    return _FooterBox(
      child: Semantics(
        identifier: 'graph-search-error',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: <Widget>[
            Text(
              detail?.message ?? error.context ?? error.code,
              style: ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1.3, color: colors.rem),
            ),
            if (expression.isNotEmpty)
              Text.rich(TextSpan(children: parts), key: const ValueKey<String>('graph-search-error-span')),
          ],
        ),
      ),
    );
  }
}

/// A Recent row; a bookmark or tag go-to goes where the ref points now, else (the ref is gone) to the change it was
/// recorded on. A change beyond the view comes from [search]'s lookup; null while only its commit id is known, which
/// must not stand in the change id's place.
GraphSearchRow? _recentRow(
  GraphSearchIndex index,
  GraphRecent recent,
  GraphSearchController search,
) => switch (recent) {
  GraphRecentGoTo(changeId: final String recorded, :final String? bookmark, :final bool tag) => () {
    final GraphSearchRef? ref = bookmark == null
        ? null
        : (tag ? index.tags : index.bookmarks).where((r) => r.display == bookmark).firstOrNull;
    final String key = ref?.key ?? recorded;
    final GraphSearchChange? change = index.change(key) ?? search.recentChange(key);
    if (change == null && ref == null && graphFullCommitId.hasMatch(key)) {
      return null;
    }
    return bookmark == null
        ? GraphChangeRow(
            change ?? GraphSearchChange(key: key, commitId: '', changeId: ZsChangeId(key), inView: false),
            GraphChangeMatch.recent,
            score: 0,
          )
        : GraphBookmarkRow(bookmark, ref?.key ?? change?.key ?? key, ref: ref, tag: tag, change: change, score: 0);
  }(),
  GraphRecentFilter(:final GraphFilter filter) => GraphFilterRow(
    filter,
    GraphFilterRowKind.recent,
    filter.value,
    score: 0,
  ),
};

/// What one place of the suggestion list shows.
enum _Slot { recentHeader, fallback, groupHeader, row, nothing }

/// The suggestion list's places in order, each with its row or group index: Recent's header and its [recentRows]
/// rows without [suggestions]; else the fallback note, each group's header (when shown) and rows, and the
/// nothing-found note.
List<(_Slot, int)> _suggestionSlots(GraphSuggestions? suggestions, int recentRows, GraphSearchScope scope) {
  if (suggestions == null) {
    return <(_Slot, int)>[
      if (recentRows > 0) (_Slot.recentHeader, 0),
      for (var i = 0; i < recentRows; i++) (_Slot.row, i),
    ];
  }
  final List<GraphSearchGroup> groups = suggestions.groups;
  final slots = <(_Slot, int)>[];
  if (suggestions.fallback) {
    slots.add((_Slot.fallback, 0));
  }
  var i = 0;
  for (var g = 0; g < groups.length; g++) {
    final GraphSearchGroup group = groups[g];
    if (group.labelled &&
        (scope == GraphSearchScope.any || suggestions.fallback || scope == GraphSearchScope.description)) {
      slots.add((_Slot.groupHeader, g));
    }
    for (final GraphSearchRow _ in group.rows) {
      slots.add((_Slot.row, i++));
    }
  }
  if (groups.isEmpty) {
    slots.add((_Slot.nothing, 0));
  }
  return slots;
}

String _number(AppLocalizations s, int n) => NumberFormat.decimalPattern(s.localeName).format(n);

/// A filter row's [count] as its meta says it: "N changes", or the cap's "N+".
String _countText(AppLocalizations s, RevsetCount count) {
  final String number = _number(s, count.capped ? graphSearchCountCap : count.n);
  return count.capped ? s.graphSearchCountCapped(number) : s.graphSearchCount(count.n, number);
}

/// A suggestion row's icon; null for an author row (it shows the avatar) and a more row.
String? _suggestionIcon(GraphSearchRow row) => switch (row) {
  GraphChangeRow() => ZI.change,
  GraphBookmarkRow(:final bool tag) => tag ? ZI.tag : ZI.bookmark,
  GraphFilterRow(:final GraphFilterRowKind kind, :final GraphFilter filter) => switch (kind) {
    GraphFilterRowKind.author => null,
    GraphFilterRowKind.contains => ZI.user,
    GraphFilterRowKind.dir => ZI.folder,
    GraphFilterRowKind.path || GraphFilterRowKind.glob => ZI.file,
    GraphFilterRowKind.description => ZI.description,
    GraphFilterRowKind.recent => _scopeIcon(filter.scope),
  },
  GraphMoreRow() => null,
  GraphRefusalRow() => ZI.alert,
};

/// The pill's tooltip: the scope searched in while focused or at a filter, else the default search or the shown
/// variant.
String _pillTooltip(AppLocalizations s, _SearchFieldController field, String scopeName) {
  final String? variant = field._currentVariant;
  final String? variantName = variant == null ? null : field._variantName(s, variant);
  return field._focus.hasFocus || variantName == null
      ? s.graphSearchSearchIn(scopeName)
      : field._atDefault
      ? s.graphSearchDefault(variantName)
      : s.graphSearchShowing(variantName);
}

String _scopeIcon(GraphSearchScope scope) => switch (scope) {
  GraphSearchScope.any => ZI.search,
  GraphSearchScope.change => ZI.change,
  GraphSearchScope.bookmark => ZI.bookmark,
  GraphSearchScope.tag => ZI.tag,
  GraphSearchScope.author => ZI.user,
  GraphSearchScope.file => ZI.file,
  GraphSearchScope.description => ZI.description,
};

TextStyle _weight(TextStyle style, int weight) => style.copyWith(
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  fontVariations: <FontVariation>[FontVariation.weight(weight.toDouble())],
);

/// One line of [text] in [style], cut with an ellipsis.
class _PlainText extends StatelessWidget {
  const _PlainText(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: style);
}

/// `$`: a variant that draws the graph (DS search.css:22).
class _Dollar extends StatelessWidget {
  const _Dollar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 14,
      height: 14,
      child: Center(
        child: Text(
          r'$', // l10n-ignore: a symbol
          style: _weight(ZsType.id, 600).copyWith(fontSize: ZsType.fsBase, height: 1, color: color),
        ),
      ),
    ),
  );
}

/// An author's initial in an 18 px circle (DS search.css:73-74, SearchPopover.jsx `SearchAvatar`): `--fs-xs` 600 in
/// `--text-muted` on `--fl-on`; on the keyboard row `--accent-text`, transparent, an inset 1 px `--accent-ring`.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.active});

  final String name;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? null : colors.flOn,
          border: active ? Border.all(color: colors.accentRing) : null,
        ),
        child: Text(
          // change-id-ignore: an author's initial.
          name.trim().characters.take(1).toString(),
          style: _weight(
            ZsType.body,
            600,
          ).copyWith(fontSize: ZsType.fsXs, height: 1, color: active ? colors.accentText : colors.textMuted),
        ),
      ),
    );
  }
}

/// A small tag (DS search.css:72).
class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.flHover,
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusTag),
      ),
      child: SizedBox(
        height: 18,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: ZsType.body.copyWith(fontSize: ZsType.fsSm, height: 1, color: colors.textDim),
            ),
          ),
        ),
      ),
    );
  }
}

/// A list heading in caps, with an optional note or action (DS search.css:46-50).
class _Header extends StatelessWidget {
  const _Header(this.label, {this.note, this.action, this.onAction});

  final String label;
  final String? note;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? action = this.action;
    final String? note = this.note;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 12,
        children: <Widget>[
          Expanded(
            child: Text(ZsType.caps(label), style: ZsType.capsLabel.copyWith(color: colors.textDim)),
          ),
          if (note != null)
            Text(
              note,
              style: ZsType.body.copyWith(fontSize: ZsType.fsId, height: 1.2, color: colors.textFaint),
            ),
          if (action != null)
            // A click keeps focus in the field; no Tab stop of its own (Claude's proposal).
            Semantics(
              button: true,
              identifier: 'graph-search-clear-recent',
              onTap: onAction,
              child: GestureDetector(
                excludeFromSemantics: true,
                onTap: onAction,
                child: Text(
                  action,
                  style: _weight(ZsType.body, 500).copyWith(fontSize: ZsType.fsId, height: 1.2, color: colors.textDim),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
    child: SizedBox(height: 1, child: ColoredBox(color: ZsColors.of(context).flBorder)),
  );
}

/// The footer band under a list (DS search.css:78).
class _FooterBox extends StatelessWidget {
  const _FooterBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: ZsColors.of(context).flBorder)),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 38),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
        child: Align(alignment: AlignmentDirectional.centerStart, child: child),
      ),
    ),
  );
}

/// The field's ✕ (DS search.css:30-32): 22 px, radius `--radius-sm`. It takes no focus, so a click keeps the field's.
/// Its press follows the tap, so a pointer dragged off ends it.
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.tooltip, required this.onPressed});

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return ZsTooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        identifier: 'graph-search-clear',
        onTap: onPressed,
        child: ZsHoverPressBuilder(
          onTap: onPressed,
          builder: (context, {required hovered, required pressed}) => DecoratedBox(
            decoration: BoxDecoration(
              color: pressed ? colors.flPress : (hovered ? colors.flOn : const Color(0x00000000)),
              borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusSm),
            ),
            child: SizedBox.square(
              dimension: 22,
              child: Center(
                child: ZanshinIcon(
                  ZI.close,
                  size: ZsIconSize.xs,
                  color: hovered || pressed ? colors.text : colors.textDim,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The well (DS search.css:7-8): `--fl-hover`, a 1 px border and the focus halo outside it.
class _WellPainter extends CustomPainter {
  _WellPainter({
    required this.fill,
    required this.border,
    required this.halo,
    required this.radius,
    required this.haloWidth,
  });

  final Color fill;
  final Color border;
  final Color halo;
  final double radius;
  final double haloWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    if (halo.a > 0) {
      canvas.drawDRRect(rrect.inflate(haloWidth), rrect, Paint()..color = halo);
    }
    canvas.drawRRect(rrect, Paint()..color = fill);
    if (border.a > 0) {
      canvas.drawDRRect(rrect, rrect.deflate(1), Paint()..color = border);
    }
  }

  @override
  bool shouldRepaint(_WellPainter old) =>
      old.fill != fill ||
      old.border != border ||
      old.halo != halo ||
      old.radius != radius ||
      old.haloWidth != haloWidth;
}
