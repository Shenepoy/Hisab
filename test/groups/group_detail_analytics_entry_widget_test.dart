import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hisab/core/widgets/amount_text.dart';
import 'package:hisab/core/widgets/anchored_dropdown_chip.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/pages/group_analytics_page.dart';
import 'package:hisab/features/groups/pages/group_detail_page.dart';
import 'package:hisab/features/groups/providers/group_member_provider.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';
import 'package:hisab/features/groups/widgets/expense_summary_card.dart';
import 'package:hisab/features/groups/widgets/group_section_header.dart';
import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('group detail analytics button navigates to analytics page', (
    tester,
  ) async {
    const groupId = 'g1';
    final now = DateTime(2026, 1, 1);
    final group = Group(
      id: groupId,
      name: 'Trip',
      currencyCode: 'USD',
      createdAt: now,
      updatedAt: now,
    );
    final participants = [
      Participant(
        id: 'p1',
        groupId: groupId,
        name: 'Ali',
        order: 0,
        createdAt: now,
        updatedAt: now,
      ),
    ];
    final router = GoRouter(
      initialLocation: '/groups/$groupId',
      routes: [
        GoRoute(
          path: '/groups/:id',
          builder: (context, state) {
            return GroupDetailPage(groupId: state.pathParameters['id']!);
          },
        ),
        GoRoute(
          path: '/groups/:id/analytics',
          builder: (context, state) {
            return GroupAnalyticsPage(groupId: state.pathParameters['id']!);
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          futureGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(group)),
          expensesByGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(<Expense>[])),
          participantsByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(participants)),
          tagsByGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
          myMemberInGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(null)),
        ],
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: testSupportedLocales,
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('group_detail_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('analytics'.tr()));
    await tester.pumpAndSettle();

    expect(find.byType(GroupAnalyticsPage), findsOneWidget);
  });

  testWidgets('analytics trend card switches chart mode from top-right menu', (
    tester,
  ) async {
    const groupId = 'g2';
    // Analytics range filter uses wall-clock "now", not fixture timestamps.
    final now = DateTime.now();
    final group = Group(
      id: groupId,
      name: 'Trip',
      currencyCode: 'USD',
      createdAt: now,
      updatedAt: now,
    );
    final participants = [
      Participant(
        id: 'p1',
        groupId: groupId,
        name: 'Ali',
        order: 0,
        createdAt: now,
        updatedAt: now,
      ),
      Participant(
        id: 'p2',
        groupId: groupId,
        name: 'Sara',
        order: 1,
        createdAt: now,
        updatedAt: now,
      ),
    ];
    // Keep dates inside the default 90-day analytics window.
    final expenses = [
      Expense(
        id: 'e1',
        groupId: groupId,
        payerParticipantId: 'p1',
        amountCents: 1400,
        currencyCode: 'USD',
        title: 'Coffee',
        date: now.subtract(const Duration(days: 3)),
        splitType: SplitType.equal,
        splitShares: const {},
        createdAt: now,
        updatedAt: now,
        tag: 'coffee',
      ),
      Expense(
        id: 'e2',
        groupId: groupId,
        payerParticipantId: 'p2',
        amountCents: 900,
        currencyCode: 'USD',
        title: 'Taxi',
        date: now.subtract(const Duration(days: 2)),
        splitType: SplitType.equal,
        splitShares: const {},
        createdAt: now,
        updatedAt: now,
        tag: 'transport',
      ),
    ];
    final router = GoRouter(
      initialLocation: '/groups/$groupId/analytics',
      routes: [
        GoRoute(
          path: '/groups/:id',
          builder: (context, state) {
            return GroupDetailPage(groupId: state.pathParameters['id']!);
          },
        ),
        GoRoute(
          path: '/groups/:id/analytics',
          builder: (context, state) {
            return GroupAnalyticsPage(groupId: state.pathParameters['id']!);
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          futureGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(group)),
          expensesByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(expenses)),
          participantsByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(participants)),
          tagsByGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
          myMemberInGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(null)),
        ],
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: testSupportedLocales,
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final totalBarLabel = 'analytics_chart_mode_total_bar'.tr();
    final userComparisonLabel = 'analytics_chart_mode_users_line'.tr();
    expect(find.text(totalBarLabel), findsOneWidget);
    await tester.tap(find.text(totalBarLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(userComparisonLabel));
    await tester.pumpAndSettle();

    expect(find.text(userComparisonLabel), findsWidgets);
  });

  testWidgets('category analytics renders with expense data', (tester) async {
    const groupId = 'g3';
    final now = DateTime.now();
    final group = Group(
      id: groupId,
      name: 'Trip',
      currencyCode: 'USD',
      createdAt: now,
      updatedAt: now,
    );
    final participants = [
      Participant(
        id: 'p1',
        groupId: groupId,
        name: 'Ali',
        order: 0,
        createdAt: now,
        updatedAt: now,
      ),
      Participant(
        id: 'p2',
        groupId: groupId,
        name: 'Sara',
        order: 1,
        createdAt: now,
        updatedAt: now,
      ),
    ];
    final expenses = [
      Expense(
        id: 'e1',
        groupId: groupId,
        payerParticipantId: 'p1',
        amountCents: 2200,
        currencyCode: 'USD',
        title: 'Groceries',
        date: now.subtract(const Duration(days: 3)),
        splitType: SplitType.equal,
        splitShares: const {},
        createdAt: now,
        updatedAt: now,
        tag: 'groceries',
      ),
      Expense(
        id: 'e2',
        groupId: groupId,
        payerParticipantId: 'p2',
        amountCents: 900,
        currencyCode: 'USD',
        title: 'Taxi',
        date: now.subtract(const Duration(days: 2)),
        splitType: SplitType.equal,
        splitShares: const {},
        createdAt: now,
        updatedAt: now,
        tag: 'transport',
      ),
    ];

    final router = GoRouter(
      initialLocation: '/groups/$groupId/analytics',
      routes: [
        GoRoute(
          path: '/groups/:id',
          builder: (context, state) {
            return GroupDetailPage(groupId: state.pathParameters['id']!);
          },
        ),
        GoRoute(
          path: '/groups/:id/analytics',
          builder: (context, state) {
            return GroupAnalyticsPage(groupId: state.pathParameters['id']!);
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          futureGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(group)),
          expensesByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(expenses)),
          participantsByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(participants)),
          tagsByGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
          myMemberInGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(null)),
        ],
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: testSupportedLocales,
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GroupAnalyticsPage), findsOneWidget);
    expect(find.byType(GroupSectionHeader), findsWidgets);
  });

  testWidgets(
    'analytics filters use AnchoredDropdownChip for range payer and category',
    (tester) async {
      const groupId = 'g-filters';
      final now = DateTime.now();
      final group = Group(
        id: groupId,
        name: 'Trip',
        currencyCode: 'USD',
        createdAt: now,
        updatedAt: now,
      );
      final participants = [
        Participant(
          id: 'p1',
          groupId: groupId,
          name: 'Ali',
          order: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final router = GoRouter(
        initialLocation: '/groups/$groupId/analytics',
        routes: [
          GoRoute(
            path: '/groups/:id/analytics',
            builder: (context, state) {
              return GroupAnalyticsPage(groupId: state.pathParameters['id']!);
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            futureGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(group)),
            expensesByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<Expense>[])),
            participantsByGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(participants)),
            tagsByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
            myMemberInGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(null)),
          ],
          child: EasyLocalization(
            path: 'assets/translations',
            supportedLocales: testSupportedLocales,
            fallbackLocale: const Locale('en'),
            startLocale: const Locale('en'),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ChoiceChip), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is AnchoredDropdownChip),
        findsNWidgets(3),
      );
      expect(find.text('analytics_range_90d'.tr()), findsOneWidget);
      expect(find.text('analytics_filter_all_payers'.tr()), findsOneWidget);
      expect(find.text('analytics_filter_all_categories'.tr()), findsOneWidget);
    },
  );

  for (final (name, orders, visible) in [
    ('shows what you owe and paid when the first person is you', [0, 1], true),
    ('hides your amounts once that person is deleted', [1, 2], false),
  ]) {
    testWidgets('group header $name', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const groupId = 'g-self';
      final now = DateTime(2026, 12);
      final participants = [
        for (final order in orders)
          Participant(
            id: 'p$order',
            groupId: groupId,
            name: 'Person $order',
            order: order,
            createdAt: now,
            updatedAt: now,
          ),
      ];
      final router = GoRouter(
        initialLocation: '/groups/$groupId',
        routes: [
          GoRoute(
            path: '/groups/:id',
            builder: (_, state) =>
                GroupDetailPage(groupId: state.pathParameters['id']!),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            futureGroupProvider(groupId).overrideWithValue(
              AsyncValue.data(
                Group(
                  id: groupId,
                  name: 'Trip',
                  currencyCode: 'USD',
                  createdAt: now,
                  updatedAt: now,
                ),
              ),
            ),
            expensesByGroupProvider(groupId).overrideWithValue(
              AsyncValue.data([
                Expense(
                  id: 'e1',
                  groupId: groupId,
                  payerParticipantId: participants.first.id,
                  amountCents: 9000,
                  currencyCode: 'USD',
                  title: 'Dinner',
                  date: now,
                  splitType: SplitType.equal,
                  splitShares: {for (final p in participants) p.id: 4500},
                  createdAt: now,
                  updatedAt: now,
                ),
              ]),
            ),
            participantsByGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(participants)),
            tagsByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
            myMemberInGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(null)),
          ],
          child: EasyLocalization(
            path: 'assets/translations',
            supportedLocales: testSupportedLocales,
            fallbackLocale: const Locale('en'),
            startLocale: const Locale('en'),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();

      String? valueOf(String label) => tester
          .widgetList<ExpenseSummaryCard>(find.byType(ExpenseSummaryCard))
          .where((card) => card.label == label.tr())
          .firstOrNull
          ?.value;
      expect(valueOf('total_expenses'), contains('90'));
      expect(valueOf('your_share'), visible ? contains('45') : isNull);
      expect(valueOf('you_paid'), visible ? contains('90') : isNull);
    });
  }

  for (final (currency, budget, spent, remaining, over) in [
    ('SAR', 90000, 4550, '854.50', false),
    ('SAR', 90000, 95000, '50.00', true),
    // Budgets are stored in whole yen and in thousandths of a dinar.
    ('JPY', 90000, 50000, '89,500', false),
    ('KWD', 900000, 4550, '854.500', false),
    ('SAR', null, 4550, null, false),
  ]) {
    testWidgets('$currency list with budget $budget and $spent spent', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const groupId = 'g-budget';
      final now = DateTime(2026, 12);
      final router = GoRouter(
        initialLocation: '/groups/$groupId',
        routes: [
          GoRoute(
            path: '/groups/:id',
            builder: (_, state) =>
                GroupDetailPage(groupId: state.pathParameters['id']!),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            futureGroupProvider(groupId).overrideWithValue(
              AsyncValue.data(
                Group(
                  id: groupId,
                  name: 'Desk',
                  currencyCode: currency,
                  createdAt: now,
                  updatedAt: now,
                  isPersonal: true,
                  budgetAmountCents: budget,
                ),
              ),
            ),
            expensesByGroupProvider(groupId).overrideWithValue(
              AsyncValue.data([
                Expense(
                  id: 'e1',
                  groupId: groupId,
                  payerParticipantId: 'p1',
                  amountCents: spent,
                  currencyCode: currency,
                  title: 'Coffee',
                  date: now,
                  splitType: SplitType.equal,
                  splitShares: const {},
                  createdAt: now,
                  updatedAt: now,
                ),
              ]),
            ),
            participantsByGroupProvider(groupId).overrideWithValue(
              AsyncValue.data([
                Participant(
                  id: 'p1',
                  groupId: groupId,
                  name: 'Me',
                  order: 0,
                  createdAt: now,
                  updatedAt: now,
                ),
              ]),
            ),
            tagsByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
            myMemberInGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(null)),
          ],
          child: EasyLocalization(
            path: 'assets/translations',
            supportedLocales: testSupportedLocales,
            fallbackLocale: const Locale('en'),
            startLocale: const Locale('en'),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();

      String? amountOf(String key) {
        final metric = find.byKey(ValueKey('personal_$key'));
        if (metric.evaluate().isEmpty) return null;
        final amount = tester.widget<AmountText>(
          find.descendant(of: metric, matching: find.byType(AmountText)),
        );
        return RegExp(r'\d[\d,.]*').stringMatch(amount.data);
      }

      expect(amountOf('budget_spent'), isNotNull);
      expect(amountOf(over ? 'budget_over' : 'budget_remaining'), remaining);
      expect(amountOf(over ? 'budget_remaining' : 'budget_over'), isNull);
      expect(amountOf('my_budget') != null, budget != null);
    });
  }
}
