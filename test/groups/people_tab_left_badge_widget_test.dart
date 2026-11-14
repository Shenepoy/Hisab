import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/pages/group_detail_page.dart';
import 'package:hisab/features/groups/providers/group_member_provider.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets(
    'People tab does not mark the owner as Left when group_members have not loaded',
    (tester) async {
      const groupId = 'g-left';
      const ownerId = 'user-owner';
      final now = DateTime(2026, 8, 31);
      final group = Group(
        id: groupId,
        name: '1st Test Group',
        currencyCode: 'USD',
        createdAt: now,
        updatedAt: now,
        ownerId: ownerId,
      );
      final participants = [
        Participant(
          id: 'p-owner',
          groupId: groupId,
          name: 'Shenepoy',
          order: 0,
          userId: ownerId,
          createdAt: now,
          updatedAt: now,
        ),
        Participant(
          id: 'p-one',
          groupId: groupId,
          name: 'One',
          order: 1,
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
              return GroupDetailPage(
                groupId: state.pathParameters['id']!,
                initialTab: GroupDetailTab.people,
              );
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveLocalOnlyProvider.overrideWith((ref) => false),
            futureGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(group)),
            expensesByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<Expense>[])),
            participantsByGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(participants)),
            tagsByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
            membersByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<GroupMember>[])),
            myMemberInGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(null)),
            myRoleInGroupProvider(groupId)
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

      expect(find.text('Shenepoy'), findsOneWidget);
      expect(find.text('left'.tr()), findsNothing);
      expect(find.text('group_owner'.tr()), findsOneWidget);
    },
  );

  testWidgets(
    'People tab still shows Left for a participant who actually left',
    (tester) async {
      const groupId = 'g-past';
      final now = DateTime(2026, 8, 31);
      final group = Group(
        id: groupId,
        name: 'Trip',
        currencyCode: 'USD',
        createdAt: now,
        updatedAt: now,
        ownerId: 'owner-1',
      );
      final participants = [
        Participant(
          id: 'p-active',
          groupId: groupId,
          name: 'Ali',
          order: 0,
          createdAt: now,
          updatedAt: now,
        ),
        Participant(
          id: 'p-left',
          groupId: groupId,
          name: 'Sara',
          order: 1,
          userId: 'user-sara',
          leftAt: now,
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
              return GroupDetailPage(
                groupId: state.pathParameters['id']!,
                initialTab: GroupDetailTab.people,
              );
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveLocalOnlyProvider.overrideWith((ref) => false),
            futureGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(group)),
            expensesByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<Expense>[])),
            participantsByGroupProvider(groupId)
                .overrideWithValue(AsyncValue.data(participants)),
            tagsByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<ExpenseTag>[])),
            membersByGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(<GroupMember>[])),
            myMemberInGroupProvider(groupId)
                .overrideWithValue(const AsyncValue.data(null)),
            myRoleInGroupProvider(groupId)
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

      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('left'.tr()), findsOneWidget);
    },
  );
}
