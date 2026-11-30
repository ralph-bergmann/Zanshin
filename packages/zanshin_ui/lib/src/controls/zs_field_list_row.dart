// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_appearance.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_type.dart';
import '../icons/zanshin_icon.dart';
import 'zs_control.dart';
import 'zs_control_text.dart';
import 'zs_hover_press_builder.dart';
import 'zs_lerp_builder.dart';

/// A row of a field-attached list (DS readme.md:137-138; components/search/search.css:56-62): at least 34 high, a 20
/// px icon column, the content and an end column, gap 10, padding 0 10, radius `--radius-md`, `--fs-base` in
/// `--text-muted`.
///
/// The keyboard row ([active]) is `--accent-soft` with its icon in `--accent-text`, plus a 1 px `--accent-line` edge
/// under increased contrast (DS tokens/contrast.css:26); hover is `--fl-hover` and never moves the keyboard row;
/// pressed `--fl-on`. What the list [shown] is carries a check in `--accent-text`, never a fill. A [danger] row's
/// text and icon are `--rem`. It takes no focus — focus stays in the field.
class ZsFieldListRow extends StatelessWidget implements ZsControl {
  /// A row showing [child].
  const ZsFieldListRow({
    required this.child,
    this.active = false,
    this.shown = false,
    this.danger = false,
    this.icon,
    this.leading,
    this.onPressed,
    this.semanticLabel,
    this.identifier,
    super.key,
  });

  /// `min-height:34px` and the icon column (DS components/search/search.css:56).
  static const double _minHeight = 34;
  static const double _iconColumn = 20;

  /// The row's content.
  final Widget child;

  /// Whether this is the keyboard row.
  final bool active;

  /// Whether this is what the list shows: a check at the end.
  final bool shown;

  /// Whether the row is destructive.
  final bool danger;

  /// A `ZI` glyph in the icon column.
  final String? icon;

  /// A widget in the icon column instead of [icon] (e.g. an author's initial avatar); it styles itself for [active].
  final Widget? leading;

  /// Runs on a click.
  final VoidCallback? onPressed;

  /// What VoiceOver reads for the row.
  final String? semanticLabel;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    identifier: identifier,
    button: true,
    selected: active,
    checked: shown ? true : null,
    label: semanticLabel,
    onTap: onPressed,
    child: ZsHoverPressBuilder(
      builder: (context, {required hovered, required pressed}) =>
          _FieldListRowBody(row: this, hovered: hovered, pressed: pressed),
    ),
  );
}

/// Whether the row at [index] can be the keyboard row.
typedef ZsRowEnabled = bool Function(int index);

/// The keyboard row of a field-attached list (DS readme.md:137-138; rule 4): focus stays in the field, ↑ ↓ move
/// the keyboard row, ↩ activates it. A `ZsTextField` or `ZsSearchField` given this controller routes ↑ ↓ Home End ↩
/// to it while it is [attached]; the first Esc detaches it.
///
/// ↑ ↓ wrap, as the menus do (Claude's proposal, Story 11.11); Home and End go to the first and the last enabled
/// row; disabled rows are skipped. 10.21 builds its lists on it.
class ZsFieldListController extends ChangeNotifier {
  static bool _always(int index) => true;

  var _count = 0;
  ZsRowEnabled _enabled = _always;
  ValueChanged<int>? _onActivate;
  var _active = -1;
  var _attached = false;

  /// Whether a list is attached to the field.
  bool get attached => _attached;

  /// The keyboard row, or −1.
  int get active => _active;

  /// Attaches a list of [count] rows; [enabled] tells which can be the keyboard row, [onActivate] runs on ↩.
  /// [active] starts the keyboard row there (else on none).
  void attach({required int count, ZsRowEnabled? enabled, ValueChanged<int>? onActivate, int active = -1}) {
    _attached = true;
    _count = count;
    _enabled = enabled ?? _always;
    _onActivate = onActivate;
    _active = active;
    notifyListeners();
  }

  /// Detaches the list: the field's keys are its own again.
  void detach() {
    if (!_attached) {
      return;
    }
    _attached = false;
    _active = -1;
    notifyListeners();
  }

  /// ↓: the next enabled row, wrapping.
  void next() {
    if (_count > 0) {
      _moveTo(_step(_active, 1));
    }
  }

  /// ↑: the previous enabled row, wrapping (from none, the last).
  void previous() {
    if (_count > 0) {
      _moveTo(_step(_active < 0 ? _count : _active, -1));
    }
  }

  /// Home: the first enabled row.
  void first() {
    if (_count > 0) {
      _moveTo(_step(-1, 1));
    }
  }

  /// End: the last enabled row.
  void last() {
    if (_count > 0) {
      _moveTo(_step(_count, -1));
    }
  }

  /// ↩: runs the keyboard row; false when there is none.
  bool activate() {
    if (_active < 0 || !_enabled(_active)) {
      return false;
    }
    _onActivate?.call(_active);
    return true;
  }

  void _moveTo(int index) {
    if (index != _active) {
      _active = index;
      notifyListeners();
    }
  }

  int _step(int from, int direction) {
    for (var k = 1; k <= _count; k++) {
      final int j = ((from + direction * k) % _count + _count) % _count;
      if (_enabled(j)) {
        return j;
      }
    }
    // No row is enabled: stay where it was, or on none when it was on none.
    return from >= 0 && from < _count ? from : -1;
  }
}

typedef _RowLook = ({Color fill, Color icon, Color edge});

_RowLook _lerpRow(_RowLook a, _RowLook b, double t) => (
  fill: Color.lerp(a.fill, b.fill, t)!,
  icon: Color.lerp(a.icon, b.icon, t)!,
  edge: Color.lerp(a.edge, b.edge, t)!,
);

/// [row]'s tap target and painted row for its hover and press.
class _FieldListRowBody extends StatelessWidget {
  const _FieldListRowBody({required this.row, required this.hovered, required this.pressed});

  final ZsFieldListRow row;
  final bool hovered;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final appearance = ZsAppearance.of(context);
    const clear = Color(0x00000000);
    final bool hover = hovered && !appearance.inactive;
    final Color fill = row.active ? colors.accentSoft : (pressed ? colors.flOn : (hover ? colors.flHover : clear));
    final Color rest = row.danger ? colors.rem : colors.textDim;
    final _RowLook target = (
      fill: fill,
      icon: row.active && !row.danger ? colors.accentText : rest,
      edge: row.active && appearance.increasedContrast ? colors.accentLine : clear,
    );
    final Color text = row.danger ? colors.rem : colors.textMuted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: row.onPressed,
      child: ZsLerpBuilder<_RowLook>(
        value: target,
        lerp: _lerpRow,
        duration: pressed ? motion.durInstant : motion.durHover,
        curve: motion.easeState,
        builder: (context, look, _) => _FieldListRowFace(row: row, look: look, text: text, colors: colors),
      ),
    );
  }
}

/// [row] painted in [look]: its icon column, its content in [text], and the shown check.
class _FieldListRowFace extends StatelessWidget {
  const _FieldListRowFace({required this.row, required this.look, required this.text, required this.colors});

  final ZsFieldListRow row;
  final _RowLook look;
  final Color text;
  final ZsColors colors;

  @override
  Widget build(BuildContext context) {
    final String? glyph = row.icon;
    return CustomPaint(
      painter: _RowPainter(look: look, radius: ZsMetrics.of(context).radiusMd),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: ZsFieldListRow._minHeight + ZsMetrics.of(context).rowStep),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            spacing: 10,
            children: <Widget>[
              SizedBox(
                width: ZsFieldListRow._iconColumn,
                child: row.leading != null
                    ? Center(child: row.leading)
                    : glyph == null
                    ? null
                    : Center(
                        child: ZanshinIcon(glyph, size: ZsIconSize.md, color: look.icon),
                      ),
              ),
              Expanded(
                child: DefaultTextStyle.merge(
                  style: zsSans(ZsType.fsBase, height: ZsType.lhSnug).copyWith(color: text),
                  child: row.child,
                ),
              ),
              if (row.shown) ZanshinIcon(ZI.check, size: ZsIconSize.md, color: colors.accentText),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowPainter extends CustomPainter {
  _RowPainter({required this.look, required this.radius});

  final _RowLook look;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(rrect, Paint()..color = look.fill);
    if (look.edge.a > 0) {
      canvas.drawDRRect(rrect, rrect.deflate(1), Paint()..color = look.edge);
    }
  }

  @override
  bool shouldRepaint(_RowPainter oldDelegate) => oldDelegate.look != look || oldDelegate.radius != radius;
}
