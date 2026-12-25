import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';
import 'package:hisab/core/theme/accent_style.dart';
import 'package:hisab/core/theme/blood_orange_theme.dart';
import 'package:hisab/core/theme/flex_theme_builder.dart';
import 'package:hisab/features/balance/widgets/personal_balance_label.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Blood Orange is selectable and keeps money distinct from actions and errors', () {
    expect(defaultThemeSchemeId, BloodOrangeTheme.id);
    expect(themeSchemeSettingDef.options, contains(BloodOrangeTheme.id));
    expect(
      primaryColorForSchemeId(BloodOrangeTheme.id),
      BloodOrangeTheme.lightPrimary,
    );
    for (final mode in ['light', 'dark', 'amoled']) {
      final light = mode == 'light';
      final theme = light
          ? FlexThemeBuilder.light(
              themeScheme: BloodOrangeTheme.id,
              themeColorValue: 0,
            )
          : FlexThemeBuilder.dark(
              themeScheme: BloodOrangeTheme.id,
              themeColorValue: 0,
              amoled: mode == 'amoled',
            );
      final colors = theme.colorScheme;
      final original = light
          ? FlexThemeBuilder.light(themeScheme: 'green', themeColorValue: 0)
          : FlexThemeBuilder.dark(
              themeScheme: 'green',
              themeColorValue: 0,
              amoled: mode == 'amoled',
            );
      TextTheme typography(ThemeData value) => value.textTheme.apply(
        displayColor: Colors.black,
        bodyColor: Colors.black,
        decorationColor: Colors.black,
      );
      expect(typography(theme), typography(original));
      expect(colors.surface, switch (mode) {
        'light' => const Color(0xFFFAF6EF),
        'dark' => const Color(0xFF191713),
        _ => Colors.black,
      });
      expect(theme.scaffoldBackgroundColor, colors.surface);
      for (final subtle in [false, true]) {
        final money = BalanceColors.of(
          withAccentStyle(theme, subtleAccents: subtle),
        );
        expect(
          money.personalNet(-2500),
          light ? const Color(0xFFD2004B) : const Color(0xFFFF6182),
        );
        expect(
          money.personalNet(7500),
          light ? const Color(0xFF146652) : const Color(0xFF83D8BB),
        );
        expect(money.personalNet(0), colors.onSurfaceVariant);
        expect(money.memberNet(-16000), colors.onSurface);
        expect(
          money.transfer(from: 'me', to: 'sara', viewer: 'me'),
          money.outgoing,
        );
        expect(
          money.transfer(from: 'sara', to: 'me', viewer: 'me'),
          money.incoming,
        );
        expect(
          money.transfer(from: 'omar', to: 'sara', viewer: 'me'),
          colors.onSurface,
        );
        expect(money.transfer(from: 'omar', to: 'sara'), colors.onSurface);
        expect(money.outgoing, isNot(colors.error));
        expect(money.incoming, isNot(colors.primary));
      }
    }
  });

  test('AMOLED keeps page backgrounds black for every saved palette', () {
    for (final scheme in flexSchemeOptionIds) {
      final theme = FlexThemeBuilder.dark(
        themeScheme: scheme,
        themeColorValue: 0xFF452385,
        amoled: true,
      );
      for (final subtle in [false, true]) {
        final styled = withAccentStyle(theme, subtleAccents: subtle);
        expect(styled.scaffoldBackgroundColor, Colors.black, reason: scheme);
        expect(styled.canvasColor, Colors.black);
        expect(styled.colorScheme.surface, Colors.black);
        expect(styled.colorScheme.surfaceDim, Colors.black);
        expect(styled.colorScheme.surfaceContainerLowest, Colors.black);
        expect(styled.appBarTheme.backgroundColor, Colors.black);
        expect(styled.appBarTheme.surfaceTintColor, Colors.transparent);
      }
    }
  });

  test(
    'a saved scheme survives restart and legacy color settings still migrate',
    () async {
      SharedPreferences.setMockInitialValues({});
      final fresh = (await initializeHisabSettings())!;
      expect(fresh.controller.get(themeSchemeSettingDef), BloodOrangeTheme.id);
      expect(fresh.controller.hasValue(themeSchemeSettingDef), isFalse);
      expect(fresh.controller.get(themeModeSettingDef), 'system');
      expect(
        await fresh.controller.set(themeSchemeSettingDef, 'green'),
        isTrue,
      );
      expect(await fresh.controller.set(themeModeSettingDef, 'amoled'), isTrue);
      final reopened = (await initializeHisabSettings())!;
      expect(reopened.controller.get(themeSchemeSettingDef), 'green');
      expect(reopened.controller.get(themeModeSettingDef), 'amoled');

      for (final saved in ['green', 'custom', BloodOrangeTheme.id]) {
        SharedPreferences.setMockInitialValues({
          'theme_scheme': saved,
          'theme_color': 0xFF1565C0,
        });
        final restored = (await initializeHisabSettings())!;
        expect(restored.controller.get(themeSchemeSettingDef), saved);
        expect(restored.controller.get(themeColorSettingDef), 0xFF1565C0);
      }
      for (final (color, scheme) in [
        (0xFF1565C0, 'blue'),
        (0xFF2E7D32, 'green'),
        (0xFFA12D74, 'custom'),
      ]) {
        SharedPreferences.setMockInitialValues({'theme_color': color});
        final legacy = (await initializeHisabSettings())!;
        expect(legacy.controller.get(themeSchemeSettingDef), scheme);
        expect(legacy.controller.get(themeColorSettingDef), color);
      }
      final green = FlexThemeBuilder.light(
        themeScheme: 'green',
        themeColorValue: 0,
      );
      final unknown = FlexThemeBuilder.light(
        themeScheme: 'unknown-preset',
        themeColorValue: 0,
      );
      expect(unknown.colorScheme, green.colorScheme);
      expect(BalanceColors.of(green).outgoing, green.colorScheme.error);
    },
  );

  testWidgets('checked settlement requires an empty personal payment list', (
    tester,
  ) async {
    for (final (amount, open, icon) in [
      (7500, true, Icons.south_west_rounded),
      (-2500, true, Icons.north_east_rounded),
      (0, true, Icons.swap_vert_rounded),
      (0, false, Icons.check_circle_outline_rounded),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: BloodOrangeTheme.build(Brightness.light),
          home: Scaffold(
            body: PersonalBalanceLabel(cents: amount, hasOpenPayments: open),
          ),
        ),
      );
      expect(find.byIcon(icon), findsOneWidget);
    }
  });
}
