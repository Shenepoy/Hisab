import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// Compatibility alias for leftover public FOSS imports.
typedef AccentStyleExtension = SafaehAccentStyle;

/// Compatibility alias for leftover public FOSS imports.
extension AccentStyleContext on BuildContext {
  bool get subtleAccents => safaehSubtleAccents;
}

/// Compatibility alias for leftover public FOSS imports.
typedef AccentSurfaces = SafaehAccentSurfaces;

/// Compatibility alias for leftover public FOSS imports.
ThemeData withAccentStyle(ThemeData theme, {required bool subtleAccents}) {
  return withSafaehAccentStyle(theme, subtleAccents: subtleAccents);
}
