import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/features/settings/widgets/theme_color_picker_sheet.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('theme color picker uses a responsive sheet, not AlertDialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Color? picked;
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                onPressed: () async {
                  picked = await showThemeColorPickerSheet(
                    ctx,
                    initial: const Color(0xFF2196F3),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      EasyLocalization(
        path: 'assets/translations',
        supportedLocales: testSupportedLocales,
        fallbackLocale: const Locale('en'),
        startLocale: const Locale('en'),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('pick_custom_theme_color'), findsWidgets);
    expect(find.byKey(const ValueKey('safaeh_panel')), findsOneWidget);

    await tester.tap(find.text('done'));
    await tester.pumpAndSettle();
    expect(picked, isNotNull);
  });
}
