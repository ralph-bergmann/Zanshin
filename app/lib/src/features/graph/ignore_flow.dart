// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsTextEditingController;

import '../shell/shell_toasts.dart';
import 'graph_actions.dart';
import 'graph_layout.dart' show GraphLayout;
import 'graph_toasts.dart' show noIgnoreFileToast, refusalToast;
import 'graph_view_model.dart';

/// `RepoHandle.ignoreOptions`: the ignore files and the rules for `path`, a [folder] or a file.
typedef IgnoreOptionsRead = Future<IgnoreOptions> Function(String path, {required bool folder});

/// `RepoHandle.ignoreMatches`: the tracked files `rule` matches in the file at `place`.
typedef IgnoreMatchesRead = Future<List<IgnoreMatch>> Function(String path, IgnorePlace place, String rule);

/// The way from "Ignore…" in the inspector's file menu to the written rule: [open] reads what the dialog needs and
/// shows it, [confirm] runs [GraphIgnore] through [graph]. A refusal stays in the dialog; a first read that fails or
/// finds no ignore file is a toast, because there is no dialog yet.
class IgnoreFlow extends ChangeNotifier {
  /// The flow over [graph]'s runner, which reads through [options] and [matches].
  IgnoreFlow({required this.graph, required this.options, required this.matches, this.toasts});

  /// The graph's view model: the runner of every verb.
  final GraphViewModel graph;

  /// Reads the ignore files and the rules.
  final IgnoreOptionsRead options;

  /// Reads the matched files.
  final IgnoreMatchesRead matches;

  /// The project window's toasts, or null.
  final ShellToasts? toasts;

  /// The overlay that shows the dialog.
  final portal = OverlayPortalController();

  IgnoreDialogModel? _dialog;

  // The graph the dialog's files were read beside.
  GraphLayout? _layout;
  var _opening = false;
  var _closing = false;
  var _disposed = false;

  /// What the dialog shows, or null.
  IgnoreDialogModel? get dialog => _dialog;

  /// Whether the dialog leaves.
  bool get closing => _closing;

  /// "Ignore…" of [path], a [folder] or a file.
  Future<void> open(String path, {required bool folder}) async {
    if (_opening || _dialog != null) {
      return;
    }
    _opening = true;
    _layout = graph.layout;
    try {
      final IgnoreOptions read = await options(path, folder: folder);
      if (read.targets.isEmpty) {
        toasts?.show(noIgnoreFileToast(), live: !_disposed);
        return;
      }
      final model = IgnoreDialogModel(path: path, folder: folder, options: read, matches: matches);
      await model._follow();
      final ZanshinFfiException? error = model.readError;
      if (_disposed || error != null) {
        model.dispose();
        if (error != null) {
          throw error;
        }
        return;
      }
      _dialog = model;
      _closing = false;
      notifyListeners();
      portal.show();
      graph.addListener(_graphChanged);
      _graphChanged();
    } on ZanshinFfiException catch (error) {
      toasts?.show(refusalToast(error), live: !_disposed);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project was left.
    } finally {
      _opening = false;
    }
  }

  /// The dialog's confirm: writes the rule and stops tracking the checked files, then the dialog leaves.
  Future<void> confirm() async {
    final IgnoreDialogModel? model = _dialog;
    if (model == null || _closing || !model.ready || !graph.actionsEnabled) {
      return;
    }
    model._start();
    GraphActionResult? result;
    try {
      result = await graph.run(
        GraphIgnore(path: model.path, place: model.place, rule: model.rule, untrack: model.untrack),
      );
    } finally {
      if (!_disposed) {
        model._ended(result is GraphActionRefused ? result.error : null);
      }
    }
    if (_disposed) {
      return;
    }
    if (result is GraphActionDone) {
      cancel();
    } else {
      _graphChanged();
    }
  }

  /// The dialog's Cancel and Esc.
  void cancel() {
    if (_dialog != null && !_closing) {
      _closing = true;
      notifyListeners();
    }
  }

  /// The dialog has left.
  void closed() {
    final IgnoreDialogModel? model = _dialog;
    _dialog = null;
    graph.removeListener(_graphChanged);
    portal.hide();
    if (model != null) {
      // The dialog leaves the tree in the next frame's build.
      WidgetsBinding.instance.addPostFrameCallback((_) => model.dispose());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    graph.removeListener(_graphChanged);
    _dialog?.dispose();
    super.dispose();
  }

  /// A new graph can mean another `@`: a file that was new may be committed now, which needs the warning. While the
  /// dialog's own rule is written its files stay, because they are what the user confirmed.
  void _graphChanged() {
    final IgnoreDialogModel? model = _dialog;
    if (model == null || _closing || model.busy || identical(_layout, graph.layout)) {
      return;
    }
    _layout = graph.layout;
    model._reread();
  }
}

/// One ignore dialog: the rule the user composes for [path] and the matched files with their checks. Rust composes the
/// rules; only the typed [pattern] is the user's own text, taken as it is.
class IgnoreDialogModel extends ChangeNotifier {
  /// The dialog for [path], a [folder] or a file, with the first choice that fits. [options] has one ignore file at
  /// least.
  IgnoreDialogModel({required this.path, required this.folder, required this.options, required this.matches})
    : _choice = IgnoreChoice.values.where((choice) => _placeFor(options, choice) != null).firstOrNull {
    _place = _placeFor(options, _choice) ?? options.targets.first.place;
    pattern = ZsTextEditingController(
      text:
          options.rules[(IgnoreChoice.extension, _place)] ??
          options.rules[(IgnoreChoice.name, _place)] ??
          options.rules[(IgnoreChoice.folder, _place)],
    );
  }

  /// The first place [choice] fits, the project first.
  static IgnorePlace? _placeFor(IgnoreOptions options, IgnoreChoice? choice) => options.targets
      .map((target) => target.place)
      .where((place) => options.rules.containsKey((choice, place)))
      .firstOrNull;

  /// Whether [a] and [b] show the same files in the same groups.
  static bool _same(List<IgnoreMatch> a, List<IgnoreMatch> b) {
    List<(String, bool)> shown(List<IgnoreMatch> files) => <(String, bool)>[
      for (final IgnoreMatch file in files) (file.path, file.committed),
    ];
    return listEquals(shown(a), shown(b));
  }

  /// The clicked file or folder.
  final String path;

  /// Whether [path] is a folder.
  final bool folder;

  /// The ignore files, and every choice's rule for each.
  final IgnoreOptions options;

  /// Reads the matched files.
  final IgnoreMatchesRead matches;

  /// The typed pattern.
  late final ZsTextEditingController pattern;

  /// The list's scroll position.
  final scroll = ScrollController();

  // The checks the user set; every other file has the start's.
  final _checks = <String, bool>{};

  // The groups the user unfolded (true) or folded, by whether their files are committed.
  final _unfolded = <bool, bool>{};
  ({int groups, int files}) _startSize = (groups: 0, files: 0);

  IgnoreChoice? _choice;
  late IgnorePlace _place;

  // The rule the shown files belong to, and whether they must be read again.
  (IgnorePlace, String)? _shown;
  var _outdated = false;
  var _files = const <IgnoreMatch>[];
  var _reading = false;
  var _busy = false;
  var _disposed = false;
  ZanshinFfiException? _readError;
  ZanshinFfiException? _error;

  /// What the rule names; null is the typed pattern.
  IgnoreChoice? get choice => _choice;

  /// The ignore file the rule goes to.
  IgnorePlace get place => _place;

  /// The choices that fit at one place at least.
  List<IgnoreChoice> get choices => <IgnoreChoice>[
    for (final IgnoreChoice choice in IgnoreChoice.values)
      if (_placeFor(options, choice) != null) choice,
  ];

  /// The ignore files the chosen rule can go to.
  List<IgnoreTarget> get targets => <IgnoreTarget>[
    for (final IgnoreTarget target in options.targets)
      if (_choice == null || options.rules.containsKey((_choice, target.place))) target,
  ];

  /// The exact line.
  String get rule => options.rules[(_choice, _place)] ?? pattern.text;

  /// The matched files no parent of `@` has.
  Iterable<IgnoreMatch> get fresh => _files.where((file) => !file.committed);

  /// The matched files a parent of `@` has.
  Iterable<IgnoreMatch> get committed => _files.where((file) => file.committed);

  /// The size of the first list of the rule's files: whether that one fits decides how the groups start. Reading the
  /// same rule's files again leaves it, so no group folds or unfolds by itself.
  ({int groups, int files}) get startSize => _startSize;

  /// The checked files, which jj stops tracking.
  List<String> get untrack => <String>[
    for (final IgnoreMatch file in _files)
      if (checked(file)) file.path,
  ];

  /// Why jj could not say which files the rule matches.
  ZanshinFfiException? get readError => _readError;

  /// Why the last confirm was refused.
  ZanshinFfiException? get error => _error;

  /// Whether the confirmed rule is being written.
  bool get busy => _busy;

  /// Whether the shown files belong to the shown rule, and there is a rule.
  bool get ready => !blank && !_busy && _readError == null && _shown == (_place, rule);

  /// Whether the typed pattern is no rule yet.
  // No text with a NUL can go to Rust: the call throws.
  bool get blank => rule.trim().isEmpty || rule.contains('\u0000');

  /// Whether jj stops tracking [file]. From the start that is every new file and what was clicked: nothing committed
  /// that the user did not pick.
  bool checked(IgnoreMatch file) =>
      _checks[file.path] ?? (!file.committed || file.path == path || (folder && file.path.startsWith('$path/')));

  /// Checks every one of [files], or none.
  void check(Iterable<IgnoreMatch> files, {required bool on}) {
    for (final file in files) {
      _checks[file.path] = on;
    }
    notifyListeners();
  }

  /// Whether the user unfolded the group of the [committed] or the new files; null while it is as it started.
  bool? unfolded({required bool committed}) => _unfolded[committed];

  /// Unfolds the group of the [committed] or the new files, or folds it.
  void unfold({required bool committed, required bool on}) {
    _unfolded[committed] = on;
    notifyListeners();
  }

  /// Chooses what the rule names; the place moves where that choice does not fit.
  void choose(IgnoreChoice? next) {
    _choice = next;
    if (next != null && !options.rules.containsKey((next, _place))) {
      _place = _placeFor(options, next) ?? _place;
    }
    ruleChanged();
  }

  /// Chooses the ignore file.
  void addTo(IgnorePlace next) {
    _place = next;
    ruleChanged();
  }

  /// The rule may be another one: its files are read. The last refusal was about the old rule.
  void ruleChanged() {
    _error = null;
    notifyListeners();
    unawaited(_follow());
  }

  @override
  void dispose() {
    _disposed = true;
    pattern.dispose();
    scroll.dispose();
    super.dispose();
  }

  /// Reads the files again: the rule is the same, `@` may not be. The last refusal stays, and so does "Ignore": the
  /// graph also reloads without a change of `@`, and a click in that moment must not be lost.
  void _reread() {
    _outdated = true;
    unawaited(_follow());
  }

  /// Reads the files of the rule until they belong to the one shown: one read at a time, and the last rule wins.
  Future<void> _follow() async {
    if (_reading) {
      return;
    }
    _reading = true;
    while (!_disposed && (_outdated || _shown != (_place, rule))) {
      final (IgnorePlace, String) wanted = (_place, rule);
      _outdated = false;
      ZanshinFfiException? error;
      var files = const <IgnoreMatch>[];
      if (!blank) {
        try {
          files = await matches(path, wanted.$1, wanted.$2);
        } on ZanshinFfiException catch (refused) {
          error = refused;
          // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
        } on RepoHandleClosedError {
          break;
        }
      }
      if (!_disposed) {
        _show(files, wanted);
        _readError = error;
        notifyListeners();
      }
    }
    _reading = false;
  }

  /// Shows [read], the files of the place and rule [wanted]: the clicked file first, the others in their order. Other
  /// files for another place or rule start with the groups as they fit. A read of the same rule that finds none or
  /// fails does not: its next files keep the folding.
  void _show(List<IgnoreMatch> read, (IgnorePlace, String) wanted) {
    final files = <IgnoreMatch>[
      ...read.where((file) => file.path == path),
      ...read.where((file) => file.path != path),
    ];
    if (_startSize.files == 0 || (_shown != wanted && (_files.isEmpty || !_same(_files, files)))) {
      _unfolded.clear();
      _startSize = (groups: files.map((file) => file.committed).toSet().length, files: files.length);
    }
    _files = files;
    _shown = wanted;
  }

  void _start() {
    _busy = true;
    _error = null;
    notifyListeners();
  }

  void _ended(ZanshinFfiException? error) {
    _busy = false;
    _error = error;
    notifyListeners();
  }
}
