// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:inject_annotation/inject_annotation.dart';

import '../graph/active_graph.dart';
import '../projects/project_repos.dart' show ProjectRepo;
import '../projects/project_session.dart';
import '../shell/shell_toasts.dart';
import 'project_scope.dart';

/// The project window's graph host state: one [ProjectScope] per open [ProjectRepo] of [_session], its toasts in the
/// window's queue, recreated when the repository changes and disposed with the view model. It publishes the graph to
/// the window's [ActiveGraph] (the menu bar's View, Change, Go, Undo and Find) and clears that binding, if it is still
/// its own, before it disposes the scope.
@inject
class ProjectGraphHostViewModel extends ChangeNotifier {
  /// The host state over the open project.
  ProjectGraphHostViewModel(this._session, this._scopes);

  final ProjectSession _session;
  final ProjectComponentFactory _scopes;

  late ShellToasts _toasts;
  late ActiveGraph _activeGraph;
  ProjectRepo? _repo;
  String? _root;
  ProjectScope? _scope;

  /// The open repository's objects; null without one.
  ProjectScope? get scope => _scope;

  /// Follows the session's repository, the scopes' toasts in [toasts], each scope's graph published to [activeGraph].
  void start(ShellToasts toasts, ActiveGraph activeGraph) {
    _toasts = toasts;
    _activeGraph = activeGraph;
    _session.addListener(_sync);
    _sync();
  }

  /// The scope's `SyncModel.reload` (the project read, the graph and the remotes, then its toast); without a scope one
  /// [ProjectSession.refresh].
  void reload() {
    final ProjectScope? scope = _scope;
    if (scope == null) {
      _session.refresh();
      return;
    }
    unawaited(scope.sync.reload());
  }

  @override
  void dispose() {
    _session.removeListener(_sync);
    _drop();
    super.dispose();
  }

  void _sync() {
    final ProjectRepo? repo = _session.repo;
    final String? root = _session.current?.path;
    if (identical(repo, _repo) && root == _root) {
      return;
    }
    _drop();
    _repo = repo;
    _root = root;
    if (repo != null && root != null) {
      final ProjectScope scope = _scope = _scopes.create(repo, root, _toasts).scope;
      _activeGraph.value = scope.binding;
    }
    notifyListeners();
  }

  /// Unbinds the menu (only its own binding) before the model it names is disposed.
  void _drop() {
    final ProjectScope? scope = _scope;
    if (scope == null) {
      return;
    }
    if (identical(_activeGraph.value, scope.binding)) {
      _activeGraph.value = null;
    }
    scope.dispose();
    _scope = null;
  }
}
