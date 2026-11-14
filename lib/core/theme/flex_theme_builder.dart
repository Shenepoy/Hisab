import 'package:material_ui/material_ui.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:safaeh/safaeh.dart';

import 'hisab_chrome.dart';
import 'theme_config.dart';
import 'theme_extensions.dart';

/// Curated [FlexScheme] enum names shown in settings, plus "custom".
/// Order and selection can be changed here.
const List<String> flexSchemeOptionIds = [
  'green',
  'blue',
  'tealM3',
  'indigo',
  'mandyRed',
  'red',
  'purpleBrown',
  'deepPurple',
  'amber',
  'custom',
];

/// Default theme scheme (closest to legacy default green 0xFF2E7D32).
const String defaultThemeSchemeId = 'green';

/// Primary color for a scheme id (for settings preview chips). Returns transparent for "custom".
Color primaryColorForSchemeId(String schemeId) {
  if (schemeId == 'custom') return Colors.transparent;
  try {
    final scheme = FlexScheme.values.byName(schemeId);
    return FlexThemeData.light(scheme: scheme).colorScheme.primary;
  } catch (_) {
    return Colors.grey;
  }
}

/// Builds light and dark [ThemeData] using FlexColorScheme.
/// Supports predefined [FlexScheme] by name or custom seed color.
class FlexThemeBuilder {
  FlexThemeBuilder._();

  static ThemeData _applyAppOverrides(
    ThemeData theme,
    Brightness brightness, {
    required bool alwaysShowScrollbars,
    required double scaleFactor,
  }) {
    final colorScheme = brightness == Brightness.light
        ? theme.colorScheme.copyWith(
            surface: ThemeConfig.lightSurface,
            surfaceContainerHighest: ThemeConfig.lightSurfaceContainerHighest,
            onSurface: ThemeConfig.lightOnSurface,
            onSurfaceVariant: ThemeConfig.lightOnSurfaceVariant,
            outline: ThemeConfig.lightOutline,
            outlineVariant: ThemeConfig.lightOutlineVariant,
          )
        : theme.colorScheme;
    return applyHisabChrome(
      theme,
      colorScheme: colorScheme,
      textTheme: scaleSafaehTextTheme(
        GoogleFonts.cairoTextTheme(theme.textTheme),
        scaleFactor,
      ),
      dividerColor: colorScheme.outlineVariant,
      outlineColor: colorScheme.outline,
      errorColor: colorScheme.error,
      primarySeed: colorScheme.primary,
      extension: brightness == Brightness.light
          ? AppThemeExtension.light
          : AppThemeExtension.dark,
      alwaysShowScrollbars: alwaysShowScrollbars,
    );
  }

  /// Builds light theme. [themeScheme] is a [FlexScheme] enum name or "custom".
  /// When "custom", [themeColorValue] is used as seed (int, e.g. 0xFF2E7D32).
  static ThemeData light({
    required String themeScheme,
    required int themeColorValue,
    String? fontSizeScale,
    bool alwaysShowScrollbars = false,
  }) {
    final scaleFactor = ThemeConfig.getTextScaleFactor(fontSizeScale);
    final ThemeData baseTheme;
    if (themeScheme == 'custom') {
      final seedColor = Color(themeColorValue);
      baseTheme = FlexThemeData.light(
        colors: FlexSchemeColor.from(primary: seedColor),
        keyColors: FlexKeyColors(
          keyPrimary: seedColor,
          useExpressiveOnContainerColors: false,
        ),
      );
    } else {
      final scheme = FlexScheme.values.byName(themeScheme);
      baseTheme = FlexThemeData.light(
        scheme: scheme,
        keyColors: const FlexKeyColors(useExpressiveOnContainerColors: false),
      );
    }
    return _applyAppOverrides(
      baseTheme,
      Brightness.light,
      alwaysShowScrollbars: alwaysShowScrollbars,
      scaleFactor: scaleFactor,
    );
  }

  /// Builds dark theme. [amoled] when true uses pure black surfaces.
  static ThemeData dark({
    required String themeScheme,
    required int themeColorValue,
    String? fontSizeScale,
    bool alwaysShowScrollbars = false,
    bool amoled = false,
  }) {
    final scaleFactor = ThemeConfig.getTextScaleFactor(fontSizeScale);
    final ThemeData baseTheme;
    if (themeScheme == 'custom') {
      final seedColor = Color(themeColorValue);
      baseTheme = FlexThemeData.dark(
        colors: FlexSchemeColor.from(primary: seedColor),
        keyColors: FlexKeyColors(keyPrimary: seedColor),
        darkIsTrueBlack: amoled,
      );
    } else {
      final scheme = FlexScheme.values.byName(themeScheme);
      baseTheme = FlexThemeData.dark(scheme: scheme, darkIsTrueBlack: amoled);
    }
    return _applyAppOverrides(
      baseTheme,
      Brightness.dark,
      alwaysShowScrollbars: alwaysShowScrollbars,
      scaleFactor: scaleFactor,
    );
  }
}
