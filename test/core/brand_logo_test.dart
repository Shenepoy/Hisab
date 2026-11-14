import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hisab/core/widgets/brand_logo.dart';

void main() {
  test('OAuth brand marks are bundled in the cloud app', () async {
    for (final asset in const [
      'assets/icons/google.svg',
      'assets/icons/github.svg',
      'assets/icons/apple.svg',
      'assets/icons/x.svg',
    ]) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  testWidgets('OAuth brand marks render from the bundled assets', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            BrandLogo.google(),
            BrandLogo.github(),
            BrandLogo.apple(),
            BrandLogo.x(),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BrandLogo), findsNWidgets(4));
  });
}
