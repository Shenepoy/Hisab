import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hisab/features/transaction_scanner/pages/scanner_setup_page.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });
  testWidgets('explains when notification scanning is unavailable', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
      ProviderScope(
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: const [Locale('en'), Locale('ar')],
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: const MaterialApp(home: ScannerSetupPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('scanner_android_only_title'.tr()), findsOneWidget);
    expect(find.text('scanner_android_only_body'.tr()), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
