// SPDX-License-Identifier: MIT

import 'package:inject_annotation/inject_annotation.dart';

import 'shell_toasts.dart';

/// The toasts and the messages of every project opened since the app started, by the project's root folder.
///
/// They belong to the app, not to the project window: a project that comes back, also after its window was closed,
/// finds its messages again.
@inject
@singleton
class ProjectToasts {
  final _byRoot = <String, ShellToasts>{};

  /// The toasts of the project at [root].
  ShellToasts of(String root) => _byRoot[root] ??= ShellToasts();
}
