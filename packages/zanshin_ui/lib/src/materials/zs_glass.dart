// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_elevation.dart';
import 'zs_surface.dart';

/// Floating glass: `--fl-sheen` over the [fill], a 1 px `--fl-border` and `--fl-shadow` (its inset top highlight
/// and two drops) over a grouped backdrop blur (DS components/base.css:7), painted by [ZsSurface].
///
/// Reduce transparency and increased contrast reach it only through the tokens: `--fl-bg` and `--fl-bg-strong`
/// resolve to `--fl-bg-solid`'s value and the blurs to none, so it paints solid without a `BackdropFilter` (DS
/// tokens/transparency.css:9-10; tokens/contrast.css:21-22). Its backdrop joins the nearest [BackdropGroup].
///
/// Glass never nests (DS components/surfaces/Island.prompt.md:13); a `ZsGlass` below another fails an assertion in
/// debug builds, as nested grouped backdrops would overlap. The check walks the element tree, where an
/// `OverlayPortal`'s overlay child counts as a child of the portal: glass must therefore never mount through an
/// `OverlayPortal` placed inside other glass. Story 11.3 settles it that way — none of the overlay host's surfaces
/// does (its preview is the menu material, its flyout a sibling of the rail). Never fade glass through an `Opacity`
/// or a `FadeTransition` above it: the engine then drops the blur for the whole fade; fade it through `ZsFade`.
///
/// Besides the islands (`ZsIsland`), two surfaces are plain glass (Claude's proposal for their build):
/// - the toast (10.23): `ZsGlass(fill: ZsGlassFill.strong, blur: ZsGlassBlur.regular, radius: radiusPill)` (DS
///   components/overlays/overlays.css:4); a warn or error toast adds its tone as [tint] and [border], and the
///   toast stack's header pills are the same glass (overlays.css:13-14, :18);
/// - the minimap (10.16): `ZsGlass(fill: ZsGlassFill.strong, blur: ZsGlassBlur.strong, radius: radiusIsland)` (DS
///   ui_kits/desktop/kit.css:147).
class ZsGlass extends StatelessWidget {
  /// Paints [child] on glass at [radius].
  const ZsGlass({
    required this.radius,
    required this.child,
    this.fill = ZsGlassFill.regular,
    this.blur = ZsGlassBlur.regular,
    this.tint,
    this.border,
    this.clip = false,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  /// The corner radius, a `ZsMetrics` radius token.
  final double radius;

  /// The fill.
  final ZsGlassFill fill;

  /// The backdrop blur.
  final ZsGlassBlur blur;

  /// A colour layered over the [fill] (a warn or error toast's `--warn-bg` / `--rem-bg`); none by default.
  final Color? tint;

  /// The 1 px edge; `--fl-border` by default.
  final Color? border;

  /// Whether the child is clipped to the inside of the border (`overflow:hidden`).
  final bool clip;

  /// The space between the border and the child.
  final EdgeInsetsGeometry padding;

  /// The glass's content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    assert(
      context.findAncestorWidgetOfExactType<ZsGlass>() == null,
      'Glass never nests (DS components/surfaces/Island.prompt.md:13): nested grouped backdrops would overlap.',
    );
    final ZsColors colors = ZsColors.of(context);
    final ZsElevation elevation = ZsElevation.of(context);
    final Color base = switch (fill) {
      ZsGlassFill.regular => colors.flBg,
      ZsGlassFill.strong => colors.flBgStrong,
    };
    final Color? tint = this.tint;
    return ZsSurface(
      // shortcut: the tint is blended into the fill, so it paints under `--fl-sheen` where the DS paints it over
      // (overlays.css:13); the sheen is a faint top band. Upgrade to a layer of its own in ZsSurface if they differ.
      fill: tint == null ? base : Color.alphaBlend(tint, base),
      sheen: colors.flSheen,
      border: border ?? colors.flBorder,
      shadow: elevation.flShadow,
      radius: radius,
      filter: switch (blur) {
        ZsGlassBlur.regular => elevation.glassBlur,
        ZsGlassBlur.strong => elevation.glassBlurStrong,
      },
      clip: clip,
      padding: padding,
      child: child,
    );
  }
}

/// The glass fills (DS tokens/colors.css:36; paper :88).
enum ZsGlassFill {
  /// `--fl-bg`: the islands (DS components/base.css:7).
  regular,

  /// `--fl-bg-strong`: the panel island, the minimap and the toast (DS components/surfaces/surfaces.css:4;
  /// ui_kits/desktop/kit.css:147; components/overlays/overlays.css:4).
  strong,
}

/// The glass blurs (DS tokens/effects.css:36-37).
enum ZsGlassBlur {
  /// `--glass-blur`, σ 18 with saturate 1.4: the islands and the toast (DS components/overlays/overlays.css:4).
  regular,

  /// `--glass-blur-strong`, σ 22 with saturate 1.4: the panel island and the minimap (DS
  /// components/surfaces/surfaces.css:4; ui_kits/desktop/kit.css:147).
  strong,
}
