import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/repository/expense_repository.dart';
import 'package:hisab/core/repository/group_member_repository.dart';
import 'package:hisab/core/repository/group_repository.dart';
import 'package:hisab/core/repository/participant_repository.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/transaction_scanner/domain/draft_transaction.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_notification_log.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';
import 'package:hisab/features/transaction_scanner/services/draft_confirmation_service.dart';

import 'support/scanner_test_db.dart';

class _FakeGroupRepo extends Fake implements IGroupRepository {
  _FakeGroupRepo(this.groups);
  final List<Group> groups;

  @override
  Future<List<Group>> getAll() async => groups;
}

class _FakeParticipantRepo extends Fake implements IParticipantRepository {
  _FakeParticipantRepo(this.participants);
  final List<Participant> participants;

  @override
  Future<List<Participant>> getByGroupId(String groupId) async =>
      participants.where((p) => p.groupId == groupId).toList();
}

class _FakeMemberRepo extends Fake implements IGroupMemberRepository {
  @override
  Future<GroupMember?> getMyMember(String groupId) async => null;
}

class _FakeExpenseRepo extends Fake implements IExpenseRepository {
  final List<Expense> created = [];

  @override
  Future<String> create(Expense expense) async {
    created.add(expense);
    return 'exp-${created.length}';
  }
}

void main() {
  ScannerTestDb? testDb;
  late ScannerRepository repo;
  late _FakeExpenseRepo expenses;
  final now = DateTime(2026, 2, 1);

  final personal = Group(
    id: 'g-personal',
    name: 'Me',
    currencyCode: 'SAR',
    isPersonal: true,
    ownerId: 'u1',
    createdAt: now,
    updatedAt: now,
  );
  final shared = Group(
    id: 'g-shared',
    name: 'Trip',
    currencyCode: 'SAR',
    ownerId: 'u2',
    allowMemberAddExpense: false,
    createdAt: now,
    updatedAt: now,
  );
  final participants = [
    Participant(
      id: 'p-me',
      groupId: 'g-personal',
      name: 'Me',
      order: 0,
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
    ),
    Participant(
      id: 'p-a',
      groupId: 'g-shared',
      name: 'A',
      order: 0,
      userId: 'u2',
      createdAt: now,
      updatedAt: now,
    ),
    Participant(
      id: 'p-b',
      groupId: 'g-shared',
      name: 'B',
      order: 1,
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
    ),
  ];

  setUp(() async {
    testDb = await ScannerTestDb.open('confirm');
    if (testDb == null) return;
    repo = ScannerRepository(testDb!.db);
    expenses = _FakeExpenseRepo();
  });

  tearDown(() async => testDb?.close());

  DraftConfirmationService service({String defaultGroupId = ''}) {
    return DraftConfirmationService(
      scannerRepo: repo,
      groupRepo: _FakeGroupRepo([personal, shared]),
      participantRepo: _FakeParticipantRepo(participants),
      groupMemberRepo: _FakeMemberRepo(),
      expenseRepo: expenses,
      currentUserId: () => 'u1',
      defaultGroupId: () => defaultGroupId,
      defaultIntent: () => ScannerTransactionIntent.expense,
    );
  }

  Future<DraftTransaction> insertDraft({
    int amountCents = 4250,
    ScannerTransactionIntent intent = ScannerTransactionIntent.expense,
    String? targetGroupId,
    String? category,
    int? convertedCents,
    String? convertedCurrency,
  }) async {
    final draft = await repo.insertDraft(
      DraftTransaction(
        id: '',
        targetGroupId: targetGroupId,
        amountCents: amountCents,
        currencyCode: 'USD',
        convertedAmountCents: convertedCents,
        convertedCurrencyCode: convertedCurrency,
        intent: intent,
        merchantName: 'Starbucks',
        merchantCategory: category,
        placeName: 'Riyadh',
        transactionDate: now,
        capturedAt: now,
        locationAddress: 'King Fahd Rd',
        rawNotificationText: 'Purchase of USD 42.50 at Starbucks',
        senderPackage: 'com.bank',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.insertLog(
      ScannerNotificationLog(
        id: '',
        senderPackage: 'com.bank',
        rawText: draft.rawNotificationText,
        postedAt: now,
        capturedAt: now,
        outcome: ScannerLogOutcome.pending,
        draftId: draft.id,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return draft;
  }

  test(
    'creates an expense in the personal group and marks draft confirmed',
    () async {
      if (testDb == null) return;
      final draft = await insertDraft();
      final ok = await service().confirm(draft.id);

      expect(ok, isTrue);
      expect(expenses.created, hasLength(1));
      final expense = expenses.created.single;
      expect(expense.groupId, 'g-personal');
      expect(expense.payerParticipantId, 'p-me');
      expect(expense.amountCents, 4250);
      expect(expense.currencyCode, 'USD');
      expect(expense.title, 'Starbucks');
      expect(expense.description, 'Riyadh\nKing Fahd Rd');
      expect(expense.transactionType, TransactionType.expense);
      expect(expense.splitShares, {'p-me': 4250});

      final saved = await repo.getDraftById(draft.id);
      expect(saved!.status, DraftStatus.confirmed);
      expect(saved.createdExpenseId, 'exp-1');
      final log = (await repo.getNotificationLog()).single;
      expect(log.outcome, ScannerLogOutcome.added);
      expect(log.createdExpenseId, 'exp-1');
      expect(log.targetGroupId, 'g-personal');
    },
  );

  test(
    'stores scanner GPS on the expense instead of the description',
    () async {
      if (testDb == null) return;
      final draft = await repo.insertDraft(
        DraftTransaction(
          id: '',
          amountCents: 1000,
          currencyCode: 'SAR',
          intent: ScannerTransactionIntent.expense,
          merchantName: 'Cafe',
          placeName: 'Olaya',
          latitude: 24.71,
          longitude: 46.67,
          locationAddress: 'King Fahd Rd',
          transactionDate: now,
          capturedAt: now,
          rawNotificationText: 'Purchase',
          senderPackage: 'com.bank',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.insertLog(
        ScannerNotificationLog(
          id: '',
          senderPackage: 'com.bank',
          rawText: draft.rawNotificationText,
          postedAt: now,
          capturedAt: now,
          outcome: ScannerLogOutcome.pending,
          draftId: draft.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(await service().confirm(draft.id), isTrue);
      final expense = expenses.created.last;
      expect(expense.description, 'Olaya');
      expect(expense.location, isNotNull);
      expect(expense.location!.latitude, 24.71);
      expect(expense.location!.longitude, 46.67);
      expect(expense.location!.address, 'King Fahd Rd');
      expect(expense.location!.source, ExpenseLocationSource.scanner);
    },
  );

  test(
    'incoming intents become income with a positive stored amount',
    () async {
      if (testDb == null) return;
      final draft = await insertDraft(intent: ScannerTransactionIntent.refund);
      expect(await service().confirm(draft.id), isTrue);
      final expense = expenses.created.single;
      expect(expense.transactionType, TransactionType.income);
      expect(expense.amountCents, 4250);
    },
  );

  test('sender destination wins over the default group', () async {
    if (testDb == null) return;
    await repo.upsertSenderRule(
      SenderRule(
        id: 's',
        packageName: 'com.bank',
        targetGroupId: 'g-shared',
        createdAt: now,
      ),
    );
    final draft = await insertDraft();
    // Shared group forbids member expenses and u1 is not the owner.
    expect(
      await service(defaultGroupId: 'g-personal').confirm(draft.id),
      isFalse,
    );
    expect(expenses.created, isEmpty);
    expect((await repo.getDraftById(draft.id))!.status, DraftStatus.pending);
  });

  test('explicit override group splits equally among participants', () async {
    if (testDb == null) return;
    final draft = await insertDraft(amountCents: 1001);
    final permissive = Group(
      id: 'g-shared',
      name: 'Trip',
      currencyCode: 'SAR',
      ownerId: 'u2',
      createdAt: now,
      updatedAt: now,
    );
    final svc = DraftConfirmationService(
      scannerRepo: repo,
      groupRepo: _FakeGroupRepo([personal, permissive]),
      participantRepo: _FakeParticipantRepo(participants),
      groupMemberRepo: _FakeMemberRepo(),
      expenseRepo: expenses,
      currentUserId: () => 'u1',
      defaultGroupId: () => '',
      defaultIntent: () => ScannerTransactionIntent.expense,
    );
    expect(
      await svc.confirm(
        draft.id,
        overrides: const DraftConfirmOverrides(targetGroupId: 'g-shared'),
      ),
      isTrue,
    );
    final expense = expenses.created.single;
    expect(expense.groupId, 'g-shared');
    expect(expense.payerParticipantId, 'p-b');
    expect(expense.splitShares, {'p-a': 501, 'p-b': 500});
  });

  test('a changed category is learned as a merchant rule', () async {
    if (testDb == null) return;
    final draft = await insertDraft(category: 'food');
    await service().confirm(
      draft.id,
      overrides: const DraftConfirmOverrides(category: 'coffee'),
    );
    final rules = await repo.getCategoryRules();
    expect(rules, hasLength(1));
    expect(rules.single.merchantPattern, 'Starbucks');
    expect(rules.single.categoryId, 'coffee');
    expect(expenses.created.single.tag, 'coffee');
  });

  test(
    'group-currency conversion feeds base amount and exchange rate',
    () async {
      if (testDb == null) return;
      final draft = await insertDraft(
        amountCents: 10000,
        convertedCents: 37500,
        convertedCurrency: 'SAR',
      );
      await service().confirm(draft.id);
      final expense = expenses.created.single;
      expect(expense.baseAmountCents, 37500);
      expect(expense.exchangeRate, closeTo(10000 / 37500, 1e-9));
    },
  );

  test('pending or auto intents are refused', () async {
    if (testDb == null) return;
    final draft = await insertDraft(intent: ScannerTransactionIntent.pending);
    expect(await service().confirm(draft.id), isFalse);
    expect(expenses.created, isEmpty);
  });

  test('missing draft returns false without throwing', () async {
    if (testDb == null) return;
    expect(await service().confirm('nope'), isFalse);
  });

  test('dismiss updates draft and log', () async {
    if (testDb == null) return;
    final draft = await insertDraft();
    await service().dismiss(draft.id);
    expect((await repo.getDraftById(draft.id))!.status, DraftStatus.dismissed);
    expect(
      (await repo.getNotificationLog()).single.outcome,
      ScannerLogOutcome.dismissed,
    );
  });

  test('promoteLog creates a pending draft from an ignored row', () async {
    if (testDb == null) return;
    final log = await repo.insertLog(
      ScannerNotificationLog(
        id: '',
        senderPackage: 'com.bank',
        rawText: 'Refund of SAR 20.00 from Shop',
        postedAt: now,
        capturedAt: now,
        outcome: ScannerLogOutcome.ignoredFilter,
        amountCents: 2000,
        currencyCode: 'SAR',
        createdAt: now,
        updatedAt: now,
      ),
    );
    final draft = await service().promoteLog(log);
    expect(draft, isNotNull);
    expect(draft!.intent, ScannerTransactionIntent.refund);
    final updated = await repo.getNotificationLogById(log.id);
    expect(updated!.outcome, ScannerLogOutcome.pending);
    expect(updated.draftId, draft.id);

    expect(
      await service().promoteLog(
        ScannerNotificationLog(
          id: 'no-amount',
          senderPackage: 'x',
          rawText: 'y',
          postedAt: now,
          capturedAt: now,
          outcome: ScannerLogOutcome.ignoredNoAmount,
          createdAt: now,
          updatedAt: now,
        ),
      ),
      isNull,
    );
  });

  test('scannerExpenseDescription joins place and address once', () {
    expect(
      scannerExpenseDescription(place: 'Cafe', locationAddress: 'Cafe'),
      'Cafe',
    );
    expect(
      scannerExpenseDescription(place: null, locationAddress: ' Riyadh '),
      'Riyadh',
    );
    expect(scannerExpenseDescription(place: '', locationAddress: null), isNull);
  });
}
