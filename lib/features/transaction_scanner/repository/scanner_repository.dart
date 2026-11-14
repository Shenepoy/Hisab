import 'package:powersync/powersync.dart';
import 'package:uuid/uuid.dart';

import '../domain/draft_transaction.dart';
import '../domain/field_span.dart';
import '../domain/scanner_category_rule.dart';
import '../domain/scanner_filter_rule.dart';
import '../domain/scanner_notification_log.dart';
import '../domain/scanner_pattern.dart';
import '../domain/sender_rule.dart';
import 'scanner_row_mappers.dart';

const _uuid = Uuid();

const _ignoredOutcomesSql =
    "('dismissed','ignored_otp','ignored_no_amount','ignored_duplicate','ignored_filter','ignored_error')";

/// Local-only repository for the transaction scanner feature.
class ScannerRepository {
  final PowerSyncDatabase db;

  ScannerRepository(this.db);

  // ── One-shot local migrations ──

  /// Copies the legacy `personal_group_id` destination into `target_group_id`
  /// for rows written by older builds. Safe to run on every start.
  Future<void> migrateLegacyDestinationColumn() async {
    await db.execute('''UPDATE draft_transactions
         SET target_group_id = personal_group_id
         WHERE target_group_id IS NULL AND personal_group_id IS NOT NULL''');
  }

  /// Removes seeded built-in patterns. Matching is handled by the generic
  /// parser, so these rows only shadowed user templates in the UI.
  Future<void> deleteBuiltInPatterns() async {
    await db.execute('DELETE FROM scanner_patterns WHERE is_built_in = 1');
  }

  // ── Draft Transactions ──

  DraftTransaction _rowToDraft(Map<String, dynamic> row) =>
      draftTransactionFromRow(row);

  Future<List<DraftTransaction>> getPendingDrafts({
    int? limit,
    int offset = 0,
  }) async {
    final args = <Object?>[];
    var sql =
        "SELECT * FROM draft_transactions WHERE status = 'pending' ORDER BY captured_at DESC";
    if (limit != null) {
      sql += ' LIMIT ? OFFSET ?';
      args.addAll([limit, offset]);
    }
    final rows = await db.getAll(sql, args);
    return rows.map(_rowToDraft).toList();
  }

  /// Pending drafts whose destination is [groupId]. When [includeUnrouted] is
  /// true, drafts with no destination are included so the caller can apply
  /// the fallback group.
  Future<List<DraftTransaction>> getPendingDraftsForGroup(
    String groupId, {
    bool includeUnrouted = false,
    int? limit,
    int offset = 0,
  }) async {
    final args = <Object?>[groupId];
    var where = "status = 'pending' AND (target_group_id = ?";
    if (includeUnrouted) {
      where += " OR target_group_id IS NULL OR target_group_id = ''";
    }
    where += ')';
    var sql =
        'SELECT * FROM draft_transactions WHERE $where ORDER BY captured_at DESC';
    if (limit != null) {
      sql += ' LIMIT ? OFFSET ?';
      args.addAll([limit, offset]);
    }
    final rows = await db.getAll(sql, args);
    return rows.map(_rowToDraft).toList();
  }

  Future<List<DraftTransaction>> getRecentDrafts({int limit = 200}) async {
    final rows = await db.getAll(
      'SELECT * FROM draft_transactions ORDER BY captured_at DESC LIMIT ?',
      [limit],
    );
    return rows.map(_rowToDraft).toList();
  }

  /// Recent drafts from one sender, used by the duplicate detector so the
  /// window is not diluted by unrelated senders.
  Future<List<DraftTransaction>> getRecentDraftsForSender(
    String senderPackage, {
    int limit = 50,
  }) async {
    final rows = await db.getAll(
      'SELECT * FROM draft_transactions WHERE sender_package = ? ORDER BY captured_at DESC LIMIT ?',
      [senderPackage, limit],
    );
    return rows.map(_rowToDraft).toList();
  }

  Future<DraftTransaction?> getDraftById(String id) async {
    final row = await db.getOptional(
      'SELECT * FROM draft_transactions WHERE id = ?',
      [id],
    );
    if (row == null) return null;
    return _rowToDraft(row);
  }

  Stream<List<T>> _watchRows<T>(
    String sql,
    List<Object?> args,
    T Function(Map<String, dynamic>) map,
  ) {
    return db
        .watch(sql, parameters: args)
        .map((rows) => rows.map(map).toList());
  }

  Stream<List<DraftTransaction>> watchPendingDrafts({
    int? limit,
    int offset = 0,
  }) {
    final args = <Object?>[];
    var sql =
        "SELECT * FROM draft_transactions WHERE status = 'pending' ORDER BY captured_at DESC";
    if (limit != null) {
      sql += ' LIMIT ? OFFSET ?';
      args.addAll([limit, offset]);
    }
    return _watchRows(sql, args, _rowToDraft);
  }

  Stream<List<DraftTransaction>> watchPendingDraftsForGroup(
    String groupId, {
    bool includeUnrouted = false,
    int? limit,
    int offset = 0,
  }) {
    final args = <Object?>[groupId];
    var where = "status = 'pending' AND (target_group_id = ?";
    if (includeUnrouted) {
      where += " OR target_group_id IS NULL OR target_group_id = ''";
    }
    where += ')';
    var sql =
        'SELECT * FROM draft_transactions WHERE $where ORDER BY captured_at DESC';
    if (limit != null) {
      sql += ' LIMIT ? OFFSET ?';
      args.addAll([limit, offset]);
    }
    return _watchRows(sql, args, _rowToDraft);
  }

  Stream<DraftTransaction?> watchDraftById(String id) {
    return db
        .watch(
          'SELECT * FROM draft_transactions WHERE id = ?',
          parameters: [id],
        )
        .map((rows) => rows.isEmpty ? null : _rowToDraft(rows.first));
  }

  Stream<int> watchPendingCount() {
    return db
        .watch(
          "SELECT COUNT(*) as cnt FROM draft_transactions WHERE status = 'pending'",
        )
        .map((rows) => (rows.first['cnt'] as num).toInt());
  }

  Stream<Map<String, int>> watchPendingCountByGroup() {
    return db
        .watch(
          "SELECT target_group_id, COUNT(*) as cnt FROM draft_transactions WHERE status = 'pending' GROUP BY target_group_id",
        )
        .map((rows) {
          final out = <String, int>{};
          for (final row in rows) {
            final id = (row['target_group_id'] as String?) ?? '';
            out[id] = (out[id] ?? 0) + (row['cnt'] as num).toInt();
          }
          return out;
        });
  }

  Future<int> getPendingCount() async {
    final result = await db.get(
      "SELECT COUNT(*) as cnt FROM draft_transactions WHERE status = 'pending'",
    );
    return (result['cnt'] as num).toInt();
  }

  Future<Map<String, int>> getPendingCountByGroup() async {
    final rows = await db.getAll(
      "SELECT target_group_id, COUNT(*) as cnt FROM draft_transactions WHERE status = 'pending' GROUP BY target_group_id",
    );
    final out = <String, int>{};
    for (final row in rows) {
      final id = (row['target_group_id'] as String?) ?? '';
      out[id] = (out[id] ?? 0) + (row['cnt'] as num).toInt();
    }
    return out;
  }

  Future<DraftTransaction> insertDraft(DraftTransaction draft) async {
    final id = draft.id.isEmpty ? _uuid.v4() : draft.id;
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''INSERT INTO draft_transactions
         (id, personal_group_id, target_group_id, amount_cents, currency_code,
          converted_amount_cents, converted_currency_code, conversion_rate,
          fee_amount_cents, fee_currency_code, intent, card_last_four,
          merchant_name, merchant_category, place_name, field_spans_json,
          transaction_date, captured_at,
          latitude, longitude, location_address, raw_notification_text,
          sender_package,
          sender_title, status, matched_pattern_id, confidence,
          created_expense_id, created_at, updated_at)
         VALUES (
           ?, ?, ?, ?, ?, ?, ?, ?,
           ?, ?, ?, ?, ?, ?, ?,
           ?, ?, ?, ?, ?, ?, ?,
           ?, ?, ?, ?, ?, ?, ?, ?
         )''',
      [
        id,
        draft.targetGroupId,
        draft.targetGroupId,
        draft.amountCents,
        draft.currencyCode,
        draft.convertedAmountCents,
        draft.convertedCurrencyCode,
        draft.conversionRate,
        draft.feeAmountCents,
        draft.feeCurrencyCode,
        draft.intent.storageName,
        draft.cardLastFour,
        draft.merchantName,
        draft.merchantCategory,
        draft.placeName,
        FieldSpan.encode(draft.fieldSpans),
        draft.transactionDate.toIso8601String(),
        draft.capturedAt.toIso8601String(),
        draft.latitude,
        draft.longitude,
        draft.locationAddress,
        draft.rawNotificationText,
        draft.senderPackage,
        draft.senderTitle,
        draft.status.name,
        draft.matchedPatternId,
        draft.confidence,
        draft.createdExpenseId,
        now,
        now,
      ],
    );
    return draft.copyWith(
      id: id,
      createdAt: DateTime.parse(now),
      updatedAt: DateTime.parse(now),
    );
  }

  Future<void> updateDraft(DraftTransaction draft) async {
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''UPDATE draft_transactions
         SET personal_group_id = ?, target_group_id = ?, amount_cents = ?,
             currency_code = ?,
             converted_amount_cents = ?, converted_currency_code = ?,
             conversion_rate = ?, fee_amount_cents = ?, fee_currency_code = ?,
             intent = ?,
             card_last_four = ?, merchant_name = ?, merchant_category = ?,
             place_name = ?, field_spans_json = ?, transaction_date = ?,
             latitude = ?, longitude = ?, location_address = ?,
             status = ?, confidence = ?, updated_at = ?
         WHERE id = ?''',
      [
        draft.targetGroupId,
        draft.targetGroupId,
        draft.amountCents,
        draft.currencyCode,
        draft.convertedAmountCents,
        draft.convertedCurrencyCode,
        draft.conversionRate,
        draft.feeAmountCents,
        draft.feeCurrencyCode,
        draft.intent.storageName,
        draft.cardLastFour,
        draft.merchantName,
        draft.merchantCategory,
        draft.placeName,
        FieldSpan.encode(draft.fieldSpans),
        draft.transactionDate.toIso8601String(),
        draft.latitude,
        draft.longitude,
        draft.locationAddress,
        draft.status.name,
        draft.confidence,
        now,
        draft.id,
      ],
    );
  }

  /// Applies deferred AI enrichment to a draft that is still pending. Returns
  /// false when the draft was already reviewed and nothing was written.
  Future<bool> updateDraftEnrichmentIfPending(DraftTransaction draft) async {
    final current = await db.getOptional(
      'SELECT status FROM draft_transactions WHERE id = ?',
      [draft.id],
    );
    if (current == null || current['status'] != DraftStatus.pending.name) {
      return false;
    }
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''UPDATE draft_transactions
         SET merchant_name = ?, merchant_category = ?, place_name = ?,
             intent = ?, currency_code = ?, transaction_date = ?,
             confidence = ?, updated_at = ?
         WHERE id = ? AND status = 'pending' ''',
      [
        draft.merchantName,
        draft.merchantCategory,
        draft.placeName,
        draft.intent.storageName,
        draft.currencyCode,
        draft.transactionDate.toIso8601String(),
        draft.confidence,
        now,
        draft.id,
      ],
    );
    return true;
  }

  Future<void> updateDraftStatus(
    String id,
    DraftStatus status, {
    String? createdExpenseId,
  }) async {
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''UPDATE draft_transactions
         SET status = ?, created_expense_id = COALESCE(?, created_expense_id), updated_at = ?
         WHERE id = ?''',
      [status.name, createdExpenseId, now, id],
    );
  }

  Future<void> deleteDraft(String id) async {
    await db.execute('DELETE FROM draft_transactions WHERE id = ?', [id]);
  }

  Future<void> deleteOldDismissed({int retentionDays = 90}) async {
    final cutoff = DateTime.now()
        .subtract(Duration(days: retentionDays))
        .toIso8601String();
    await db.execute(
      "DELETE FROM draft_transactions WHERE status IN ('dismissed', 'duplicate') AND updated_at < ?",
      [cutoff],
    );
    await db.execute(
      'DELETE FROM scanner_notification_log WHERE updated_at < ?',
      [cutoff],
    );
  }

  // ── Sender Rules ──

  SenderRule _rowToRule(Map<String, dynamic> row) => senderRuleFromRow(row);

  Future<List<SenderRule>> getSenderRules() async {
    final rows = await db.getAll(
      'SELECT * FROM scanner_sender_rules ORDER BY match_count DESC',
    );
    return rows.map(_rowToRule).toList();
  }

  Future<List<SenderRule>> getEnabledSenderRules() async {
    final rows = await db.getAll(
      'SELECT * FROM scanner_sender_rules WHERE enabled = 1',
    );
    return rows.map(_rowToRule).toList();
  }

  Future<SenderRule?> getSenderRuleByPackage(String packageName) async {
    final row = await db.getOptional(
      'SELECT * FROM scanner_sender_rules WHERE package_name = ? LIMIT 1',
      [packageName],
    );
    if (row == null) return null;
    return _rowToRule(row);
  }

  Stream<List<SenderRule>> watchSenderRules() {
    return _watchRows(
      'SELECT * FROM scanner_sender_rules ORDER BY match_count DESC',
      const [],
      _rowToRule,
    );
  }

  Stream<SenderRule?> watchSenderRuleByPackage(String packageName) {
    return db
        .watch(
          'SELECT * FROM scanner_sender_rules WHERE package_name = ? LIMIT 1',
          parameters: [packageName],
        )
        .map((rows) => rows.isEmpty ? null : _rowToRule(rows.first));
  }

  Future<void> upsertSenderRule(SenderRule rule) async {
    final existing = await db.getOptional(
      'SELECT * FROM scanner_sender_rules WHERE package_name = ? LIMIT 1',
      [rule.packageName],
    );
    final id = existing != null
        ? existing['id'] as String
        : (rule.id.isEmpty ? _uuid.v4() : rule.id);
    final createdAt = existing != null
        ? existing['created_at']
        : rule.createdAt.toIso8601String();
    final existingCount = (existing?['match_count'] as num?)?.toInt() ?? 0;
    final matchCount = rule.matchCount > existingCount
        ? rule.matchCount
        : existingCount;
    final label = rule.senderLabel ?? existing?['sender_label'] as String?;
    final targetGroupId =
        rule.targetGroupId ?? existing?['target_group_id'] as String?;
    if (existing != null) {
      await db.execute(
        'DELETE FROM scanner_sender_rules WHERE package_name = ? AND id != ?',
        [rule.packageName, id],
      );
    }
    await db.execute(
      '''INSERT OR REPLACE INTO scanner_sender_rules
         (id, package_name, sender_label, sender_number, target_group_id,
          default_intent, filter_mode, notes, enabled, match_count, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        id,
        rule.packageName,
        label,
        rule.senderNumber ?? existing?['sender_number'],
        targetGroupId,
        rule.defaultIntent?.storageName,
        rule.filterMode.storageName,
        rule.notes,
        rule.enabled ? 1 : 0,
        matchCount,
        createdAt,
      ],
    );
  }

  /// Replaces the full rule row, including cleared optional fields.
  Future<void> updateSenderRule(SenderRule rule) async {
    await db.execute(
      '''UPDATE scanner_sender_rules
         SET sender_label = ?, sender_number = ?, target_group_id = ?,
             default_intent = ?, filter_mode = ?, notes = ?, enabled = ?
         WHERE id = ?''',
      [
        rule.senderLabel,
        rule.senderNumber,
        rule.targetGroupId,
        rule.defaultIntent?.storageName,
        rule.filterMode.storageName,
        rule.notes,
        rule.enabled ? 1 : 0,
        rule.id,
      ],
    );
  }

  Future<void> deleteSenderRule(String id) async {
    await db.execute('DELETE FROM scanner_sender_rules WHERE id = ?', [id]);
  }

  Future<void> incrementSenderMatchCount(String packageName) async {
    await db.execute(
      'UPDATE scanner_sender_rules SET match_count = match_count + 1 WHERE package_name = ?',
      [packageName],
    );
  }

  // ── Filter rules (block / allow words) ──

  ScannerFilterRule _rowToFilterRule(Map<String, dynamic> row) =>
      scannerFilterRuleFromRow(row);

  Future<List<ScannerFilterRule>> getFilterRules({String? packageName}) async {
    final args = <Object?>[];
    var where = '';
    if (packageName != null && packageName.isNotEmpty) {
      where = 'WHERE sender_package = ?';
      args.add(packageName);
    }
    final rows = await db.getAll(
      'SELECT * FROM scanner_block_rules $where ORDER BY match_count DESC, created_at DESC',
      args,
    );
    return rows.map(_rowToFilterRule).toList();
  }

  Future<List<ScannerFilterRule>> getEnabledFilterRules() async {
    final rows = await db.getAll(
      'SELECT * FROM scanner_block_rules WHERE enabled = 1',
    );
    return rows.map(_rowToFilterRule).toList();
  }

  Stream<List<ScannerFilterRule>> watchFilterRules({String? packageName}) {
    final args = <Object?>[];
    var where = '';
    if (packageName != null && packageName.isNotEmpty) {
      where = 'WHERE sender_package = ?';
      args.add(packageName);
    }
    return _watchRows(
      'SELECT * FROM scanner_block_rules $where ORDER BY match_count DESC, created_at DESC',
      args,
      _rowToFilterRule,
    );
  }

  Future<void> upsertFilterRule(ScannerFilterRule rule) async {
    final word = rule.word?.trim().isEmpty == true ? null : rule.word?.trim();
    final existing = await db.getOptional(
      '''SELECT * FROM scanner_block_rules
         WHERE sender_package = ? AND COALESCE(word, '') = COALESCE(?, '')
           AND COALESCE(kind, 'block') = ?
         LIMIT 1''',
      [rule.senderPackage, word, rule.kind.storageName],
    );
    final id = existing != null
        ? existing['id'] as String
        : (rule.id.isEmpty ? _uuid.v4() : rule.id);
    final createdAt =
        existing?['created_at'] ?? rule.createdAt.toIso8601String();
    final existingCount = (existing?['match_count'] as num?)?.toInt() ?? 0;
    final matchCount = rule.matchCount > existingCount
        ? rule.matchCount
        : existingCount;
    if (existing != null) {
      await db.execute(
        '''DELETE FROM scanner_block_rules
           WHERE sender_package = ? AND COALESCE(word, '') = COALESCE(?, '')
             AND COALESCE(kind, 'block') = ? AND id != ?''',
        [rule.senderPackage, word, rule.kind.storageName, id],
      );
    }
    await db.execute(
      '''INSERT OR REPLACE INTO scanner_block_rules
         (id, sender_package, word, kind, is_regex, enabled, match_count, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        id,
        rule.senderPackage,
        word,
        rule.kind.storageName,
        rule.isRegex ? 1 : 0,
        rule.enabled ? 1 : 0,
        matchCount,
        createdAt,
      ],
    );
  }

  Future<void> deleteFilterRule(String id) async {
    await db.execute('DELETE FROM scanner_block_rules WHERE id = ?', [id]);
  }

  Future<void> incrementFilterRuleMatchCount(String id) async {
    await db.execute(
      'UPDATE scanner_block_rules SET match_count = match_count + 1 WHERE id = ?',
      [id],
    );
  }

  // ── Scanner Patterns ──

  ScannerPattern _rowToPattern(Map<String, dynamic> row) =>
      scannerPatternFromRow(row);

  Future<List<ScannerPattern>> getPatterns({String? senderPackage}) async {
    final args = <Object?>[];
    var where = '';
    if (senderPackage != null && senderPackage.isNotEmpty) {
      where =
          "WHERE sender_match = ? OR sender_match = '*' OR sender_match = ''";
      args.add(senderPackage);
    }
    final rows = await db.getAll(
      'SELECT * FROM scanner_patterns $where ORDER BY success_count DESC',
      args,
    );
    return rows.map(_rowToPattern).toList();
  }

  Future<List<ScannerPattern>> getEnabledPatterns() async {
    final rows = await db.getAll(
      'SELECT * FROM scanner_patterns WHERE enabled = 1',
    );
    return rows.map(_rowToPattern).toList();
  }

  Future<ScannerPattern?> getPatternById(String id) async {
    final row = await db.getOptional(
      'SELECT * FROM scanner_patterns WHERE id = ?',
      [id],
    );
    if (row == null) return null;
    return _rowToPattern(row);
  }

  Stream<List<ScannerPattern>> watchPatterns({String? senderPackage}) {
    final args = <Object?>[];
    var where = '';
    if (senderPackage != null && senderPackage.isNotEmpty) {
      where =
          "WHERE sender_match = ? OR sender_match = '*' OR sender_match = ''";
      args.add(senderPackage);
    }
    return _watchRows(
      'SELECT * FROM scanner_patterns $where ORDER BY success_count DESC',
      args,
      _rowToPattern,
    );
  }

  Stream<ScannerPattern?> watchPatternById(String id) {
    return db
        .watch('SELECT * FROM scanner_patterns WHERE id = ?', parameters: [id])
        .map((rows) => rows.isEmpty ? null : _rowToPattern(rows.first));
  }

  Future<void> upsertPattern(ScannerPattern pattern) async {
    final id = pattern.id.isEmpty ? _uuid.v4() : pattern.id;
    await db.execute(
      '''INSERT OR REPLACE INTO scanner_patterns
         (id, name, sender_match, amount_regex, currency_regex, card_regex,
          merchant_regex, date_regex, date_format, sample_text, intent,
          is_built_in, enabled, success_count, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        id,
        pattern.name,
        pattern.senderMatch,
        pattern.amountRegex,
        pattern.currencyRegex,
        pattern.cardRegex,
        pattern.merchantRegex,
        pattern.dateRegex,
        pattern.dateFormat,
        pattern.sampleText,
        pattern.intent.storageName,
        pattern.isBuiltIn ? 1 : 0,
        pattern.enabled ? 1 : 0,
        pattern.successCount,
        pattern.createdAt.toIso8601String(),
      ],
    );
  }

  Future<void> deletePattern(String id) async {
    await db.execute('DELETE FROM scanner_patterns WHERE id = ?', [id]);
  }

  Future<void> incrementPatternSuccess(String id) async {
    await db.execute(
      'UPDATE scanner_patterns SET success_count = success_count + 1 WHERE id = ?',
      [id],
    );
  }

  // ── Category rules ──

  Future<List<ScannerCategoryRule>> getCategoryRules() async {
    final rows = await db.getAll(
      'SELECT * FROM scanner_category_rules ORDER BY hit_count DESC',
    );
    return rows.map(categoryRuleFromRow).toList();
  }

  Stream<List<ScannerCategoryRule>> watchCategoryRules() {
    return _watchRows(
      'SELECT * FROM scanner_category_rules ORDER BY hit_count DESC',
      const [],
      categoryRuleFromRow,
    );
  }

  Future<void> upsertCategoryRule(ScannerCategoryRule rule) async {
    final id = rule.id.isEmpty ? _uuid.v4() : rule.id;
    await db.execute(
      '''INSERT OR REPLACE INTO scanner_category_rules
         (id, merchant_pattern, category_id, source, hit_count, created_at)
         VALUES (?, ?, ?, ?, ?, ?)''',
      [
        id,
        rule.merchantPattern,
        rule.categoryId,
        rule.source.name,
        rule.hitCount,
        rule.createdAt.toIso8601String(),
      ],
    );
  }

  Future<void> incrementCategoryHit(String id) async {
    await db.execute(
      'UPDATE scanner_category_rules SET hit_count = hit_count + 1 WHERE id = ?',
      [id],
    );
  }

  // ── Notification log ──

  Future<List<ScannerNotificationLog>> getNotificationLog({
    String? packageName,
    ScannerLogOutcome? outcome,
    int limit = 200,
    int offset = 0,
  }) async {
    final clauses = <String>[];
    final args = <Object?>[];
    if (packageName != null && packageName.isNotEmpty) {
      clauses.add('sender_package = ?');
      args.add(packageName);
    }
    if (outcome != null) {
      clauses.add('outcome = ?');
      args.add(outcome.storageName);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    args.addAll([limit, offset]);
    final rows = await db.getAll(
      'SELECT * FROM scanner_notification_log $where ORDER BY captured_at DESC LIMIT ? OFFSET ?',
      args,
    );
    return rows.map(notificationLogFromRow).toList();
  }

  Future<ScannerNotificationLog?> getNotificationLogById(String id) async {
    final row = await db.getOptional(
      'SELECT * FROM scanner_notification_log WHERE id = ?',
      [id],
    );
    if (row == null) return null;
    return notificationLogFromRow(row);
  }

  Stream<List<ScannerNotificationLog>> watchNotificationLog({
    String? packageName,
    ScannerLogOutcome? outcome,
    int limit = 200,
    int offset = 0,
  }) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (packageName != null && packageName.isNotEmpty) {
      clauses.add('sender_package = ?');
      args.add(packageName);
    }
    if (outcome != null) {
      clauses.add('outcome = ?');
      args.add(outcome.storageName);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    args.addAll([limit, offset]);
    return _watchRows(
      'SELECT * FROM scanner_notification_log $where ORDER BY captured_at DESC LIMIT ? OFFSET ?',
      args,
      notificationLogFromRow,
    );
  }

  Stream<ScannerNotificationLog?> watchNotificationLogById(String id) {
    return db
        .watch(
          'SELECT * FROM scanner_notification_log WHERE id = ?',
          parameters: [id],
        )
        .map(
          (rows) => rows.isEmpty ? null : notificationLogFromRow(rows.first),
        );
  }

  Stream<List<ScannerNotificationLog>> watchIgnoredLogs({
    String? packageName,
    int limit = 200,
    int offset = 0,
  }) {
    final args = <Object?>[];
    var where = 'WHERE outcome IN $_ignoredOutcomesSql';
    if (packageName != null && packageName.isNotEmpty) {
      where += ' AND sender_package = ?';
      args.add(packageName);
    }
    args.addAll([limit, offset]);
    return _watchRows(
      'SELECT * FROM scanner_notification_log $where ORDER BY captured_at DESC LIMIT ? OFFSET ?',
      args,
      notificationLogFromRow,
    );
  }

  Stream<({int added, int ignored, int pending})> watchLogSummary({
    Duration window = const Duration(hours: 24),
  }) {
    return db
        .watch('SELECT id FROM scanner_notification_log')
        .asyncMap((_) => getLogSummary(window: window));
  }

  Future<List<ScannerNotificationLog>> getIgnoredLogs({
    String? packageName,
    int limit = 200,
    int offset = 0,
  }) async {
    final args = <Object?>[];
    var where = 'WHERE outcome IN $_ignoredOutcomesSql';
    if (packageName != null && packageName.isNotEmpty) {
      where += ' AND sender_package = ?';
      args.add(packageName);
    }
    args.addAll([limit, offset]);
    final rows = await db.getAll(
      'SELECT * FROM scanner_notification_log $where ORDER BY captured_at DESC LIMIT ? OFFSET ?',
      args,
    );
    return rows.map(notificationLogFromRow).toList();
  }

  Future<({int added, int ignored, int pending})> getLogSummary({
    Duration window = const Duration(hours: 24),
  }) async {
    final cutoff = DateTime.now().subtract(window).toIso8601String();
    final rows = await db.getAll(
      'SELECT outcome, COUNT(*) as cnt FROM scanner_notification_log WHERE captured_at >= ? GROUP BY outcome',
      [cutoff],
    );
    var added = 0;
    var ignored = 0;
    var pending = 0;
    for (final row in rows) {
      final outcome = ScannerLogOutcome.fromString(row['outcome'] as String);
      final count = (row['cnt'] as num).toInt();
      if (outcome == ScannerLogOutcome.added) {
        added += count;
      } else if (outcome == ScannerLogOutcome.pending) {
        pending += count;
      } else if (outcome.isIgnored) {
        ignored += count;
      }
    }
    return (added: added, ignored: ignored, pending: pending);
  }

  Future<bool> hasNotificationLog({
    required String senderPackage,
    required DateTime postedAt,
    required String rawText,
  }) async {
    final row = await db.getOptional(
      '''SELECT id FROM scanner_notification_log
         WHERE sender_package = ? AND posted_at = ? AND raw_text = ?
         LIMIT 1''',
      [senderPackage, postedAt.toIso8601String(), rawText],
    );
    return row != null;
  }

  /// Inserts a log row unless an identical capture already exists. Returns
  /// null when the row was a duplicate, so callers cannot double-log a
  /// notification that two overlapping flushes both pulled.
  Future<ScannerNotificationLog?> insertLogIfAbsent(
    ScannerNotificationLog log,
  ) async {
    final exists = await hasNotificationLog(
      senderPackage: log.senderPackage,
      postedAt: log.postedAt,
      rawText: log.rawText,
    );
    if (exists) return null;
    return insertLog(log);
  }

  Future<ScannerNotificationLog> insertLog(ScannerNotificationLog log) async {
    final id = log.id.isEmpty ? _uuid.v4() : log.id;
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''INSERT INTO scanner_notification_log
         (id, sender_package, sender_title, raw_text, posted_at, captured_at,
          outcome, reason, amount_cents, currency_code, converted_amount_cents,
          converted_currency_code, conversion_rate, fee_amount_cents,
          fee_currency_code, merchant_name, place_name,
          latitude, longitude, location_address,
          draft_id, created_expense_id, target_group_id, created_at, updated_at)
         VALUES (
           ?, ?, ?, ?, ?, ?, ?,
           ?, ?, ?, ?, ?, ?, ?,
           ?, ?, ?, ?, ?, ?, ?, ?, ?,
           ?, ?
         )''',
      [
        id,
        log.senderPackage,
        log.senderTitle,
        log.rawText,
        log.postedAt.toIso8601String(),
        log.capturedAt.toIso8601String(),
        log.outcome.storageName,
        log.reason,
        log.amountCents,
        log.currencyCode,
        log.convertedAmountCents,
        log.convertedCurrencyCode,
        log.conversionRate,
        log.feeAmountCents,
        log.feeCurrencyCode,
        log.merchantName,
        log.placeName,
        log.latitude,
        log.longitude,
        log.locationAddress,
        log.draftId,
        log.createdExpenseId,
        log.targetGroupId,
        now,
        now,
      ],
    );
    return log.copyWith(id: id, updatedAt: DateTime.parse(now));
  }

  Future<void> updateLog(ScannerNotificationLog log) async {
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''UPDATE scanner_notification_log
         SET outcome = ?, reason = ?, draft_id = ?, created_expense_id = ?,
             target_group_id = ?, updated_at = ?
         WHERE id = ?''',
      [
        log.outcome.storageName,
        log.reason,
        log.draftId,
        log.createdExpenseId,
        log.targetGroupId,
        now,
        log.id,
      ],
    );
  }

  Future<void> updateLogOutcomeForDraft(
    String draftId,
    ScannerLogOutcome outcome, {
    String? createdExpenseId,
    String? targetGroupId,
  }) async {
    final now = DateTime.now().toIso8601String();
    await db.execute(
      '''UPDATE scanner_notification_log
         SET outcome = ?, created_expense_id = COALESCE(?, created_expense_id),
             target_group_id = COALESCE(?, target_group_id), updated_at = ?
         WHERE draft_id = ?''',
      [outcome.storageName, createdExpenseId, targetGroupId, now, draftId],
    );
  }
}
