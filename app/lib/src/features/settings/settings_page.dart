// SPDX-License-Identifier: MIT

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;

/// A page inside a Settings tab (DS components/settings/SettingsPage.*, settings.css:30-36): the back button "‹ [back]"
/// (read "Back to [back]"; ⌘[ goes back too, and Tab starts at it), the [title] (17/600, a heading), one sentence
/// [intro], then its groups 18 apart.
class SettingsPage extends StatelessWidget {
  /// The page [title] under a back button to [back].
  const SettingsPage({
    required this.back,
    required this.onBack,
    required this.title,
    required this.intro,
    required this.children,
    this.spacing = 18,
    super.key,
  });

  /// The gap between the heading block and each child (the config page's is 14, DS settings.css:96).
  final double spacing;

  /// Where back leads: the tab's name.
  final String back;

  /// Goes back to the tab.
  final VoidCallback onBack;

  /// The page's name.
  final String title;

  /// One sentence under the title.
  final InlineSpan intro;

  /// The groups.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true): onBack,
      },
      child: FocusTraversalGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Transform.translate(
                  offset: const Offset(-6, -4),
                  child: ZsControlCore(
                    identifier: 'settings-page-back',
                    onActivate: onBack,
                    ring: ZsRingPlacement.outside,
                    ringRadius: ZsMetrics.of(context).radiusChip,
                    semantics: SemanticsProperties(button: true, label: context.l10n.settingsBackTo(back)),
                    builder: (context, status) => _BackFace(status: status, back: back),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: Semantics(
                    header: true,
                    child: Text(title, style: ZsType.dialogTitle.copyWith(color: colors.text)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Text.rich(
                      intro,
                      style: ZsType.secondary.copyWith(fontSize: ZsType.fsControl, color: colors.textMuted),
                    ),
                  ),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The sentence [message] with [name] at its [toastSlot] 0, semibold: a project can be called `gitonly`, and "For
/// gitonly only" reads wrong when the name does not stand out.
InlineSpan settingsNameSpan(BuildContext context, String message, String name) => toastSpan(message, <InlineSpan>[
  TextSpan(
    text: name,
    style: TextStyle(
      color: ZsColors.of(context).text,
      fontWeight: ZsType.fwSemibold,
      // The variable font follows its `wght` axis, not `fontWeight`.
      fontVariations: const <FontVariation>[FontVariation.weight(600)],
    ),
  ),
]);

/// The back button's face in [status]: ‹ and the [back] tab's name.
class _BackFace extends StatelessWidget {
  const _BackFace({required this.status, required this.back});

  final ZsControlStatus status;
  final String back;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: status.pressed
            ? colors.flOn
            : status.hovered
            ? colors.flHover
            : const Color(0x00000000),
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusChip),
      ),
      child: SizedBox(
        height: 26,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 10, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: <Widget>[
              ZanshinIcon(
                ZI.chevronLeft,
                size: ZsIconSize.sm,
                color: status.hovered || status.pressed ? colors.text : colors.textMuted,
              ),
              Text(
                back,
                style: ZsType.control.copyWith(
                  fontWeight: FontWeight.w400,
                  fontVariations: const <FontVariation>[FontVariation.weight(400)],
                  color: status.hovered || status.pressed ? colors.text : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
