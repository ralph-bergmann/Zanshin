// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart' show TopologyRef, TopologyRefKind;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../graph/graph_layout.dart' show jjRevsetSymbol;
import '../graph/immutable_reasons.dart' show builtinImmutableHeads, immutableBuiltins, splitRevsetUnion;

export '../projects/projects_environment.dart' show effectiveConfigEntry;

/// The config key the Immutable commits page writes.
const immutableHeadsKey = 'revset-aliases."immutable_heads()"'; // l10n-ignore: jj's config key

/// The config key History › Trunk writes.
const trunkKey = 'revset-aliases."trunk()"'; // l10n-ignore: jj's config key

/// `revset-aliases."immutable_heads()"` as the Immutable commits page's controls (Story 11.7): the four built-ins,
/// the bookmark chips (`present(<name>)`), "Other people's changes" and a custom revset.
@immutable
class ImmutableHeads {
  /// The controls; jj's default when nothing is given.
  const ImmutableHeads({
    this.builtins = const <String>{...immutableBuiltins},
    this.bookmarks = const <String>[],
    this.others = false,
    this.custom = '',
  });

  /// Maps [alias] — the effective alias's text, or null when it is unset (jj's default) — onto the controls: its
  /// top-level `|` terms; `builtin_immutable_heads()` turns all four built-ins on, a built-in its switch,
  /// `present(x)` with `x` spelled as [compose] writes it, or a bare identifier among the local [bookmarks], a chip
  /// (any other bare symbol — `@-`, `main@origin`, a change id, a tag — stays custom), [othersImmutableTerm] its
  /// switch, the rest the custom revset in order, `none()` nothing.
  factory ImmutableHeads.parse(String? alias, {Iterable<String> bookmarks = const <String>[]}) {
    if (alias == null) {
      return const ImmutableHeads();
    }
    final Set<String> known = bookmarks.toSet();
    final builtins = <String>{};
    final chips = <String>[];
    var others = false;
    final custom = <String>[];
    for (final String term in splitRevsetUnion(alias)) {
      final String compact = term.replaceAll(RegExp(r'\s+'), '');
      if (term == builtinImmutableHeads) {
        builtins.addAll(immutableBuiltins);
      } else if (immutableBuiltins.contains(term)) {
        builtins.add(term);
      } else if (compact == _othersCompact || '($compact)' == _othersCompact) {
        others = true;
      } else if (term == 'none()') {
        // Nothing: the empty set.
      } else if (_bookmarkOf(term, known) case final String name when !chips.contains(name)) {
        chips.add(name);
      } else {
        custom.add(term);
      }
    }
    return ImmutableHeads(builtins: builtins, bookmarks: chips, others: others, custom: custom.join(' | '));
  }

  /// The bookmark name of a `present(x)` [term] whose `x` is the name as [jjRevsetSymbol] spells it, or of a bare
  /// identifier [term] among the [known] bookmarks, else null. Only the page's own spelling is a chip, so a parsed
  /// alias composes back to the same text.
  static String? _bookmarkOf(String term, Set<String> known) {
    if (term.startsWith('present(') && term.endsWith(')')) {
      final String inner = term.substring('present('.length, term.length - 1);
      final String? name = inner.startsWith('"') ? _revsetStringValue(inner) : inner;
      return name != null && name.isNotEmpty && jjRevsetSymbol(name) == inner ? name : null;
    }
    return known.contains(term) && jjRevsetSymbol(term) == term ? term : null;
  }

  /// The built-ins on, as their revset calls.
  final Set<String> builtins;

  /// The bookmark chips, by name.
  final List<String> bookmarks;

  /// Whether "Other people's changes" is on.
  final bool others;

  /// The custom revset, trimmed; empty for none.
  final String custom;

  /// Whether the controls write jj's default.
  bool get isDefault => compose() == builtinImmutableHeads;

  @override
  int get hashCode => Object.hash(Object.hashAllUnordered(builtins), Object.hashAll(bookmarks), others, custom);

  /// The alias the controls write: the built-ins (or `builtin_immutable_heads()` when all four are on), the chips as
  /// `present(<name>)`, [othersImmutableTerm], the custom revset — joined with ` | ` (the lowest precedence, so no term
  /// needs parentheses); `none()` when nothing is on.
  String compose() {
    final bool all = immutableBuiltins.every(builtins.contains);
    final String customText = custom.trim();
    final parts = <String>[
      if (all) builtinImmutableHeads else ...immutableBuiltins.where(builtins.contains),
      for (final String name in bookmarks) 'present(${jjRevsetSymbol(name)})',
      if (others) othersImmutableTerm,
      if (customText.isNotEmpty) customText,
    ];
    return parts.isEmpty ? 'none()' : parts.join(' | ');
  }

  /// A copy with the given fields replaced.
  ImmutableHeads copyWith({Set<String>? builtins, List<String>? bookmarks, bool? others, String? custom}) =>
      ImmutableHeads(
        builtins: builtins ?? this.builtins,
        bookmarks: bookmarks ?? this.bookmarks,
        others: others ?? this.others,
        custom: custom ?? this.custom,
      );

  @override
  bool operator ==(Object other) =>
      other is ImmutableHeads &&
      setEquals(other.builtins, builtins) &&
      listEquals(other.bookmarks, bookmarks) &&
      other.others == others &&
      other.custom == custom;
}

/// One commit a revset denotes, as the Immutable commits page names it.
@immutable
class RevsetMember {
  /// A member with its [refs], its [changeId] and whether it [isRoot].
  const RevsetMember({this.refs = const <TopologyRef>[], this.changeId = const ZsChangeId(''), this.isRoot = false});

  /// Its bookmarks then tags, local and remote.
  final List<TopologyRef> refs;

  /// Its change id.
  final ZsChangeId changeId;

  /// Whether it is the root commit.
  final bool isRoot;
}

/// jj's ignored remote, the colocated Git repository's refs (`parse_remote_refs_arguments`, jj-lib 0.46 `revset.rs`).
const _gitRemote = 'git'; // l10n-ignore: jj's remote name

/// The names [term] (one of [immutableBuiltins] after `trunk()`) matches among its [members]: `tags()` the local tags,
/// the untracked terms the untracked remote refs of their kind as `name@remote`; deduplicated, in [members]' order.
List<String> matchNames(List<RevsetMember> members, String term) => <String>{
  for (final RevsetMember member in members)
    for (final TopologyRef ref in member.refs)
      if (switch (term) {
        'tags()' => ref.kind == TopologyRefKind.tag && ref.remote == null, // l10n-ignore: jj's revset
        'untracked_remote_bookmarks()' => _untrackedRemote(ref, TopologyRefKind.bookmark), // l10n-ignore: jj's revset
        'untracked_remote_tags()' => _untrackedRemote(ref, TopologyRefKind.tag), // l10n-ignore: jj's revset
        _ => false,
      })
        if (ref.remote == null) ref.name else _remoteName(ref),
}.toList();

/// One label of the heads line: a name, or the change id of a commit without one.
typedef HeadLabel = ({String name, ZsChangeId? changeId});

/// The heads line's labels: each member as its local refs' names, else its remote refs (`name@remote`, not `git`), else
/// `root()` for the root, else its change id; deduplicated.
List<HeadLabel> headLabels(List<RevsetMember> members) {
  final labels = <HeadLabel>{};
  for (final member in members) {
    final List<String> local = _localNames(member);
    final List<String> names = local.isNotEmpty ? local : _remoteNames(member);
    if (names.isEmpty && !member.isRoot) {
      labels.add((name: member.changeId.short(), changeId: member.changeId));
    } else {
      labels.addAll(<HeadLabel>[
        for (final String name in names.isEmpty ? const <String>['root()'] : names) // l10n-ignore: jj's revset
          (name: name, changeId: null),
      ]);
    }
  }
  return labels.toList();
}

/// The label of the [count] names left out of a list.
typedef MoreLabel = String Function(int count);

/// [names] cut to [cap], then [more] of the rest's count as the last item.
List<String> nameList(List<String> names, int cap, MoreLabel more) =>
    names.length <= cap ? names : <String>[...names.take(cap), more(names.length - cap)];

/// The text of a TOML string value ([toml] as `jj config list` reads it: a basic `"…"`, a literal `'…'` or a
/// multi-line `"""…"""` / `'''…'''` string), or null when [toml] is not a string (a list, a table, a number).
String? tomlStringValue(String? toml) {
  final String? text = toml?.trim();
  if (text == null || text.length < 2) {
    return null;
  }
  if (_multilineStringValue(text) case final String body) {
    return body;
  }
  if (text.startsWith("'") && text.endsWith("'")) {
    return text.substring(1, text.length - 1);
  }
  if (!text.startsWith('"') || !text.endsWith('"')) {
    return null;
  }
  return _unescape(text.substring(1, text.length - 1));
}

/// [text] as a TOML string, in the DS's order: double quotes when it holds no double quote, backslash or control
/// character; else single quotes when it holds no single quote and no control character but tab; else an escaped
/// basic string. [tomlStringValue] reads it back as [text].
String tomlString(String text) {
  // TOML allows no control character but tab in a literal string, and none unescaped in a basic one.
  final bool control = text.runes.any((c) => (c < 0x20 && c != 0x09) || c == 0x7F);
  if (!control && !text.contains(RegExp('["\\\\\t]'))) {
    return '"$text"';
  }
  if (!control && !text.contains("'")) {
    return "'$text'";
  }
  final out = StringBuffer('"');
  for (final int c in text.runes) {
    out.write(switch (c) {
      0x22 => r'\"',
      0x5C => r'\\',
      0x08 => r'\b',
      0x09 => r'\t',
      0x0A => r'\n',
      0x0C => r'\f',
      0x0D => r'\r',
      < 0x20 || 0x7F => '\\u${c.toRadixString(16).toUpperCase().padLeft(4, '0')}',
      _ => String.fromCharCode(c),
    });
  }
  return (out..write('"')).toString();
}

/// "Other people's changes", jj's own example term.
const othersImmutableTerm = '(trunk().. & ~mine())'; // l10n-ignore: jj's revset

/// [othersImmutableTerm] without whitespace, for matching.
const _othersCompact = '(trunk()..&~mine())';

/// A remote ref's display name, `name@remote`.
String _remoteName(TopologyRef ref) => '${ref.name}@${ref.remote}';

/// Whether [ref] is a remote ref of [kind] that jj counts as untracked.
bool _untrackedRemote(TopologyRef ref, TopologyRefKind kind) =>
    ref.kind == kind && ref.remote != null && ref.remote != _gitRemote && !ref.tracked;

/// The names of [member]'s local refs.
List<String> _localNames(RevsetMember member) => <String>[
  for (final TopologyRef ref in member.refs)
    if (ref.remote == null) ref.name,
];

/// [member]'s remote refs as `name@remote`, without the `git` remote.
List<String> _remoteNames(RevsetMember member) => <String>[
  for (final TopologyRef ref in member.refs)
    if (ref.remote != null && ref.remote != _gitRemote) _remoteName(ref),
];

/// The text of a multi-line TOML string ([text] as `"""…"""` or `'''…'''`), or null when [text] is not one.
String? _multilineStringValue(String text) {
  for (final quote in <String>["'''", '"""']) {
    if (text.length >= 6 && text.startsWith(quote) && text.endsWith(quote)) {
      String body = text.substring(3, text.length - 3);
      // TOML drops a newline right after the opening delimiter.
      if (body.startsWith('\r\n')) {
        body = body.substring(2);
      } else if (body.startsWith('\n')) {
        body = body.substring(1);
      }
      return quote == "'''" ? body : _unescape(body);
    }
  }
  return null;
}

/// A basic string's [body] with its escapes resolved.
String _unescape(String body) {
  final out = StringBuffer();
  for (var i = 0; i < body.length; i++) {
    final String c = body[i];
    if (c != r'\' || i + 1 >= body.length) {
      out.write(c);
      continue;
    }
    final String next = body[++i];
    switch (next) {
      case 'n':
        out.write('\n');
      case 't':
        out.write('\t');
      case 'r':
        out.write('\r');
      case 'b':
        out.write('\b');
      case 'f':
        out.write('\f');
      case 'u' || 'U':
        i += _writeUnicodeEscape(out, body: body, at: i, letter: next);
      default:
        out.write(next);
    }
  }
  return out.toString();
}

/// Writes the `\u` or `\U` escape whose [letter] sits at index [at] of [body] to [out]; returns how many hex digits it
/// consumed (none when they are missing, invalid or above U+10FFFF, and then the escape stays as written).
int _writeUnicodeEscape(StringBuffer out, {required String body, required int at, required String letter}) {
  final length = letter == 'u' ? 4 : 8;
  // Exactly [length] hex digits: int.tryParse alone would accept a sign.
  final String? digits = RegExp('[0-9a-fA-F]{$length}').matchAsPrefix(body, at + 1)?[0];
  final int? code = digits == null ? null : int.parse(digits, radix: 16);
  if (code == null || code > 0x10FFFF) {
    out.write('\\$letter');
    return 0;
  }
  out.writeCharCode(code);
  return length;
}

/// The text of [literal] when it is exactly one revset string literal (`"…"` with jj's escapes `\" \\ \t \r \n \0
/// \e \xHH`, revset.pest), else null.
String? _revsetStringValue(String literal) {
  if (literal.length < 2 || !literal.endsWith('"')) {
    return null;
  }
  final out = StringBuffer();
  final int end = literal.length - 1;
  for (var i = 1; i < end; i++) {
    final String c = literal[i];
    if (c == '"') {
      return null;
    }
    if (c != r'\') {
      out.write(c);
      continue;
    }
    if (++i >= end) {
      return null;
    }
    switch (literal[i]) {
      case '"' || r'\':
        out.write(literal[i]);
      case 't':
        out.write('\t');
      case 'r':
        out.write('\r');
      case 'n':
        out.write('\n');
      case '0':
        out.writeCharCode(0);
      case 'e':
        out.writeCharCode(0x1B);
      case 'x' when i + 2 < end && RegExp('[0-9a-fA-F]{2}').matchAsPrefix(literal, i + 1) != null:
        out.writeCharCode(int.parse(literal.substring(i + 1, i + 3), radix: 16));
        i += 2;
      default:
        return null;
    }
  }
  return out.toString();
}
