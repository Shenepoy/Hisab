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
import 'package:hisab/features/groups/pages/group_settings_page.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _name = Key('wizard_name_field');
const _budget = Key('wizard_budget_field');
const _next = Key('wizard_next_button');
const _create = Key('wizard_create_button');

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('group creation first step has no framework rendering errors', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/groups/create',
      routes: [
        GoRoute(
          path: '/groups/create',
          builder: (context, state) => const GroupCreatePage(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await _pump(tester, router);

    expect(tester.takeException(), isNull);
  });

  testWidgets('a new personal list keeps a budget typed in Arabic digits and '
      'returns its ID to the caller', (tester) async {
    final repository = _GroupRepository();
    final result = await _openFromCaller(tester, repository);

    await tester.enterText(find.byKey(_name), 'Desk');
    await tester.enterText(find.byKey(_budget), '١٬٥٠٠');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _create);

    expect(await result(), 'new-list');
    expect(repository.budgets, [150000]);
    expect(find.text('Caller'), findsOneWidget);
  });

  testWidgets('an unreadable budget is refused instead of being dropped', (
    tester,
  ) async {
    final repository = _GroupRepository();
    await _openFromCaller(tester, repository);

    await tester.enterText(find.byKey(_name), 'Desk');
    await tester.enterText(find.byKey(_budget), '12.50');
    await _tap(tester, _next);

    expect(find.text('invalid_number'.tr()), findsOneWidget);
    expect(find.byKey(_budget), findsOneWidget);
    expect(repository.budgets, isEmpty);
  });

  testWidgets('a blank budget still creates a list without one', (
    tester,
  ) async {
    final repository = _GroupRepository();
    final result = await _openFromCaller(tester, repository);

    await tester.enterText(find.byKey(_name), 'Desk');
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, _create);

    expect(await result(), 'new-list');
    expect(repository.budgets, [null]);
  });

  testWidgets('unreadable text never clears a saved budget', (tester) async {
    final repository = await _openBudget(tester);

    await tester.enterText(find.byType(TextFormField), '12.50');
    await tester.tap(find.text('done'.tr()));
    await tester.pumpAndSettle();

    expect(find.text('invalid_number'.tr()), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(repository.updates, isEmpty);
  });

  testWidgets('Arabic digits replace the saved budget', (tester) async {
    final repository = await _openBudget(tester);

    await tester.enterText(find.byType(TextFormField), '١٥٠٠');
    await tester.tap(find.text('done'.tr()));
    await tester.pumpAndSettle();

    expect(repository.updates.single.budgetAmountCents, 150000);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Clear still removes the budget', (tester) async {
    final repository = await _openBudget(tester);

    await tester.tap(find.text('clear'.tr()));
    await tester.pumpAndSettle();

    expect(repository.updates.single.budgetAmountCents, isNull);
    await tester.pump(const Duration(seconds: 10));
  });
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<Future<String?> Function()> _openFromCaller(
  WidgetTester tester,
  _GroupRepository repository,
) async {
  tester.view.physicalSize = const Size(420, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Caller')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await _pump(
    tester,
    router,
    overrides: [
      groupRepositoryProvider.overrideWithValue(repository),
      extraAnimationsEnabledProvider.overrideWithValue(false),
    ],
  );
  final result = Navigator.of(tester.element(find.text('Caller'))).push<String>(
    MaterialPageRoute<String>(
      builder: (_) =>
          const GroupCreatePage(isPersonal: true, returnCreatedId: true),
    ),
  );
  await tester.pumpAndSettle();
  return () => result;
}

Future<_GroupRepository> _openBudget(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = _GroupRepository();
  final now = DateTime(2026, 12);
  final list = Group(
    id: 'g1',
    name: 'Desk',
    currencyCode: 'SAR',
    createdAt: now,
    updatedAt: now,
    isPersonal: true,
    budgetAmountCents: 90000,
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const GroupSettingsPage(groupId: 'g1'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await _pump(
    tester,
    router,
    overrides: [
      groupRepositoryProvider.overrideWithValue(repository),
      futureGroupProvider('g1').overrideWith((ref) => Stream.value(list)),
      activeParticipantsByGroupProvider('g1')
          .overrideWith((ref) => Stream.value(const [])),
      expensesByGroupProvider('g1')
          .overrideWith((ref) => Stream.value(const [])),
      locallyArchivedGroupIdsProvider.overrideWith(
        (ref) => Stream.value(const <String>{}),
      ),
    ],
  );
  await tester.tap(find.byIcon(Icons.edit_outlined).last);
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _pump(
  WidgetTester tester,
  GoRouter router, {
  List<dynamic> overrides = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides.cast(),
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
}

class _GroupRepository extends Fake implements IGroupRepository {
  final budgets = <int?>[];
  final updates = <Group>[];

  @override
  Future<void> update(Group group) async => updates.add(group);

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
  }) async {
    budgets.add(budgetAmountCents);
    return 'new-list';
  }
}
