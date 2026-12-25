import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/repository/expense_batch_repository.dart';
import 'package:hisab/core/repository/repository_providers.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/expenses/widgets/expense_batch_sheet.dart';
import 'package:hisab/features/groups/pages/group_detail_page.dart';
import 'package:hisab/features/groups/providers/group_member_provider.dart';
import 'package:hisab/features/groups/providers/groups_provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(initializeDateFormatting);

  testWidgets('bulk toolbar keeps one row on a narrow layout with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = 1;
    const matching = 1234;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: StatefulBuilder(
              builder: (context, setState) => ExpenseBatchToolbar(
                selected: selected,
                matching: matching,
                allMatchingSelected: selected == matching,
                filtered: true,
                onSelectMatching: () => setState(() => selected = matching),
                onClose: () {},
                onEdit: () {},
                onDelete: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final toolbar = find.byType(ExpenseBatchToolbar);
    final selectAll = find.byKey(const ValueKey('bulk_expense_select_all'));
    final height = tester.getSize(toolbar).height;
    expect(height, lessThanOrEqualTo(54));
    await tester.tap(selectAll);
    await tester.pumpAndSettle();
    expect(selected, matching);
    expect(tester.getSize(toolbar).height, height);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selects expenses and reviews the local deletion before saving', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    EasyLocalization.logger.enableBuildModes = [];
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final day = DateTime(2026, 12, 12);
    final group = Group(
      id: 'trip',
      name: 'Trip',
      currencyCode: 'USD',
      isPersonal: true,
      createdAt: day,
      updatedAt: day,
    );
    final person = Participant(
      id: 'sam',
      groupId: group.id,
      name: 'Sam',
      order: 0,
      createdAt: day,
      updatedAt: day,
    );
    final expenses = [
      for (final (id, title) in [('rail', 'Rail pass'), ('hotel', 'Hotel')])
        Expense(
          id: id,
          groupId: group.id,
          amountCents: 7000,
          currencyCode: 'USD',
          title: title,
          date: day,
          payerParticipantId: person.id,
          splitType: SplitType.equal,
          splitShares: {person.id: 7000},
          createdAt: day,
          updatedAt: day,
        ),
    ];
    final mutations = _BulkChanges();
    final router = GoRouter(
      initialLocation: '/groups/trip/expenses',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SizedBox()),
        GoRoute(
          path: '/groups/trip/expenses',
          builder: (_, _) => const GroupDetailPage(groupId: 'trip'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expenseBatchRepositoryProvider.overrideWithValue(mutations),
          futureGroupProvider('trip').overrideWithValue(AsyncValue.data(group)),
          expensesByGroupProvider('trip')
              .overrideWithValue(AsyncValue.data(expenses)),
          participantsByGroupProvider('trip')
              .overrideWithValue(AsyncValue.data([person])),
          tagsByGroupProvider('trip')
              .overrideWithValue(const AsyncValue.data([])),
          myMemberInGroupProvider('trip')
              .overrideWithValue(const AsyncValue.data(null)),
        ],
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: const [Locale('en')],
          startLocale: const Locale('en'),
          saveLocale: false,
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const ValueKey('rail')));
    await tester.pumpAndSettle();
    final toolbar = find.byType(ExpenseBatchToolbar);
    final height = tester.getSize(toolbar).height;
    expect(height, lessThanOrEqualTo(54));
    await tester.tap(find.byKey(const ValueKey('bulk_expense_select_all')));
    await tester.pumpAndSettle();
    expect(tester.getSize(toolbar).height, height);
    await tester.tap(find.byKey(const ValueKey('bulk_expense_delete')));
    await tester.pumpAndSettle();
    expect(mutations.changes, isEmpty);
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(
      find.byKey(const ValueKey('bulk_expense_review_toggle_all')),
    );
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('bulk_expense_confirm'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.tap(
      find.byKey(const ValueKey('bulk_expense_review_toggle_all')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bulk_expense_confirm')));
    await tester.pumpAndSettle();
    expect(
      mutations.changes.map((change) => change.before.id),
      unorderedEquals(['rail', 'hotel']),
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _BulkChanges implements IExpenseBatchRepository {
  final changes = <ExpenseBatchChange>[];

  @override
  Future<void> commitBatch(List<ExpenseBatchChange> changes) async {
    this.changes.addAll(changes);
  }
}
