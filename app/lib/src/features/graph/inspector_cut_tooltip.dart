// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Wraps a row's label in a probe that reports whether the label is cut.
typedef InspectorLabelProbe = Widget Function(Widget label);

/// Builds an inspector row whose label goes through `probe`.
typedef InspectorCutRowBuilder = Widget Function(BuildContext context, InspectorLabelProbe probe);

/// Wraps an inspector row, or a panel's note, in a [ZsTooltip] of [message] only while the row's label is cut (an
/// ellipsis shows) or [always] holds (a note such as masked or conflict), so moving down a list whose names all fit
/// shows no tooltip.
///
/// [builder] builds the row and gets a probe to wrap its label in; the probe reports after layout whether any text
/// below it ran out of room. The row keeps one element subtree whether or not the tooltip wraps it: a drag starting
/// from it or its checkbox's focus survives the tooltip coming and going.
// WHY: whether the label is cut is known only after layout, so the row keeps it in a notifier its State owns and
// disposes; the GlobalKey that moves the row in and out of the tooltip belongs to that State too.
// ignore: extra_lints/avoid_stateful_widget
class InspectorCutTooltip extends StatefulWidget {
  /// The row [builder] builds, with a tooltip of [message] while its label is cut or [always] holds.
  const InspectorCutTooltip({
    required this.message,
    required this.builder,
    this.always = false,
    this.mono = false,
    super.key,
  });

  /// The tooltip's text.
  final String message;

  /// Whether the [message] is jj's own text, shown in mono ([ZsTooltip.mono]).
  final bool mono;

  /// Whether the row has the tooltip even when its label fits.
  final bool always;

  /// Builds the row; its `probe` wraps the label whose cut decides the tooltip.
  final InspectorCutRowBuilder builder;

  @override
  State<InspectorCutTooltip> createState() => _InspectorCutTooltipState();
}

class _InspectorCutTooltipState extends State<InspectorCutTooltip> {
  // Keeps the row's element when the tooltip around it comes or goes: it moves, it is not rebuilt.
  final GlobalKey _row = GlobalKey();
  final _cut = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _cut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _cut,
    builder: (context, cut, row) =>
        widget.always || cut ? ZsTooltip(message: widget.message, mono: widget.mono, child: row!) : row!,
    child: KeyedSubtree(
      key: _row,
      child: widget.builder(context, (label) => _CutProbe(cut: _cut, child: label)),
    ),
  );
}

/// Sets [cut], after the frame it changed in, to whether a text below it is cut.
class _CutProbe extends SingleChildRenderObjectWidget {
  const _CutProbe({required this.cut, super.child});

  final ValueNotifier<bool> cut;

  @override
  _RenderCutProbe createRenderObject(BuildContext context) => _RenderCutProbe(cut);

  @override
  void updateRenderObject(BuildContext context, _RenderCutProbe renderObject) => renderObject.cut = cut;
}

class _RenderCutProbe extends RenderProxyBox {
  _RenderCutProbe(this.cut);

  ValueNotifier<bool> cut;
  bool? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final bool now = _anyCut(this);
    if (now != _reported) {
      _reported = now;
      // Layout must not rebuild: the change lands after the frame.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (attached && _reported == now) {
          cut.value = now;
        }
      });
    }
  }
}

/// Whether a paragraph below [parent] ran out of lines, its ellipsis showing.
bool _anyCut(RenderObject parent) {
  var cut = false;
  parent.visitChildren((child) {
    if (!cut) {
      cut = (child is RenderParagraph && child.didExceedMaxLines) || _anyCut(child);
    }
  });
  return cut;
}
