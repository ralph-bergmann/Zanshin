// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show RevsetCounts, ZanshinFfiException;

/// jj's default for `immutable_heads()`.
const builtinImmutableHeads = 'builtin_immutable_heads()'; // l10n-ignore: jj's revset

/// What [builtinImmutableHeads] stands for, in the jj CLI's order (`cli/src/config/revsets.toml` @ v0.46.0).
const immutableBuiltins = <String>[
  'trunk()', // l10n-ignore: jj's revset
  'tags()', // l10n-ignore: jj's revset
  'untracked_remote_bookmarks()', // l10n-ignore: jj's revset
  'untracked_remote_tags()', // l10n-ignore: jj's revset
];

/// [revset]'s top-level `|` terms, trimmed, empty ones dropped: a `|` inside parentheses or a quoted string does not
/// split. `builtin_immutable_heads() | present(develop) | heads(foo)` → those three.
List<String> splitRevsetUnion(String revset) {
  final terms = <String>[];
  final current = StringBuffer();
  var depth = 0;
  String? quote;
  for (var i = 0; i < revset.length; i++) {
    final String c = revset[i];
    if (quote != null) {
      current.write(c);
      if (c == r'\' && quote == '"' && i + 1 < revset.length) {
        current.write(revset[++i]);
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    switch (c) {
      case '"' || "'":
        quote = c;
      case '(':
        depth++;
      case ')':
        depth--;
      case '|' when depth == 0:
        terms.add(current.toString());
        current.clear();
        continue;
    }
    current.write(c);
  }
  terms.add(current.toString());
  return <String>[
    for (final String term in terms)
      if (term.trim() case final String trimmed when trimmed.isNotEmpty) trimmed,
  ];
}

/// Counts revsets at an operation, as `RepoHandle.revsetCounts`.
typedef ImmutableReasonCounts = Future<RevsetCounts> Function(
  String operationId,
  List<String> expressions, {
  required int cap,
});

/// Why a change is immutable (Story 11.7, I7/I8): the first top-level term of `immutable_heads()` whose ancestors
/// hold it, verbatim (jj's text) — `trunk()` for a change below trunk.
///
/// The alias is read once per operation ([readAlias]: its effective text, null when unset) and split into its
/// top-level `|` terms, `builtin_immutable_heads()` expanded to the CLI's v0.46.0 definition ([immutableBuiltins]).
/// For a commit it asks [counts] for `<commitId> & ::(<term>)` per term (cap 1); the first with a match is the
/// reason. Answers are cached per (operation, commit); a failed read answers null.
class ImmutableReasons {
  /// The reasons over [readAlias] and [counts].
  ImmutableReasons({required this.readAlias, required this.counts});

  /// The effective `revset-aliases."immutable_heads()"` text, or null when it is unset.
  final AsyncValueGetter<String?> readAlias;

  /// `revsetCounts` at an operation.
  final ImmutableReasonCounts counts;
  final _cache = <(String, String), Future<String?>>{};

  String? _termsOperation;
  late Future<List<String>> _terms;

  /// The reason [commitId] is immutable at [operationId], or null when none is known.
  Future<String?> reasonOf(String operationId, String commitId) {
    if (_termsOperation != operationId) {
      _termsOperation = operationId;
      _terms = _readTerms();
      _cache.clear();
    }
    final Future<List<String>> terms = _terms;
    return _cache.putIfAbsent((operationId, commitId), () => _reason(terms, operationId, commitId));
  }

  /// Drops the terms and every cached answer: a config write changes the alias without an operation.
  void invalidate() {
    _termsOperation = null;
    _cache.clear();
  }

  Future<List<String>> _readTerms() async {
    final String alias = await readAlias() ?? builtinImmutableHeads;
    return <String>[
      for (final String term in splitRevsetUnion(alias))
        if (term == builtinImmutableHeads) ...immutableBuiltins else term,
    ];
  }

  Future<String?> _reason(Future<List<String>> termsRead, String operationId, String commitId) async {
    try {
      final List<String> terms = await termsRead;
      if (terms.isEmpty) {
        return null;
      }
      final RevsetCounts answer = await counts(operationId, <String>[
        for (final String term in terms) '$commitId & ::($term)',
      ], cap: 1);
      for (var i = 0; i < terms.length && i < answer.length; i++) {
        if (answer[i].error == null && answer[i].n > 0) {
          return terms[i];
        }
      }
      return null;
    } on ZanshinFfiException {
      return null;
    }
  }
}

/// Provides the open repository's [ImmutableReasons] to the graph's peek and inspector (Story 11.7); null without one.
class ImmutableReasonScope extends InheritedWidget {
  /// Provides [reasons] to [child].
  const ImmutableReasonScope({required this.reasons, required super.child, super.key});

  /// The nearest reasons, or null.
  // WHY: a lookup read by other libraries (immutable_reason_builder.dart).
  // ignore: extra_lints/prefer_widget_private_members
  static ImmutableReasons? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ImmutableReasonScope>()?.reasons;

  /// The reasons, or null.
  final ImmutableReasons? reasons;

  @override
  bool updateShouldNotify(ImmutableReasonScope oldWidget) => !identical(reasons, oldWidget.reasons);
}
