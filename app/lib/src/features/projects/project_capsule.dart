// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/calm_controller.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'project_status_style.dart';

/// The project capsule in the top bar's PLACE slot, with the Project menu (epics.md Story 11.5 items 3-5; DS
/// ui_kits/desktop/kit.css:35-41, chrome.jsx:70-77; components/menus/ProjectMenu.{jsx,prompt.md}).
///
/// **Capsule.** A 44 px glass island (radius `--radius-island` 14, padding 0 12 0 8, gaps 10) holding the 28 px Nami
/// chip, [project]'s name in 13/600 cut with an ellipsis at 220 px, the 7 px status dot in its `--proj-*` colour (none
/// without a status; the floating export's app-float.jsx:160) and the chevron in `--text-dim`. Hover fills it with
/// `--fl-hover`; while the menu is open it shows `--fl-on` (hover `--fl-on-hover`, pressed `--fl-press`), as the icon
/// buttons do. Its tooltip is the path, the dot's the status label. A click, ↩, Space or ↓ opens the menu; a second
/// click closes it. VoiceOver reads a button named after the project, the status as its value, and whether the menu
/// is expanded.
///
/// **Menu.** 11.11's menu, 300 wide, [menuGap] below the capsule's left edge: RECENT with [recent] as radio rows
/// (the open project checked and semibold, its status dot after the name, the bookmark or "—" in the mono column cut
/// at 130 px) · All Projects… ⇧⌘O · Project Settings… · Settings… ⌘, (ProjectMenu.jsx:9-23). A row whose callback is
/// null is disabled (until 11.6 and 11.7 pass theirs). While open it holds the shell's calm scrolling (ledger I1).
/// VoiceOver names the open menu "Project" (ProjectMenu.jsx:30); it has no head.
///
/// Identifiers: `project-capsule`, `project-menu`, `project-menu-recent-<i>`, `project-menu-all`,
/// `project-menu-project-settings`, `project-menu-settings`.
class ProjectCapsule extends StatelessWidget {
  /// The capsule of the open [project].
  const ProjectCapsule({
    required this.project,
    required this.recent,
    required this.onOpen,
    required this.menu,
    this.onAllProjects,
    this.onProjectSettings,
    this.onSettings,
    super.key,
  });

  /// The menu's gap below the capsule (`top:calc(100% + 10px)`, DS ui_kits/desktop/kit.css:41).
  static const double menuGap = 10;

  /// The menu's width (`.zs-pm{width:300px}`, DS components/menus/menus.css:57).
  static const double menuWidth = 300;

  /// The bookmark column's limit (`.zs-pm .zs-menu-cmd{max-width:130px}`, DS components/menus/menus.css:62).
  static const double bookmarkMaxWidth = 130;

  /// The name's limit (`.zk-proj-name{max-width:220px}`, DS ui_kits/desktop/kit.css:39).
  static const double nameMaxWidth = 220;

  /// The bookmark column without a bookmark (design question (b)).
  static const noBookmark = '—';

  /// Where the menu opens, from the capsule's top left: [menuGap] below the capsule's `--chrome-h`, at its left edge
  /// (`top:calc(100% + 10px);left:0`, DS ui_kits/desktop/kit.css:41).
  // WHY: a lookup read by other libraries (the catalogue opens the menu where the capsule does).
  // ignore: extra_lints/prefer_widget_private_members
  static Offset menuPositionOf(BuildContext context) => Offset(0, ZsMetrics.of(context).chromeH + menuGap);

  /// The open project.
  final ProjectEntry project;

  /// The Project menu's Recent rows, the open project first.
  final List<ProjectEntry> recent;

  /// Opens the project at the given path (a Recent row).
  final ValueChanged<String> onOpen;

  /// All Projects… (11.6); null disables the row.
  final VoidCallback? onAllProjects;

  /// Project Settings… (11.7, the Project tab); null disables the row.
  final VoidCallback? onProjectSettings;

  /// Settings… (11.7, the tab shown last); null disables the row.
  final VoidCallback? onSettings;

  /// The Project menu's state, which the capsule's owner creates and disposes.
  final ProjectCapsuleMenu menu;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: menu,
    builder: (context, _) {
      final ProjectStatus? status = project.status;
      final bool open = menu.open;
      return ZsMenuAnchor(
        entries: _entriesOf(this, context.l10n, ZsColors.of(context)),
        controller: menu.menu,
        width: ProjectCapsule.menuWidth,
        cmdMaxWidth: ProjectCapsule.bookmarkMaxWidth,
        // `<Menu aria-label="Project" …>` (DS components/menus/ProjectMenu.jsx:30): a name, no head.
        semanticLabel: context.l10n.capsuleMenuLabel,
        onOpen: () => menu.opened(ShellScope.maybeOf(context)),
        onClose: menu.closed,
        identifier: 'project-menu',
        // The path tooltip sits inside the anchor, so the open menu — an element child of the anchor, focused while
        // open — is not inside it: focus within the menu never shows the path over the menu's Recent header.
        builder: (context, _) => ZsTooltip(
          message: project.path,
          child: ZsControlCore(
            identifier: 'project-capsule',
            onActivate: () => menu.toggle(ProjectCapsule.menuPositionOf(context)),
            selected: open,
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.arrowDown): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) => menu.toggle(ProjectCapsule.menuPositionOf(context)),
              ),
            },
            semantics: SemanticsProperties(
              button: true,
              label: project.name,
              value: status?.labelIn(context.l10n),
              expanded: open,
            ),
            ring: ZsRingPlacement.outside,
            ringRadius: ZsMetrics.of(context).radiusIsland,
            builder: (context, state) => _CapsuleFace(project: project, state: state),
          ),
        ),
      );
    },
  );
}

/// The Project menu of a [ProjectCapsule]: its menu controller, whether it is open and the calm hold while it is. Its
/// owner creates it, hands it to the capsule and disposes it. A capsule that leaves the tree with its menu open ends
/// the menu there, which reports its close and releases the hold; an owner disposing it first releases the hold
/// itself. It notifies where the capsule used to rebuild.
class ProjectCapsuleMenu extends ChangeNotifier {
  /// Opens and closes the menu.
  final menu = ZsMenuController();

  /// Whether the menu is open.
  var open = false;

  CalmHold? _hold;

  // Guards a close the menu may report after the owner disposed this.
  var _disposed = false;

  @override
  void dispose() {
    _hold?.release();
    _disposed = true;
    menu.dispose();
    super.dispose();
  }

  /// The menu opened: it holds the calm scrolling of [shell], the capsule's shell.
  void opened(ShellController? shell) {
    _hold?.release();
    _hold = shell?.openSurface();
    open = true;
    notifyListeners();
  }

  /// The menu is gone.
  void closed() {
    _hold?.release();
    _hold = null;
    if (!_disposed) {
      open = false;
      notifyListeners();
    }
  }

  /// Opens the menu at [position] in the capsule's coordinates, or closes it when open.
  void toggle(Offset position) {
    if (menu.isOpen) {
      menu.close();
    } else {
      menu.open(position: position);
    }
  }
}

/// [capsule]'s menu rows: RECENT with the recent projects, then All Projects…, Project Settings… and Settings….
List<ZsMenuEntry> _entriesOf(ProjectCapsule capsule, AppLocalizations strings, ZsColors colors) {
  final String open = capsule.project.path;
  return <ZsMenuEntry>[
    ZsMenuHeader(strings.capsuleRecent),
    for (final (int i, ProjectEntry project && ProjectEntry(:ProjectStatus? status)) in capsule.recent.indexed)
      ZsMenuItem(
        label: project.name,
        checked: project.path == open,
        radio: true,
        strong: project.path == open,
        dot: status?.colorIn(colors),
        dotLabel: status?.labelIn(strings),
        cmd: project.bookmark ?? ProjectCapsule.noBookmark,
        onSelected: () => capsule.onOpen(project.path),
        identifier: 'project-menu-recent-$i',
      ),
    const ZsMenuSeparator(),
    ZsMenuItem(
      label: strings.capsuleAllProjects,
      shortcut: '⇧⌘O',
      enabled: capsule.onAllProjects != null,
      onSelected: capsule.onAllProjects,
      identifier: 'project-menu-all',
    ),
    const ZsMenuSeparator(),
    ZsMenuItem(
      label: strings.capsuleProjectSettings,
      enabled: capsule.onProjectSettings != null,
      onSelected: capsule.onProjectSettings,
      identifier: 'project-menu-project-settings',
    ),
    ZsMenuItem(
      label: strings.settingsEllipsis,
      shortcut: '⌘,',
      enabled: capsule.onSettings != null,
      onSelected: capsule.onSettings,
      identifier: 'project-menu-settings',
    ),
  ];
}

/// The capsule as it paints in [state].
class _CapsuleFace extends StatelessWidget {
  const _CapsuleFace({required this.project, required this.state});

  final ProjectEntry project;
  final ZsControlStatus state;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    // As the icon buttons (ZsIconButton): `.zk-proj:hover` --fl-hover, `.is-on` --fl-on (DS ui_kits/desktop/kit.css:36-37).
    final Color fill = state.selected
        ? (state.pressed ? colors.flPress : (state.hovered ? colors.flOnHover : colors.flOn))
        : (state.pressed ? colors.flOn : (state.hovered ? colors.flHover : const Color(0x00000000)));
    return SizedBox(
      height: metrics.chromeH,
      child: ZsGlass(
        radius: metrics.radiusIsland,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: fill),
          duration: state.pressed ? motion.durInstant : motion.durHover,
          curve: motion.easeState,
          builder: (context, color, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(metrics.radiusIsland - ZsSurface.borderWidth),
            ),
            child: child,
          ),
          child: _CapsuleRow(project: project),
        ),
      ),
    );
  }
}

/// The capsule's row: the mark, [project]'s name, its status dot when it has a status, and the chevron.
class _CapsuleRow extends StatelessWidget {
  const _CapsuleRow({required this.project});

  /// `.zk-dot{width:7px;height:7px}` (DS ui_kits/desktop/kit.css:40).
  static const double _dot = 7;

  final ProjectEntry project;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ProjectStatus? status = project.status;
    // `.zk-proj-name{font-size:13px;font-weight:600;letter-spacing:var(--tracking-label)}` (DS ui_kits/desktop/kit.css:39).
    final TextStyle name = ZsType.cardSubject.copyWith(
      fontWeight: ZsType.fwSemibold,
      fontVariations: const <FontVariation>[FontVariation.weight(600)],
      fontSize: ZsType.fsBase,
      letterSpacing: ZsType.trackingLabel * ZsType.fsBase,
      color: colors.text,
    );
    return Padding(
      // `padding:0 12px 0 8px` (DS ui_kits/desktop/kit.css:35).
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: <Widget>[
          const ZsNamiMark(chip: true),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ProjectCapsule.nameMaxWidth),
            child: Text(project.name, style: name, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
          ),
          if (status != null)
            ZsTooltip(
              message: status.labelIn(context.l10n),
              child: SizedBox.square(
                dimension: _dot,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: status.colorIn(colors), shape: BoxShape.circle),
                ),
              ),
            ),
          ZanshinIcon(ZI.chevronDown, size: ZsIconSize.md, color: colors.textDim),
        ],
      ),
    );
  }
}
