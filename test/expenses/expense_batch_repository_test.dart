import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/database/powersync_schema.dart' as ps;
import 'package:hisab/core/repository/expense_batch_repository.dart';
import 'package:hisab/core/repository/powersync_repository.dart';
import 'package:hisab/domain/domain.dart';
import 'package:powersync/powersync.dart';

void main() {
  test(
    'a local batch rolls back on a changed row, then edits and deletes',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'hisab-local-expense-batch',
      );
      final db = PowerSyncDatabase(schema: ps.schema, path: '${dir.path}/db');
      await db.initialize();
      addTearDown(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
      final group = await PowerSyncGroupRepository(db).create('Trip', 'SAR');
      final payer = await PowerSyncParticipantRepository(db)
          .create(group, 'Sam', 0);
      final repository = PowerSyncExpenseRepository(db);
      final time = DateTime(2026, 12, 13, 9, 30);
      final entry = Expense(
        id: '',
        groupId: group,
        payerParticipantId: payer,
        title: 'Train',
        date: time,
        createdAt: time,
        updatedAt: time,
        amountCents: 5000,
        currencyCode: 'JPY',
        baseAmountCents: 12000,
        exchangeRate: 5000 / 120,
        splitType: SplitType.equal,
        splitShares: {payer: 5000},
      );
      final a = await repository.create(entry);
      final b = await repository.create(entry.copyWith(title: 'Ferry'));
      final first = (await repository.getById(a))!;
      final second = (await repository.getById(b))!;
      await repository.update(second.copyWith(title: 'Ferry 2'));
      await expectLater(
        repository.commitBatch([
          (before: first, after: first.copyWith(tag: 'transport')),
          (before: second, after: second.copyWith(tag: 'transport')),
        ]),
        throwsA(isA<ExpenseBatchConflict>()),
      );
      expect((await repository.getById(a))!.tag, isNull);
      final latest = (await repository.getById(b))!;
      await repository.commitBatch([
        for (final expense in [first, latest])
          (before: expense, after: expense.copyWith(tag: 'transport')),
      ]);
      final after = await repository.getByGroupId(group);
      expect(after.map((expense) => expense.tag), everyElement('transport'));
      expect(
        after.map((expense) => expense.baseAmountCents),
        everyElement(12000),
      );
      await repository.commitBatch([
        for (final expense in after) (before: expense, after: null),
      ]);
      expect(await repository.getByGroupId(group), isEmpty);
    },
  );
}
