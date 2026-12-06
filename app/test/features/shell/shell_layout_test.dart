// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/shell/graph_insets.dart';
import 'package:zanshin/src/features/shell/shell_layout.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

void main() {
  test(
    'the collapse rule: 1192 both, 1122 and 1052 both shrink in proportion to their room above the minimums, 1051 '
    'collapsed',
    () {
      for (final (double width, double panel, double inspector, bool collapsed, double left)
          in const <(double, double, double, bool, double)>[
            (1192, 300, 460, false, 388),
            (1122, 270, 420, false, 358),
            (1052, 240, 380, false, 328),
            (1051, 300, 460, true, 76),
          ]) {
        final ShellLayout layout = _layout(width);
        expect(layout.collapsed, collapsed, reason: '$width');
        if (!collapsed) {
          expect(layout.panelWidth, panel, reason: '$width');
        }
        expect(layout.inspectorWidth, inspector, reason: '$width');
        expect(layout.insets.left, left, reason: '$width');
        expect(layout.insets.right, layout.inspectorWidth + 24, reason: '$width');
        // At least 320 px of graph stay visible.
        expect(width - layout.insets.left - layout.insets.right, greaterThanOrEqualTo(320), reason: '$width');
      }
    },
  );

  test('widening after a collapse, the panel stays collapsed until 1112 and returns at its remembered 300', () {
    expect(_layout(1052, wasCollapsed: true).collapsed, isTrue);
    expect(_layout(1111, wasCollapsed: true).collapsed, isTrue);
    final ShellLayout back = _layout(1112, wasCollapsed: true);
    expect(back.collapsed, isFalse);
    expect(back.panelWidth, 300);
    expect(back.inspectorWidth, 380);
  });

  test('at the 880 minimum the pinned panel collapses beside the open inspector, which leaves exactly 320', () {
    final ShellLayout layout = _layout(880);
    expect(layout.collapsed, isTrue);
    expect(layout.inspectorWidth, 460);
    expect(880 - layout.insets.left - layout.insets.right, 320);
  });

  test(
    'insets: top 68 (also in full screen), left 76 without a pin, right by inspector, minimap or the inset, bottom 12',
    () {
      final GraphInsets none = _layout(1440, pinned: false, inspector: false).insets;
      expect(none, const GraphInsets(top: 68, left: 76, right: 12, bottom: 12, inspectorWidth: 0, minimapWidth: 0));
      expect(_layout(1440, pinned: false).insets.inspectorWidth, 460, reason: 'the open inspector');
      final GraphInsets minimapOnly = _layout(1440, pinned: false, inspector: false, minimap: true).insets;
      expect(minimapOnly.right, 158);
      expect(minimapOnly.minimapWidth, 134);
      expect(_layout(1440, pinned: false, minimap: true).insets.right, 484, reason: 'the inspector wins');
      expect(_layout(1440, inspector: false).insets.left, 388);
      final fullScreen = ZsMetrics.resolve(const ZsAppearance(fullScreen: true));
      expect(_layout(1440, metrics: fullScreen).insets.top, 68);
    },
  );

  test('without a pin the inspector shrinks toward 380 as the window narrows past 420 + its width', () {
    expect(_layout(1440, pinned: false).inspectorWidth, 460);
    expect(_layout(840, pinned: false).inspectorWidth, 420);
    expect(_layout(700, pinned: false).inspectorWidth, 380);
  });

  test('a pinned panel without the inspector keeps 320 of graph beside the minimap column', () {
    final ShellLayout layout = _layout(900, inspector: false, minimap: true, panel: 440);
    expect(layout.collapsed, isFalse);
    expect(layout.panelWidth, 900 - 88 - 158 - 320);
  });

  test('the minimap column follows the card width the graph asks for (Story 10.31)', () {
    final ShellLayout wide = _layout(1440, pinned: false, inspector: false, minimap: true, minimapWidth: 234);
    expect(wide.insets.minimapWidth, 234);
    expect(wide.insets.right, 234 + 24);
    final ShellLayout pinned = _layout(1000, inspector: false, minimap: true, minimapWidth: 200, panel: 440);
    expect(pinned.panelWidth, 1000 - 88 - 224 - 320);
  });

  test('remembered widths clamp only to their minimums (Story 10.38: no maximum)', () {
    final ShellLayout layout = _layout(2000, panel: 900, inspectorWidth: 100);
    expect(layout.panelWidth, 900);
    expect(layout.inspectorWidth, 380);
    expect(_layout(2000, pinned: false, inspectorWidth: 1000).inspectorWidth, 1000, reason: 'above the old 720');
  });

  test('a collapsed panel\'s flyout leaves 320 of the window beside the rail, its gap and the inset', () {
    final ShellLayout layout = _layout(1000, panel: 900);
    expect(layout.collapsed, isTrue);
    expect(layout.panelWidth, 1000 - 88 - 12 - 320);
    expect(_layout(1000, panel: 300).panelWidth, 300);
  });

  test('the drag limits keep 320 of graph and count the other side at its minimum', () {
    final ShellLayout pinned1192 = _layout(1192);
    expect(pinned1192.panelMax, 380);
    expect(_layout(2000).panelMax, 2000 - 88 - 404 - 320);
    expect(_layout(1000, pinned: false).panelMax, 240);
    expect(_layout(1440, pinned: false).inspectorMax, 1440 - 76 - 24 - 320);
    expect(_layout(2000, pinned: false).inspectorMax, 2000 - 76 - 24 - 320, reason: 'beyond 720');
    expect(pinned1192.inspectorMax, 520);
    expect(_layout(800, pinned: false).inspectorMax, 380);
    expect(_layout(1440, inspector: false).panelMax, 1440 - 88 - 12 - 320, reason: 'the inspector closed: as before');
  });

  test('a resize in 1 pt steps from 1192 to 1122, each layout starting from the last, ends at 270 / 420', () {
    ShellLayout layout = _layout(1192);
    for (var width = 1191; width >= 1122; width--) {
      layout = _layout(width.toDouble(), shown: (panel: layout.panelWidth, inspector: layout.inspectorWidth));
    }
    expect(layout.panelWidth, closeTo(270, 1e-6));
    expect(layout.inspectorWidth, closeTo(420, 1e-6));
  });

  test('a resize in small steps gives exactly 240 / 380 at 1052 and exactly 300 / 460 back at 1192, for each step '
      'size', () {
    for (final step in const <double>[1, 0.5, 0.3, 3, 7, 13]) {
      ShellLayout layout = _layout(1192);
      ShellLayout next(double width) =>
          _layout(width, shown: (panel: layout.panelWidth, inspector: layout.inspectorWidth));
      for (double width = 1192 - step; width > 1052; width -= step) {
        layout = next(width);
      }
      layout = next(1052);
      expect((layout.panelWidth, layout.inspectorWidth), (240, 380), reason: 'narrowing, step $step');
      for (double width = 1052 + step; width < 1192; width += step) {
        layout = next(width);
      }
      layout = next(1192);
      expect((layout.panelWidth, layout.inspectorWidth), (300, 460), reason: 'widening, step $step');
    }
  });

  test('without the shown widths at 1121 both widths fill the room, 689', () {
    final ShellLayout layout = _layout(1121);
    expect(layout.panelWidth + layout.inspectorWidth, closeTo(1121 - 88 - 24 - 320, 1e-6));
  });

  test('with the shown widths a layout starts from them: a used-up room keeps them, a wider or narrower window moves '
      'them in proportion', () {
    expect(_layout(1122, shown: (panel: 240, inspector: 450)).panelWidth, 240, reason: 'the room is used up');
    final ShellLayout wider = _layout(1182, inspectorWidth: 450, shown: (panel: 240, inspector: 450));
    expect((wider.panelWidth, wider.inspectorWidth), (300, 450), reason: 'only the panel has room to grow');
    final ShellLayout narrower = _layout(1117, inspectorWidth: 450, shown: (panel: 300, inspector: 450));
    expect((narrower.panelWidth, narrower.inspectorWidth), (270, 415));
  });

  test('the resized side keeps its remembered width; the other gives way down to its minimum or grows back', () {
    for (final (ShellSide side, double panel, double inspector, double shownPanel, double shownInspector)
        in const <(ShellSide, double, double, double, double)>[
          (ShellSide.inspector, 300, 450, 240, 450),
          (ShellSide.inspector, 300, 400, 290, 400),
          (ShellSide.inspector, 300, 380, 300, 380),
          (ShellSide.panel, 310, 460, 310, 380),
          (ShellSide.panel, 270, 460, 270, 420),
          (ShellSide.panel, 400, 460, 310, 380),
        ]) {
      final ShellLayout layout = _layout(
        1122,
        panel: panel,
        inspectorWidth: inspector,
        shown: (panel: 270, inspector: 420),
        resized: side,
      );
      expect(
        (layout.panelWidth, layout.inspectorWidth),
        (shownPanel, shownInspector),
        reason: '$side $panel/$inspector',
      );
    }
  });

  test('beside a pinned panel a closed inspector keeps the width it showed, else its remembered one; the panel is '
      'at its remembered width', () {
    final ShellLayout layout = _layout(1122, inspector: false, shown: (panel: 270, inspector: 420));
    expect(layout.inspectorWidth, 420);
    expect(layout.panelWidth, 300);
    expect(_layout(1122, inspector: false).inspectorWidth, 460, reason: 'nothing shown yet');
  });

  test('an unpinned panel keeps the width it showed, else its remembered one; the inspector takes its width alone', () {
    final ShellLayout layout = _layout(1122, pinned: false, shown: (panel: 270, inspector: 420));
    expect(layout.panelWidth, 270);
    expect(layout.inspectorWidth, 460);
    expect(_layout(1122, pinned: false).panelWidth, 300, reason: 'nothing shown yet');
  });

  test('equal layouts are equal; toString shows the widths', () {
    expect(_layout(1192), _layout(1192));
    expect(_layout(1192).hashCode, _layout(1192).hashCode);
    expect(_layout(1192), isNot(_layout(1150)));
    expect(_layout(1192).toString(), contains('panel: 300.0'));
  });
}

ShellLayout _layout(
  double width, {
  bool pinned = true,
  bool inspector = true,
  bool minimap = false,
  double minimapWidth = 134,
  double panel = 300,
  double inspectorWidth = 460,
  bool wasCollapsed = false,
  ({double panel, double inspector})? shown,
  ShellSide? resized,
  ZsMetrics metrics = ZsMetrics.standard,
}) => ShellLayout.resolve(
  windowWidth: width,
  metrics: metrics,
  pinned: pinned,
  inspectorOpen: inspector,
  minimapWidth: minimap ? minimapWidth : 0,
  rememberedPanel: panel,
  rememberedInspector: inspectorWidth,
  wasCollapsed: wasCollapsed,
  shown: shown,
  resized: resized,
);
