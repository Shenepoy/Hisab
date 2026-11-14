import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisab/core/theme/bundled_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all selectable fonts load from assets with network fetching disabled',
    () async {
      configureBundledFonts();
      expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
      for (final family in ['Cairo', 'Tajawal', 'Almarai', 'Changa', 'Amiri']) {
        expect(
          await rootBundle.loadString('assets/fonts/$family-OFL.txt'),
          contains('SIL OPEN FONT LICENSE'),
        );
        for (final weight in FontWeight.values) {
          GoogleFonts.getFont(family, fontWeight: weight);
        }
        GoogleFonts.getFont(family, fontStyle: FontStyle.italic);
      }
      await GoogleFonts.pendingFonts();
    },
  );
}
