import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/domain/group.dart';
import 'package:hisab/features/transaction_scanner/domain/draft_transaction.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_filter_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_notification_log.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';
import 'package:hisab/features/transaction_scanner/services/notification_bridge.dart';
import 'package:hisab/features/transaction_scanner/services/scanner_ai_enrichment.dart';
import 'package:hisab/features/transaction_scanner/services/scanner_flush_service.dart';
import 'package:hisab/features/transaction_scanner/services/transaction_parser.dart';

import 'support/scanner_test_db.dart';

/// In-memory stand-in for the native queue. Tracks which ids were flushed and
/// lets a test hold the first `getPending` call open to simulate overlap.
class _FakeSource implements ScannerNotificationSource {
  final List<CapturedNotification> queue = [];
  final List<int> flushed = [];
  int pullCount = 0;
  Completer<void>? gate;

  @override
  Future<List<CapturedNotification>> getPending() async {
    pullCount++;
    if (gate != null) await gate!.future;
    return queue.where((n) => !flushed.contains(n.nativeId)).toList();
  }

  @override
  Future<void> markFlushed(List<int> nativeIds) async {
    flushed.addAll(nativeIds);
  }
}

class _FakeEnricher implements ScannerEnricher {
  final Completer<void> release = Completer<void>();
  int calls = 0;

  @override
  bool shouldEnrich(ParseResult result) => true;

  @override
  Future<ParseResult> enrich(String body, ParseResult result) async {
    calls++;
    await release.future;
    return ParseResult(
      amountCents: result.amountCents,
      currencyCode: result.currencyCode,
      merchantName: 'AI Merchant',
      placeName: result.placeName,
      transactionDate: result.transactionDate,
      confidence: 0.95,
      intent: result.intent,
      fieldSpans: result.fieldSpans,
    );
  }
}

/// Throws once for a chosen notification so per-row isolation can be tested.
class _FlakyRepo extends ScannerRepository {
  _FlakyRepo(super.db, this.failOn);

  final String failOn;
  bool _failed = false;

  @override
  Future<bool> hasNotificationLog({
    required String senderPackage,
    required DateTime postedAt,
    required String rawText,
  }) {
    if (!_failed && rawText.contains(failOn)) {
      _failed = true;
      throw StateError('boom');
    }
    return super.hasNotificationLog(
      senderPackage: senderPackage,
      postedAt: postedAt,
      rawText: rawText,
    );
  }
}

CapturedNotification _notif(
  int id,
  String body, {
  String sender = 'com.bank',
  String? senderTitle = 'Bank',
  DateTime? postedAt,
}) {
  final posted = postedAt ?? DateTime(2026, 1, 1, 12, 0, id);
  return CapturedNotification(
    nativeId: id,
    senderPackage: sender,
    senderTitle: senderTitle,
    body: body,
    postedAt: posted,
    capturedAt: posted,
  );
}

void main() {
  ScannerTestDb? testDb;
  late ScannerRepository repo;
  final personal = Group(
    id: 'g-personal',
    name: 'Me',
    currencyCode: 'SAR',
    isPersonal: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  setUp(() async {
    testDb = await ScannerTestDb.open('flush');
    if (testDb != null) repo = ScannerRepository(testDb!.db);
  });

  tearDown(() async {
    await testDb?.close();
  });

  ScannerFlushService service(
    _FakeSource source, {
    ScannerEnricher? enricher,
    Future<bool> Function(String)? confirm,
    ScannerFlushSettings settings = const ScannerFlushSettings(),
    void Function()? onChanged,
  }) {
    return ScannerFlushService(
      repo: repo,
      source: source,
      loadGroups: () async => [personal],
      readSettings: () => settings,
      confirmDraft: confirm ?? (_) async => true,
      enricher: enricher,
      onChanged: onChanged,
    );
  }

  test(
    'creates a pending draft and log for a parseable notification',
    () async {
      if (testDb == null) return;
      final source = _FakeSource()
        ..queue.add(_notif(1, 'Purchase of SAR 42.50 at Starbucks card *1234'));
      var changed = 0;
      await service(source, onChanged: () => changed++).flush();

      final drafts = await repo.getPendingDrafts();
      expect(drafts, hasLength(1));
      expect(drafts.first.amountCents, 4250);
      expect(drafts.first.targetGroupId, 'g-personal');
      expect(source.flushed, [1]);
      expect(changed, 1);

      final logs = await repo.getNotificationLog();
      expect(logs.single.outcome, ScannerLogOutcome.pending);
      expect(logs.single.draftId, drafts.first.id);
    },
  );

  test('coalesces overlapping triggers into one drain', () async {
    if (testDb == null) return;
    final source = _FakeSource()
      ..queue.add(_notif(1, 'Paid SAR 10.00 at A'))
      ..gate = Completer<void>();
    final svc = service(source);

    final first = svc.flush();
    final second = svc.flush();
    expect(svc.isDraining, isTrue);
    source.gate!.complete();
    source.gate = null;
    await Future.wait([first, second]);

    expect(await repo.getPendingCount(), 1);
    // The rerun requested by the second trigger pulls once more and finds
    // the queue empty.
    expect(source.pullCount, greaterThanOrEqualTo(2));
  });

  test('drains until the queue is empty across batches', () async {
    if (testDb == null) return;
    final source = _FakeSource();
    for (var i = 1; i <= 5; i++) {
      source.queue.add(_notif(i, 'Paid SAR $i.00 at Shop$i'));
    }
    await service(source).flush();
    expect(await repo.getPendingCount(), 5);
    expect(source.flushed.toSet(), {1, 2, 3, 4, 5});
  });

  test('a failing notification is logged and the rest still process', () async {
    if (testDb == null) return;
    final flaky = _FlakyRepo(testDb!.db, '6.00');
    final source = _FakeSource()
      ..queue.add(_notif(1, 'Paid SAR 5.00 at A'))
      ..queue.add(_notif(2, 'Paid SAR 6.00 at B'))
      ..queue.add(_notif(3, 'Paid SAR 7.00 at C'));

    final svc = ScannerFlushService(
      repo: flaky,
      source: source,
      loadGroups: () async => [personal],
      readSettings: () => const ScannerFlushSettings(),
      confirmDraft: (_) async => true,
    );
    await svc.flush();

    expect(source.flushed.toSet(), {1, 2, 3});
    final logs = await flaky.getNotificationLog();
    final errorLogs = logs.where(
      (l) => l.outcome == ScannerLogOutcome.ignoredError,
    );
    expect(errorLogs, hasLength(1));
    expect(errorLogs.single.rawText, contains('6.00'));
    expect(errorLogs.single.reason, 'StateError');
    expect(await flaky.getPendingCount(), 2);
  });

  test('block words drop notifications before parsing', () async {
    if (testDb == null) return;
    await repo.upsertFilterRule(
      ScannerFilterRule(
        id: 'b',
        senderPackage: 'com.bank',
        word: 'promo',
        createdAt: DateTime(2026),
      ),
    );
    final source = _FakeSource()
      ..queue.add(_notif(1, 'PROMO: spend SAR 100.00 and win'));
    await service(source).flush();

    expect(await repo.getPendingCount(), 0);
    final log = (await repo.getNotificationLog()).single;
    expect(log.outcome, ScannerLogOutcome.ignoredFilter);
    expect(log.reason, 'blocked_word');
    final rules = await repo.getFilterRules();
    expect(rules.single.matchCount, 1);
  });

  test('allow-list senders only keep matching notifications', () async {
    if (testDb == null) return;
    await repo.upsertSenderRule(
      SenderRule(
        id: 's',
        packageName: 'com.bank',
        filterMode: SenderFilterMode.allowWords,
        createdAt: DateTime(2026),
      ),
    );
    await repo.upsertFilterRule(
      ScannerFilterRule(
        id: 'a',
        senderPackage: 'com.bank',
        kind: ScannerFilterKind.allow,
        word: 'purchase',
        createdAt: DateTime(2026),
      ),
    );
    final source = _FakeSource()
      ..queue.add(_notif(1, 'Purchase of SAR 20.00 at A'))
      ..queue.add(_notif(2, 'Your balance is SAR 900.00'));
    await service(source).flush();

    expect(await repo.getPendingCount(), 1);
    final ignored = await repo.getIgnoredLogs();
    expect(ignored.single.reason, 'not_in_allow_list');
  });

  test('SMS bank-name allow list uses the sender title', () async {
    if (testDb == null) return;
    await repo.upsertSenderRule(
      SenderRule(
        id: 'sms',
        packageName: 'com.google.android.apps.messaging',
        filterMode: SenderFilterMode.allowWords,
        createdAt: DateTime(2026),
      ),
    );
    await repo.upsertFilterRule(
      ScannerFilterRule(
        id: 'a',
        senderPackage: 'com.google.android.apps.messaging',
        kind: ScannerFilterKind.allow,
        word: 'Al Rajhi',
        createdAt: DateTime(2026),
      ),
    );
    final source = _FakeSource()
      ..queue.add(
        _notif(
          1,
          'Purchase of SAR 20.00 at Cafe',
          sender: 'com.google.android.apps.messaging',
          senderTitle: 'AlRajhiBank',
        ),
      )
      ..queue.add(
        _notif(
          2,
          'Paid SAR 15.00 at Al Rajhi',
          sender: 'com.google.android.apps.messaging',
          senderTitle: 'Mom',
        ),
      );
    await service(source).flush();

    expect(await repo.getPendingCount(), 1);
    final ignored = await repo.getIgnoredLogs();
    expect(ignored.single.reason, 'not_in_allow_list');
  });

  test('OTP and no-amount notifications are logged, not drafted', () async {
    if (testDb == null) return;
    final source = _FakeSource()
      ..queue.add(_notif(1, 'Your OTP is 123456'))
      ..queue.add(_notif(2, 'Welcome to mobile banking'));
    await service(source).flush();

    expect(await repo.getPendingCount(), 0);
    final outcomes = (await repo.getNotificationLog())
        .map((l) => l.outcome)
        .toSet();
    expect(outcomes, {
      ScannerLogOutcome.ignoredOtp,
      ScannerLogOutcome.ignoredNoAmount,
    });
  });

  test('duplicate within the window is marked duplicate', () async {
    if (testDb == null) return;
    final t = DateTime(2026, 1, 1, 12);
    final source = _FakeSource()
      ..queue.add(_notif(1, 'Paid SAR 30.00 at Cafe', postedAt: t))
      ..queue.add(
        _notif(
          2,
          'Paid SAR 30.00 at Cafe (copy)',
          postedAt: t.add(const Duration(seconds: 10)),
        ),
      );
    await service(source).flush();

    final drafts = await repo.getRecentDrafts();
    expect(drafts, hasLength(2));
    expect(drafts.map((d) => d.status).toSet(), {
      DraftStatus.pending,
      DraftStatus.duplicate,
    });
  });

  test('re-processing an already logged capture is a no-op', () async {
    if (testDb == null) return;
    final n = _notif(1, 'Paid SAR 30.00 at Cafe');
    final source = _FakeSource()..queue.add(n);
    await service(source).flush();
    source.flushed.clear();
    await service(source).flush();

    expect(await repo.getPendingCount(), 1);
    expect(await repo.getNotificationLog(), hasLength(1));
  });

  test('auto-confirm runs immediately when no enrichment is needed', () async {
    if (testDb == null) return;
    final confirmed = <String>[];
    final source = _FakeSource()
      ..queue.add(
        _notif(
          1,
          'Purchase of SAR 42.50 at Starbucks on 25/08/2026 card *1234',
        ),
      );
    await service(
      source,
      settings: const ScannerFlushSettings(autoConfirmThreshold: 0.7),
      confirm: (id) async {
        confirmed.add(id);
        return true;
      },
    ).flush();
    expect(confirmed, hasLength(1));
  });

  test('AI enrichment runs after the draft exists and updates it', () async {
    if (testDb == null) return;
    final enricher = _FakeEnricher();
    final confirmed = <String>[];
    final source = _FakeSource()..queue.add(_notif(1, 'Paid SAR 12.00'));
    final svc = service(
      source,
      enricher: enricher,
      settings: const ScannerFlushSettings(autoConfirmThreshold: 0.9),
      confirm: (id) async {
        confirmed.add(id);
        return true;
      },
    );
    await svc.flush();

    // Draft is visible before the (slow) model answers.
    final before = (await repo.getPendingDrafts()).single;
    expect(before.merchantName, isNull);
    expect(svc.pendingEnrichments, 1);
    expect(confirmed, isEmpty);

    enricher.release.complete();
    await svc.idle;

    final after = (await repo.getDraftById(before.id))!;
    expect(after.merchantName, 'AI Merchant');
    expect(after.confidence, 0.95);
    expect(confirmed, [before.id]);
  });

  test(
    'enrichment does not overwrite a draft the user already reviewed',
    () async {
      if (testDb == null) return;
      final enricher = _FakeEnricher();
      final source = _FakeSource()..queue.add(_notif(1, 'Paid SAR 12.00'));
      final svc = service(source, enricher: enricher);
      await svc.flush();
      final draft = (await repo.getPendingDrafts()).single;
      await repo.updateDraftStatus(draft.id, DraftStatus.dismissed);

      enricher.release.complete();
      await svc.idle;

      final after = (await repo.getDraftById(draft.id))!;
      expect(after.merchantName, isNull);
      expect(after.status, DraftStatus.dismissed);
    },
  );
}
