import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// Hisab's default appearance for Safaeh floating surfaces.
///
/// Leave the tint unset so Safaeh keeps the legacy host fallback in dark mode
/// and uses the active light ColorScheme surface in light mode.
const hisabFloatingAppearance = SafaehFloatingAppearance(
  style: SafaehFloatingSurfaceStyle.glass,
);

/// Sheet surface treatments available to the debug preview menu.
enum SheetSurfacePreset { solid, tunedGlass, translucent, glass }

/// Opaque sheet surface with no backdrop blur.
const hisabSheetSolidAppearance = SafaehFloatingAppearance(
  style: SafaehFloatingSurfaceStyle.solid,
);

/// Readable glass treatment with a stronger blur and lower transparency.
const hisabSheetTunedGlassAppearance = SafaehFloatingAppearance.tunedGlass();

/// Lightly transparent sheet surface without backdrop blur.
const hisabSheetTranslucentAppearance = SafaehFloatingAppearance(
  style: SafaehFloatingSurfaceStyle.translucent,
  transparency: 15,
);

/// Default sheet treatment. Keep this separate from the floating navigation
/// appearance so modal content remains readable over the page scrim.
const hisabSheetAppearance = hisabSheetTunedGlassAppearance;

/// Light, lightly branded film used behind payment sheets so the page remains
/// visible and colorful instead of being darkened by the default scrim.
Color hisabSheetBarrierFilm(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  if (cs.brightness == Brightness.dark) {
    return cs.scrim.withValues(alpha: 0.32);
  }
  final film = Color.lerp(Colors.white, cs.primary, 0.18)!;
  return film.withValues(alpha: 0.24);
}

SafaehFloatingAppearance sheetAppearanceForPreset(
  BuildContext context,
  SheetSurfacePreset preset,
) {
  return switch (preset) {
    SheetSurfacePreset.solid => hisabSheetSolidAppearance,
    SheetSurfacePreset.tunedGlass => hisabSheetTunedGlassAppearance,
    SheetSurfacePreset.translucent => hisabSheetTranslucentAppearance,
    SheetSurfacePreset.glass => hisabFloatingAppearance,
  };
}
