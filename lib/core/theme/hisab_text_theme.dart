import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:safaeh/safaeh.dart';

/// Cairo-scaled text theme for [brightness].
TextTheme hisabCairoTextTheme(Brightness brightness, double scaleFactor) {
  final base = brightness == Brightness.dark
      ? ThemeData.dark().textTheme
      : ThemeData.light().textTheme;
  return scaleSafaehTextTheme(GoogleFonts.cairoTextTheme(base), scaleFactor);
}
