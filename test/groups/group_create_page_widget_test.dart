import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/repository/group_repository.dart';
import 'package:hisab/core/repository/repository_providers.dart';
import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/pages/group_create_page.dart';

import '../widget_test_helpers.dart';

Finder _reviewCard() =>
    find.byKey(const Key('wizard_review_card'), skipOffstage: false);

Finder _inReview(Finder matching) =>
    find.descendant(of: _reviewCard(), matching: matching, skipOffstage: false);

Future<void> _pumpReviewStep(
  WidgetTester tester, {
  required Locale locale,
}) async {
  final frameworkErrors = <FlutterErrorDetails>[];
  final previousFlutterErrorHandler = FlutterError.onError;
  FlutterError.onError = frameworkErrors.add;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [extraAnimationsEnabledProvider.overrideWithValue(false)],
      child: EasyLocalization(
        path: 'assets/translations',
        supportedLocales: testSupportedLocales,
        fallbackLocale: const Locale('en'),
        startLocale: locale,
        child: const MaterialApp(home: GroupCreatePage(initialStep: 3)),
      ),
    ),
  );
  await tester.pump();
  await tester.pumpAndSettle(const Duration(milliseconds: 100));

  FlutterError.onError = previousFlutterErrorHandler;
  expect(
    frameworkErrors,
    isEmpty,
    reason: frameworkErrors
        .map((error) => error.exceptionAsString())
        .join('\n'),
  );
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('group creation first step has no framework rendering errors', (
    tester,
  ) async {
    final frameworkErrors = <FlutterErrorDetails>[];
    final previousFlutterErrorHandler = FlutterError.onError;
    FlutterError.onError = frameworkErrors.add;

    final router = GoRouter(
      initialLocation: '/groups/create',
      routes: [
        GoRoute(
          path: '/groups/create',
          builder: (context, state) => const GroupCreatePage(),
        ),
      ],
    );

    try {
      await tester.pumpWidget(
        ProviderScope(
          child: EasyLocalization(
            path: 'assets/translations',
            supportedLocales: const [Locale('en'), Locale('ar')],
            fallbackLocale: const Locale('en'),
            startLocale: const Locale('en'),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    } finally {
      FlutterError.onError = previousFlutterErrorHandler;
    }

    expect(
      frameworkErrors,
      isEmpty,
      reason: frameworkErrors
          .map((error) => error.exceptionAsString())
          .join('\n'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'embedded personal-list creation returns to the caller with the new id',
    (tester) async {
      final repository = _FakeGroupRepository();
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupRepositoryProvider.overrideWithValue(repository),
            extraAnimationsEnabledProvider.overrideWithValue(false),
          ],
          child: EasyLocalization(
            path: 'assets/translations',
            supportedLocales: const [Locale('en'), Locale('ar')],
            fallbackLocale: const Locale('en'),
            startLocale: const Locale('en'),
            child: MaterialApp(
              navigatorKey: navigatorKey,
              home: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final resultFuture = navigatorKey.currentState!.push<String>(
        MaterialPageRoute<String>(
          builder: (_) =>
              const GroupCreatePage(isPersonal: true, returnCreatedId: true),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.enterText(
        find.byKey(const Key('wizard_name_field')),
        'Desk',
      );
      await tester.tap(find.byKey(const Key('wizard_next_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('wizard_next_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('wizard_create_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(repository.createdId, 'personal-created');
      expect(await resultFuture, 'personal-created');
    },
  );

  testWidgets('group creation review aligns fields in English', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpReviewStep(tester, locale: const Locale('en'));

    expect(_reviewCard(), findsOneWidget);
    expect(_inReview(find.text('currency'.tr())), findsOneWidget);
    expect(_inReview(find.text('participants'.tr())), findsOneWidget);
    expect(_inReview(find.text('wizard_color_label'.tr())), findsOneWidget);
    expect(_inReview(find.text('settlement_method'.tr())), findsOneWidget);
    expect(_inReview(find.byIcon(Icons.edit_outlined)), findsNWidgets(4));
    expect(_inReview(find.byIcon(Icons.palette_outlined)), findsOneWidget);
  });

  testWidgets('group creation review aligns fields in Arabic', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpReviewStep(tester, locale: const Locale('ar'));

    expect(_reviewCard(), findsOneWidget);
    expect(_inReview(find.text('currency'.tr())), findsOneWidget);
    expect(_inReview(find.text('participants'.tr())), findsOneWidget);
    expect(_inReview(find.text('wizard_color_label'.tr())), findsOneWidget);
    expect(_inReview(find.text('settlement_method'.tr())), findsOneWidget);
    expect(_inReview(find.byIcon(Icons.edit_outlined)), findsNWidgets(4));
    expect(_inReview(find.byIcon(Icons.palette_outlined)), findsOneWidget);
  });
}

class _FakeGroupRepository implements IGroupRepository {
  String? createdId;

  @override
  Future<String> create(
    String name,
    String currencyCode, {
    String? icon,
    int? color,
    List<String> initialParticipants = const [],
    bool isPersonal = false,
    int? budgetAmountCents,
    SettlementMethod settlementMethod = SettlementMethod.greedy,
    bool allowMemberAddExpense = true,
    bool allowMemberChangeSettings = true,
    bool allowExpenseAsOtherParticipant = true,
    bool allowMemberSettleForOthers = false,
    bool householdCountingEnabled = false,
    String? treasurerInitialParticipantName,
  }) async {
    createdId = 'personal-created';
    return createdId!;
  }

  @override
  Future<List<Group>> getAll() async => const [];

  @override
  Stream<List<Group>> watchAll() => Stream.value(const []);

  @override
  Stream<List<Group>> watchArchived() => const Stream.empty();

  @override
  Future<Group?> getById(String id) async => null;

  @override
  Stream<Group?> watchById(String id) => Stream.value(null);

  @override
  Future<void> update(Group group) async {}

  @override
  Future<void> delete(String id) async {}

  @override
  Future<void> freezeSettlement(
    String groupId,
    SettlementSnapshot snapshot,
  ) async {}

  @override
  Future<void> unfreezeSettlement(String groupId) async {}

  @override
  Future<void> archive(String groupId) async {}

  @override
  Future<void> unarchive(String groupId) async {}

  @override
  Future<void> setLocalArchived(String groupId) async {}

  @override
  Future<void> clearLocalArchived(String groupId) async {}

  @override
  Future<Set<String>> getLocallyArchivedGroupIds() async => <String>{};

  @override
  Stream<Set<String>> watchLocallyArchivedGroupIds() =>
      Stream.value(<String>{});

  @override
  Stream<List<Group>> watchLocallyArchivedGroups() => const Stream.empty();
}
