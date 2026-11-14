import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Third-party brand marks used on the OAuth buttons.
enum BrandMark { google, github, apple, x }

/// Renders an identity provider's official mark.
///
/// Google's mark keeps its four brand colours in every theme — recolouring it
/// breaks Google's branding terms. The monochrome marks are tinted to
/// [ColorScheme.onSurface] so they stay legible on both light and dark
/// surfaces.
class BrandLogo extends StatelessWidget {
  const BrandLogo(this.mark, {super.key, this.size = 20});

  const BrandLogo.google({super.key, this.size = 20}) : mark = BrandMark.google;

  const BrandLogo.github({super.key, this.size = 20}) : mark = BrandMark.github;

  const BrandLogo.apple({super.key, this.size = 20}) : mark = BrandMark.apple;

  const BrandLogo.x({super.key, this.size = 20}) : mark = BrandMark.x;

  final BrandMark mark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = switch (mark) {
      BrandMark.google => 'assets/icons/google.svg',
      BrandMark.github => 'assets/icons/github.svg',
      BrandMark.apple => 'assets/icons/apple.svg',
      BrandMark.x => 'assets/icons/x.svg',
    };
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: mark == BrandMark.google
          ? null
          : ColorFilter.mode(
              Theme.of(context).colorScheme.onSurface,
              BlendMode.srcIn,
            ),
      // Brand names are not translated, so the mark carries the label.
      excludeFromSemantics: true,
    );
  }
}
