// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// A Settings group (DS components/settings/SettingsGroup.*, settings.css:2-4,16): the sentence-case [title] rendered
/// in caps, [meta] in mono beside it, then its rows in one `--fl-hover` box of radius 12 — or, [bare], as they are
/// (the Result well).
class SettingsGroup extends StatelessWidget {
  /// The group [title] over [children].
  const SettingsGroup({required this.title, required this.children, this.meta, this.bare = false, super.key});

  /// The heading, sentence case.
  final String title;

  /// A mono note beside the heading (`builtin_immutable_heads()`).
  final String? meta;

  /// Whether the rows sit without the box.
  final bool bare;

  /// The rows.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final wellRadius = BorderRadius.circular(ZsMetrics.of(context).radiusWell);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _GroupHeading(title: title, meta: meta),
        if (bare)
          ...children
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.flHover,
              borderRadius: wellRadius,
            ),
            // A row painting its own fill (a remote form's `--fl-on`) keeps the box's corners.
            child: ClipRRect(
              borderRadius: wellRadius,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // One wrapper type for every row, keyed by the row's key: a keyed row keeps its element (and its
                  // state) when a row before it comes or goes.
                  for (var i = 0; i < children.length; i++)
                    DecoratedBox(
                      key: switch (children[i].key) {
                        final Key key => ValueKey<Key>(key),
                        null => null,
                      },
                      decoration: BoxDecoration(
                        border: i == 0 ? null : Border(top: BorderSide(color: colors.flBorder)),
                      ),
                      child: children[i],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The group's heading: [title] in caps, [meta] in mono beside it.
class _GroupHeading extends StatelessWidget {
  const _GroupHeading({required this.title, required this.meta});

  final String title;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? meta = this.meta;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 7),
      child: Semantics(
        header: true,
        child: Text.rich(
          TextSpan(
            text: ZsType.caps(title),
            children: <InlineSpan>[
              if (meta != null)
                TextSpan(
                  text: '  $meta',
                  style: ZsType.id.copyWith(fontSize: ZsType.fsXs, letterSpacing: 0, color: colors.textFaint),
                ),
            ],
          ),
          style: ZsType.capsLabel.copyWith(color: colors.textDim),
        ),
      ),
    );
  }
}
