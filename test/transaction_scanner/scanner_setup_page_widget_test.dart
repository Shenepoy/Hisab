import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/repository/group_repository.dart';
import 'package:hisab/core/repository/repository_providers.dart';
import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/pages/scanner_setup_page.dart';
import 'package:hisab/features/transaction_scanner/providers/scanner_providers.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';
import 'package:hisab/features/transaction_scanner/widgets/scanner_group_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('a list created during setup becomes the destination', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The test font is far wider than the shipped one.
    tester.platformDispatcher.textScaleFactorTestValue = 0.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const channel = MethodChannel('com.shenepoy.hisab/scanner');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'isListenerEnabled' => true,
        'listInstalledApps' => [
          {'package': 'com.example.bank', 'label': 'Example Bank'},
        ],
        _ => null,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const ScannerSetupPage())],
    );
    addTearDown(router.dispose);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hisabSettingsProvidersProvider.overrideWithValue(null),
            extraAnimationsEnabledProvider.overrideWithValue(false),
            scannerRepositoryProvider.overrideWithValue(_ScannerRepository()),
            groupRepositoryProvider.overrideWithValue(_GroupRepository()),
            groupsProvider.overrideWith(
              (ref) => Stream.value([_list('old', 'Old'), _list('new', 'New')]),
            ),
          ],
          child: EasyLocalization(
            path: 'assets/translations',
            supportedLocales: const [Locale('en'), Locale('ar')],
            fallbackLocale: const Locale('en'),
            startLocale: const Locale('en'),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tapText(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await tapText('scanner_setup_continue'.tr());
      await tapText('scanner_setup_continue'.tr());
      await tapText('Example Bank');
      await tapText('scanner_setup_continue'.tr());
      await tapText('scanner_setup_skip'.tr());
      expect(_selected(tester), 'old');

      await tapText('scanner_create_personal'.tr());
      await tester.enterText(find.byKey(const Key('wizard_name_field')), 'New');
      await tester.pumpAndSettle();
      for (final key in ['next', 'next', 'create']) {
        await tester.tap(find.byKey(Key('wizard_${key}_button')));
        await tester.pumpAndSettle();
      }

      expect(_selected(tester), 'new');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

String? _selected(WidgetTester tester) => tester
    .widget<ScannerGroupPicker>(find.byType(ScannerGroupPicker))
    .selectedId;

Group _list(String id, String name) => Group(
  id: id,
  name: name,
  currencyCode: 'SAR',
  createdAt: DateTime(2026, 12),
  updatedAt: DateTime(2026, 12),
  isPersonal: true,
);

class _ScannerRepository extends Fake implements ScannerRepository {
  @override
  Future<List<SenderRule>> getSenderRules() async => const [];
}

class _GroupRepository extends Fake implements IGroupRepository {
  @override
  Future<String> create(
    String name,
    String currencyCode, {
    String? icon,
    int? color,
    List<String> initialParticipants = const [],
    bool isPersonal = false,
    int? budgetAmountCents,
    SettlementMethod settlementMethod = SettlementMethod.pairwise,
    bool allowMemberAddExpense = true,
    bool allowMemberChangeSettings = true,
    bool allowExpenseAsOtherParticipant = true,
    bool allowMemberSettleForOthers = false,
    bool householdCountingEnabled = false,
    String? treasurerInitialParticipantName,
  }) async => 'new';
}
