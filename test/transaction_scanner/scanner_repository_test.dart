import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/draft_transaction.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_filter_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_notification_log.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_pattern.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';

import 'support/scanner_test_db.dart';

void main() {
  ScannerTestDb? testDb;
  late ScannerRepository repo;
  final now = DateTime(2026, 3, 1);

  setUp(() async {
    testDb = await ScannerTestDb.open('repo');
    if (testDb != null) repo = ScannerRepository(testDb!.db);
  });

  tearDown(() async => testDb?.close());

  DraftTransaction draft({
    String? group,
    int amount = 100,
    DateTime? capturedAt,
    String sender = 'com.bank',
  }) {
    final t = capturedAt ?? now;
    return DraftTransaction(
      id: '',
      targetGroupId: group,
      amountCents: amount,
      currencyCode: 'SAR',
      transactionDate: t,
      capturedAt: t,
      rawNotificationText: 'Paid $amount',
      senderPackage: sender,
      createdAt: t,
      updatedAt: t,
    );
  }

  group('drafts', () {
    test('pagination and per-group SQL filter', () async {
      if (testDb == null) return;
      for (var i = 0; i < 5; i++) {
        await repo.insertDraft(
          draft(
            group: i.isEven ? 'g1' : 'g2',
            amount: i,
            capturedAt: now.add(Duration(minutes: i)),
          ),
        );
      }
      await repo.insertDraft(
        draft(
          group: null,
          amount: 99,
          capturedAt: now.add(const Duration(hours: 1)),
        ),
      );

      final page = await repo.getPendingDrafts(limit: 2);
      expect(page.map((d) => d.amountCents), [99, 4]);
      final next = await repo.getPendingDrafts(limit: 2, offset: 2);
      expect(next.map((d) => d.amountCents), [3, 2]);

      final g1 = await repo.getPendingDraftsForGroup('g1');
      expect(g1.map((d) => d.amountCents), [4, 2, 0]);
      final g1WithUnrouted = await repo.getPendingDraftsForGroup(
        'g1',
        includeUnrouted: true,
      );
      expect(g1WithUnrouted.map((d) => d.amountCents), [99, 4, 2, 0]);

      final counts = await repo.getPendingCountByGroup();
      expect(counts, {'g1': 3, 'g2': 2, '': 1});
    });

    test(
      'legacy destination column is migrated into target_group_id',
      () async {
        if (testDb == null) return;
        await testDb!.db.execute(
          '''INSERT INTO draft_transactions
           (id, personal_group_id, amount_cents, currency_code, transaction_date,
            captured_at, raw_notification_text, sender_package, status,
            created_at, updated_at)
           VALUES ('old', 'legacy-group', 100, 'SAR', ?, ?, 'x', 'com.bank',
                   'pending', ?, ?)''',
          [
            now.toIso8601String(),
            now.toIso8601String(),
            now.toIso8601String(),
            now.toIso8601String(),
          ],
        );
        expect((await repo.getDraftById('old'))!.targetGroupId, 'legacy-group');

        await repo.migrateLegacyDestinationColumn();
        final row = await testDb!.db.get(
          'SELECT target_group_id FROM draft_transactions WHERE id = ?',
          ['old'],
        );
        expect(row['target_group_id'], 'legacy-group');
        expect(
          await repo.getPendingDraftsForGroup('legacy-group'),
          hasLength(1),
        );
      },
    );

    test('enrichment update only touches pending drafts', () async {
      if (testDb == null) return;
      final saved = await repo.insertDraft(draft());
      final enriched = saved.copyWith(merchantName: 'AI', confidence: 0.9);
      expect(await repo.updateDraftEnrichmentIfPending(enriched), isTrue);
      expect((await repo.getDraftById(saved.id))!.merchantName, 'AI');

      await repo.updateDraftStatus(saved.id, DraftStatus.confirmed);
      expect(
        await repo.updateDraftEnrichmentIfPending(
          saved.copyWith(merchantName: 'Later'),
        ),
        isFalse,
      );
      expect((await repo.getDraftById(saved.id))!.merchantName, 'AI');
    });

    test('recent drafts for one sender ignore other senders', () async {
      if (testDb == null) return;
      await repo.insertDraft(draft(sender: 'a'));
      await repo.insertDraft(draft(sender: 'b'));
      expect(await repo.getRecentDraftsForSender('a'), hasLength(1));
    });

    test('watchPendingCount emits on change', () async {
      if (testDb == null) return;
      final seen = <int>[];
      final reachedOne = Completer<void>();
      final sub = repo.watchPendingCount().listen((count) {
        seen.add(count);
        if (count == 1 && !reachedOne.isCompleted) reachedOne.complete();
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await repo.insertDraft(draft());
      await reachedOne.future.timeout(const Duration(seconds: 5));
      await sub.cancel();
      expect(seen.first, 0);
      expect(seen.last, 1);
    });

    test('watchPendingDrafts emits inserted draft', () async {
      if (testDb == null) return;
      final seen = <int>[];
      final reachedOne = Completer<void>();
      final sub = repo.watchPendingDrafts(limit: 10).listen((drafts) {
        seen.add(drafts.length);
        if (drafts.length == 1 && !reachedOne.isCompleted) {
          reachedOne.complete();
        }
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await repo.insertDraft(draft());
      await reachedOne.future.timeout(const Duration(seconds: 5));
      await sub.cancel();
      expect(seen.first, 0);
      expect(seen.last, 1);
    });
  });

  group('sender rules', () {
    test(
      'round-trips the new columns and updateSenderRule clears fields',
      () async {
        if (testDb == null) return;
        await repo.upsertSenderRule(
          SenderRule(
            id: '',
            packageName: 'com.bank',
            senderLabel: 'Bank',
            targetGroupId: 'g1',
            defaultIntent: ScannerTransactionIntent.income,
            filterMode: SenderFilterMode.allowWords,
            notes: 'salary',
            createdAt: now,
          ),
        );
        final saved = (await repo.getSenderRuleByPackage('com.bank'))!;
        expect(saved.defaultIntent, ScannerTransactionIntent.income);
        expect(saved.filterMode, SenderFilterMode.allowWords);
        expect(saved.notes, 'salary');

        await repo.updateSenderRule(
          saved.copyWith(clearTargetGroupId: true, clearDefaultIntent: true),
        );
        final cleared = (await repo.getSenderRuleByPackage('com.bank'))!;
        expect(cleared.targetGroupId, isNull);
        expect(cleared.defaultIntent, isNull);
        expect(cleared.senderLabel, 'Bank');
      },
    );

    test(
      'upsert keeps one row per package and the higher match count',
      () async {
        if (testDb == null) return;
        await repo.upsertSenderRule(
          SenderRule(id: 'a', packageName: 'p', matchCount: 5, createdAt: now),
        );
        await repo.upsertSenderRule(
          SenderRule(id: 'b', packageName: 'p', matchCount: 2, createdAt: now),
        );
        final rules = await repo.getSenderRules();
        expect(rules, hasLength(1));
        expect(rules.single.id, 'a');
        expect(rules.single.matchCount, 5);
      },
    );
  });

  group('filter rules', () {
    test('allow and block rules with the same word coexist', () async {
      if (testDb == null) return;
      await repo.upsertFilterRule(
        ScannerFilterRule(
          id: '',
          senderPackage: 'p',
          word: 'promo',
          createdAt: now,
        ),
      );
      await repo.upsertFilterRule(
        ScannerFilterRule(
          id: '',
          senderPackage: 'p',
          word: 'promo',
          kind: ScannerFilterKind.allow,
          isRegex: true,
          createdAt: now,
        ),
      );
      final rules = await repo.getFilterRules(packageName: 'p');
      expect(rules, hasLength(2));
      expect(rules.where((r) => r.isAllow).single.isRegex, isTrue);
      expect(await repo.getFilterRules(packageName: 'other'), isEmpty);
    });

    test('re-upserting the same block word does not duplicate', () async {
      if (testDb == null) return;
      final rule = ScannerFilterRule(
        id: '',
        senderPackage: 'p',
        word: 'x',
        createdAt: now,
      );
      await repo.upsertFilterRule(rule);
      await repo.upsertFilterRule(rule.copyWith(enabled: false));
      final rules = await repo.getFilterRules();
      expect(rules, hasLength(1));
      expect(rules.single.enabled, isFalse);
    });
  });

  group('patterns', () {
    test('sample text is stored and sender filter includes global', () async {
      if (testDb == null) return;
      await repo.upsertPattern(
        ScannerPattern(
          id: 'own',
          name: 'own',
          senderMatch: 'com.bank',
          amountRegex: r'(\d+)',
          sampleText: 'Paid 5',
          createdAt: now,
        ),
      );
      await repo.upsertPattern(
        ScannerPattern(
          id: 'global',
          name: 'global',
          senderMatch: '*',
          amountRegex: r'(\d+)',
          createdAt: now,
        ),
      );
      await repo.upsertPattern(
        ScannerPattern(
          id: 'other',
          name: 'other',
          senderMatch: 'com.other',
          amountRegex: r'(\d+)',
          createdAt: now,
        ),
      );
      await repo.upsertPattern(
        ScannerPattern(
          id: 'builtin',
          name: 'builtin',
          senderMatch: '*',
          amountRegex: r'(\d+)',
          isBuiltIn: true,
          createdAt: now,
        ),
      );

      final forBank = await repo.getPatterns(senderPackage: 'com.bank');
      expect(forBank.map((p) => p.id).toSet(), {'own', 'global', 'builtin'});
      expect((await repo.getPatternById('own'))!.sampleText, 'Paid 5');

      await repo.deleteBuiltInPatterns();
      expect((await repo.getPatterns()).map((p) => p.id).toSet(), {
        'own',
        'global',
        'other',
      });
    });
  });

  group('notification log', () {
    test('pagination, ignored filter, and summary counts', () async {
      if (testDb == null) return;
      final outcomes = [
        ScannerLogOutcome.added,
        ScannerLogOutcome.pending,
        ScannerLogOutcome.ignoredOtp,
        ScannerLogOutcome.ignoredError,
        ScannerLogOutcome.dismissed,
      ];
      for (var i = 0; i < outcomes.length; i++) {
        await repo.insertLog(
          ScannerNotificationLog(
            id: '',
            senderPackage: 'p',
            rawText: 'row $i',
            postedAt: now.add(Duration(minutes: i)),
            capturedAt: now.add(Duration(minutes: i)),
            outcome: outcomes[i],
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      expect(await repo.getNotificationLog(limit: 2), hasLength(2));
      expect(
        (await repo.getNotificationLog(limit: 2, offset: 4)).single.rawText,
        'row 0',
      );
      expect(await repo.getIgnoredLogs(), hasLength(3));

      final summary = await repo.getLogSummary(
        window: const Duration(days: 36500),
      );
      expect(summary.added, 1);
      expect(summary.pending, 1);
      expect(summary.ignored, 3);
    });

    test('block and dismiss keep the same history row', () async {
      if (testDb == null) return;
      final log = await repo.insertLog(
        ScannerNotificationLog(
          id: '',
          senderPackage: 'p',
          rawText: 'OTP 1234',
          postedAt: now,
          capturedAt: now,
          outcome: ScannerLogOutcome.ignoredOtp,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.updateLog(
        log.copyWith(
          outcome: ScannerLogOutcome.ignoredFilter,
          reason: 'blocked_word',
        ),
      );
      final blocked = await repo.getNotificationLogById(log.id);
      expect(blocked, isNotNull);
      expect(blocked!.id, log.id);
      expect(blocked.outcome, ScannerLogOutcome.ignoredFilter);
      expect(blocked.rawText, 'OTP 1234');

      await repo.updateLog(
        blocked.copyWith(
          outcome: ScannerLogOutcome.dismissed,
          reason: 'user_dismissed',
        ),
      );
      final dismissed = await repo.getNotificationLogById(log.id);
      expect(dismissed, isNotNull);
      expect(dismissed!.id, log.id);
      expect(dismissed.outcome, ScannerLogOutcome.dismissed);
      expect(await repo.getNotificationLog(), hasLength(1));
    });

    test('insertLogIfAbsent de-duplicates identical captures', () async {
      if (testDb == null) return;
      final log = ScannerNotificationLog(
        id: '',
        senderPackage: 'p',
        rawText: 'same',
        postedAt: now,
        capturedAt: now,
        outcome: ScannerLogOutcome.pending,
        createdAt: now,
        updatedAt: now,
      );
      expect(await repo.insertLogIfAbsent(log), isNotNull);
      expect(await repo.insertLogIfAbsent(log), isNull);
      expect(await repo.getNotificationLog(), hasLength(1));
    });
  });
}
