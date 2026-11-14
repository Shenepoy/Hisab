import 'dart:async';

import 'package:custom_sliding_segmented_control/custom_sliding_segmented_control.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/expenses/widgets/expense_detail_body.dart';
import 'package:hisab/features/groups/pages/group_detail_page.dart';
import 'package:hisab/features/groups/providers/group_member_provider.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';
import 'package:hisab/features/transaction_scanner/providers/scanner_providers.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('expense stays listed and openable after list → group → list', (
    tester,
  ) async {
    const groupId = 'g-flip';
    const expenseId = 'e-coffee';
    final now = DateTime(2026, 9, 21);
    final personal = Group(
      id: groupId,
      name: 'Groceries',
      currencyCode: 'USD',
      createdAt: now,
      updatedAt: now,
      isPersonal: true,
    );
    final shared = personal.copyWith(isPersonal: false);
    final participants = [
      Participant(
        id: 'p1',
        groupId: groupId,
        name: 'Alex',
        order: 0,
        createdAt: now,
        updatedAt: now,
      ),
    ];
    final expense = Expense(
      id: expenseId,
      groupId: groupId,
      payerParticipantId: 'p1',
      amountCents: 350,
      currencyCode: 'USD',
      title: 'Coffee',
      date: now,
      splitType: SplitType.equal,
      splitShares: const {'p1': 350},
      createdAt: now,
      updatedAt: now,
    );

    final groups = StreamController<Group?>.broadcast();
    addTearDown(groups.close);

    final router = GoRouter(
      initialLocation: '/groups/$groupId/expenses',
      routes: [
        GoRoute(
          path: '/groups/:id/expenses',
          builder: (context, state) =>
              GroupDetailPage(groupId: state.pathParameters['id']!),
          routes: [
            GoRoute(
              path: ':eid',
              builder: (context, state) => ExpenseDetailBody(
                groupId: state.pathParameters['id']!,
                expenseId: state.pathParameters['eid']!,
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          effectiveLocalOnlyProvider.overrideWith((ref) => true),
          futureGroupProvider(groupId).overrideWith((ref) => groups.stream),
          expensesByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data([expense])),
          futureExpenseProvider(expenseId)
              .overrideWithValue(AsyncValue.data(expense)),
          participantsByGroupProvider(groupId)
              .overrideWithValue(AsyncValue.data(participants)),
          tagsByGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
          myMemberInGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data(null)),
          pendingDraftsForGroupProvider(groupId)
              .overrideWithValue(const AsyncValue.data([])),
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

    groups.add(personal);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.byType(CustomSlidingSegmentedControl<int>), findsNothing);

    groups.add(shared);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.byType(CustomSlidingSegmentedControl<int>), findsOneWidget);

    groups.add(personal);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.byType(CustomSlidingSegmentedControl<int>), findsNothing);

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseDetailBody), findsOneWidget);
    expect(find.text('Coffee'), findsWidgets);
  });
}
