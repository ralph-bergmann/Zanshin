// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import 'graph_change_id.dart';
import 'graph_layout.dart';
import 'graph_outcome_names.dart' show graphFullChangeId, graphFullCommitId, graphKeysLookup;
import 'graph_search_index.dart';
import 'graph_search_store.dart';
import 'graph_shown_view.dart';
import 'graph_source.dart';
import 'graph_view_model.dart';
import 'revset_configs/revset_config_expression.dart';

final _log = Logger('zanshin.graph.search');

/// The cap of a suggestion's count (Story 10.21 item 4): a capped count reads "10,000+".
const graphSearchCountCap = 10000;

/// How many changes a description lookup beyond the view asks for.
const _foundLimit = 8;

/// What a `findChanges` lookup brought for one input: the changes, and jj's refusal of the input as a symbol.
typedef GraphSearchFinds = ({List<GraphSearchChange> found, String? refusal});

/// Focuses the search field with its text selected (⌘F, `/`); false when the field is disabled.
typedef SearchFieldFocus = ValueGetter<bool>;

/// The graph search (Story 10.21): it owns what the graph shows ([view], persisted per repository through its
/// [GraphSearchStore]) and drives [model] — `setRevset` for the default search, `all()` and a filter, `goTo` for a
/// visible go-to target, `goToHidden` for one beyond the view — and keeps Recent (10 stored, 6 shown per scope).
///
/// It also feeds the suggestions: the bookmarks, the tags, @'s paths and `user.email`, read once per operation
/// ([prepare]); `findChanges` lookups and op-pinned counts, cached per (operation, expression) and batched per [pause]
/// in typing.
class GraphSearchController extends ChangeNotifier {
  /// The search of [model] over [_source], its state in [_store].
  GraphSearchController({
    required this.model,
    required this._source,
    required GraphSearchStore store,
    ValueListenable<AppSettings>? settings,
    this.pause = const Duration(milliseconds: 150),
  }) : _store = store,
       _settings = settings,
       _view = store.loadView(),
       _recent = store.loadRecent() {
    _view = _resolvable(_view);
    _sent = revsetOf(_view);
    _seen = (configs: configurations.revsetConfigs, home: configurations.effectiveRevsetDefault);
    settings?.addListener(_configurationsChanged);
  }

  /// How many Recent entries are stored.
  static const maxRecent = 10;

  /// How many Recent entries show.
  static const shownRecent = 6;

  static RevsetConfiguration? _configuration(GraphSettings settings, String id) {
    for (final RevsetConfiguration c in settings.revsetConfigs) {
      if (c.id == id) {
        return c;
      }
    }
    return null;
  }

  static String? _defaultRevset(GraphSettings settings) {
    final String id = settings.effectiveRevsetDefault;
    return switch (id) {
      revsetDefaultLog => null,
      revsetDefaultAll => GraphAllView.expression,
      _ => revsetConfigText(_configuration(settings, id)!),
    };
  }

  static Future<T> _read<T>(AsyncValueGetter<T> call, T fallback) async {
    try {
      return await call();
    } on ZanshinFfiException catch (error) {
      _log.warning('a search read failed: ${error.code}');
      return fallback;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return fallback;
    }
  }

  static String _cacheKey(String op, String expression) => '$op\n$expression';

  static List<({String expression, int limit})> _lookupsFor(GraphSearchScope scope, String query) {
    final String q = query.trim();
    if (q.length < 2 ||
        !(scope == GraphSearchScope.any || scope == GraphSearchScope.change || scope == GraphSearchScope.description)) {
      return const <({String expression, int limit})>[];
    }
    return <({String expression, int limit})>[
      // The input as `-r <input>` resolves it: bookmark, tag, change or commit prefix, jj's ambiguity refusal.
      if (scope != GraphSearchScope.description) (expression: jjRevsetSymbol(q), limit: 1),
      (expression: descriptionRevset(q, caseInsensitive: true), limit: _foundLimit),
    ];
  }

  /// The graph's view model.
  final GraphViewModel model;

  final GraphSearchSource _source;
  final GraphSearchStore _store;

  /// The settings holding the jj log configurations and the default search (Story 10.22, `graph`), global; null
  /// knows none (`jj log` is the default).
  final ValueListenable<AppSettings>? _settings;

  /// The pause in typing a batch of counts and lookups waits for.
  final Duration pause;

  final _counts = <String, RevsetCount>{};
  final _countsAsked = <String>{};
  final _pendingCounts = <String>{};
  final _lookups = <String, Object>{};
  final _lookupsAsked = <String>{};
  final _pendingLookups = <({String expression, int limit})>{};
  final _foundContent = <String, GraphCommitContent>{};

  late ({List<RevsetConfiguration> configs, String home}) _seen;

  GraphShownView _view;
  List<GraphRecent> _recent;
  var _disposed = false;

  /// The revset the last request for [view] sent.
  String? _sent;

  /// While set, a configuration change sends nothing ([showSaving]).
  var _holding = false;

  /// How the field takes focus; the field sets it (null on dispose).
  SearchFieldFocus? fieldFocus;

  /// How an open jj log Configurations window selects a configuration by its id; the window sets it (null without one).
  ValueChanged<String>? selectConfiguration;

  String? _preparedOp;
  var _bookmarks = const <Bookmark>[];
  var _tags = const <Tag>[];
  var _files = const <String>[];
  String? _email;
  var _emailRead = false;
  Timer? _batch;
  String? _cacheOp;

  /// What the graph shows.
  GraphShownView get view => _view;

  /// The revset [view] sends; null for the effective `revsets.log`. Pass it to the model's first request.
  String? get revset => revsetOf(_view);

  /// The id of the configuration [view] shows, also as the default search; null when it shows none.
  String? get shownConfiguration => switch (_view) {
    GraphDefaultSearch() => _configuration(configurations, defaultSearch)?.id,
    GraphConfigView(:final String id) => id,
    GraphLogView() || GraphAllView() || GraphFilterView() => null,
  };

  /// The configurations and the default search, as stored.
  GraphSettings get configurations => _settings?.value.graph ?? const GraphSettings();

  /// The default search's value: `log`, `all` or a configuration id ([GraphSettings.effectiveRevsetDefault]).
  String get defaultSearch => configurations.effectiveRevsetDefault;

  /// The default search's revset ([revsetOf] of [GraphShownView.defaultSearch]).
  String? get defaultSearchRevset => revsetOf(GraphShownView.defaultSearch);

  /// Recent, newest first (at most [maxRecent]).
  List<GraphRecent> get recent => List<GraphRecent>.unmodifiable(_recent);

  /// `user.email`, once [prepare] read it.
  String? get userEmail => _email;

  /// The lookup of the Recent go-tos beyond the view; null without one.
  ({String expression, int limit})? get _recentLookup {
    final GraphLayout? layout = model.layout;
    final keys = <String>{
      for (final GraphRecent r in _recent)
        if (r case GraphRecentGoTo(changeId: final String key)
            when layout?.indexOfKey(key) == null &&
                (graphFullChangeId.hasMatch(key) || graphFullCommitId.hasMatch(key)))
          key,
    };
    return keys.isEmpty ? null : graphKeysLookup(keys);
  }

  /// The revset [view] sends: null for `jj log` (the effective `revsets.log`); the default search and a configuration
  /// resolve through [configurations] — a vanished configuration reads as the default search.
  String? revsetOf(GraphShownView view) => switch (view) {
    GraphDefaultSearch() => _defaultRevset(configurations),
    GraphLogView() => null,
    GraphAllView() => GraphAllView.expression,
    GraphConfigView(:final String id) => switch (_configuration(configurations, id)) {
      final RevsetConfiguration c => revsetConfigText(c),
      null => _defaultRevset(configurations),
    },
    GraphFilterView(:final GraphFilter filter) => filter.revset,
  };

  /// The default search: one request for its revset ([defaultSearchRevset]).
  void showDefault() => show(GraphShownView.defaultSearch);

  /// The built-in `jj log`: one request for the effective `revsets.log`.
  void showLog() => show(const GraphLogView());

  /// `all()`: one request.
  void showAll() => show(const GraphAllView());

  /// [showAll] that leaves the stored view as it is: the way out of a failing search must not lose it.
  void showAllForNow() {
    _setView(const GraphAllView(), save: false);
    model.setRevset(_sent);
  }

  /// The configuration [id]: one request for its expression (the default search's when it is gone).
  void showConfig(String id) => show(GraphConfigView(id));

  /// Shows [view] in one request.
  void show(GraphShownView view) {
    _setView(_resolvable(view));
    model.setRevset(_sent);
  }

  /// Runs [save] (a configurations write, which notifies synchronously) and shows [view] with what it saved: one
  /// request, whatever [save] changed (the window's OK).
  void showSaving(GraphShownView view, VoidCallback save) {
    _holding = true;
    try {
      save();
    } finally {
      _holding = false;
    }
    show(view);
  }

  /// Applies [filter]: one request for its revset, run in `all()`, and a Recent entry.
  void apply(GraphFilter filter) {
    _addRecent(GraphRecentFilter(filter));
    show(GraphFilterView(filter));
  }

  /// Goes to [key] (item 5): a shown one is selected, revealed and pulsed without a request; one beyond the view
  /// switches to `all()` in one request that lands it, or [otherKey] when `all()` lacks [key].
  /// A bookmark or [tag] go-to keeps the ref's [bookmark] name in Recent; with [recent] false (a rail pick, 10.14)
  /// nothing enters it. While a failed load stands ([GraphViewModel.error]) it changes nothing: the graph shown is not
  /// the current one, and the repaired one must load the same view.
  void goTo(String key, {String? bookmark, bool tag = false, String? otherKey, bool recent = true}) {
    if (model.error != null) {
      return;
    }
    if (recent) {
      _addRecent(GraphRecentGoTo(key, bookmark: bookmark, tag: tag));
    }
    if (model.layout?.indexOfKey(key) != null) {
      model.goTo(key);
      notifyListeners();
      return;
    }
    _setView(const GraphAllView());
    model.goToHidden(key, otherKey: otherKey);
  }

  /// A gap's "Show in `all()`" (Story 10.19): [GraphViewModel.showGap]'s one `show` and one request; once that is
  /// issued the field reads `$ all()` (an active filter is replaced, it stays in Recent). A failed `show` changes
  /// nothing.
  Future<void> showGap(GraphGapTarget gap) async {
    if (await model.showGap(gap) && !_disposed) {
      _setView(const GraphAllView());
    }
  }

  /// Focuses the field with its text selected (⌘F, `/`); false when there is none or it is disabled.
  bool focusField() => fieldFocus?.call() ?? false;

  /// Clears Recent.
  void clearRecent() {
    _recent = <GraphRecent>[];
    _store.saveRecent(_recent);
    _notify();
  }

  /// The Recent entries [scope] lists while its field is empty, at most [shownRecent]: a go-to whose change is absent
  /// from a shown `all()` layout is hidden.
  List<GraphRecent> recentFor(GraphSearchScope scope) {
    final GraphLayout? layout = model.layout;
    final bool all = _view is GraphAllView && layout != null;
    return _recent
        .where(
          (r) => switch (r) {
            GraphRecentGoTo(:final String changeId, :final String? bookmark, :final bool tag) =>
              (scope == GraphSearchScope.any ||
                      (scope == GraphSearchScope.change && bookmark == null) ||
                      (scope == GraphSearchScope.bookmark && bookmark != null && !tag) ||
                      (scope == GraphSearchScope.tag && bookmark != null && tag)) &&
                  !(all && layout.indexOfKey(changeId) == null),
            GraphRecentFilter(:final GraphFilter filter) => scope == GraphSearchScope.any || scope == filter.scope,
          },
        )
        .take(shownRecent)
        .toList();
  }

  /// Reads the bookmarks, the tags and @'s paths once per operation, and `user.email` once it answers (the field
  /// opened).
  Future<void> prepare() async {
    final String? op = model.layout?.operationId;
    // No layout yet: nothing to pin the reads to; the landing layout's notify asks again. Behind a failed load jj may
    // refuse the reads too, and the repaired graph can land at the same operation.
    if (op == null || op == _preparedOp || model.error != null) {
      return;
    }
    _preparedOp = op;
    final (List<Bookmark>, List<Tag>, List<String>, String?) read = await (
      _read(_source.bookmarks, const <Bookmark>[]),
      _read(_source.tags, const <Tag>[]),
      _read(_source.files, const <String>[]),
      _emailRead ? Future<String?>.value(_email) : _read<String?>(_source.userEmail, null),
    ).wait;
    if (_disposed || _preparedOp != op) {
      return;
    }
    _bookmarks = read.$1;
    _tags = read.$2;
    _files = read.$3;
    _email = read.$4;
    // An unset or failed read is asked again with the next operation.
    _emailRead = read.$4 != null;
    notifyListeners();
  }

  /// The suggestions' index for [scope] and [query]: the shown layout and its content, the bookmarks, tags and paths of
  /// [prepare], and what the lookups for them found.
  GraphSearchIndex index(GraphSearchScope scope, String query) {
    final GraphLayout? layout = model.layout;
    return GraphSearchIndex.build(
      layout: layout,
      content: layout == null ? null : model.content,
      bookmarks: _bookmarks,
      tags: _tags,
      paths: _files,
      found: finds(scope, query)?.found ?? const <GraphSearchChange>[],
      userEmail: _email,
    );
  }

  /// [expression]'s count at the shown layout's operation; null until it arrives. A count with an `error` shows none.
  RevsetCount? countOf(String expression) {
    final String? op = model.layout?.operationId;
    return op == null ? null : _counts[_cacheKey(op, expression)];
  }

  /// Asks for the counts of [expressions] not yet asked at this operation, after the next pause in typing.
  void wantCounts(Iterable<String> expressions) {
    final String? op = model.layout?.operationId;
    if (op == null) {
      return;
    }
    _sync(op);
    var added = false;
    for (final e in expressions) {
      if (_countsAsked.add(_cacheKey(op, e))) {
        _pendingCounts.add(e);
        added = true;
      }
    }
    if (added) {
      _schedule();
    }
  }

  /// Asks `findChanges` over `all()` for [query] in [scope] (the input as a revset symbol; its text in descriptions),
  /// after the next pause in typing.
  void lookup(GraphSearchScope scope, String query) => _ask(_lookupsFor(scope, query));

  /// Asks `findChanges` for the changes of the Recent go-tos beyond the view, which [recentChange] answers.
  void lookupRecent() => _ask(<({String expression, int limit})>[?_recentLookup]);

  /// The change of the Recent go-to to [key] beyond the view, as [lookupRecent] found it; null before it answered, and
  /// when jj no longer knows it.
  GraphSearchChange? recentChange(String key) {
    final GraphLayout? layout = model.layout;
    final String? op = layout?.operationId;
    final String? expression = _recentLookup?.expression;
    final Object? result = op == null || expression == null ? null : _lookups[_cacheKey(op, expression)];
    final FoundChange? found = result is FoundChanges
        ? result.entries.where((f) => f.commitId == key || f.changeId == key).firstOrNull
        : null;
    return found == null ? null : _change(layout!, found, symbol: false);
  }

  /// What the lookups for [query] in [scope] found so far; null before any answered.
  GraphSearchFinds? finds(GraphSearchScope scope, String query) {
    final GraphLayout? layout = model.layout;
    final String? op = layout?.operationId;
    final List<({String expression, int limit})> lookups = _lookupsFor(scope, query);
    if (op == null || lookups.isEmpty) {
      return null;
    }
    final found = <GraphSearchChange>[];
    String? refusal;
    var any = false;
    for (final l in lookups) {
      final bool symbol = l.limit == 1 && scope != GraphSearchScope.description;
      switch (_lookups[_cacheKey(op, l.expression)]) {
        case final FoundChanges result:
          any = true;
          for (final FoundChange f in result.entries) {
            found.add(_change(layout!, f, symbol: symbol));
          }
        case final ZanshinFfiException error:
          any = true;
          final RevsetErrorKind? kind = error.revsetError?.kind;
          if (kind == RevsetErrorKind.ambiguousChangeIdPrefix || kind == RevsetErrorKind.ambiguousCommitIdPrefix) {
            refusal = error.context;
          }
      }
    }
    return any ? (found: found, refusal: refusal) : null;
  }

  @override
  void dispose() {
    _disposed = true;
    _settings?.removeListener(_configurationsChanged);
    _batch?.cancel();
    super.dispose();
  }

  /// [view], or the default search when it names a configuration that is gone.
  GraphShownView _resolvable(GraphShownView view) =>
      view is GraphConfigView && _configuration(configurations, view.id) == null ? GraphShownView.defaultSearch : view;

  /// The configurations changed: a vanished shown configuration falls back to the default search, and a changed
  /// expression of what the graph shows redraws it in one request.
  void _configurationsChanged() {
    final GraphSettings now = configurations;
    final ({List<RevsetConfiguration> configs, String home}) seen = (
      configs: now.revsetConfigs,
      home: now.effectiveRevsetDefault,
    );
    // Every other settings write (a card width, the view this controller saves) is none of its business.
    if (_disposed || seen == _seen) {
      return;
    }
    _seen = seen;
    final GraphShownView view = _resolvable(_view);
    if (view != _view) {
      _view = view;
      _store.saveView(view);
    }
    final String? revset = revsetOf(_view);
    if (!_holding && revset != _sent) {
      _sent = revset;
      model.setRevset(revset);
    }
    _notify();
  }

  void _setView(GraphShownView view, {bool save = true}) {
    _view = view;
    _sent = revsetOf(view);
    if (save) {
      _store.saveView(view);
    }
    _notify();
  }

  /// Asks for those of [lookups] not yet asked at this operation, after the next pause in typing.
  void _ask(List<({String expression, int limit})> lookups) {
    final String? op = model.layout?.operationId;
    if (op == null) {
      return;
    }
    _sync(op);
    var added = false;
    for (final l in lookups) {
      if (_lookupsAsked.add(_cacheKey(op, l.expression))) {
        _pendingLookups.add(l);
        added = true;
      }
    }
    if (added) {
      _schedule();
    }
  }

  void _addRecent(GraphRecent entry) {
    _recent = <GraphRecent>[entry, ..._recent.where((r) => r != entry)].take(maxRecent).toList();
    _store.saveRecent(_recent);
  }

  /// Drops every cache and pending ask when the shown layout's operation moved on: they are per operation.
  void _sync(String op) {
    if (op == _cacheOp) {
      return;
    }
    _cacheOp = op;
    _counts.clear();
    _countsAsked.clear();
    _pendingCounts.clear();
    _lookups.clear();
    _lookupsAsked.clear();
    _pendingLookups.clear();
    _foundContent.clear();
  }

  GraphSearchChange _change(GraphLayout layout, FoundChange f, {required bool symbol}) {
    final String key = graphGoToKey(layout, f.shownId, f.commitId);
    final GraphCommitContent? content = _foundContent[f.commitId];
    return GraphSearchChange(
      key: key,
      commitId: f.commitId,
      commitPrefixLength: f.commitPrefixLen,
      changeId: f.shownId,
      subject: content?.subject,
      authorName: content?.authorName ?? '',
      authorEmail: content?.authorEmail ?? '',
      inView: layout.indexOfKey(key) != null,
      timestampMs: content?.timestampMs,
      symbolMatch: symbol,
      bodyMatch: !symbol,
    );
  }

  void _schedule() {
    _batch?.cancel();
    _batch = Timer(pause, () => unawaited(_flush()));
  }

  Future<void> _flush() async {
    final String? op = model.layout?.operationId;
    if (op != null) {
      _sync(op);
    }
    final List<String> counts = _pendingCounts.toList();
    final List<({String expression, int limit})> lookups = _pendingLookups.toList();
    _pendingCounts.clear();
    _pendingLookups.clear();
    if (op == null) {
      return;
    }
    await (_countBatch(op, counts), _lookupBatch(op, lookups)).wait;
  }

  Future<void> _countBatch(String op, List<String> expressions) async {
    if (expressions.isEmpty) {
      return;
    }
    List<RevsetCount> counts;
    try {
      counts = await _source.revsetCounts(op, expressions, cap: graphSearchCountCap);
    } on ZanshinFfiException catch (error) {
      _log.warning('counting search rows failed: ${error.code}');
      counts = <RevsetCount>[for (final _ in expressions) RevsetCount(n: 0, capped: false, error: error)];
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    }
    if (op != _cacheOp) {
      return;
    }
    for (var i = 0; i < expressions.length && i < counts.length; i++) {
      _counts[_cacheKey(op, expressions[i])] = counts[i];
    }
    _notify();
  }

  Future<void> _lookupBatch(String op, List<({String expression, int limit})> lookups) async {
    if (lookups.isEmpty) {
      return;
    }
    final String shortPrefixes = model.logDefaults?.shortPrefixes ?? '';
    final hidden = <String>{};
    await Future.wait(<Future<void>>[
      for (final ({String expression, int limit}) l in lookups) _lookupOne(op, l, shortPrefixes, hidden),
    ]);
    if (op != _cacheOp) {
      return;
    }
    if (hidden.isNotEmpty) {
      try {
        final Map<String, GraphCommitContent> page = await _source.content(op, hidden.toList());
        if (op == _cacheOp) {
          _foundContent.addAll(page);
        }
      } on ZanshinFfiException catch (error) {
        _log.warning('loading found changes failed: ${error.code}');
        // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
      } on RepoHandleClosedError {
        // The project closed: the lookups already kept are still announced.
      }
    }
    _notify();
  }

  /// Runs the lookup [l] at [op] and keeps its result or error; adds the found changes whose content is neither
  /// shown nor loaded into the caller's [hidden] set, in place.
  Future<void> _lookupOne(
    String op,
    ({String expression, int limit}) l,
    String shortPrefixes,
    Set<String> hidden,
  ) async {
    try {
      final FoundChanges result = await _source.findChanges(
        op,
        l.expression,
        limit: l.limit,
        shortPrefixes: shortPrefixes,
      );
      if (op != _cacheOp) {
        return;
      }
      _lookups[_cacheKey(op, l.expression)] = result;
      final GraphLayout? layout = model.layout;
      for (final FoundChange f in result.entries) {
        if (layout?.indexOfKey(graphGoToKey(layout, f.shownId, f.commitId)) == null &&
            !_foundContent.containsKey(f.commitId)) {
          hidden.add(f.commitId);
        }
      }
    } on ZanshinFfiException catch (error) {
      if (op == _cacheOp) {
        _lookups[_cacheKey(op, l.expression)] = error;
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to keep.
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}
