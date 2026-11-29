// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:zanshin_settings/zanshin_settings.dart' show FileMask, GeneralSettings, SettingsChange, SettingsStore;

// File masks (design `Inspector Extras Study.html` §4): one app-wide list of IntelliJ-style masks in
// `general.fileMasks`; ticked ones hide matching rows from the inspector's and the operation view's file lists.

/// The compiled masks of one `general.fileMasks` value: build it once per settings value, never per row.
///
/// An entry splits at commas into trimmed, non-empty masks and matches a path when any of them does. A mask without
/// `/` matches the file name (after the last `/`), one with `/` the whole repo path (a leading `/` dropped). `**/` is
/// zero or more whole folders, any other `**` any characters, `*` any characters but `/`, `?` one character but `/`;
/// the rest is literal; anchored at both ends; case-sensitive.
class FileMaskMatcher {
  /// The matcher of [masks].
  FileMaskMatcher(this.masks)
    : _entries = <List<({RegExp pattern, bool byPath})>>[for (final FileMask mask in masks) _compile(mask.mask)];

  /// Whether [entry] holds at least one usable mask (`,` or `/` alone holds none).
  static bool usable(String entry) => _compile(entry).isNotEmpty;

  static List<({RegExp pattern, bool byPath})> _compile(String entry) => <({RegExp pattern, bool byPath})>[
    for (final String part in entry.split(','))
      if (part.trim() case final String mask when (mask.startsWith('/') ? mask.substring(1) : mask).isNotEmpty)
        (
          pattern: _pattern(mask.startsWith('/') ? mask.substring(1) : mask),
          byPath: mask.contains('/'),
        ),
  ];

  static RegExp _pattern(String mask) {
    final out = StringBuffer('^');
    var i = 0;
    while (i < mask.length) {
      if (mask.startsWith('**/', i)) {
        out.write('(?:.*/)?');
        i += 3;
      } else if (mask.startsWith('**', i)) {
        out.write('.*');
        i += 2;
      } else if (mask[i] == '*') {
        out.write('[^/]*');
        i++;
      } else if (mask[i] == '?') {
        out.write('[^/]');
        i++;
      } else {
        out.write(RegExp.escape(mask[i]));
        i++;
      }
    }
    out.write(r'$');
    return RegExp(out.toString());
  }

  /// The entries, in the settings' order.
  final List<FileMask> masks;

  final List<List<({RegExp pattern, bool byPath})>> _entries;

  /// How many entries are ticked.
  int get activeCount => masks.where((mask) => mask.active).length;

  /// Whether entry [index] matches [path].
  bool entryMatches(int index, String path) {
    final String name = path.substring(path.lastIndexOf('/') + 1);
    return _entries[index].any((mask) => mask.pattern.hasMatch(mask.byPath ? path : name));
  }

  /// Whether a ticked entry matches [path].
  bool hides(String path) {
    for (var i = 0; i < masks.length; i++) {
      if (masks[i].active && entryMatches(i, path)) {
        return true;
      }
    }
    return false;
  }

  /// How many of [paths] entry [index] matches.
  int count(int index, Iterable<String> paths) => paths.where((path) => entryMatches(index, path)).length;
}

/// The mask edits both views share; a failed write is swallowed (the store keeps the value).
extension FileMaskEdits on SettingsStore {
  /// Adds [text], trimmed, at the top and ticked; an equal entry moves to the top and is ticked instead of doubling.
  /// Text that holds no usable mask (blank, `,`, `/`) does nothing.
  void addFileMask(String text) {
    final String mask = text.trim();
    if (!FileMaskMatcher.usable(mask)) {
      return;
    }
    _editMasks(
      (masks) => <FileMask>[
        FileMask(mask: mask, active: true),
        for (final FileMask entry in masks)
          if (entry.mask != mask) entry,
      ],
    );
  }

  /// Ticks or unticks entry [index].
  void toggleFileMask(int index) => _editMasks(
    (masks) => <FileMask>[
      for (final (int i, FileMask mask) in masks.indexed)
        if (i == index) mask.copyWith(active: !mask.active) else mask,
    ],
  );

  /// Removes entry [index].
  void removeFileMask(int index) => _editMasks(
    (masks) => <FileMask>[
      for (var i = 0; i < masks.length; i++)
        if (i != index) masks[i],
    ],
  );

  void _editMasks(SettingsChange<List<FileMask>> edit) => unawaited(
    update(
      (s) {
        final GeneralSettings general = s.general;
        return s.copyWith(general: general.copyWith(fileMasks: edit(general.fileMasks)));
      },
    ).onError<FileSystemException>((_, _) {}),
  );
}
