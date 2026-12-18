// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/projects/project_status_style.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show ProjectStatus;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../over_busy_canvas.dart';

/// The "Materials" folder: each Story 11.2 material over a busy canvas inside one [BackdropGroup], so its blur, sheen
/// and edge read against something.
final materialsFolder = WidgetbookFolder(
  name: 'Materials',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Island',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Shapes', builder: (context) => const OverBusyCanvas(_Islands())),
        // Story 11.3: glass faded through ZsFade keeps its blur (an Opacity above it would drop it).
        WidgetbookUseCase(
          name: 'Fade',
          builder: (context) => OverBusyCanvas(
            ZsFade(
              opacity: context.knobs.double.slider(label: 'opacity', initialValue: .5, max: 1, divisions: 20),
              child: const _Islands(),
            ),
          ),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Glass',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Toast and minimap', builder: (context) => const OverBusyCanvas(_Glass())),
      ],
    ),
    WidgetbookComponent(
      name: 'Menu material',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'With and without arrow', builder: (context) => const OverBusyCanvas(_Menus())),
      ],
    ),
    WidgetbookComponent(
      name: 'Sheet',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Over islands', builder: _sheet),
      ],
    ),
    WidgetbookComponent(
      name: 'Window fill',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Fill',
          builder: (context) => const ZsWindowFill(child: Center(child: Text('ZsWindowFill'))),
        ),
      ],
    ),
    // Story 11.4: the project window's canvas, the two static shaders, full bleed (no islands over it).
    WidgetbookComponent(
      name: 'Canvas',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Window canvas', builder: (context) => const ZsCanvas()),
      ],
    ),
    // Story 11.15: the chip a dragged Projects row carries, over the window fill.
    WidgetbookComponent(
      name: 'Drag ghost',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Kinds',
          builder: (context) => const ZsWindowFill(child: _Ghosts()),
        ),
      ],
    ),
  ],
);

/// A project and a group with a target, and a project with the hint (DS components/overlays/DragGhost.prompt.md:7);
/// the graph's bookmark and diff ghosts.
class _Ghosts extends StatelessWidget {
  const _Ghosts();

  /// The diff ghosts: one file over a target, a hunk with its symbol, then several files with the hint.
  static const _diffGhosts = <ZsDragGhost>[
    ZsDragGhost(
      kind: ZsDragGhostKind.diff,
      label: 'graph_drag.dart',
      status: 'M',
      added: 12,
      removed: 3,
      command: 'jj squash --from wkumzvop --into nmomqylo root:app/lib/graph_drag.dart',
    ),
    ZsDragGhost(
      kind: ZsDragGhostKind.diff,
      label: 'void _runRow(GraphDropRow row) async {',
      status: 'A',
      added: 4,
      command: 'jj split -r wkumzvop -A nmomqylo -i',
    ),
    ZsDragGhost(
      kind: ZsDragGhostKind.diff,
      label: '5 parts from 3 files',
      added: 31,
      removed: 9,
      hint: 'Drop on the change it belongs to',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    // Story 10.27's diff ghosts make the list taller than a small window.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 40,
        children: <Widget>[
          ZsDragGhost(
            kind: ZsDragGhostKind.project,
            label: 'dotfiles',
            dot: ProjectStatus.clean.colorIn(colors),
            target: 'Into Backend',
          ),
          const ZsDragGhost(kind: ZsDragGhostKind.group, label: 'Mobile', target: 'To the top level'),
          ZsDragGhost(
            kind: ZsDragGhostKind.project,
            label: 'workers',
            dot: ProjectStatus.conflict.colorIn(colors),
            hint: 'Drop between rows or on a group',
          ),
          // A bookmark over a forward target, then over a backwards one: first only here, then on a remote too.
          const ZsDragGhost(
            kind: ZsDragGhostKind.bookmark,
            label: 'feature/WMMA-607_Add_new_ids_for_test_automation',
            command: 'jj bookmark move feature/WMMA-607_Add_new_ids_for_test_automation --to yrooyzzy',
          ),
          for (final String warning in <String>[
            context.l10n.dragBackwardsWarning,
            context.l10n.dragBackwardsWarningRemote,
          ])
            ZsDragGhost(
              kind: ZsDragGhostKind.bookmark,
              label: 'feature/WMMA-607_Add_new_ids_for_test_automation',
              command: 'jj bookmark move feature/WMMA-607_Add_new_ids_for_test_automation --to nmomqylo',
              warning: warning,
            ),
          ..._diffGhosts,
        ],
      ),
    );
  }
}

class _Islands extends StatelessWidget {
  const _Islands();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: <Widget>[
        const _IslandBar(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: <Widget>[
              ZsIsland(
                shape: ZsIslandShape.rail,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: ZsIslandShape.rail.gap,
                  children: <Widget>[
                    ZsIconButton(icon: ZI.folder, label: 'Projects', size: ZsIconButtonSize.lg, onPressed: () {}),
                    ZsIconButton(icon: ZI.history, label: 'Operations', size: ZsIconButtonSize.lg, onPressed: () {}),
                  ],
                ),
              ),
              const SizedBox(
                width: 280,
                height: 220,
                child: ZsIsland(
                  shape: ZsIslandShape.panel,
                  child: Padding(padding: EdgeInsets.all(14), child: Text('Panel: strong glass, clipped')),
                ),
              ),
              const ZsIsland(
                shape: ZsIslandShape.free,
                child: Padding(padding: EdgeInsets.all(14), child: Text('Free island')),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A bar island: Undo and Fetch, a separator, then Push.
class _IslandBar extends StatelessWidget {
  const _IslandBar();

  @override
  Widget build(BuildContext context) => ZsIsland(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: ZsIslandShape.bar.gap,
      children: <Widget>[
        ZsIconButton(icon: ZI.undo, label: 'Undo', onPressed: () {}),
        ZsIconButton(icon: ZI.fetch, label: 'Fetch', onPressed: () {}),
        const ZsIslandSeparator(),
        ZsIconButton(icon: ZI.push, label: 'Push', onPressed: () {}),
      ],
    ),
  );
}

class _Glass extends StatelessWidget {
  const _Glass();

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: <Widget>[
          ZsGlass(
            fill: ZsGlassFill.strong,
            radius: metrics.radiusPill,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: const Text('Toast: pushed feat/onboarding to origin'),
          ),
          ZsGlass(
            fill: ZsGlassFill.strong,
            blur: ZsGlassBlur.strong,
            radius: metrics.radiusIsland,
            child: const SizedBox(width: 180, height: 120, child: Center(child: Text('Minimap'))),
          ),
        ],
      ),
    );
  }
}

class _Menus extends StatelessWidget {
  const _Menus();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 24,
      children: <Widget>[
        SizedBox(
          width: 240,
          child: ZsMenuMaterial(padding: EdgeInsets.all(12), child: Text('Menu material')),
        ),
        SizedBox(
          width: 240,
          child: ZsMenuMaterial(arrow: true, padding: EdgeInsets.all(12), child: Text('With the arrow')),
        ),
      ],
    ),
  );
}

Widget _sheet(BuildContext context) {
  // Each toggle builds a fresh sheet, so its entrance plays again.
  final bool replay = context.knobs.boolean(label: 'replay entrance');
  return OverBusyCanvas(
    Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const _Islands(),
        ZsSheet(
          key: ValueKey<bool>(replay),
          semanticLabel: 'Sheet',
          onCancel: () {},
          width: 420,
          child: const Padding(padding: EdgeInsets.all(20), child: Text('A sheet over the islands and its scrim')),
        ),
      ],
    ),
  );
}
