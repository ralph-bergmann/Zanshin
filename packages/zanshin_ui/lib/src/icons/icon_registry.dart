// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:vector_graphics/vector_graphics.dart';

import 'zanshin_icon.dart';

/// Every glyph of `assets/icons/svg/`, precompiled at build time by `vector_graphics_compiler` and decoded once
/// during the boot (decision 16.32), so a [ZanshinIcon] paints synchronously on its first frame.
///
/// The pictures live as long as the app; an icon edit needs a hot restart.
class IconRegistry {
  IconRegistry._(this._pictures);

  /// Loads every [ZI.all] glyph in parallel from the root asset bundle.
  static Future<IconRegistry> load() async {
    final List<MapEntry<String, PictureInfo>> entries = await Future.wait(<Future<MapEntry<String, PictureInfo>>>[
      for (final String name in ZI.all)
        vg
            .loadPicture(AssetBytesLoader('assets/icons/svg/$name.svg', packageName: 'zanshin_ui'), null)
            .then((picture) => MapEntry(name, picture)),
    ]);
    return IconRegistry._(Map<String, PictureInfo>.fromEntries(entries));
  }

  final Map<String, PictureInfo> _pictures;

  /// The picture of the glyph [name], or null for a name the registry does not hold.
  PictureInfo? operator [](String name) => _pictures[name];
}

/// Provides an [IconRegistry] to its subtree: the app's window roots each provide the boot-loaded registry, so every
/// window shares the one registry. A null registry provides none (a test or a preview without icons).
class IconRegistryScope extends InheritedWidget {
  /// Provides [registry] to [child].
  const IconRegistryScope({required this.registry, required super.child, super.key});

  /// The nearest registry, or null.
  // WHY: a lookup read by other libraries (the icon widget, the graph cards).
  // ignore: extra_lints/prefer_widget_private_members
  static IconRegistry? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<IconRegistryScope>()?.registry;

  /// The loaded registry, or null for none.
  final IconRegistry? registry;

  @override
  bool updateShouldNotify(IconRegistryScope oldWidget) => !identical(registry, oldWidget.registry);
}
