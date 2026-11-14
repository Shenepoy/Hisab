import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/glyph_avatar.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('GlyphAvatar shows letter when no icon', (tester) async {
    await pumpApp(tester, child: const GlyphAvatar(letter: 'Home'));
    expect(find.text('H'), findsOneWidget);
  });

  testWidgets('GlyphAvatar shows icon when provided', (tester) async {
    await pumpApp(tester, child: const GlyphAvatar(icon: Icons.home));
    expect(find.byIcon(Icons.home), findsOneWidget);
  });
}
