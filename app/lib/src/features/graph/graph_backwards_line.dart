// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_drag.dart';

/// The line in a ref popover that says a bookmark move leaves commits behind, in the drag's words and the warn colour.
/// It tells VoiceOver once, when it appears; a [key] per move it is about makes it speak again for the next one.
// WHY: Flutter needs a State to tell the line's first frame from a rebuild.
// ignore: extra_lints/avoid_stateful_widget
class GraphBackwardsLine extends StatefulWidget {
  /// The line of one move; [pushLeavesBehind] as in [graphBackwardsWarning].
  const GraphBackwardsLine({required this.pushLeavesBehind, required super.key});

  /// Whether a push takes the commits off the bookmark on the remote too.
  final bool pushLeavesBehind;

  @override
  State<GraphBackwardsLine> createState() => _GraphBackwardsLineState();
}

class _GraphBackwardsLineState extends State<GraphBackwardsLine> {
  var _announced = false;

  String get _text => graphBackwardsWarning(context.l10n, pushLeavesBehind: widget.pushLeavesBehind);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_announced) {
      return;
    }
    _announced = true;
    // Focus stays in the field, and Flutter's macOS bridge passes on no live region.
    unawaited(SemanticsService.sendAnnouncement(View.of(context), _text, Directionality.of(context)));
  }

  @override
  Widget build(BuildContext context) => Text(
    _text,
    style: ZsType.body.copyWith(fontSize: ZsType.fsSm, height: 1.4, color: ZsColors.of(context).warn),
  );
}
