// SPDX-License-Identifier: MIT

import 'package:zanshin_core/zanshin_core.dart' show ZanshinFfiException;

/// jj's line above git's own lines when git failed a fetch or a push.
const jjGitFailedLine = 'Git process failed: External git program failed:'; // l10n-ignore: jj's text

/// The line above git's own lines when git failed the check of a remote: the bridge words it without jj's prefix.
const jjGitCheckFailedLine = 'External git program failed:'; // l10n-ignore: jj's text

/// jj's text of [error], its code when it has none, then its hints: [jjTextWithHints].
String jjErrorText(ZanshinFfiException error) => jjTextWithHints(error.context ?? error.code, error.hints);

/// jj's [text], then its [hints], one per line. Some of jj's texts end with a line break (git's lines, a config file that
/// is no TOML), which would show as an empty line before whatever follows.
String jjTextWithHints(String text, Iterable<String> hints) => <String>[text.trimRight(), ...hints].join('\n');

/// What git wrote below jj's [line] at the start of [text]; null when [text] begins with something else or git wrote
/// nothing.
String? gitLinesBelow(String line, String text) {
  final String said = text.startsWith(line) ? text.substring(line.length).trim() : '';
  return said.isEmpty ? null : said;
}
