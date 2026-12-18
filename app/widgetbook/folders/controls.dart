// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../catalogue_view_model.dart';
import '../over_busy_canvas.dart';

/// The "Controls" folder: per control family a "State matrix" (rows the variants, columns the states its `.d.ts`
/// lists, interaction states forced through a `WidgetStatesController`; DS components/controls/state-matrix.card.html)
/// and an "Interactive" use case (the live control, with knobs where they help).
final controlsFolder = WidgetbookFolder(
  name: 'Controls',
  children: <WidgetbookNode>[
    _family(
      'Button',
      _buttonMatrix,
      _buttonInteractive,
      more: <WidgetbookUseCase>[WidgetbookUseCase(name: 'Large primary over glass', builder: _buttonOverGlass)],
    ),
    _family('IconButton', _iconButtonMatrix, _iconButtonInteractive),
    _family('Badge', _badgeMatrix, _badgeInteractive),
    _family('Switch', _switchMatrix, _switchInteractive),
    _family('Checkbox', _checkboxMatrix, _checkboxInteractive),
    _family('Radio', _radioMatrix, _radioInteractive),
    _family('Segmented', _segmentedMatrix, _segmentedInteractive),
    _family('Slider', _sliderMatrix, _sliderInteractive),
    _family('Resize edge', _resizeEdgeMatrix, _resizeEdgeInteractive),
    _family('Split divider', _splitDividerMatrix, _splitDividerInteractive),
    _family('TextField', _textFieldMatrix, _textFieldInteractive),
    _family('SearchField', _searchFieldMatrix, _searchFieldInteractive),
    _family(
      'Select',
      _selectMatrix,
      _selectInteractive,
      more: <WidgetbookUseCase>[WidgetbookUseCase(name: 'Long list', builder: _selectLong)],
    ),
    _family('Menu', _menuMatrix, _menuInteractive),
    _family('MenuButton', _menuButtonMatrix, _menuButtonInteractive),
    _family('SplitButton', _splitButtonMatrix, _splitButtonInteractive),
    _family('Field list', _fieldListMatrix, _fieldListInteractive),
    _family(
      'Tooltip',
      _tooltipMatrix,
      _tooltipInteractive,
      more: <WidgetbookUseCase>[WidgetbookUseCase(name: 'jj diagram', builder: _tooltipDiagram)],
    ),
    _family('Popover', _popoverMatrix, _popoverInteractive),
    _family('ConfirmDialog', _confirmMatrix, _confirmInteractive),
    _family('ScrollArea', _scrollAreaMatrix, _scrollAreaInteractive),
    _family('Chip', _chipMatrix, _chipInteractive),
    _family('Link', _linkMatrix, _linkInteractive),
    _family('Disclosure', _disclosureMatrix, _disclosureInteractive),
    _family('Spinner', _spinnerMatrix, _spinnerInteractive),
    _family('ProgressBar', _progressMatrix, _progressInteractive),
    _family('Skeleton', _skeletonMatrix, _skeletonInteractive),
    _family('Presence', _presenceMatrix, _presenceInteractive),
    _family('Kbd', _kbdMatrix, _kbdInteractive),
    _family('Change id', _changeIdMatrix, _changeIdInteractive),
  ],
);

WidgetbookComponent _family(
  String name,
  WidgetBuilder matrix,
  WidgetBuilder interactive, {
  List<WidgetbookUseCase> more = const <WidgetbookUseCase>[],
}) => WidgetbookComponent(
  name: name,
  useCases: <WidgetbookUseCase>[
    WidgetbookUseCase(name: 'State matrix', builder: matrix),
    WidgetbookUseCase(name: 'Interactive', builder: interactive),
    ...more,
  ],
);

// ---- the state matrix ----

/// A column of the DS state matrix (DS components/controls/state-matrix.card.html: `COLS`, `HEAD`).
enum MatrixState {
  rest('Rest'),
  hover('Hover'),
  press('Pressed'),
  focus('Focus'),
  on('On / sel.'),
  mixed('Mixed'),
  disabled('Disabled'),
  error('Error'),
  busy('Busy'),
  readOnly('Read-only');

  const MatrixState(this.label);

  /// The column heading.
  final String label;

  /// The interaction states a cell's controller is forced to (a forced `focused` counts as focus-visible).
  Set<WidgetState> get forced => switch (this) {
    MatrixState.hover => <WidgetState>{WidgetState.hovered},
    MatrixState.press => <WidgetState>{WidgetState.pressed},
    MatrixState.focus => <WidgetState>{WidgetState.focused},
    _ => <WidgetState>{},
  };
}

/// One cell of the matrix: its [state], the [states] controller forced to it, and [own] for further notifiers the
/// cell disposes with itself.
abstract interface class MatrixCell {
  /// The column.
  MatrixState get state;

  /// The controller forced to [state]'s interaction states.
  WidgetStatesController get states;

  /// The menu controller of a control with a menu.
  ZsMenuController get menu;

  /// Creates a notifier with [create] and keeps it until the cell goes away.
  T own<T extends ChangeNotifier>(ValueGetter<T> create);
}

/// Builds the control in a matrix [cell].
typedef MatrixCellBuilder = Widget Function(MatrixCell cell);

/// One row of the matrix: a variant named [name] ([spec] under it) shown in the [states] it has.
class MatrixRow {
  /// A row.
  const MatrixRow(this.name, this.spec, this.states, this.build);

  /// The control family.
  final String name;

  /// The variant.
  final String spec;

  /// The columns this row fills; the others read "—".
  final List<MatrixState> states;

  /// The control in a cell.
  final MatrixCellBuilder build;
}

/// The DS state matrix: a 150 px name column, then one column of [columnWidth] per state any row has.
class StateMatrix extends StatelessWidget {
  /// The matrix of [rows].
  const StateMatrix(this.rows, {this.columnWidth = 180, super.key});

  /// The variants.
  final List<MatrixRow> rows;

  /// Every state column's width.
  final double columnWidth;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final columns = <MatrixState>[
      for (final MatrixState state in MatrixState.values)
        if (rows.any((row) => row.states.contains(state))) state,
    ];
    final TextStyle head = ZsType.capsLabel.copyWith(color: colors.textDim);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            columnWidths: const <int, TableColumnWidth>{0: FixedColumnWidth(150)},
            // The state columns shrink to the use-case area, down to two thirds of [columnWidth]; past that the table
            // scrolls sideways. A column past the right edge went unseen (Ralph, 2026-10-18: the Checkbox's Disabled).
            defaultColumnWidth: FixedColumnWidth(
              box.hasBoundedWidth
                  ? ((box.maxWidth - 2 * 22 - 150) / columns.length).clamp(columnWidth * 2 / 3, columnWidth)
                  : columnWidth,
            ),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              top: BorderSide(color: colors.borderStrong),
              horizontalInside: BorderSide(color: colors.border),
              bottom: BorderSide(color: colors.border),
            ),
            children: <TableRow>[
              TableRow(
                children: <Widget>[
                  _Pad(Text(ZsType.caps('Control'), style: head)),
                  for (final MatrixState state in columns) _Pad(Text(ZsType.caps(state.label), style: head)),
                ],
              ),
              for (final MatrixRow row in rows)
                TableRow(
                  children: <Widget>[
                    _MatrixNameCell(row),
                    for (final MatrixState state in columns) _MatrixStateCell(row, state),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A matrix row's name cell: the control family over its variant.
class _MatrixNameCell extends StatelessWidget {
  const _MatrixNameCell(this.row);

  final MatrixRow row;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return _Pad(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: <Widget>[
          Text(
            row.name,
            style: ZsType.control.copyWith(color: colors.text, fontWeight: FontWeight.w500),
          ),
          Text(row.spec, style: ZsType.meta.copyWith(color: colors.textFaint)),
        ],
      ),
    );
  }
}

/// A matrix row's cell in one state column: the control in [state], or "—" when [row] has no such state.
class _MatrixStateCell extends StatelessWidget {
  const _MatrixStateCell(this.row, this.state);

  final MatrixRow row;
  final MatrixState state;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 52),
    child: Center(
      child: row.states.contains(state)
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              // A control wider than its column (a long label, a large text scale) shrinks to fit.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _MatrixCell(
                  viewModelFactory: catalogueViewModelFactory(() => _MatrixCellModel(state)),
                  builder: row.build,
                ),
              ),
            )
          : Text('—', style: ZsType.meta.copyWith(color: ZsColors.of(context).textFaint)),
    ),
  );
}

/// A matrix header or name cell's padding.
class _Pad extends StatelessWidget {
  const _Pad(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: child);
}

class _MatrixCell extends StatelessWidget {
  const _MatrixCell({required this.viewModelFactory, required this.builder});

  final ViewModelFactory<_MatrixCellModel> viewModelFactory;
  final MatrixCellBuilder builder;

  @override
  Widget build(BuildContext context) => viewModelFactory(builder: (context, cell, _) => builder(cell));
}

/// A cell's [state] and the notifiers it owns; the cell's view model, so they go when the cell goes.
class _MatrixCellModel extends ChangeNotifier implements MatrixCell {
  _MatrixCellModel(this.state);

  final _owned = <ChangeNotifier>[];

  @override
  final MatrixState state;

  @override
  late final WidgetStatesController states = own(() => WidgetStatesController(state.forced));

  @override
  late final ZsMenuController menu = own(ZsMenuController.new);

  @override
  void dispose() {
    for (final ChangeNotifier notifier in _owned) {
      notifier.dispose();
    }
    super.dispose();
  }

  @override
  T own<T extends ChangeNotifier>(ValueGetter<T> create) {
    final T notifier = create();
    _owned.add(notifier);
    return notifier;
  }
}

/// A live control centred on the canvas.
class _Live extends StatelessWidget {
  const _Live(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(padding: const EdgeInsets.all(24), child: child),
  );
}

/// Builds a control from its [value]; [set] changes it.
typedef _ValueBuilder<T> = Widget Function(T value, ValueChanged<T> set);

/// A control with state of its own: [builder] gets the value and a setter.
class _Stateful<T> extends StatelessWidget {
  const _Stateful({required this.viewModelFactory, required this.builder, super.key});

  final ViewModelFactory<_Value<T>> viewModelFactory;
  final _ValueBuilder<T> builder;

  @override
  Widget build(BuildContext context) =>
      viewModelFactory(builder: (context, model, _) => builder(model.value, model.set));
}

/// The value of a [_Stateful] control.
class _Value<T> extends ChangeNotifier {
  _Value(this.value);

  T value;

  void set(T next) {
    value = next;
    notifyListeners();
  }
}

const _interaction = <MatrixState>[MatrixState.rest, MatrixState.hover, MatrixState.press, MatrixState.focus];

VoidCallback? _enabled(MatrixCell cell) => cell.state == MatrixState.disabled ? null : () {};

// ---- Button ----

Widget _buttonMatrix(BuildContext context) {
  MatrixRow row(String spec, String label, ZsButtonVariant variant, {bool busy = false, String? icon}) => MatrixRow(
    'Button',
    spec,
    <MatrixState>[..._interaction, MatrixState.disabled, if (busy) MatrixState.busy],
    (cell) => ZsButton(
      label: label,
      icon: icon,
      variant: variant,
      busy: cell.state == MatrixState.busy,
      onPressed: _enabled(cell),
      statesController: cell.states,
    ),
  );
  return StateMatrix(<MatrixRow>[
    row('default', 'Describe…', ZsButtonVariant.quiet, busy: true),
    row('primary · gold', 'Commit', ZsButtonVariant.primary, busy: true),
    row('ghost', 'Cancel', ZsButtonVariant.ghost),
    row('danger · quiet', 'Abandon', ZsButtonVariant.danger, icon: ZI.abandon),
    row('destructive · filled', 'Clear history', ZsButtonVariant.destructive, busy: true),
    for (final ZsButtonSize size in ZsButtonSize.values)
      MatrixRow(
        'Button',
        '${size.name} · icon',
        const <MatrixState>[MatrixState.rest],
        (cell) => ZsButton(label: 'New change', icon: ZI.plus, size: size, onPressed: () {}),
      ),
  ]);
}

Widget _buttonInteractive(BuildContext context) {
  final String label = context.knobs.string(label: 'label', initialValue: 'Commit');
  final ObjectKnobsBuilder objectKnobs = context.knobs.object;
  final ZsButtonVariant variant = objectKnobs.dropdown(
    label: 'variant',
    options: ZsButtonVariant.values,
    initialOption: ZsButtonVariant.primary,
    labelBuilder: (value) => value.name,
  );
  final ZsButtonSize size = objectKnobs.dropdown(
    label: 'size',
    options: ZsButtonSize.values,
    labelBuilder: (value) => value.name,
  );
  final bool icon = context.knobs.boolean(label: 'icon');
  final bool busy = context.knobs.boolean(label: 'busy');
  final String? reason = context.knobs.stringOrNull(label: 'disabled reason', initialValue: 'Nothing to commit');
  return _Live(
    ZsButton(
      label: label,
      variant: variant,
      size: size,
      icon: icon ? ZI.plus : null,
      busy: busy,
      disabledReason: reason,
      onPressed: () {},
      identifier: 'button',
    ),
  );
}

/// The large primary enabled and disabled over a busy canvas: the disabled one keeps its glass blur and fades whole.
Widget _buttonOverGlass(BuildContext context) => OverBusyCanvas(
  Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 24,
      children: <Widget>[
        ZsButton(
          label: 'New change',
          variant: ZsButtonVariant.primary,
          size: ZsButtonSize.lg,
          onPressed: () {},
          identifier: 'button-lg',
        ),
        const ZsButton(
          label: 'New change',
          variant: ZsButtonVariant.primary,
          size: ZsButtonSize.lg,
          disabledReason: 'The working copy is stale',
          identifier: 'button-lg-disabled',
        ),
      ],
    ),
  ),
);

// ---- IconButton ----

Widget _iconButtonMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final ZsIconButtonSize size in ZsIconButtonSize.values)
    MatrixRow(
      'IconButton',
      size.name,
      const <MatrixState>[..._interaction, MatrixState.on, MatrixState.disabled],
      (cell) => ZsIconButton(
        icon: ZI.bookmark,
        label: 'Bookmarks',
        size: size,
        active: cell.state == MatrixState.on,
        onPressed: _enabled(cell),
        statesController: cell.states,
      ),
    ),
  MatrixRow(
    'IconButton',
    'md · badge',
    const <MatrixState>[..._interaction, MatrixState.on, MatrixState.disabled],
    // As DS components/controls/state-matrix.card.html:43: the badge at rest and on hover only.
    (cell) => ZsIconButton(
      icon: ZI.fetch,
      label: 'Fetch',
      badge: cell.state == MatrixState.rest || cell.state == MatrixState.hover ? 3 : null,
      active: cell.state == MatrixState.on,
      onPressed: _enabled(cell),
      statesController: cell.states,
    ),
  ),
]);

Widget _iconButtonInteractive(BuildContext context) {
  final ZsIconButtonSize size = context.knobs.object.dropdown(
    label: 'size',
    options: ZsIconButtonSize.values,
    initialOption: ZsIconButtonSize.md,
    labelBuilder: (value) => value.name,
  );
  final int badge = context.knobs.int.slider(label: 'badge', max: 120);
  return _Live(
    _Stateful<bool>(
      viewModelFactory: catalogueViewModelFactory(() => _Value(false)),
      builder: (active, set) => ZsIconButton(
        icon: ZI.bookmark,
        label: 'Bookmarks',
        size: size,
        active: active,
        badge: badge == 0 ? null : badge,
        onPressed: () => set(!active),
        identifier: 'icon-button',
      ),
    ),
  );
}

// ---- Badge ----

Widget _badgeMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final ZsBadgeTone tone in ZsBadgeTone.values) ...<MatrixRow>[
    MatrixRow('Badge', '${tone.name} · 3', const <MatrixState>[
      MatrixState.rest,
    ], (cell) => ZsBadge(count: 3, tone: tone)),
    MatrixRow(
      'Badge',
      '${tone.name} · over 99',
      const <MatrixState>[MatrixState.rest],
      (cell) => ZsBadge(count: 120, tone: tone),
    ),
  ],
]);

Widget _badgeInteractive(BuildContext context) {
  final int count = context.knobs.int.slider(label: 'count', initialValue: 3, max: 150);
  final ZsBadgeTone tone = context.knobs.object.dropdown(
    label: 'tone',
    options: ZsBadgeTone.values,
    labelBuilder: (value) => value.name,
  );
  return _Live(ZsBadge(count: count, tone: tone, identifier: 'badge'));
}

// ---- Switch ----

Widget _switchMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Switch',
    '30 × 18',
    const <MatrixState>[..._interaction, MatrixState.on, MatrixState.disabled],
    (cell) => ZsSwitch(
      value: cell.state == MatrixState.on,
      onChanged: cell.state == MatrixState.disabled ? null : (_) {},
      label: 'Show elided',
      statesController: cell.states,
    ),
  ),
]);

Widget _switchInteractive(BuildContext context) => _Live(
  _Stateful<bool>(
    viewModelFactory: catalogueViewModelFactory(() => _Value(true)),
    builder: (value, set) => ZsSwitch(value: value, onChanged: set, label: 'Show elided', identifier: 'switch'),
  ),
);

// ---- Checkbox ----

Widget _checkboxMatrix(BuildContext context) {
  bool? value(MatrixCell cell) => switch (cell.state) {
    MatrixState.on => true,
    MatrixState.mixed => null,
    _ => false,
  };
  return StateMatrix(<MatrixRow>[
    MatrixRow(
      'Checkbox',
      '15 · accent',
      const <MatrixState>[..._interaction, MatrixState.on, MatrixState.mixed, MatrixState.disabled],
      (cell) => ZsCheckbox(
        value: value(cell),
        tristate: true,
        onChanged: cell.state == MatrixState.disabled ? null : (_) {},
        label: 'Select',
        statesController: cell.states,
      ),
    ),
    MatrixRow(
      'Checkbox',
      '13 · Viewed',
      const <MatrixState>[MatrixState.rest, MatrixState.hover, MatrixState.on],
      (cell) => ZsCheckbox(
        value: value(cell),
        size: ZsCheckboxSize.sm,
        tone: ZsCheckboxTone.add,
        onChanged: (_) {},
        label: 'Viewed',
        statesController: cell.states,
      ),
    ),
  ]);
}

Widget _checkboxInteractive(BuildContext context) {
  final bool tristate = context.knobs.boolean(label: 'tristate');
  return _Live(
    _Stateful<bool?>(
      viewModelFactory: catalogueViewModelFactory(() => _Value(false)),
      builder: (value, set) => ZsCheckbox(
        value: value,
        tristate: tristate,
        onChanged: (next) => set(tristate && value == true ? null : next),
        label: 'Viewed',
        identifier: 'checkbox',
      ),
    ),
  );
}

// ---- Radio ----

Widget _radioMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Radio',
    '15',
    const <MatrixState>[..._interaction, MatrixState.on, MatrixState.disabled],
    (cell) => RadioGroup<String>(
      groupValue: cell.state == MatrixState.on ? 'origin' : null,
      onChanged: (_) {},
      child: ZsRadio<String>(
        value: 'origin',
        enabled: cell.state != MatrixState.disabled,
        statesController: cell.states,
      ),
    ),
  ),
]);

Widget _radioInteractive(BuildContext context) => _Live(
  // The options of DS components/controls/controls.card.html ("Radio group").
  _Stateful<String>(
    viewModelFactory: catalogueViewModelFactory(() => _Value('new')),
    builder: (value, set) => ZsRadioGroup<String>(
      label: 'When @ has changes',
      value: value,
      onChanged: set,
      identifier: 'radio',
      options: const <ZsRadioOption<String>>[
        ZsRadioOption<String>(value: 'new', label: 'Start a new change', hint: 'jj new — @ stays as it is'),
        ZsRadioOption<String>(value: 'squash', label: 'Squash into @', hint: 'jj squash'),
        ZsRadioOption<String>(
          value: 'ask',
          label: 'Ask every time',
          hint: 'Needs a newer jj',
          disabledReason: 'Needs a newer jj',
        ),
      ],
    ),
  ),
);

// ---- Segmented ----

const _density = <ZsSegment<String>>[
  ZsSegment<String>(value: 'free', label: 'Free'),
  ZsSegment<String>(value: 'compact', label: 'Compact'),
];

Widget _segmentedMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Segmented',
    'state on “Compact”',
    const <MatrixState>[..._interaction, MatrixState.on, MatrixState.disabled],
    (cell) => ZsSegmented<String>(
      segments: cell.state == MatrixState.disabled
          ? const <ZsSegment<String>>[
              ZsSegment<String>(value: 'free', label: 'Free'),
              ZsSegment<String>(value: 'compact', label: 'Compact', disabledReason: 'Needs a wider window'),
            ]
          : _density,
      value: cell.state == MatrixState.on ? 'compact' : 'free',
      onChanged: (_) {},
      statesControllers: <WidgetStatesController>[cell.own(WidgetStatesController.new), cell.states],
    ),
  ),
  for (final ZsSegmentedVariant variant in ZsSegmentedVariant.values)
    for (final ZsSegmentedSize size in ZsSegmentedSize.values)
      MatrixRow(
        'Segmented',
        '${variant.name} · ${size.name}',
        const <MatrixState>[MatrixState.rest],
        (cell) => ZsSegmented<String>(
          segments: _density,
          value: 'compact',
          onChanged: (_) {},
          variant: variant,
          size: size,
        ),
      ),
]);

Widget _segmentedInteractive(BuildContext context) {
  final ZsSegmentedVariant variant = context.knobs.object.dropdown(
    label: 'variant',
    options: ZsSegmentedVariant.values,
    labelBuilder: (value) => value.name,
  );
  return _Live(
    _Stateful<String>(
      viewModelFactory: catalogueViewModelFactory(() => _Value('graph')),
      builder: (value, set) => ZsSegmented<String>(
        label: 'View',
        variant: variant,
        value: value,
        onChanged: set,
        identifier: 'segmented',
        segments: const <ZsSegment<String>>[
          ZsSegment<String>(value: 'graph', label: 'Graph'),
          ZsSegment<String>(value: 'list', label: 'List'),
          ZsSegment<String>(value: 'ops', label: 'Operations'),
        ],
      ),
    ),
  );
}

// ---- Slider ----

Widget _sliderMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Slider',
    'thumb',
    const <MatrixState>[..._interaction, MatrixState.disabled],
    (cell) => ZsSlider(
      value: 40,
      onChanged: (_) {},
      unit: 'px',
      label: 'Card width',
      disabledReason: cell.state == MatrixState.disabled ? 'Fixed in compact mode' : null,
      statesController: cell.states,
    ),
  ),
  MatrixRow(
    'Slider',
    'ticks',
    const <MatrixState>[MatrixState.rest],
    (cell) => ZsSlider(value: 50, onChanged: (_) {}, step: 25, ticks: true, label: 'Spacing'),
  ),
]);

Widget _sliderInteractive(BuildContext context) {
  final bool ticks = context.knobs.boolean(label: 'ticks');
  return _Live(
    _Stateful<double>(
      viewModelFactory: catalogueViewModelFactory(() => _Value(240)),
      builder: (value, set) => ZsSlider(
        value: value,
        onChanged: set,
        min: 180,
        max: 320,
        step: ticks ? 20 : 1,
        ticks: ticks,
        unit: 'px',
        label: 'Card width',
        identifier: 'slider',
      ),
    ),
  );
}

// ---- Resize edge ----

/// An island [width] wide with a [ZsResizeEdge] on its [side], as the shell places it: 3 over the island, 7 in the
/// gap, the 16 px corners left out (DS components/surfaces/ResizeEdge.prompt.md:9).
class _EdgeSample extends StatelessWidget {
  const _EdgeSample({required this.side, required this.edge, this.width = 120, this.height = 140});

  final ZsResizeSide side;
  final double width;
  final double height;
  final Widget edge;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final double gap = metrics.resizeHitOut;
    final double corner = metrics.radiusPanel;
    final right = side == ZsResizeSide.right;
    return SizedBox(
      width: width + gap,
      height: height,
      child: Stack(
        children: <Widget>[
          Positioned(
            left: right ? 0 : gap,
            top: 0,
            bottom: 0,
            width: width,
            child: const ZsIsland(shape: ZsIslandShape.panel, child: SizedBox.expand()),
          ),
          Positioned(
            left: right ? width - (metrics.resizeHit - gap) : 0,
            top: corner,
            bottom: corner,
            width: metrics.resizeHit,
            child: edge,
          ),
        ],
      ),
    );
  }
}

Widget _resizeEdgeMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final (ZsResizeSide side, String spec, String label, double value, double min, double max)
      in <(ZsResizeSide, String, String, double, double, double)>[
        (ZsResizeSide.right, 'right · a pinned panel', 'Panel width', 300, 240, 440),
        (ZsResizeSide.left, 'left · the inspector', 'Inspector width', 460, 380, 720),
      ])
    MatrixRow(
      'ResizeEdge',
      spec,
      _interaction,
      (cell) => _EdgeSample(
        side: side,
        edge: ZsResizeEdge(
          side: side,
          value: value,
          min: min,
          max: max,
          defaultValue: value,
          label: label,
          onChanged: (_) {},
          statesController: cell.states,
        ),
      ),
    ),
  MatrixRow(
    'ResizeEdge',
    'inert · an item drag',
    const <MatrixState>[MatrixState.rest],
    (cell) => _EdgeSample(
      side: ZsResizeSide.right,
      edge: ZsResizeEdge(
        side: ZsResizeSide.right,
        value: 300,
        min: 240,
        max: 440,
        defaultValue: 300,
        label: 'Panel width',
        inert: true,
        onChanged: (_) {},
      ),
    ),
  ),
]);

Widget _resizeEdgeInteractive(BuildContext context) {
  final bool left = context.knobs.boolean(label: 'left side (the inspector)');
  final ZsResizeSide side = left ? ZsResizeSide.left : ZsResizeSide.right;
  return _Live(
    _Stateful<double>(
      key: ValueKey<ZsResizeSide>(side),
      viewModelFactory: catalogueViewModelFactory(() => _Value(left ? 460 : 300)),
      builder: (value, set) => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: <Widget>[
          _EdgeSample(
            side: side,
            width: value,
            height: 260,
            edge: ZsResizeEdge(
              side: side,
              value: value,
              min: left ? 380 : 240,
              max: left ? 720 : 440,
              defaultValue: left ? 460 : 300,
              label: left ? 'Inspector width' : 'Panel width',
              identifier: 'resize-edge',
              onChanged: set,
            ),
          ),
          Text('${value.round()} points', style: ZsType.meta),
        ],
      ),
    ),
  );
}

// ---- Split divider ----

/// Two panes along [axis] with [divider] between them, the leading one [value] long (Story 10.38: the inspector's
/// files and diff; DS components/surfaces/SplitDivider.prompt.md).
class _SplitSample extends StatelessWidget {
  const _SplitSample({required this.axis, required this.value, required this.divider, this.length = 260});

  final Axis axis;
  final double value;
  final double length;
  final Widget divider;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final wide = axis == Axis.horizontal;
    return SizedBox(
      width: wide ? length : 160,
      height: wide ? 120 : length,
      child: Flex(
        direction: axis,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: wide ? value : null,
            height: wide ? null : value,
            child: ColoredBox(color: colors.flHover),
          ),
          divider,
          Expanded(child: ColoredBox(color: colors.codeBg)),
        ],
      ),
    );
  }
}

Widget _splitDividerMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final (Axis axis, String spec) in const <(Axis, String)>[
    (Axis.horizontal, 'side by side · files beside the diff'),
    (Axis.vertical, 'stacked · files above the diff'),
  ])
    MatrixRow(
      'SplitDivider',
      spec,
      _interaction,
      (cell) => _SplitSample(
        axis: axis,
        value: 90,
        divider: ZsSplitDivider(
          axis: axis,
          value: 90,
          min: 40,
          max: 200,
          defaultValue: 90,
          total: 248,
          label: 'Files and diff',
          onChanged: (_) {},
          statesController: cell.states,
        ),
      ),
    ),
]);

Widget _splitDividerInteractive(BuildContext context) {
  final bool stacked = context.knobs.boolean(label: 'stacked (files above the diff)');
  final Axis axis = stacked ? Axis.vertical : Axis.horizontal;
  // Side by side the files keep 220 and the diff 320; 720 leaves the divider room to move between them.
  final double length = stacked ? 420 : 720;
  final double room = length - ZsSplitDivider.band;
  return _Live(
    _Stateful<double>(
      key: ValueKey<Axis>(axis),
      viewModelFactory: catalogueViewModelFactory(() => _Value(room * (stacked ? .38 : .34))),
      builder: (value, set) => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: <Widget>[
          _SplitSample(
            axis: axis,
            value: value,
            length: length,
            divider: ZsSplitDivider(
              axis: axis,
              value: value,
              min: stacked ? 110 : 220,
              max: room - (stacked ? 140 : 320),
              defaultValue: room * (stacked ? .38 : .34),
              total: room,
              label: 'Files and diff',
              tooltip: 'Drag to resize · double-click to reset',
              identifier: 'split-divider',
              onChanged: set,
            ),
          ),
          Text('${(value / room * 100).round()} %', style: ZsType.meta),
        ],
      ),
    ),
  );
}

// ---- TextField ----

Widget _textFieldMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  const MatrixRow(
    'TextField',
    'sm 30',
    <MatrixState>[
      MatrixState.rest,
      MatrixState.hover,
      MatrixState.focus,
      MatrixState.disabled,
      MatrixState.error,
      MatrixState.readOnly,
    ],
    _TextFieldStateCell.new,
  ),
  for (final ZsTextFieldSize size in ZsTextFieldSize.values)
    MatrixRow(
      'TextField',
      size.name,
      const <MatrixState>[MatrixState.rest],
      (cell) => SizedBox(
        width: 160,
        child: ZsTextField(size: size, placeholder: 'Bookmark name'),
      ),
    ),
  MatrixRow(
    'TextField',
    'multiline · mono',
    const <MatrixState>[MatrixState.rest],
    (cell) => const SizedBox(
      width: 160,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: <Widget>[
          ZsTextField(multiline: true, placeholder: 'Details'),
          ZsTextField(mono: true, placeholder: 'trunk()..@'),
        ],
      ),
    ),
  ),
]);

/// The text field in a matrix [cell]'s state: disabled, with an error or read-only with a value.
class _TextFieldStateCell extends StatelessWidget {
  const _TextFieldStateCell(this.cell);

  final MatrixCell cell;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 160,
    child: ZsTextField(
      placeholder: 'Subject',
      controller: cell.state == MatrixState.readOnly
          ? cell.own(() => ZsTextEditingController(text: 'feat: swipe'))
          : null,
      enabled: cell.state != MatrixState.disabled,
      error: cell.state == MatrixState.error ? 'Required' : null,
      readOnly: cell.state == MatrixState.readOnly,
      statesController: cell.states,
    ),
  );
}

Widget _textFieldInteractive(BuildContext context) {
  final String? error = context.knobs.stringOrNull(label: 'error', initialValue: 'Unknown function “trunks”');
  final bool readOnly = context.knobs.boolean(label: 'read-only');
  final bool multiline = context.knobs.boolean(label: 'multiline');
  final bool mono = context.knobs.boolean(label: 'mono', initialValue: true);
  return _Live(
    SizedBox(
      width: 320,
      child: ZsTextField(
        label: 'Revset',
        placeholder: 'trunk()..@',
        error: error,
        readOnly: readOnly,
        multiline: multiline,
        mono: mono,
        identifier: 'text-field',
      ),
    ),
  );
}

// ---- SearchField ----

Widget _searchFieldMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'SearchField',
    '30 · key cap',
    const <MatrixState>[MatrixState.rest, MatrixState.hover, MatrixState.focus],
    (cell) => SizedBox(
      width: 160,
      child: ZsSearchField(shortcutLabel: '/', statesController: cell.states),
    ),
  ),
]);

Widget _searchFieldInteractive(BuildContext context) => const _Live(
  SizedBox(
    width: 280,
    child: ZsSearchField(placeholder: 'Search projects', shortcutLabel: '/', identifier: 'search-field'),
  ),
);

// ---- Select ----

const _remotes = <ZsSelectEntry<String>>[
  ZsSelectHeader<String>('Remotes'),
  ZsSelectOption<String>(value: 'origin', label: 'origin'),
  ZsSelectOption<String>(value: 'upstream', label: 'upstream'),
  ZsSelectOption<String>(value: 'fork', label: 'fork', enabled: false),
  ZsSelectSeparator<String>(),
  ZsSelectOption<String>(value: 'all', label: 'All remotes'),
];

Widget _selectMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Select',
    'pop-up button',
    const <MatrixState>[..._interaction, MatrixState.disabled],
    (cell) => ZsSelect<String>(
      options: _remotes,
      value: 'origin',
      onChanged: (_) {},
      label: 'Fetch from',
      disabledReason: cell.state == MatrixState.disabled ? 'No remote configured' : null,
      statesController: cell.states,
    ),
  ),
]);

Widget _selectInteractive(BuildContext context) {
  final ZsSelectPlacement placement = context.knobs.object.dropdown(
    label: 'placement',
    options: ZsSelectPlacement.values,
    labelBuilder: (value) => value.name,
  );
  return _Live(
    _Stateful<String>(
      viewModelFactory: catalogueViewModelFactory(() => _Value('origin')),
      builder: (value, set) => ZsSelect<String>(
        options: _remotes,
        value: value,
        onChanged: set,
        label: 'Fetch from',
        placement: placement,
        identifier: 'select',
      ),
    ),
  );
}

/// More rows than the window holds: ↓ and typeahead past the window edge scroll the highlighted row into view.
Widget _selectLong(BuildContext context) => _Live(
  _Stateful<String>(
    viewModelFactory: catalogueViewModelFactory(() => _Value('remote-0')),
    builder: (value, set) => ZsSelect<String>(
      options: <ZsSelectEntry<String>>[
        for (var i = 0; i < 60; i++) ZsSelectOption<String>(value: 'remote-$i', label: 'remote-$i'),
      ],
      value: value,
      onChanged: set,
      label: 'Fetch from',
      identifier: 'select-long',
    ),
  ),
);

// ---- Menu ----

List<ZsMenuEntry> _menuEntries() => const <ZsMenuEntry>[
  ZsMenuHeader('Change'),
  ZsMenuItem(label: 'New change on top', icon: ZI.newOnTop, cmd: 'jj new', shortcut: '⌘N'),
  ZsMenuItem(label: 'Edit', icon: ZI.change, cmd: 'jj edit'),
  ZsMenuItem(label: 'Describe…', icon: ZI.describe, shortcut: '⌘D'),
  ZsMenuItem(label: 'Squash into parent', icon: ZI.squash, enabled: false),
  ZsMenuSeparator(),
  ZsMenuHeader('Show'),
  ZsMenuItem(label: 'Elided changes', checked: true),
  ZsMenuItem(label: 'Free', radio: true, checked: true),
  ZsMenuItem(label: 'Compact', radio: true, checked: false),
  ZsMenuItem(
    label: 'Copy',
    submenu: <ZsMenuEntry>[
      ZsMenuItem(label: 'Change ID', mono: true, text: 'change id'),
      ZsMenuItem(label: 'Commit ID', mono: true, text: 'commit id'),
    ],
  ),
  ZsMenuSeparator(),
  ZsMenuItem(label: 'Abandon', icon: ZI.abandon, danger: true, cmd: 'jj abandon'),
];

/// Every kind of row in one menu, opened when the use case shows.
Widget _menuMatrix(BuildContext context) =>
    _MenuStage(child: _OpenMenu(viewModelFactory: catalogueViewModelFactory(_OpenMenuModel.new)));

/// The open menu's anchor, up and left so the panel and its submenu fit.
class _MenuStage extends StatelessWidget {
  const _MenuStage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: const Alignment(-.6, -.8),
    child: child,
  );
}

class _OpenMenu extends StatelessWidget {
  const _OpenMenu({required this.viewModelFactory});

  final ViewModelFactory<_OpenMenuModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) => ZsMenuAnchor(
      controller: model.menu,
      entries: _menuEntries(),
      subject: 'feat(onboarding): swipe gestures',
      identifier: 'menu',
      builder: (context, controller) => ZsButton(label: 'Actions', onPressed: controller.open),
    ),
  );
}

/// Opens the menu after the first frame, when its anchor is laid out.
class _OpenMenuModel extends ChangeNotifier {
  final menu = ZsMenuController();
  var _disposed = false;

  void start() => WidgetsBinding.instance.addPostFrameCallback(_open);

  @override
  void dispose() {
    _disposed = true;
    menu.dispose();
    super.dispose();
  }

  void _open(Duration _) {
    if (!_disposed) {
      menu.open();
    }
  }
}

/// Builds a menu anchor that opens [menu].
typedef _MenuBuilder = Widget Function(ZsMenuController menu);

/// A live control with a menu: [builder] gets the menu's controller.
class _WithMenu extends StatelessWidget {
  const _WithMenu({required this.viewModelFactory, required this.builder});

  final ViewModelFactory<_MenuModel> viewModelFactory;
  final _MenuBuilder builder;

  @override
  Widget build(BuildContext context) => viewModelFactory(builder: (context, model, _) => builder(model.menu));
}

/// The menu controller of a [_WithMenu] control.
class _MenuModel extends ChangeNotifier {
  final menu = ZsMenuController();

  @override
  void dispose() {
    menu.dispose();
    super.dispose();
  }
}

Widget _menuInteractive(BuildContext context) {
  final bool blink = context.knobs.boolean(label: 'blink', initialValue: true);
  return _Live(
    _WithMenu(
      viewModelFactory: catalogueViewModelFactory(_MenuModel.new),
      builder: (menu) => ZsMenuAnchor(
        controller: menu,
        entries: _menuEntries(),
        subject: 'feat(onboarding): swipe gestures',
        blink: blink,
        identifier: 'menu',
        builder: (context, controller) => ZsButton(label: 'Actions', icon: ZI.more, onPressed: controller.open),
      ),
    ),
  );
}

// ---- MenuButton ----

/// The inspector's Squash menu (Story 10.36): Absorb off when nothing is absorbable.
const _squashMenu = <ZsMenuEntry>[
  ZsMenuItem(label: 'Squash into parent', cmd: 'jj squash -r kmnvxoqp'),
  ZsMenuItem(
    label: 'Absorb into ancestors',
    cmd: 'jj absorb --from kmnvxoqp',
    enabled: false,
    tooltip: 'Nothing to absorb: no part belongs to an earlier change.',
  ),
];

Widget _menuButtonMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final (String spec, ZsButtonVariant variant) in const <(String, ZsButtonVariant)>[
    ('default', ZsButtonVariant.quiet),
    ('ghost', ZsButtonVariant.ghost),
  ])
    MatrixRow(
      'MenuButton',
      spec,
      const <MatrixState>[..._interaction, MatrixState.disabled],
      (cell) => ZsMenuButton(
        label: 'Squash',
        controller: cell.menu,
        variant: variant,
        entries: _squashMenu,
        disabledReason: cell.state == MatrixState.disabled ? 'Another action is running' : null,
        statesController: cell.states,
      ),
    ),
  // Story 10.33: the diff header's options, icon-only; active while a value is off its default.
  for (final (String spec, bool active) in const <(String, bool)>[('icon-only', false), ('icon-only active', true)])
    MatrixRow(
      'MenuButton',
      spec,
      const <MatrixState>[..._interaction, MatrixState.disabled],
      (cell) => ZsMenuButton(
        label: 'Diff options — Ignore all whitespace, 3 context lines',
        controller: cell.menu,
        icon: ZI.viewOptions,
        iconOnly: true,
        active: active,
        variant: ZsButtonVariant.ghost,
        entries: _squashMenu,
        disabledReason: cell.state == MatrixState.disabled ? 'Another action is running' : null,
        statesController: cell.states,
      ),
    ),
]);

Widget _menuButtonInteractive(BuildContext context) {
  final String label = context.knobs.string(label: 'label', initialValue: 'Squash');
  final ZsButtonVariant variant = context.knobs.object.dropdown(
    label: 'variant',
    options: ZsButtonVariant.values,
    labelBuilder: (value) => value.name,
  );
  final String? reason = context.knobs.stringOrNull(label: 'disabled reason');
  final bool iconOnly = context.knobs.boolean(label: 'icon only');
  final bool active = context.knobs.boolean(label: 'active (icon only)');
  return _Live(
    _WithMenu(
      viewModelFactory: catalogueViewModelFactory(_MenuModel.new),
      builder: (menu) => ZsMenuButton(
        label: label,
        controller: menu,
        variant: variant,
        icon: iconOnly ? ZI.viewOptions : null,
        iconOnly: iconOnly,
        active: active,
        entries: _squashMenu,
        disabledReason: reason,
        identifier: 'menu-button',
      ),
    ),
  );
}

// ---- SplitButton ----

/// The composer's alternatives (Story 10.48): Commit beside Split, each with where it leaves the bookmark.
const _composerMenu = <ZsMenuEntry>[
  ZsMenuItem(
    label: 'Split',
    cmd: 'jj split -r qkynoyuu',
    note: 'feature moves to the new working copy',
    noteIcon: ZI.bookmark,
  ),
  ZsMenuItem(
    label: 'Commit',
    cmd: 'jj commit',
    note: 'feature stays on this change, with what you picked',
    noteIcon: ZI.bookmark,
  ),
];

Widget _splitButtonMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final (String spec, ZsButtonVariant variant, String label, List<ZsMenuEntry> entries)
      in const <(String, ZsButtonVariant, String, List<ZsMenuEntry>)>[
        ('primary · label', ZsButtonVariant.primary, 'Split', _composerMenu),
        ('secondary · label', ZsButtonVariant.quiet, 'Squash', _squashMenu),
      ])
    MatrixRow(
      'SplitButton',
      spec,
      const <MatrixState>[..._interaction, MatrixState.disabled],
      (cell) => ZsSplitButton(
        label: label,
        controller: cell.menu,
        variant: variant,
        entries: entries,
        onPressed: () {},
        disabledReason: cell.state == MatrixState.disabled ? 'Cannot squash merge commits' : null,
        statesController: cell.states,
      ),
    ),
  for (final (String spec, ZsButtonVariant variant, String label, List<ZsMenuEntry> entries)
      in const <(String, ZsButtonVariant, String, List<ZsMenuEntry>)>[
        ('primary · chevron', ZsButtonVariant.primary, 'Split', _composerMenu),
        ('secondary · chevron', ZsButtonVariant.quiet, 'Squash', _squashMenu),
      ])
    MatrixRow(
      'SplitButton',
      spec,
      const <MatrixState>[..._interaction, MatrixState.disabled],
      (cell) => ZsSplitButton(
        label: label,
        controller: cell.menu,
        variant: variant,
        entries: entries,
        onPressed: () {},
        menuDisabledReason: cell.state == MatrixState.disabled ? 'Another action is running' : null,
        menuStatesController: cell.states,
      ),
    ),
  const MatrixRow(
    'SplitButton',
    'secondary · 26',
    <MatrixState>[..._interaction, MatrixState.disabled],
    _SmallSplitButtonCell.new,
  ),
]);

/// The small secondary split button in a matrix [cell].
class _SmallSplitButtonCell extends StatelessWidget {
  const _SmallSplitButtonCell(this.cell);

  final MatrixCell cell;

  @override
  Widget build(BuildContext context) => ZsSplitButton(
    label: 'Squash',
    controller: cell.menu,
    size: ZsSplitButtonSize.sm,
    entries: _squashMenu,
    onPressed: () {},
    disabledReason: cell.state == MatrixState.disabled ? 'Cannot squash merge commits' : null,
    statesController: cell.states,
  );
}

Widget _splitButtonInteractive(BuildContext context) {
  final String label = context.knobs.string(label: 'label', initialValue: 'Split');
  final bool primary = context.knobs.boolean(label: 'primary', initialValue: true);
  final bool small = context.knobs.boolean(label: 'size 26');
  final String? reason = context.knobs.stringOrNull(label: 'label disabled reason');
  final String? menuReason = context.knobs.stringOrNull(label: 'chevron disabled reason');
  return _Live(
    _WithMenu(
      viewModelFactory: catalogueViewModelFactory(_MenuModel.new),
      builder: (menu) => ZsSplitButton(
        label: label,
        controller: menu,
        variant: primary ? ZsButtonVariant.primary : ZsButtonVariant.quiet,
        size: small ? ZsSplitButtonSize.sm : ZsSplitButtonSize.md,
        entries: primary ? _composerMenu : _squashMenu,
        onPressed: () {},
        disabledReason: reason,
        menuDisabledReason: menuReason,
        tooltip: reason ?? 'Splits the picked parts off into a change of their own, with this description.',
        cmd: 'jj split -r qkynoyuu',
        identifier: 'split-button',
      ),
    ),
  );
}

// ---- Field list ----

Widget _fieldListMatrix(BuildContext context) {
  MatrixRow row(String spec, {bool shown = false, bool danger = false}) => MatrixRow(
    'Field list row',
    spec,
    const <MatrixState>[MatrixState.rest, MatrixState.on],
    (cell) => SizedBox(
      width: 170,
      child: ZsFieldListRow(
        active: cell.state == MatrixState.on,
        shown: shown,
        danger: danger,
        icon: danger ? ZI.abandon : ZI.bookmark,
        onPressed: () {},
        child: Text(danger ? 'Delete' : 'main'),
      ),
    ),
  );
  return StateMatrix(<MatrixRow>[row('plain'), row('shown · check', shown: true), row('danger', danger: true)]);
}

Widget _fieldListInteractive(BuildContext context) => _Live(
  SizedBox(
    width: 280,
    child: _FieldListDemo(viewModelFactory: catalogueViewModelFactory(_FieldListDemoModel.new)),
  ),
);

class _FieldListDemo extends StatelessWidget {
  const _FieldListDemo({required this.viewModelFactory});

  final ViewModelFactory<_FieldListDemoModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: <Widget>[
        ZsSearchField(placeholder: 'Move to bookmark', fieldList: model.list, identifier: 'field-list-search'),
        ListenableBuilder(
          listenable: model.list,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < _FieldListDemoModel.bookmarks.length; i++)
                ZsFieldListRow(
                  active: model.list.active == i,
                  shown: _FieldListDemoModel.bookmarks[i] == model.picked,
                  icon: ZI.bookmark,
                  onPressed: () => model.pick(i),
                  semanticLabel: _FieldListDemoModel.bookmarks[i],
                  child: Text(_FieldListDemoModel.bookmarks[i]),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The field list's bookmarks, its keyboard controller and the bookmark picked last.
class _FieldListDemoModel extends ChangeNotifier {
  static const bookmarks = <String>['main', 'feat/onboarding', 'fix/crash', 'release/2.4'];
  final list = ZsFieldListController();
  var picked = 'main';

  void start() => list.attach(count: bookmarks.length, enabled: (_) => true, onActivate: pick);

  @override
  void dispose() {
    list.dispose();
    super.dispose();
  }

  void pick(int index) {
    picked = bookmarks[index];
    notifyListeners();
  }
}

// ---- Tooltip ----

// The tooltips wrap a text button: an icon button brings its own tooltip, which would take the hover (the innermost
// `RawTooltip` wins) and show only the button's name.

Widget _tooltipMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final ZsTooltipPlacement placement in ZsTooltipPlacement.values)
    MatrixRow(
      'Tooltip',
      '${placement.name} · hover the button',
      const <MatrixState>[MatrixState.rest],
      (cell) => ZsTooltip(
        message: 'Downloads new commits and bookmarks from origin; your own changes stay as they are.',
        cmd: 'jj git fetch',
        shortcut: '⇧⌘F',
        placement: placement,
        child: ZsButton(icon: ZI.fetch, label: 'Fetch', onPressed: () {}),
      ),
    ),
  // Last, so its bubble hangs below the table (DS components/controls/controls.card.html, "Badge · Tooltip").
  MatrixRow(
    'Tooltip',
    'open · below',
    const <MatrixState>[MatrixState.rest],
    (cell) => _OpenTooltip(
      viewModelFactory: catalogueViewModelFactory(_OpenTooltipModel.new),
      child: ZsTooltip(
        message: 'Downloads new commits and bookmarks from origin; your own changes stay as they are.',
        cmd: 'jj git fetch',
        shortcut: '⇧⌘F',
        child: ZsIconButton(icon: ZI.fetch, label: 'Fetch', badge: 3, onPressed: () {}),
      ),
    ),
  ),
]);

final String _beforeNope = 'author(substring:"lena") & ' * 8;

/// A failed fetch's mono tooltip whose diagram line is wider than any bubble, open: it is cut with jj's marker in view.
Widget _tooltipDiagram(BuildContext context) => _Live(
  _OpenTooltip(
    viewModelFactory: catalogueViewModelFactory(_OpenTooltipModel.new),
    child: ZsTooltip(
      message:
          'Fetch failed: Failed to parse revset: Syntax error\nCaused by:  --> 1:${_beforeNope.length + 1}\n  |\n'
          '1 | ${_beforeNope}nope(x) & all()\n  | ${' ' * _beforeNope.length}^-----^\n  |\n'
          '  = Function `nope` is unknown',
      mono: true,
      child: ZsButton(icon: ZI.fetch, label: 'Fetch', onPressed: () {}),
    ),
  ),
);

/// Opens the tooltip below it once laid out: Marionette and screenshots cannot hover, so the matrix shows one bubble
/// without a pointer (Ralph, 2026-10-18). A click anywhere closes it, as it closes any tooltip.
class _OpenTooltip extends StatelessWidget {
  const _OpenTooltip({required this.viewModelFactory, required this.child});

  final ViewModelFactory<_OpenTooltipModel> viewModelFactory;
  final Widget child;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) => KeyedSubtree(key: model.key, child: child),
  );
}

/// Shows the tooltip under [key] after the first frame; the key gives it the subtree to search.
class _OpenTooltipModel extends ChangeNotifier {
  final GlobalKey key = GlobalKey();
  var _disposed = false;

  void start() => WidgetsBinding.instance.addPostFrameCallback(_open);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _open(Duration _) {
    if (!_disposed) {
      key.currentContext?.visitChildElements(_showTooltip);
    }
  }
}

/// Shows the outermost tooltips at or under [element].
void _showTooltip(Element element) {
  if (element is StatefulElement && element.state is RawTooltipState) {
    (element.state as RawTooltipState).ensureTooltipVisible();
    return;
  }
  element.visitChildElements(_showTooltip);
}

Widget _tooltipInteractive(BuildContext context) {
  final KnobsBuilder knobs = context.knobs;
  final String message = knobs.string(label: 'message', initialValue: 'Choose what to push to origin.');
  final String? cmd = knobs.stringOrNull(label: 'command', initialValue: 'jj git push');
  final String? shortcut = knobs.stringOrNull(label: 'shortcut', initialValue: '⇧⌘P');
  final ZsTooltipPlacement placement = knobs.object.dropdown(
    label: 'placement',
    options: ZsTooltipPlacement.values,
    labelBuilder: (value) => value.name,
  );
  return _Live(
    ZsTooltip(
      message: message,
      cmd: cmd,
      shortcut: shortcut,
      placement: placement,
      identifier: 'tooltip',
      child: ZsButton(icon: ZI.push, label: 'Push', onPressed: () {}),
    ),
  );
}

// ---- Popover ----

Widget _popoverMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Option link',
    'the way out',
    _interaction,
    (cell) => SizedBox(
      width: 170,
      child: ZsOptionLink(label: 'More', action: 'Settings…', onPressed: () {}, statesController: cell.states),
    ),
  ),
]);

Widget _popoverInteractive(BuildContext context) => _Live(
  // The View options popover of DS components/surfaces/surfaces.card.html.
  ZsPopover(
    label: 'View options',
    identifier: 'popover',
    width: 300,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: <Widget>[
        const ZsPopoverHeader('View options'),
        ZsOptionRow(
          label: 'Layout',
          child: _Stateful<String>(
            viewModelFactory: catalogueViewModelFactory(() => _Value('free')),
            builder: (value, set) => ZsSegmented<String>(
              segments: const <ZsSegment<String>>[
                ZsSegment<String>(value: 'free', label: 'Free', tooltip: 'Rows follow commit time'),
                ZsSegment<String>(value: 'compact', label: 'Compact', tooltip: 'Rows = dependency depth'),
              ],
              value: value,
              onChanged: set,
              label: 'Layout',
            ),
          ),
        ),
        for (final String option in const <String>['Detailed cards', 'Group stacks'])
          ZsOptionRow(
            label: option,
            child: _Stateful<bool>(
              viewModelFactory: catalogueViewModelFactory(() => _Value(true)),
              builder: (value, set) => ZsSwitch(value: value, onChanged: set, label: option),
            ),
          ),
        ZsOptionRow(
          label: 'Card width',
          child: _Stateful<double>(
            viewModelFactory: catalogueViewModelFactory(() => _Value(240)),
            builder: (value, set) =>
                ZsSlider(value: value, onChanged: set, min: 160, max: 400, step: 10, unit: 'px', label: 'Card width'),
          ),
        ),
        const ZsPopoverSeparator(),
        ZsOptionLink(label: 'Appearance, diffs and more', action: 'Settings…', shortcut: '⌘,', onPressed: () {}),
      ],
    ),
  ),
);

// ---- ConfirmDialog ----

/// The demo dialog in [tone]; [threeButtons] shows the variant with a secondary choice (the leave sheet during a
/// clone).
class _Dialog extends StatelessWidget {
  const _Dialog(this.tone, {this.busy = false, this.threeButtons = false, this.identifier});

  final ZsConfirmTone tone;
  final bool busy;
  final bool threeButtons;
  final String? identifier;

  @override
  Widget build(BuildContext context) => threeButtons
      ? ZsConfirmDialog(
          title: 'Close while the clone runs?',
          body: const Text('https://github.com/jj-vcs/jj.git into ~/code/jj'),
          confirmLabel: 'Wait and Close',
          secondaryLabel: 'Stop and Close',
          cancelLabel: 'Cancel',
          tone: tone,
          busy: busy,
          onConfirm: () {},
          onSecondary: () {},
          onCancel: () {},
          identifier: identifier,
        )
      : ZsConfirmDialog(
          title: switch (tone) {
            ZsConfirmTone.destructive => 'Clear the operation history?',
            ZsConfirmTone.warn => 'Push with conflicts?',
            ZsConfirmTone.standard => 'Check out this change?',
          },
          body: const Text('Undo can no longer reach the operations before now.'),
          cmd: 'jj op abandon ..@-',
          confirmLabel: switch (tone) {
            ZsConfirmTone.destructive => 'Clear history',
            ZsConfirmTone.warn => 'Push anyway',
            ZsConfirmTone.standard => 'Check out',
          },
          tone: tone,
          busy: busy,
          onConfirm: () {},
          onCancel: () {},
          identifier: identifier,
        );
}

Widget _confirmMatrix(BuildContext context) => StateMatrix(columnWidth: 520, <MatrixRow>[
  for (final ZsConfirmTone tone in ZsConfirmTone.values)
    MatrixRow(
      'ConfirmDialog',
      tone.name,
      const <MatrixState>[MatrixState.rest, MatrixState.busy],
      (cell) => SizedBox(
        width: 500,
        height: 330,
        child: Stack(children: <Widget>[_Dialog(tone, busy: cell.state == MatrixState.busy)]),
      ),
    ),
  MatrixRow(
    'ConfirmDialog',
    'three buttons',
    const <MatrixState>[MatrixState.rest],
    (cell) => const SizedBox(
      width: 500,
      height: 330,
      child: Stack(children: <Widget>[_Dialog(ZsConfirmTone.standard, threeButtons: true)]),
    ),
  ),
]);

Widget _confirmInteractive(BuildContext context) {
  final ZsConfirmTone tone = context.knobs.object.dropdown(
    label: 'tone',
    options: ZsConfirmTone.values,
    labelBuilder: (value) => value.name,
  );
  final bool busy = context.knobs.boolean(label: 'busy');
  final bool threeButtons = context.knobs.boolean(label: 'three buttons');
  return SizedBox.expand(
    child: Stack(
      children: <Widget>[_Dialog(tone, busy: busy, threeButtons: threeButtons, identifier: 'confirm')],
    ),
  );
}

// ---- ScrollArea ----

/// The demo's file list over [controller].
class _ScrollList extends StatelessWidget {
  const _ScrollList(this.controller);

  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    // DS components/controls/controls.card.html:14-15 (`.sc`, `.li`): a 12-radius `--fl-hover` box, 28-high rows,
    // padding 0 12, mono 11.5 in `--text-muted`.
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.flHover, borderRadius: BorderRadius.circular(12)),
      child: ListView.builder(
        controller: controller,
        itemCount: _files.length,
        itemExtent: 28,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              _files[i],
              style: ZsType.command.copyWith(fontSize: ZsType.fsId, color: colors.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// The files of the DS ScrollArea demo (DS components/controls/controls.card.html, `files`).
const _files = <String>[
  'lib/swipe/controller.dart',
  'lib/swipe/velocity.dart',
  'lib/onboarding/page.dart',
  'lib/onboarding/steps.dart',
  'lib/theme/colors.dart',
  'lib/theme/type.dart',
  'test/swipe_test.dart',
  'test/velocity_test.dart',
  'pubspec.yaml',
  'README.md',
  'CHANGELOG.md',
  'analysis_options.yaml',
];

Widget _scrollAreaMatrix(BuildContext context) {
  MatrixRow row(String spec, {bool? always}) => MatrixRow(
    'ScrollArea',
    spec,
    const <MatrixState>[MatrixState.rest],
    (cell) => _ScrollSample(controller: cell.own(ScrollController.new), always: always),
  );
  return StateMatrix(<MatrixRow>[row('overlay · hidden at rest'), row('always shown', always: true)]);
}

Widget _scrollAreaInteractive(BuildContext context) {
  final bool? jump = context.knobs.booleanOrNull(label: 'jump to the spot (null: the shell)');
  // `<ScrollArea height={170}>` in a column of the DS card (DS components/controls/controls.card.html:72).
  return _Live(SizedBox(width: 380, height: 170, child: _ScrollDemo(jumpToClickedSpot: jump)));
}

/// A matrix cell's scroll area over [controller], its scroll bars shown as [always] asks.
class _ScrollSample extends StatelessWidget {
  const _ScrollSample({required this.controller, required this.always});

  final ScrollController controller;
  final bool? always;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 170,
    height: 140,
    child: ZsScrollArea(controller: controller, alwaysShowScrollBars: always, child: _ScrollList(controller)),
  );
}

// WHY: owns the ScrollController of its scroll area.
// ignore: extra_lints/avoid_stateful_widget
class _ScrollDemo extends StatefulWidget {
  const _ScrollDemo({required this.jumpToClickedSpot});

  final bool? jumpToClickedSpot;

  @override
  State<_ScrollDemo> createState() => _ScrollDemoState();
}

class _ScrollDemoState extends State<_ScrollDemo> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ZsScrollArea(
    controller: _controller,
    label: 'Files',
    jumpToClickedSpot: widget.jumpToClickedSpot,
    identifier: 'scroll-area',
    child: _ScrollList(_controller),
  );
}

// ---- Chip ----

Widget _chipMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final (String spec, String label, ZsChipKind kind) in const <(String, String, ZsChipKind)>[
    ('toggle “Aa”', 'Aa', ZsChipKind.toggle),
    ('not “~”', '~', ZsChipKind.not),
  ])
    MatrixRow(
      'Chip',
      spec,
      const <MatrixState>[..._interaction, MatrixState.on, MatrixState.disabled],
      (cell) => ZsChip(
        label: label,
        kind: kind,
        on: cell.state == MatrixState.on,
        onChanged: cell.state == MatrixState.disabled ? null : (_) {},
        statesController: cell.states,
      ),
    ),
  MatrixRow(
    'Chip',
    'filter',
    _interaction,
    (cell) => ZsChip(
      label: 'author: ralph',
      kind: ZsChipKind.filter,
      mono: true,
      onRemove: () {},
      statesController: cell.states,
    ),
  ),
  MatrixRow(
    'Chip',
    'add',
    _interaction,
    (cell) => ZsChip(label: 'Add rule', kind: ZsChipKind.add, onPressed: () {}, statesController: cell.states),
  ),
  MatrixRow(
    'Chip',
    'sm · icon',
    const <MatrixState>[MatrixState.rest, MatrixState.on],
    (cell) => ZsChip(
      label: 'conflicts',
      icon: ZI.conflict,
      size: ZsChipSize.sm,
      on: cell.state == MatrixState.on,
      onChanged: (_) {},
    ),
  ),
]);

Widget _chipInteractive(BuildContext context) =>
    _Live(_ChipDemo(viewModelFactory: catalogueViewModelFactory(_ChipDemoModel.new)));

class _ChipDemo extends StatelessWidget {
  const _ChipDemo({required this.viewModelFactory});

  final ViewModelFactory<_ChipDemoModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: <Widget>[
        ZsChip(label: 'Aa', on: model.matchCase, onChanged: model.setMatchCase, identifier: 'chip-case'),
        ZsChip(label: '~', kind: ZsChipKind.not, on: model.not, onChanged: model.setNot),
        if (model.filter)
          ZsChip(label: 'author: ralph', kind: ZsChipKind.filter, mono: true, onRemove: model.removeFilter),
        ZsChip(label: 'Add rule', kind: ZsChipKind.add, onPressed: model.addFilter),
      ],
    ),
  );
}

/// The chip demo's toggles and its one filter.
class _ChipDemoModel extends ChangeNotifier {
  var matchCase = false;
  var not = false;
  var filter = true;

  void setMatchCase(bool on) {
    matchCase = on;
    notifyListeners();
  }

  void setNot(bool on) {
    not = on;
    notifyListeners();
  }

  void removeFilter() {
    filter = false;
    notifyListeners();
  }

  void addFilter() {
    filter = true;
    notifyListeners();
  }
}

// ---- Link ----

Widget _linkMatrix(BuildContext context) {
  MatrixRow row(String spec, {bool quiet = false, bool external = false}) => MatrixRow(
    'Link',
    spec,
    const <MatrixState>[..._interaction, MatrixState.disabled],
    (cell) => ZsLink(
      label: external ? 'jj docs' : 'Open log',
      quiet: quiet,
      external: external,
      onPressed: _enabled(cell),
      statesController: cell.states,
    ),
  );
  return StateMatrix(<MatrixRow>[row('inline'), row('quiet', quiet: true), row('external', external: true)]);
}

Widget _linkInteractive(BuildContext context) {
  final bool quiet = context.knobs.boolean(label: 'quiet');
  final bool external = context.knobs.boolean(label: 'external');
  return _Live(
    Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text('Fetched 3 changes. '),
        ZsLink(label: 'Show them', quiet: quiet, external: external, onPressed: () {}, identifier: 'link'),
      ],
    ),
  );
}

// ---- Disclosure ----

Widget _disclosureMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  MatrixRow(
    'Disclosure',
    'header 30',
    const <MatrixState>[..._interaction, MatrixState.on],
    (cell) => SizedBox(
      width: 170,
      child: ZsDisclosure(
        label: 'Conflicts',
        meta: '3',
        open: cell.state == MatrixState.on,
        statesController: cell.states,
        child: const Padding(padding: EdgeInsets.fromLTRB(28, 4, 8, 6), child: Text('src/app.dart')),
      ),
    ),
  ),
]);

Widget _disclosureInteractive(BuildContext context) => _Live(
  SizedBox(
    width: 280,
    child: _Stateful<bool>(
      viewModelFactory: catalogueViewModelFactory(() => _Value(true)),
      builder: (open, set) => ZsDisclosure(
        label: 'Changed files',
        meta: '12',
        open: open,
        onToggle: set,
        identifier: 'disclosure',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var i = 0; i < 6; i++)
              Padding(padding: const EdgeInsets.fromLTRB(28, 4, 8, 4), child: Text('lib/src/file_$i.dart')),
          ],
        ),
      ),
    ),
  ),
);

// ---- Spinner ----

Widget _spinnerMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final ZsIconSize size in ZsIconSize.values)
    MatrixRow('Spinner', size.name, const <MatrixState>[MatrixState.rest], (cell) => ZsSpinner(size: size)),
  MatrixRow(
    'Spinner',
    'labelled',
    const <MatrixState>[MatrixState.rest],
    (cell) => const ZsSpinner(label: 'Fetching'),
  ),
]);

Widget _spinnerInteractive(BuildContext context) {
  final ZsIconSize size = context.knobs.object.dropdown(
    label: 'size',
    options: ZsIconSize.values,
    initialOption: ZsIconSize.md,
    labelBuilder: (value) => value.name,
  );
  return _Live(ZsSpinner(size: size, label: 'Fetching', identifier: 'spinner'));
}

// ---- ProgressBar ----

Widget _progressMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final double value in const <double>[0, .4, 1])
    MatrixRow(
      'ProgressBar',
      '${(value * 100).round()} %',
      const <MatrixState>[MatrixState.rest],
      (cell) => ZsProgressBar(value: value, width: 160),
    ),
  MatrixRow(
    'ProgressBar',
    'indeterminate',
    const <MatrixState>[MatrixState.rest],
    (cell) => const ZsProgressBar(width: 160),
  ),
]);

Widget _progressInteractive(BuildContext context) {
  final bool indeterminate = context.knobs.boolean(label: 'indeterminate');
  final double value = context.knobs.double.slider(label: 'value', initialValue: .4, max: 1);
  return _Live(
    ZsProgressBar(value: indeterminate ? null : value, label: 'Fetching', width: 240, identifier: 'progress'),
  );
}

// ---- Skeleton ----

Widget _skeletonMatrix(BuildContext context) => StateMatrix(columnWidth: 280, <MatrixRow>[
  MatrixRow(
    'Skeleton',
    'bar',
    const <MatrixState>[MatrixState.rest],
    (cell) => const ZsSkeleton(width: 160),
  ),
  MatrixRow(
    'Skeleton',
    'card 240 × 62',
    const <MatrixState>[MatrixState.rest],
    (cell) => const ZsSkeleton(kind: ZsSkeletonKind.card),
  ),
  MatrixRow(
    'Skeleton',
    'row 30',
    const <MatrixState>[MatrixState.rest],
    (cell) => const SizedBox(width: 240, child: ZsSkeleton(kind: ZsSkeletonKind.row, width: 120)),
  ),
]);

Widget _skeletonInteractive(BuildContext context) {
  final ZsSkeletonKind kind = context.knobs.object.dropdown(
    label: 'kind',
    options: ZsSkeletonKind.values,
    labelBuilder: (value) => value.name,
  );
  return _Live(
    SizedBox(
      width: 280,
      child: ZsSkeleton(kind: kind, width: 160, identifier: 'skeleton'),
    ),
  );
}

// ---- Presence ----

Widget _presenceCard(BuildContext context, bool closing) => ZsSurfaceTransition(
  motion: ZsSurfaceMotion.popover,
  closing: closing,
  child: const ZsMenuMaterial(
    padding: EdgeInsets.all(12),
    child: Text('Mounted while open and through its exit'),
  ),
);

Widget _presenceMatrix(BuildContext context) => StateMatrix(columnWidth: 300, <MatrixRow>[
  for (final bool open in const <bool>[true, false])
    MatrixRow(
      'Presence',
      open ? 'open' : 'closed',
      const <MatrixState>[MatrixState.rest],
      (cell) => SizedBox(
        height: 60,
        child: ZsPresence(open: open, exit: ZsMotion.of(context).durExit, builder: _presenceCard),
      ),
    ),
]);

Widget _presenceInteractive(BuildContext context) {
  final bool open = context.knobs.boolean(label: 'open', initialValue: true);
  return _Live(ZsPresence(open: open, exit: ZsMotion.of(context).durExit, builder: _presenceCard));
}

// ---- Kbd ----

Widget _kbdMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final String key in const <String>['/', '⌘K', '⇧⌘P', 'Esc'])
    MatrixRow('Kbd', key, const <MatrixState>[MatrixState.rest], (cell) => ZsKbd(key)),
]);

Widget _kbdInteractive(BuildContext context) {
  final String label = context.knobs.string(label: 'key', initialValue: '⌘K');
  return _Live(ZsKbd(label, identifier: 'kbd'));
}

// ---- Change id and commit id ----

const _changeId = 'xsytzwlpqyyrxxymnunsotsyzwqylrpm';
const _commitId = '004c20f1b6a98d3e57f2c1a09b84e6d35c7f1a20';

Widget _changeIdMatrix(BuildContext context) => StateMatrix(<MatrixRow>[
  for (final (String variant, ZsChangeId id) in const <(String, ZsChangeId)>[
    ('plain', ZsChangeId(_changeId, prefix: 2)),
    ('divergent or hidden', ZsChangeId(_changeId, prefix: 2, offset: 1)),
    ('prefix longer than 8', ZsChangeId(_changeId, prefix: 10, offset: 0)),
    ('prefix unknown', ZsChangeId(_changeId, offset: 1)),
  ])
    MatrixRow('Change id', variant, const <MatrixState>[MatrixState.rest], (cell) => ZsChangeIdText(id)),
  for (final (String variant, int prefix) in const <(String, int)>[
    ('plain', 3),
    ('prefix longer than 8', 10),
    ('prefix unknown', 0),
  ])
    MatrixRow('Commit id', variant, const <MatrixState>[MatrixState.rest], (cell) {
      final ZsColors colors = ZsColors.of(context);
      return Text.rich(
        ZsCommitId(_commitId, prefix: prefix).span(
          ZsType.id.copyWith(color: colors.textFaint),
          strong: colors.text,
        ),
      );
    }),
]);

Widget _changeIdInteractive(BuildContext context) {
  final int prefix = context.knobs.int.slider(label: 'prefix', initialValue: 2, max: 12);
  final bool offset = context.knobs.boolean(label: 'divergent or hidden', initialValue: true);
  return _Live(ZsChangeIdText(ZsChangeId(_changeId, prefix: prefix, offset: offset ? 1 : null)));
}
