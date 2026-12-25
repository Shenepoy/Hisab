import 'package:material_ui/material_ui.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';

import '../motion/app_motion.dart';
import 'blood_orange_theme.dart';
import 'theme_config.dart';
import 'theme_extensions.dart';

/// Built-in and Hisab presets shown in settings, plus "custom".
/// Order and selection can be changed here.
const List<String> flexSchemeOptionIds = [
  BloodOrangeTheme.id,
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

/// Scheme used when the installation has no saved color preference.
const String defaultThemeSchemeId = BloodOrangeTheme.id;

final _flexSchemes = FlexScheme.values.asNameMap();

/// Primary color for a scheme id (for settings preview chips). Returns transparent for "custom".
Color primaryColorForSchemeId(String schemeId) {
  if (schemeId == BloodOrangeTheme.id) return BloodOrangeTheme.lightPrimary;
  if (schemeId == 'custom') return Colors.transparent;
  final scheme = _flexSchemes[schemeId];
  return scheme == null
      ? Colors.grey
      : FlexThemeData.light(scheme: scheme).colorScheme.primary;
}

/// Builds light and dark [ThemeData] using FlexColorScheme.
/// Supports the Hisab preset, built-in [FlexScheme] names and custom seeds.
class FlexThemeBuilder {
  FlexThemeBuilder._();

  static TextTheme _scaleTextTheme(
    TextTheme baseTextTheme,
    double scaleFactor,
  ) {
    return TextTheme(
      displayLarge: baseTextTheme.displayLarge?.copyWith(
        fontSize: (baseTextTheme.displayLarge?.fontSize ?? 57) * scaleFactor,
      ),
      displayMedium: baseTextTheme.displayMedium?.copyWith(
        fontSize: (baseTextTheme.displayMedium?.fontSize ?? 45) * scaleFactor,
      ),
      displaySmall: baseTextTheme.displaySmall?.copyWith(
        fontSize: (baseTextTheme.displaySmall?.fontSize ?? 36) * scaleFactor,
      ),
      headlineLarge: baseTextTheme.headlineLarge?.copyWith(
        fontSize: (baseTextTheme.headlineLarge?.fontSize ?? 32) * scaleFactor,
      ),
      headlineMedium: baseTextTheme.headlineMedium?.copyWith(
        fontSize: (baseTextTheme.headlineMedium?.fontSize ?? 28) * scaleFactor,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontSize: (baseTextTheme.headlineSmall?.fontSize ?? 24) * scaleFactor,
      ),
      titleLarge: baseTextTheme.titleLarge?.copyWith(
        fontSize: (baseTextTheme.titleLarge?.fontSize ?? 22) * scaleFactor,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        fontSize: (baseTextTheme.titleMedium?.fontSize ?? 16) * scaleFactor,
      ),
      titleSmall: baseTextTheme.titleSmall?.copyWith(
        fontSize: (baseTextTheme.titleSmall?.fontSize ?? 14) * scaleFactor,
      ),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(
        fontSize: (baseTextTheme.bodyLarge?.fontSize ?? 16) * scaleFactor,
      ),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(
        fontSize: (baseTextTheme.bodyMedium?.fontSize ?? 14) * scaleFactor,
      ),
      bodySmall: baseTextTheme.bodySmall?.copyWith(
        fontSize: (baseTextTheme.bodySmall?.fontSize ?? 12) * scaleFactor,
      ),
      labelLarge: baseTextTheme.labelLarge?.copyWith(
        fontSize: (baseTextTheme.labelLarge?.fontSize ?? 14) * scaleFactor,
      ),
      labelMedium: baseTextTheme.labelMedium?.copyWith(
        fontSize: (baseTextTheme.labelMedium?.fontSize ?? 12) * scaleFactor,
      ),
      labelSmall: baseTextTheme.labelSmall?.copyWith(
        fontSize: (baseTextTheme.labelSmall?.fontSize ?? 11) * scaleFactor,
      ),
    );
  }

  static ThemeData _applyAppOverrides(
    ThemeData theme,
    Brightness brightness, {
    required bool alwaysShowScrollbars,
    required double scaleFactor,
    bool isBloodOrange = false,
  }) {
    // Override light surfaces to match previous app look (white / light grey).
    final colorScheme = brightness == Brightness.light && !isBloodOrange
        ? theme.colorScheme.copyWith(
            surface: ThemeConfig.lightSurface,
            surfaceContainerHighest: ThemeConfig.lightSurfaceContainerHighest,
            onSurface: ThemeConfig.lightOnSurface,
            onSurfaceVariant: ThemeConfig.lightOnSurfaceVariant,
            outline: ThemeConfig.lightOutline,
            outlineVariant: ThemeConfig.lightOutlineVariant,
          )
        : theme.colorScheme;
    final primarySeed = colorScheme.primary;
    final exts = List<ThemeExtension<dynamic>>.from(
      theme.extensions.values.where((e) => e is! AppThemeExtension),
    );
    exts.add(
      brightness == Brightness.light
          ? AppThemeExtension.light
          : AppThemeExtension.dark,
    );
    return theme.copyWith(
      colorScheme: colorScheme,
      extensions: exts,
      pageTransitionsTheme: appPageTransitionsTheme(),
      textTheme: _scaleTextTheme(theme.textTheme, scaleFactor),
      scrollbarTheme: alwaysShowScrollbars
          ? ScrollbarThemeData(
              thumbVisibility: WidgetStateProperty.all(true),
              trackVisibility: WidgetStateProperty.all(true),
            )
          : theme.scrollbarTheme,
      appBarTheme: AppBarTheme(
        centerTitle: ThemeConfig.appBarCenterTitle,
        elevation: ThemeConfig.appBarElevation,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: ThemeConfig.elevationNone,
        shadowColor: colorScheme.brightness == Brightness.dark
            ? Colors.black.withValues(alpha: 0.45)
            : colorScheme.shadow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.cardBorderRadius),
          side: BorderSide(color: colorScheme.outlineVariant, width: 1),
        ),
        color: colorScheme.surfaceContainerHighest,
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: ThemeConfig.dividerThickness,
        space: ThemeConfig.dividerSpacing,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.inputBorderRadius),
          borderSide: BorderSide(
            color: colorScheme.outline,
            width: ThemeConfig.inputDefaultBorderWidth,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.inputBorderRadius),
          borderSide: BorderSide(
            color: colorScheme.outline,
            width: ThemeConfig.inputDefaultBorderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.inputBorderRadius),
          borderSide: BorderSide(
            color: primarySeed,
            width: ThemeConfig.inputFocusedBorderWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.inputBorderRadius),
          borderSide: BorderSide(
            color: colorScheme.error,
            width: ThemeConfig.inputDefaultBorderWidth,
          ),
        ),
      ),
      // Tag / filter chips: selection via color only — no Material checkmark.
      chipTheme: ChipThemeData(
        showCheckmark: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.radiusXL),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.surfaceContainerHighest,
        contentTextStyle: TextStyle(color: colorScheme.onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ThemeConfig.radiusM),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Builds the light theme for the saved preset or custom color.
  /// When "custom", [themeColorValue] is used as seed (int, e.g. 0xFF2E7D32).
  static ThemeData light({
    required String themeScheme,
    required int themeColorValue,
    String? fontSizeScale,
    bool alwaysShowScrollbars = false,
  }) {
    final scaleFactor = ThemeConfig.getTextScaleFactor(fontSizeScale);
    final ThemeData baseTheme;
    if (themeScheme == BloodOrangeTheme.id) {
      baseTheme = BloodOrangeTheme.build(Brightness.light);
    } else if (themeScheme == 'custom') {
      final seedColor = Color(themeColorValue);
      baseTheme = FlexThemeData.light(
        colors: FlexSchemeColor.from(primary: seedColor),
        keyColors: FlexKeyColors(keyPrimary: seedColor),
      );
    } else {
      final scheme = _flexSchemes[themeScheme] ?? FlexScheme.green;
      baseTheme = FlexThemeData.light(scheme: scheme);
    }
    return _applyAppOverrides(
      baseTheme,
      Brightness.light,
      isBloodOrange: themeScheme == BloodOrangeTheme.id,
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
    if (themeScheme == BloodOrangeTheme.id) {
      baseTheme = BloodOrangeTheme.build(Brightness.dark, amoled: amoled);
    } else if (themeScheme == 'custom') {
      final seedColor = Color(themeColorValue);
      baseTheme = FlexThemeData.dark(
        colors: FlexSchemeColor.from(primary: seedColor),
        keyColors: FlexKeyColors(keyPrimary: seedColor),
        darkIsTrueBlack: amoled,
      );
    } else {
      final scheme = _flexSchemes[themeScheme] ?? FlexScheme.green;
      baseTheme = FlexThemeData.dark(scheme: scheme, darkIsTrueBlack: amoled);
    }
    final theme = _applyAppOverrides(
      baseTheme,
      Brightness.dark,
      isBloodOrange: themeScheme == BloodOrangeTheme.id,
      alwaysShowScrollbars: alwaysShowScrollbars,
      scaleFactor: scaleFactor,
    );
    return amoled ? ThemeConfig.withAmoledBackground(theme) : theme;
  }
}
