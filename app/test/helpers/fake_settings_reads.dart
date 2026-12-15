// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// The Settings window's repository reads for tests: two remotes, `origin` the default fetch remote, `main`, `dev` and
/// `c++20` on it; [count], [errors] and [members] scripted. As jj, a revset count resolves only what the test
/// registered in [resolves] (the page's own count is registered), and refuses everything else; a cap of 0 only resolves,
/// so it counts nothing and never sees [evaluationErrors]. The remote verbs log their call in [verbs] and change
/// [remoteList] unless [verbError] fails them; an add answers [addWarnings].
class FakeSettingsReads implements SettingsRepoReads {
  /// The Immutable commits count's expression.
  static const immutableCountExpression = '::immutable_heads() ~ root()';

  /// Expressions that do not parse or resolve: their count is an error at any cap.
  final errors = <String, ZanshinFfiException>{};

  /// Expressions that resolve and fail on evaluation: their count is an error above a cap of 0.
  final evaluationErrors = <String, ZanshinFfiException>{};

  /// Expressions jj resolves, each to [count] up to the call's cap.
  final resolves = <String>{immutableCountExpression};

  /// Each revset's members; an unscripted revset fails like an unread repository.
  final members = <String, List<RevsetMember>>{};

  /// Every remote verb, as `add <name> <url> <push>`, `rename <old> <new>`, `set-url <name> <url> <push>`,
  /// `remove <name>`.
  final verbs = <String>[];

  var count = const RevsetCount(n: 14, capped: false, error: null);

  /// The remotes.
  var remoteList = <Remote>[
    const Remote(name: 'origin', url: 'git@github.com:ralph/myapp.git', pushUrl: null),
    const Remote(name: 'upstream', url: 'https://github.com/acme/myapp.git', pushUrl: null),
  ];

  /// The default fetch remotes, as far as [remoteList] has them: jj keeps only defaults that exist.
  var fetchDefault = const <String>['origin'];

  /// While set, reading the remotes waits for it.
  Completer<void>? remotesGate;

  /// While set, a remote verb waits for it.
  Completer<void>? verbGate;

  /// While set, a revset count waits for it (the recount after a remote verb's re-read, for one).
  Completer<void>? countGate;

  /// While set, a remote verb fails with it.
  Object? verbError;

  /// While set, the remotes, the bookmarks, the revset counts and the revset members fail with it.
  Object? readError;

  /// While set, only the default fetch remotes fail with it, as jj does for a `git.fetch` of a wrong type.
  Object? fetchDefaultError;

  /// While set, only the default push remotes fail with it, as jj does for a `git.push` of a wrong type.
  Object? pushDefaultError;

  /// While set, only a remote's bookmarks fail with it.
  Object? remoteBookmarksError;

  /// While set, only the revset members fail with it.
  Object? membersError;

  /// What an add warns.
  var addWarnings = const <ZanshinWarning>[];

  /// How many times the remotes were read.
  var remotesReads = 0;

  @override
  Future<List<Remote>> remotes() async {
    remotesReads++;
    await remotesGate?.future;
    _throwReadError();
    return List<Remote>.of(remoteList);
  }

  @override
  Future<List<ZanshinWarning>> remoteAdd({required String name, required String url, String? pushUrl}) => _verb(
    'add $name $url $pushUrl',
    () => remoteList = <Remote>[...remoteList, Remote(name: name, url: url, pushUrl: pushUrl)],
    addWarnings,
  );

  @override
  Future<List<ZanshinWarning>> remoteRename(String oldName, String newName) => _verb(
    'rename $oldName $newName',
    () => remoteList = <Remote>[
      for (final Remote r in remoteList)
        if (r.name == oldName) Remote(name: newName, url: r.url, pushUrl: r.pushUrl) else r,
    ],
  );

  @override
  Future<List<ZanshinWarning>> remoteSetUrl({required String name, String? url, String? pushUrl}) => _verb(
    'set-url $name $url $pushUrl',
    () => remoteList = <Remote>[
      for (final Remote r in remoteList)
        if (r.name == name) Remote(name: name, url: url ?? r.url, pushUrl: pushUrl ?? r.pushUrl) else r,
    ],
  );

  @override
  Future<List<ZanshinWarning>> remoteRemove(String name) => _verb(
    'remove $name',
    () => remoteList = <Remote>[
      for (final Remote r in remoteList)
        if (r.name != name) r,
    ],
  );

  @override
  Future<List<String>> defaultFetchRemotes() async {
    if (fetchDefaultError case final error?) {
      throw error;
    }
    return _existing(fetchDefault);
  }

  @override
  Future<List<String>> defaultPushRemotes() async {
    if (pushDefaultError case final error?) {
      throw error;
    }
    return _existing(const <String>['upstream']);
  }

  @override
  Future<List<String>> remoteBookmarks(String remote) async {
    if (remoteBookmarksError case final error?) {
      throw error;
    }
    return const <String>['main', 'dev', 'c++20', 'ümlaut'];
  }

  @override
  Future<List<String>> localBookmarks() async {
    _throwReadError();
    return const <String>['c++20', 'develop', 'main'];
  }

  @override
  Future<RevsetCounts> revsetCounts(List<String> expressions, {required int cap}) async {
    await countGate?.future;
    _throwReadError();
    return RevsetCounts(
      <RevsetCount>[
        for (final String expression in expressions)
          if (errors[expression] case final ZanshinFfiException error)
            RevsetCount(n: 0, capped: false, error: error)
          else if (evaluationErrors[expression] case final ZanshinFfiException error)
            RevsetCount(n: 0, capped: false, error: cap == 0 ? null : error)
          else if (resolves.contains(expression))
            switch (cap) {
              0 => const RevsetCount(n: 0, capped: false, error: null),
              _ when count.n > cap => RevsetCount(n: cap, capped: true, error: null),
              _ => count,
            }
          else
            RevsetCount(
              n: 0,
              capped: false,
              error: ZanshinFfiException('jj.revset_resolution_error', "Revision `$expression` doesn't exist"),
            ),
      ],
      const <ZanshinWarning>[],
    );
  }

  @override
  Future<List<RevsetMember>> revsetMembers(String revset) async {
    _throwReadError();
    if (membersError case final error?) {
      throw error;
    }
    return members[revset] ?? (throw const ZanshinFfiException('jj.revset_resolution_error', 'unscripted'));
  }

  List<String> _existing(List<String> defaults) => <String>[
    for (final String name in defaults)
      if (remoteList.any((remote) => remote.name == name)) name,
  ];

  void _throwReadError() {
    if (readError case final error?) {
      throw error;
    }
  }

  Future<List<ZanshinWarning>> _verb(String call, VoidCallback apply, [List<ZanshinWarning>? warnings]) async {
    verbs.add(call);
    await verbGate?.future;
    final Object? error = verbError;
    if (error != null) {
      throw error;
    }
    apply();
    return warnings ?? const <ZanshinWarning>[];
  }
}
