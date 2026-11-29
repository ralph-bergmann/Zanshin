// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_shell/zanshin_shell.dart' show ScrollerStyle, ShellTheme;

/// Provides the shell's last report below a `ZsRoot`: the scroll area reads `ShellTheme.scrollerStyle` and
/// `ShellTheme.jumpToClickedSpot` from it at the moment it needs them.
///
/// Claude's proposal (Story 11.11): a scope of its own, so the controls never reach for the platform channel.
class ZsShellScope extends InheritedWidget {
  /// Provides [shellTheme] to [child].
  const ZsShellScope({required this.shellTheme, required super.child, super.key});

  /// The nearest report, or null.
  // WHY: a lookup read by other libraries (the window root, the catalogue).
  // ignore: extra_lints/prefer_widget_private_members
  static ShellTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZsShellScope>()?.shellTheme;

  /// Whether scroll bars always show: "Show scroll bars: Always", the legacy scroller style.
  // WHY: a lookup read by other libraries (the scroll area).
  // ignore: extra_lints/prefer_widget_private_members
  static bool alwaysShowsScrollBars(BuildContext context) => maybeOf(context)?.scrollerStyle == ScrollerStyle.legacy;

  /// Whether a press in a scroll bar's track jumps to the spot clicked (`AppleScrollerPagingBehavior`).
  // WHY: a lookup read by other libraries (the scroll area).
  // ignore: extra_lints/prefer_widget_private_members
  static bool jumpsToClickedSpot(BuildContext context) => maybeOf(context)?.jumpToClickedSpot ?? false;

  /// The shell's last report, or null until the platform answered (or without one).
  final ShellTheme? shellTheme;

  @override
  bool updateShouldNotify(ZsShellScope oldWidget) => shellTheme != oldWidget.shellTheme;
}
