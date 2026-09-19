import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/pages/group_detail_page.dart';
import 'package:hisab/features/groups/providers/group_member_provider.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('wide layout centers the group name without overlapping chrome', (
    tester,
  ) async {
    const viewportWidth = 1200.0;
    await _pumpGroupDetail(
      tester,
      size: const Size(viewportWidth, 800),
      groupName: 'Weekend trip',
    );

    final titleRect = tester.getRect(
      find.byKey(const Key('group_detail_title_row')),
    );
    final backRect = tester.getRect(find.byIcon(Icons.arrow_back));
    final analyticsRect = tester.getRect(find.byIcon(Icons.analytics_outlined));

    expect(titleRect.left, greaterThanOrEqualTo(backRect.right));
    expect(titleRect.right, lessThanOrEqualTo(analyticsRect.left));
    expect(titleRect.center.dx, closeTo(viewportWidth / 2, 24));
  });

  testWidgets('narrow layout keeps the group name start-aligned', (
    tester,
  ) async {
    await _pumpGroupDetail(
      tester,
      size: const Size(360, 800),
      groupName: 'Weekend trip',
    );

    final titleRect = tester.getRect(
      find.byKey(const Key('group_detail_title_row')),
    );
    final backRect = tester.getRect(find.byIcon(Icons.arrow_back));
    final analyticsRect = tester.getRect(find.byIcon(Icons.analytics_outlined));

    expect(titleRect.left, greaterThanOrEqualTo(backRect.right));
    expect(titleRect.left, lessThan(backRect.right + 24));
    expect(titleRect.right, lessThanOrEqualTo(analyticsRect.left));
    expect(titleRect.center.dx, lessThan(180));
  });

  testWidgets('long group name ellipsizes on wide layout without overflow', (
    tester,
  ) async {
    await _pumpGroupDetail(
      tester,
      size: const Size(1200, 800),
      groupName:
          'This is a very long group name that should never overlap toolbar icons',
    );

    final titleRect = tester.getRect(
      find.byKey(const Key('group_detail_title_row')),
    );
    final backRect = tester.getRect(find.byIcon(Icons.arrow_back));
    final analyticsRect = tester.getRect(find.byIcon(Icons.analytics_outlined));

    expect(titleRect.left, greaterThanOrEqualTo(backRect.right));
    expect(titleRect.right, lessThanOrEqualTo(analyticsRect.left));
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpGroupDetail(
  WidgetTester tester, {
  required Size size,
  required String groupName,
}) async {
  const groupId = 'g-title';
  final now = DateTime(2026, 1, 1);
  final group = Group(
    id: groupId,
    name: groupName,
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

  final view = tester.view;
  view.physicalSize = size;
  view.devicePixelRatio = 1.0;
  addTearDown(view.resetPhysicalSize);
  addTearDown(view.resetDevicePixelRatio);

  final router = GoRouter(
    initialLocation: '/groups/$groupId',
    routes: [
      GoRoute(
        path: '/groups/:id',
        builder: (context, state) {
          return GroupDetailPage(groupId: state.pathParameters['id']!);
        },
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        futureGroupProvider(groupId).overrideWithValue(AsyncValue.data(group)),
        expensesByGroupProvider(
          groupId,
        ).overrideWithValue(const AsyncValue.data(<Expense>[])),
        participantsByGroupProvider(
          groupId,
        ).overrideWithValue(AsyncValue.data(participants)),
        tagsByGroupProvider(
          groupId,
        ).overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
        myMemberInGroupProvider(
          groupId,
        ).overrideWithValue(const AsyncValue.data(null)),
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
}
