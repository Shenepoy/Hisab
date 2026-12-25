import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Bundled typeface for Latin and Arabic text.
const appFontFamily = 'Cairo';

/// Supplies the Saudi riyal sign (U+20C1), which most system fonts lack.
const appFontFallback = ['SaudiRiyal'];

/// Uses the bundled fonts for every text style in [theme].
ThemeData withAppFonts(ThemeData theme) {
  TextTheme apply(TextTheme text) => text.apply(
    fontFamily: appFontFamily,
    fontFamilyFallback: appFontFallback,
  );
  return theme.copyWith(
    textTheme: apply(theme.textTheme),
    primaryTextTheme: apply(theme.primaryTextTheme),
  );
}

/// Adds the bundled fonts to the app's license page.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final family in [appFontFamily, ...appFontFallback]) {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString('assets/fonts/$family-OFL.txt'));
    }
  });
}
