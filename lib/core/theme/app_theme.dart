import 'package:material_ui/material_ui.dart';

import 'hisab_chrome.dart';
import 'hisab_text_theme.dart';
import 'theme_config.dart';
import 'theme_extensions.dart';

/// Central theme factory for the Hisab app (Material 3 experiment styles).
class AppTheme {
  AppTheme._();

  static ThemeData _themeFromScheme({
    required ColorScheme colorScheme,
    required Color dividerColor,
    required Color outlineColor,
    required Color errorColor,
    required Color iconColor,
    required AppThemeExtension extension,
    required Color primarySeed,
    required String? fontSizeScale,
    bool alwaysShowScrollbars = false,
  }) {
    final textTheme = hisabCairoTextTheme(
      colorScheme.brightness,
      ThemeConfig.getTextScaleFactor(fontSizeScale),
    );
    return applyHisabChrome(
      ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        brightness: colorScheme.brightness,
      ),
      colorScheme: colorScheme,
      textTheme: textTheme,
      dividerColor: dividerColor,
      outlineColor: outlineColor,
      errorColor: errorColor,
      primarySeed: primarySeed,
      extension: extension,
      iconColor: iconColor,
      alwaysShowScrollbars: alwaysShowScrollbars,
    );
  }

  static ThemeData lightTheme({
    Color? seedColor,
    String? fontSizeScale,
    bool alwaysShowScrollbars = false,
  }) {
    final baseSeedColor = seedColor ?? ThemeConfig.defaultSeedColor;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: baseSeedColor,
          brightness: Brightness.light,
        ).copyWith(
          surface: ThemeConfig.lightSurface,
          surfaceContainerHighest: ThemeConfig.lightSurfaceContainerHighest,
          onSurface: ThemeConfig.lightOnSurface,
          onSurfaceVariant: ThemeConfig.lightOnSurfaceVariant,
          outline: ThemeConfig.lightOutline,
          outlineVariant: ThemeConfig.lightOutlineVariant,
          primary: baseSeedColor,
          onPrimary: Colors.white,
          secondary: baseSeedColor.withValues(alpha: 0.8),
          onSecondary: Colors.white,
          error: ThemeConfig.lightError,
          onError: Colors.white,
        );
    return _themeFromScheme(
      colorScheme: colorScheme,
      dividerColor: ThemeConfig.lightDivider,
      outlineColor: ThemeConfig.lightOutline,
      errorColor: ThemeConfig.lightError,
      iconColor: ThemeConfig.lightIcon,
      extension: AppThemeExtension.light,
      primarySeed: baseSeedColor,
      fontSizeScale: fontSizeScale,
      alwaysShowScrollbars: alwaysShowScrollbars,
    );
  }

  static ThemeData darkTheme({
    Color? seedColor,
    String? fontSizeScale,
    bool alwaysShowScrollbars = false,
  }) {
    final baseSeedColor = seedColor ?? ThemeConfig.defaultSeedColor;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: baseSeedColor,
          brightness: Brightness.dark,
        ).copyWith(
          surface: ThemeConfig.darkSurface,
          surfaceContainerHighest: ThemeConfig.darkSurfaceContainerHighest,
          onSurface: ThemeConfig.darkOnSurface,
          onSurfaceVariant: ThemeConfig.darkOnSurfaceVariant,
          outline: ThemeConfig.darkOutline,
          outlineVariant: ThemeConfig.darkOutlineVariant,
          primary: baseSeedColor,
          onPrimary: Colors.white,
          secondary: baseSeedColor.withValues(alpha: 0.8),
          onSecondary: Colors.white,
          error: ThemeConfig.darkError,
          onError: Colors.white,
        );
    return _themeFromScheme(
      colorScheme: colorScheme,
      dividerColor: ThemeConfig.darkDivider,
      outlineColor: ThemeConfig.darkOutline,
      errorColor: ThemeConfig.darkError,
      iconColor: ThemeConfig.darkIcon,
      extension: AppThemeExtension.dark,
      primarySeed: baseSeedColor,
      fontSizeScale: fontSizeScale,
      alwaysShowScrollbars: alwaysShowScrollbars,
    );
  }

  static ThemeData amoledTheme({
    Color? seedColor,
    String? fontSizeScale,
    bool alwaysShowScrollbars = false,
  }) {
    final baseSeedColor = seedColor ?? ThemeConfig.defaultSeedColor;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: baseSeedColor,
          brightness: Brightness.dark,
        ).copyWith(
          surface: ThemeConfig.amoledSurface,
          surfaceContainerHighest: ThemeConfig.amoledSurfaceContainerHighest,
          onSurface: ThemeConfig.amoledOnSurface,
          onSurfaceVariant: ThemeConfig.amoledOnSurfaceVariant,
          outline: ThemeConfig.amoledOutline,
          outlineVariant: ThemeConfig.amoledOutlineVariant,
          primary: baseSeedColor,
          onPrimary: Colors.white,
          secondary: baseSeedColor.withValues(alpha: 0.8),
          onSecondary: Colors.white,
          error: ThemeConfig.amoledError,
          onError: Colors.white,
        );
    return _themeFromScheme(
      colorScheme: colorScheme,
      dividerColor: ThemeConfig.amoledDivider,
      outlineColor: ThemeConfig.amoledOutline,
      errorColor: ThemeConfig.amoledError,
      iconColor: ThemeConfig.amoledIcon,
      extension: AppThemeExtension.dark,
      primarySeed: baseSeedColor,
      fontSizeScale: fontSizeScale,
      alwaysShowScrollbars: alwaysShowScrollbars,
    );
  }
}
