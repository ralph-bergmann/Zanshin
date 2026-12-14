// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// A bookmark or tag that a message names.
@immutable
class ShellRef {
  /// The ref [name], on [remote] for a remote one.
  const ShellRef(this.kind, String this.name, {this.remote}) : symbol = null;

  /// The remote ref that jj prints as [symbol], for a message that has nothing but jj's text.
  const ShellRef.symbol(this.kind, String this.symbol) : name = null, remote = null;

  /// A bookmark or a tag: both can have the same name.
  final RefKind kind;

  /// The name alone; null for a ref known by its [symbol].
  final String? name;

  /// The remote; null for a local ref.
  final String? remote;

  /// `NAME@REMOTE` as jj prints it; null for a ref known by its [name]. The two are never compared: a local bookmark can be
  /// called `a@b`.
  final String? symbol;
}

/// Which refs a list shows or a message names: the verbs, labels and drag follow it.
enum RefKind {
  /// jj's bookmarks.
  bookmark,

  /// jj's tags.
  tag,
}

/// The name of [ref] in a message. A toast draws it as any other text; the bell's list makes it a link.
class ShellRefSpan extends TextSpan {
  /// [ref]'s name [text] in [style].
  const ShellRefSpan(this.ref, {required String super.text, super.style});

  /// What the text names.
  final ShellRef ref;
}
