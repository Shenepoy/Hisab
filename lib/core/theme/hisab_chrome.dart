import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../motion/app_motion.dart';
import 'theme_config.dart';
import 'theme_extensions.dart';

/// App chrome shared by Flex and experiment [AppTheme] builders.
ThemeData applyHisabChrome(
  ThemeData theme, {
  required ColorScheme colorScheme,
  required TextTheme textTheme,
  required Color dividerColor,
  required Color outlineColor,
  required Color errorColor,
  required Color primarySeed,
  required AppThemeExtension extension,
  Color? iconColor,
  bool alwaysShowScrollbars = false,
}) {
  final chrome = applySafaehMaterialChrome(
    theme,
    colorScheme: colorScheme,
    textTheme: textTheme,
    dividerColor: dividerColor,
    outlineColor: outlineColor,
    errorColor: errorColor,
    primarySeed: primarySeed,
    iconColor: iconColor,
    alwaysShowScrollbars: alwaysShowScrollbars,
    pageTransitionsTheme: appPageTransitionsTheme(),
    radii: const SafaehMaterialRadii(
      card: ThemeConfig.cardBorderRadius,
      input: ThemeConfig.inputBorderRadius,
      chip: ThemeConfig.radiusXL,
      snackBar: ThemeConfig.radiusM,
      appBarCenterTitle: ThemeConfig.appBarCenterTitle,
      appBarElevation: ThemeConfig.appBarElevation,
      dividerThickness: ThemeConfig.dividerThickness,
      dividerSpacing: ThemeConfig.dividerSpacing,
      inputDefaultBorderWidth: ThemeConfig.inputDefaultBorderWidth,
      inputFocusedBorderWidth: ThemeConfig.inputFocusedBorderWidth,
      cardElevation: ThemeConfig.cardElevation,
    ),
  );
  final exts = List<ThemeExtension<dynamic>>.from(
    chrome.extensions.values.where((e) => e is! AppThemeExtension),
  )..add(extension);
  return chrome.copyWith(extensions: exts);
}
