part of 'powersync_repository.dart';

// =============================================================================
// PowerSync Expense Repository
// =============================================================================

class PowerSyncExpenseRepository
    implements IExpenseRepository, IExpenseBatchRepository {
  final PowerSyncDatabase _db;

  PowerSyncExpenseRepository(this._db);

  @override
  Future<List<Expense>> getAll() async {
    final rows = await localWriteContext(_db)
        .getAll('SELECT * FROM expenses ORDER BY date DESC');
    return rows.map(_expenseFromRow).toList();
  }

  @override
  Stream<List<Expense>> watchAll() {
    if (kIsWeb) {
      return _pollStream(getAll, fingerprint: _expensesListFp);
    }
    return _db
        .watch('SELECT * FROM expenses ORDER BY date DESC')
        .map((rows) => rows.map(_expenseFromRow).toList());
  }

  @override
  Future<List<Expense>> getByGroupId(String groupId) async {
    final rows = await localWriteContext(_db).getAll(
      'SELECT * FROM expenses WHERE group_id = ? ORDER BY date DESC',
      [groupId],
    );
    return rows.map(_expenseFromRow).toList();
  }

  @override
  Stream<List<Expense>> watchByGroupId(String groupId) {
    if (kIsWeb) {
      return _pollStream(
        () => getByGroupId(groupId),
        fingerprint: _expensesListFp,
      );
    }
    return _db
        .watch(
          'SELECT * FROM expenses WHERE group_id = ? ORDER BY date DESC',
          parameters: [groupId],
        )
        .map((rows) => rows.map(_expenseFromRow).toList());
  }

  @override
  Future<Expense?> getById(String id) async {
    final rows = await localWriteContext(_db)
        .getAll('SELECT * FROM expenses WHERE id = ?', [id]);
    if (rows.isEmpty) return null;
    return _expenseFromRow(rows.first);
  }

  @override
  Stream<Expense?> watchById(String id) {
    if (kIsWeb) {
      return _pollStream(() => getById(id), fingerprint: _expenseFp);
    }
    return _db
        .watch('SELECT * FROM expenses WHERE id = ?', parameters: [id])
        .map((rows) => rows.isEmpty ? null : _expenseFromRow(rows.first));
  }

  Future<void> _validateCurrency(SqliteReadContext tx, Expense expense) async {
    final group = await tx.getOptional(
      'SELECT currency_code FROM groups WHERE id = ?',
      [expense.groupId],
    );
    final current = (group?['currency_code'] as String?)?.trim().toUpperCase();
    final authored = expense.authoredGroupCurrency?.trim().toUpperCase();
    if (current == null ||
        (authored != null && authored != current) ||
        (current != expense.currencyCode.trim().toUpperCase() &&
            (expense.baseAmountCents ?? 0) <= 0)) {
      throw const GroupCurrencyHasHistory();
    }
  }

  @override
  Future<String> create(Expense expense) async {
    final title = expense.title.trim();
    if (title.isEmpty || title.length > 500) {
      throw ArgumentError(
        'Expense title must be 1–500 characters (got ${title.length})',
      );
    }
    if (expense.amountCents <= 0) {
      throw ArgumentError('Expense amount_cents must be positive');
    }
    if (expense.currencyCode.trim().length != 3) {
      throw ArgumentError('currency_code must be 3 characters');
    }
    final id = _uuid.v4();
    final now = _nowIso();
    final splitSharesJson = jsonEncode(expense.splitShares);
    final householdSplitSnapshotJson = expense.householdSplitSnapshotJson;
    final lineItemsJson = expense.lineItems != null
        ? jsonEncode(expense.lineItems!.map((e) => e.toJson()).toList())
        : null;

    final imagePaths =
        expense.imagePaths ??
        (expense.imagePath != null ? [expense.imagePath!] : null);
    final imagePath = imagePaths != null && imagePaths.isNotEmpty
        ? imagePaths.first
        : expense.imagePath;
    final imagePathsJson = imagePaths != null ? jsonEncode(imagePaths) : null;
    final data = <String, dynamic>{
      'id': id,
      'group_id': expense.groupId,
      'payer_participant_id': expense.payerParticipantId,
      'amount_cents': expense.amountCents,
      'currency_code': expense.currencyCode.trim().toUpperCase(),
      'exchange_rate': expense.exchangeRate,
      'base_amount_cents': expense.baseAmountCents,
      'title': title,
      'description': expense.description,
      'date': expense.date.toUtc().toIso8601String(),
      'split_type': expense.splitType.name,
      'split_shares_json': splitSharesJson,
      'household_split_snapshot_json': householdSplitSnapshotJson,
      'type': expense.transactionType.name,
      'to_participant_id': expense.toParticipantId,
      'tag': expense.tag,
      'line_items_json': lineItemsJson,
      'image_path': imagePath,
      'image_paths': imagePathsJson,
      'created_at': now,
      'updated_at': now,
    };

    await runLocalTransaction(_db, (tx) async {
      await _validateCurrency(tx, expense);
      await tx.execute(
        '''INSERT INTO expenses (id, group_id, payer_participant_id, amount_cents,
        currency_code, exchange_rate, base_amount_cents,
        title, description, date, split_type, split_shares_json,
        type, to_participant_id, tag, line_items_json, image_path, image_paths,
        household_split_snapshot_json, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        [
          id,
          expense.groupId,
          expense.payerParticipantId,
          expense.amountCents,
          data['currency_code'],
          expense.exchangeRate,
          expense.baseAmountCents,
          title,
          expense.description,
          expense.date.toUtc().toIso8601String(),
          expense.splitType.name,
          splitSharesJson,
          expense.transactionType.name,
          expense.toParticipantId,
          expense.tag,
          lineItemsJson,
          imagePath,
          imagePathsJson,
          householdSplitSnapshotJson,
          now,
          now,
        ],
      );
    });
    return id;
  }

  @override
  Future<void> update(Expense expense) async {
    final title = expense.title.trim();
    if (title.isEmpty || title.length > 500) {
      throw ArgumentError(
        'Expense title must be 1–500 characters (got ${title.length})',
      );
    }
    if (expense.amountCents <= 0) {
      throw ArgumentError('Expense amount_cents must be positive');
    }
    if (expense.currencyCode.trim().length != 3) {
      throw ArgumentError('currency_code must be 3 characters');
    }
    final now = _nowIso();
    final splitSharesJson = jsonEncode(expense.splitShares);
    final householdSplitSnapshotJson = expense.householdSplitSnapshotJson;
    final lineItemsJson = expense.lineItems != null
        ? jsonEncode(expense.lineItems!.map((e) => e.toJson()).toList())
        : null;
    final imagePaths =
        expense.imagePaths ??
        (expense.imagePath != null ? [expense.imagePath!] : null);
    final imagePath = imagePaths != null && imagePaths.isNotEmpty
        ? imagePaths.first
        : expense.imagePath;
    final imagePathsJson = imagePaths != null ? jsonEncode(imagePaths) : null;
    final currencyCode = expense.currencyCode.trim().toUpperCase();

    await runLocalTransaction(_db, (tx) async {
      await _validateCurrency(tx, expense);
      await tx.execute(
        '''UPDATE expenses SET
        title = ?, amount_cents = ?, currency_code = ?,
        exchange_rate = ?, base_amount_cents = ?,
        payer_participant_id = ?,
        description = ?, date = ?, split_type = ?, split_shares_json = ?,
        type = ?, to_participant_id = ?, tag = ?,
        line_items_json = ?, image_path = ?, image_paths = ?, household_split_snapshot_json = ?, updated_at = ?
      WHERE id = ?''',
        [
          title,
          expense.amountCents,
          currencyCode,
          expense.exchangeRate,
          expense.baseAmountCents,
          expense.payerParticipantId,
          expense.description,
          expense.date.toUtc().toIso8601String(),
          expense.splitType.name,
          splitSharesJson,
          expense.transactionType.name,
          expense.toParticipantId,
          expense.tag,
          lineItemsJson,
          imagePath,
          imagePathsJson,
          householdSplitSnapshotJson,
          now,
          expense.id,
        ],
      );
    });
  }

  @override
  Future<void> commitBatch(List<ExpenseBatchChange> changes) async {
    if (changes.isEmpty) return;
    final batch = List<ExpenseBatchChange>.of(changes);
    final groupId = batch.first.before.groupId;
    final deleting = batch.first.after == null;
    final ids = <String>{};
    await runLocalTransaction(_db, (tx) async {
      final groupRow = await tx.getOptional(
        'SELECT * FROM groups WHERE id = ?',
        [groupId],
      );
      if (groupRow == null ||
          !canBatchChangeExpenses(_groupFromRow(groupRow), GroupRole.owner)) {
        throw const ExpenseBatchAccessDenied();
      }
      for (final (:before, :after) in batch) {
        if (before.groupId != groupId ||
            !ids.add(before.id) ||
            before.transactionType != TransactionType.expense ||
            (after == null) != deleting ||
            (after != null &&
                (after.id != before.id || after.groupId != groupId))) {
          throw ArgumentError('Invalid expense batch');
        }
        final row = await tx.getOptional(
          'SELECT * FROM expenses WHERE id = ? AND group_id = ?',
          [before.id, groupId],
        );
        final current = row == null ? null : _expenseFromRow(row);
        if (current == null ||
            !current.updatedAt.isAtSameMomentAs(before.updatedAt) ||
            current.title != before.title ||
            current.amountCents != before.amountCents ||
            current.currencyCode != before.currencyCode ||
            current.baseAmountCents != before.baseAmountCents ||
            current.transactionType != before.transactionType ||
            current.tag != before.tag ||
            current.payerParticipantId != before.payerParticipantId ||
            current.description != before.description ||
            !current.date.isAtSameMomentAs(before.date) ||
            !listEquals(
              current.effectiveImageUrls,
              before.effectiveImageUrls,
            )) {
          throw ExpenseBatchConflict(before);
        }
        if (after == null) {
          await tx.execute('DELETE FROM expenses WHERE id = ?', [before.id]);
          continue;
        }
        final title = after.title.trim();
        if (title.isEmpty || title.length > 500) {
          throw ArgumentError('Expense title must be 1–500 characters');
        }
        if (after.payerParticipantId != before.payerParticipantId) {
          final payer = await tx.getOptional(
            'SELECT * FROM participants WHERE id = ? AND group_id = ? AND left_at IS NULL',
            [after.payerParticipantId, groupId],
          );
          if (payer == null) {
            throw const ExpenseBatchAccessDenied();
          }
        }
        await tx.execute(
          'UPDATE expenses SET title = ?, tag = ?, description = ?, date = ?, '
          'payer_participant_id = ?, updated_at = ? WHERE id = ?',
          [
            title,
            after.tag,
            after.description,
            after.date.toUtc().toIso8601String(),
            after.payerParticipantId,
            _nowIso(),
            before.id,
          ],
        );
      }
    });
  }

  @override
  Future<void> delete(String id) async {
    await localWriteContext(_db)
        .execute('DELETE FROM expenses WHERE id = ?', [id]);
  }
}
