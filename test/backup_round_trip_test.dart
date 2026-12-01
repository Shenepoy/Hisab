import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/database/powersync_schema.dart' as ps;
import 'package:hisab/core/repository/group_repository.dart';
import 'package:hisab/core/utils/currency_formatter.dart';
import 'package:hisab/core/repository/powersync_repository.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/settings/backup_helper.dart';
import 'package:hisab/features/settings/backup_service.dart';
import 'package:hisab/features/settings/backup_types.dart';
import 'package:hisab/features/transaction_scanner/domain/draft_transaction.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:powersync/powersync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 11, 29);
  late PowerSyncDatabase db;
  late Directory testDirectory;
  late BackupService importing;

  setUp(() async {
    final root = await Directory.systemTemp.createTemp('hisab-usage-probe');
    testDirectory = root;
    db = PowerSyncDatabase(schema: ps.schema, path: '${root.path}/test.db');
    await db.initialize();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const scanner = MethodChannel('com.shenepoy.hisab/scanner');
    messenger.setMockMethodCallHandler(paths, (_) async => root.path);
    messenger.setMockMethodCallHandler(scanner, (_) async => null);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(scanner, null);
      await db.close();
      await root.delete(recursive: true);
    });
    PackageInfo.setMockInitialValues(
      appName: 'Hisab',
      packageName: 'hisab.test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    importing = BackupService.forImport(db: db);
  });

  test(
    'export uses one snapshot and replacement preserves scanner drafts',
    () async {
      final listId = await importing.groupRepo.create('List', 'USD');
      final scannerRepo = ScannerRepository(db);
      final draft = await scannerRepo.insertDraft(
        DraftTransaction(
          id: '',
          targetGroupId: listId,
          amountCents: 1250,
          currencyCode: 'USD',
          transactionDate: now,
          capturedAt: now,
          rawNotificationText: 'Synthetic scanner draft',
          senderPackage: 'hisab.audit',
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(await scannerRepo.getDraftById(draft.id), isNotNull);

      final writerZone = Zone.current;
      final writeFinished = Completer<void>();
      final groups = _GroupReadWithConcurrentWrite(db, (listed) async {
        final snapshot = listed.single;
        unawaited(
          writerZone.run(() async {
            try {
              await importing.groupRepo.update(
                snapshot.copyWith(currencyCode: 'JPY'),
              );
              final payer = (await importing.participantRepo.getByGroupId(
                listId,
              )).single;
              await importing.expenseRepo.create(
                Expense(
                  id: '',
                  groupId: listId,
                  title: 'A 1000 JPY purchase',
                  payerParticipantId: payer.id,
                  date: now,
                  amountCents: 1000,
                  currencyCode: 'JPY',
                  splitType: SplitType.equal,
                  splitShares: {payer.id: 1000},
                  createdAt: now,
                  updatedAt: now,
                ),
              );
              writeFinished.complete();
            } catch (error, stack) {
              writeFinished.completeError(error, stack);
            }
          }),
        );
        await Future.any([
          writeFinished.future,
          Future<void>.delayed(const Duration(milliseconds: 100)),
        ]);
      });
      final exporting = BackupService(
        db: db,
        groupRepo: groups,
        participantRepo: importing.participantRepo,
        expenseRepo: importing.expenseRepo,
        tagRepo: importing.tagRepo,
      );
      final zip = await exporting.exportFullZip();
      await writeFinished.future;
      final preview = importing
          .parsePackageBytes(zip.bytes, fileName: zip.fileName)
          .preview!;
      expect(preview.data.completeWorkspace, true);
      expect(preview.data.groups.single.currencyCode, 'USD');
      expect(preview.data.expenses, isEmpty);

      final restored = await importing.importBackup(
        data: preview.data,
        mode: BackupImportMode.replaceLocal,
        zipReceipts: preview.zipReceipts,
        fromZip: true,
        omittedReceipts: preview.omittedReceipts,
        receiptCompletenessKnown: preview.receiptCompletenessKnown,
        restoreArchivedAt: true,
      );
      expect(restored.hasFailures, isFalse);
      expect((await importing.groupRepo.getAll()).single.currencyCode, 'USD');
      expect(await importing.expenseRepo.getAll(), isEmpty);
      final restoredGroup = (await importing.groupRepo.getAll()).single;
      expect(
        (await scannerRepo.getDraftById(draft.id))?.personalGroupId,
        restoredGroup.id,
      );
      final second = await importing.importBackup(
        data: preview.data,
        mode: BackupImportMode.replaceLocal,
        zipReceipts: preview.zipReceipts,
        fromZip: true,
        restoreArchivedAt: true,
      );
      final latest = (await importing.groupRepo.getAll()).single;
      expect(second.restoredGroupIds[restoredGroup.id], latest.id);
      expect(
        (await scannerRepo.getDraftById(draft.id))?.targetGroupId,
        latest.id,
      );
    },
  );

  test(
    'replacement rejects an orphaned transfer before clearing local rows',
    () async {
      final groupId = await importing.groupRepo.create('Existing', 'USD');
      final group = (await importing.groupRepo.getAll()).single;
      final owner = (await importing.participantRepo.getByGroupId(groupId))
          .single;
      final expense = Expense(
        id: 'transfer',
        groupId: groupId,
        payerParticipantId: owner.id,
        toParticipantId: 'missing',
        amountCents: 100,
        currencyCode: 'USD',
        transactionType: TransactionType.transfer,
        splitType: SplitType.equal,
        splitShares: {},
        title: 'Transfer',
        date: now,
        createdAt: now,
        updatedAt: now,
      );
      await expectLater(
        importing.importBackup(
          data: BackupData(
            groups: [group],
            participants: [owner],
            expenses: [expense],
            expenseTags: [],
            completeWorkspace: true,
          ),
          mode: BackupImportMode.replaceLocal,
          restoreArchivedAt: true,
        ),
        throwsFormatException,
      );
      expect((await importing.groupRepo.getAll()).single.id, groupId);
    },
  );

  test('a failed Add Copies group leaves no partial rows', () async {
    final groupId = await importing.groupRepo.create('Existing', 'USD');
    final group = (await importing.groupRepo.getAll()).single;
    final owner = (await importing.participantRepo.getByGroupId(groupId))
        .single;
    final expense = Expense(
      id: 'valid',
      groupId: groupId,
      payerParticipantId: owner.id,
      amountCents: 100,
      currencyCode: 'USD',
      title: 'First expense',
      splitType: SplitType.equal,
      splitShares: {owner.id: 100},
      date: now,
      createdAt: now,
      updatedAt: now,
    );
    final result = await importing.importBackup(
      data: BackupData(
        groups: [group],
        participants: [owner],
        expenses: [
          expense,
          expense.copyWith(id: 'invalid', amountCents: 0),
        ],
        expenseTags: [],
      ),
      mode: BackupImportMode.addCopies,
      restoreArchivedAt: false,
    );
    expect(result.succeededGroups, 0);
    expect(result.failedGroups, ['Existing']);
    expect((await importing.groupRepo.getAll()).single.id, groupId);
    expect(await importing.expenseRepo.getAll(), isEmpty);
  });

  test('FOSS ledger amounts and native budgets use their own scales', () {
    expect(CurrencyFormatter.formatCompactCents(50000, 'JPY'), '500');
    expect(CurrencyFormatter.formatCompactCents(123, 'KWD'), '1.230');
    expect(
      CurrencyFormatter.formatCentsAsWholeUnits(500, 'JPY'),
      contains('500'),
    );
  });

  test(
    'a stale expense cannot be saved after a list changes currency',
    () async {
      final id = await importing.groupRepo.create('List', 'USD');
      final group = (await importing.groupRepo.getAll()).single;
      final owner = (await importing.participantRepo.getByGroupId(id)).single;
      await importing.groupRepo.update(group.copyWith(currencyCode: 'EUR'));
      await expectLater(
        importing.expenseRepo.create(
          Expense(
            id: '',
            groupId: id,
            payerParticipantId: owner.id,
            title: 'Old form',
            amountCents: 1000,
            currencyCode: 'USD',
            authoredGroupCurrency: 'USD',
            splitType: SplitType.equal,
            splitShares: {owner.id: 1000},
            date: now,
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<GroupCurrencyHasHistory>()),
      );
      expect(await importing.expenseRepo.getAll(), isEmpty);
    },
  );

  test('Add Copies rejects a foreign expense without conversion', () async {
    final id = await importing.groupRepo.create('Existing', 'USD');
    final group = (await importing.groupRepo.getAll()).single;
    final owner = (await importing.participantRepo.getByGroupId(id)).single;
    final expense = Expense(
      id: 'foreign',
      groupId: id,
      payerParticipantId: owner.id,
      amountCents: 1200,
      currencyCode: 'JPY',
      title: 'Unconverted',
      splitType: SplitType.equal,
      splitShares: {owner.id: 1200},
      date: now,
      createdAt: now,
      updatedAt: now,
    );
    final result = await importing.importBackup(
      data: BackupData(
        groups: [group],
        participants: [owner],
        expenses: [expense],
        expenseTags: [],
      ),
      mode: BackupImportMode.addCopies,
      restoreArchivedAt: false,
    );
    expect(result.failedGroups, ['Existing']);
    expect((await importing.groupRepo.getAll()).single.id, id);
    expect(await importing.expenseRepo.getAll(), isEmpty);
  });

  test(
    'both import modes reject duplicate expense IDs before writing',
    () async {
      final id = await importing.groupRepo.create('Existing', 'USD');
      final group = (await importing.groupRepo.getAll()).single;
      final owner = (await importing.participantRepo.getByGroupId(id)).single;
      final expense = Expense(
        id: 'duplicate',
        groupId: id,
        payerParticipantId: owner.id,
        amountCents: 100,
        currencyCode: 'USD',
        title: 'Expense',
        splitType: SplitType.equal,
        splitShares: {owner.id: 100},
        date: now,
        createdAt: now,
        updatedAt: now,
      );
      final data = BackupData(
        groups: [group],
        participants: [owner],
        expenses: [
          expense,
          expense.copyWith(title: 'Conflicting copy'),
        ],
        expenseTags: [],
        completeWorkspace: true,
      );
      for (final mode in BackupImportMode.values) {
        await expectLater(
          importing.importBackup(
            data: data,
            mode: mode,
            restoreArchivedAt: true,
          ),
          throwsFormatException,
        );
        expect((await importing.groupRepo.getAll()).single.id, id);
        expect(await importing.expenseRepo.getAll(), isEmpty);
      }
    },
  );

  test(
    'remaining adjustments and manual freeze block currency relabeling',
    () async {
      final first = await importing.groupRepo.create('Adjusted', 'USD');
      final second = await importing.groupRepo.create('Frozen', 'USD');
      final owner = (await importing.participantRepo.getByGroupId(first))
          .single;
      final other = await importing.participantRepo.create(first, 'Other', 1);
      await db.execute(
        'INSERT INTO household_balance_reassignments '
        '(id, group_id, source_participant_id, target_participant_id, amount_cents) '
        'VALUES (?, ?, ?, ?, ?)',
        ['adjustment', first, owner.id, other, 250],
      );
      await db.execute(
        'UPDATE groups SET settlement_freeze_at = ?, settlement_snapshot_json = ? '
        'WHERE id = ?',
        [now.toIso8601String(), '{"balances":[{"balanceCents":250}]}', second],
      );
      for (final group in await importing.groupRepo.getAll()) {
        await expectLater(
          importing.groupRepo.update(group.copyWith(currencyCode: 'JPY')),
          throwsA(isA<GroupCurrencyHasHistory>()),
        );
      }
      expect(await importing.expenseRepo.getAll(), isEmpty);
      expect((await importing.groupRepo.getAll()).map((g) => g.currencyCode), [
        'USD',
        'USD',
      ]);
    },
  );

  test('Add Copies counts missing and failed ZIP receipts only when restoring media', () async {
    final id = await importing.groupRepo.create('Existing', 'USD');
    final group = (await importing.groupRepo.getAll()).single;
    final owner = (await importing.participantRepo.getByGroupId(id)).single;
    final docs = testDirectory;
    await File('${docs.path}/receipts').writeAsString('blocks receipt writes');
    final data = BackupData(
      groups: [group],
      participants: [owner],
      expenses: [
        Expense(
          id: 'receipts',
          groupId: id,
          payerParticipantId: owner.id,
          amountCents: 100,
          currencyCode: 'USD',
          title: 'Paid',
          date: now,
          createdAt: now,
          updatedAt: now,
          splitType: SplitType.equal,
          splitShares: {owner.id: 100},
          imagePaths: ['receipts/missing.jpg', 'receipts/blocked.jpg'],
        ),
      ],
      expenseTags: [],
    );
    final bytes = {
      'receipts/blocked.jpg': Uint8List.fromList([1, 2, 3]),
    };
    final full = await importing.importBackup(
      data: data,
      mode: BackupImportMode.addCopies,
      fromZip: true,
      zipReceipts: bytes,
      omittedReceipts: 1,
      restoreArchivedAt: true,
    );
    expect(full.succeededGroups, 1);
    expect(full.failedReceipts, 3);
    final recordsOnly = await importing.importBackup(
      data: data,
      mode: BackupImportMode.addCopies,
      fromZip: true,
      zipReceipts: bytes,
      omittedReceipts: 1,
      restoreReceipts: false,
      restoreArchivedAt: true,
    );
    expect(recordsOnly.failedReceipts, 0);
  });

  test(
    'large workspaces can export a list and reject unusable full backups',
    () async {
      for (var i = 0; i < 201; i++) {
        await importing.groupRepo.create('List $i', 'USD');
      }
      await expectLater(
        importing.exportMinimalJson(),
        throwsA(isA<BackupTooLargeException>()),
      );
      await expectLater(
        importing.exportFullZip(),
        throwsA(isA<BackupTooLargeException>()),
      );
      final group = (await importing.groupRepo.getAll()).first;
      final selected = await importing.exportMinimalJson(groupIds: {group.id});
      final preview = importing
          .parsePackageBytes(selected.bytes, fileName: selected.fileName)
          .preview!;
      expect(preview.data.groups.single.id, group.id);
      expect(preview.data.completeWorkspace, isFalse);
    },
  );
}

class _GroupReadWithConcurrentWrite extends PowerSyncGroupRepository {
  _GroupReadWithConcurrentWrite(PowerSyncDatabase db, this.onFirst) : super(db);
  final Future<void> Function(List<Group>) onFirst;
  bool _done = false;

  @override
  Future<List<Group>> getAll({bool includeArchived = false}) async {
    final result = await super.getAll(includeArchived: includeArchived);
    if (!_done) {
      _done = true;
      await onFirst(result);
    }
    return result;
  }
}
