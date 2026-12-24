import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/repository/group_repository.dart';
import 'package:hisab/core/repository/repository_providers.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/pages/group_settings_page.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
    SharedPreferences.setMockInitialValues({});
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
  await tester.pumpWidget(
    ProviderScope(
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
  await tester.tap(find.byIcon(Icons.edit_outlined).last);
  await tester.pumpAndSettle();
  return repository;
}

class _GroupRepository extends Fake implements IGroupRepository {
  final updates = <Group>[];

  @override
  Future<void> update(Group group) async => updates.add(group);
}
