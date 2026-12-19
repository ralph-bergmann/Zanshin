// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// Gives every `ZsSheet` below it a window of its own: the app provides one per window, so a
/// confirmation shows in a dialog window that no other window covers. Without it a sheet draws in place.
///
/// A sheet reads it once, when it starts; [maybeOf] makes no dependency.
class ZsSheetWindowScope extends InheritedWidget {
  /// Hands [windows] to the sheets in [child].
  const ZsSheetWindowScope({required this.windows, required super.child, super.key});

  /// The windows of the nearest scope above [context], or null.
  static ZsSheetWindows? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ZsSheetWindowScope>()?.windows;

  /// Where the sheets below open their windows.
  final ZsSheetWindows windows;

  @override
  bool updateShouldNotify(ZsSheetWindowScope oldWidget) => false;
}

/// Opens a sheet's window. The sheet calls it, and its window's methods, after a frame, never during a build.
abstract interface class ZsSheetWindows {
  /// Opens a window for the sheet in the view [ownerView], titled [title], over the owner's window;
  /// [onCloseRequested] runs on a close request for the window, and when it could not be created.
  ZsSheetWindow open({required int ownerView, required String title, required VoidCallback onCloseRequested});
}

/// The window a sheet's panel shows in.
abstract interface class ZsSheetWindow {
  /// Shows [panel] as the window's content, in place of the last one.
  void show(Widget panel);

  /// Closes the window; once closed, it shows nothing more.
  void close();
}
