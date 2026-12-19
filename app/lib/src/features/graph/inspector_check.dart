// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'inspector_check_reveal.dart';

/// One pick box: shown while its [InspectorCheckReveal] is revealed or its [value] is not `false` (picked or
/// half-picked). Hidden, only its opacity changes: it keeps its size, semantics and hit target, so no row shifts and
/// VoiceOver still reaches it; so does Tab, except in the file list, whose boxes take no focus (`InspectorCheckGutter`).
/// Outside any scope it always shows.
class InspectorCheck extends StatelessWidget {
  /// The wrapper of [child], the box of [value].
  const InspectorCheck({required this.value, required this.child, super.key});

  /// The box's value: picked, not picked, or null for half-picked.
  final bool? value;

  /// The box.
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: InspectorCheckReveal.revealedOf(context) || value != false ? 1 : 0,
    duration: ZsMotion.of(context).durHover,
    alwaysIncludeSemantics: true,
    child: child,
  );
}
