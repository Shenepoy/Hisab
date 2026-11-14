import 'dart:async';

import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/group.dart';
import '../domain/draft_transaction.dart';
import '../domain/scanner_category_rule.dart';
import '../domain/scanner_filter_rule.dart';
import '../domain/scanner_notification_log.dart';
import '../domain/scanner_pattern.dart';
import '../domain/sender_rule.dart';
import '../domain/transaction_intent.dart';
import '../repository/scanner_repository.dart';
import '../utils/scanner_destination.dart';
import 'category_rules.dart';
import 'duplicate_detector.dart';
import 'notification_bridge.dart';
import 'scanner_ai_enrichment.dart';
import 'scanner_confidence.dart';
import 'sender_filters.dart';
import 'transaction_parser.dart';

const _uuid = Uuid();

/// Settings snapshot taken once per flush.
class ScannerFlushSettings {
  final bool categorize;
  final String defaultGroupId;
  final ScannerTransactionIntent defaultIntent;
  final double? autoConfirmThreshold;
  final String fallbackCurrency;

  const ScannerFlushSettings({
    this.categorize = true,
    this.defaultGroupId = '',
    this.defaultIntent = ScannerTransactionIntent.expense,
    this.autoConfirmThreshold,
    this.fallbackCurrency = 'SAR',
  });
}

/// Everything loaded once for a drain so per-notification work is pure
/// in-memory logic plus the inserts it needs.
class _FlushContext {
  final List<ScannerPattern> patterns;
  final List<ScannerCategoryRule> categoryRules;
  final List<SenderRule> senderRules;
  final List<ScannerFilterRule> filterRules;
  final List<Group> groups;
  final ScannerFlushSettings settings;
  final Map<String, List<DraftTransaction>> recentBySender = {};

  _FlushContext({
    required this.patterns,
    required this.categoryRules,
    required this.senderRules,
    required this.filterRules,
    required this.groups,
    required this.settings,
  });

  SenderRule? sender(String packageName) =>
      senderRules.where((r) => r.packageName == packageName).firstOrNull;
}

/// Pulls captured notifications from the native queue, turns them into
/// drafts, and records every outcome in the notification log.
///
/// Guarantees:
/// - Concurrent triggers coalesce into one drain; a trigger during a drain
///   schedules exactly one more pass.
/// - A drain pulls batches until the queue is empty.
/// - One failing notification is logged and flushed; the rest still run.
/// - AI enrichment runs after the draft exists so a slow model never blocks
///   later notifications.
class ScannerFlushService {
  final ScannerRepository _repo;
  final ScannerNotificationSource _source;
  final Future<List<Group>> Function() _loadGroups;
  final ScannerFlushSettings Function() _readSettings;
  final Future<bool> Function(String draftId) _confirmDraft;
  final ScannerEnricher? _enricher;
  final void Function()? _onChanged;
  final int _maxBatchesPerDrain;

  Completer<void>? _draining;
  bool _rerunRequested = false;
  Future<void> _enrichmentChain = Future.value();
  int _pendingEnrichments = 0;

  ScannerFlushService({
    required ScannerRepository repo,
    required ScannerNotificationSource source,
    required Future<List<Group>> Function() loadGroups,
    required ScannerFlushSettings Function() readSettings,
    required Future<bool> Function(String draftId) confirmDraft,
    ScannerEnricher? enricher,
    void Function()? onChanged,
    int maxBatchesPerDrain = 50,
  }) : _repo = repo,
       _source = source,
       _loadGroups = loadGroups,
       _readSettings = readSettings,
       _confirmDraft = confirmDraft,
       _enricher = enricher,
       _onChanged = onChanged,
       _maxBatchesPerDrain = maxBatchesPerDrain;

  bool get isDraining => _draining != null;
  int get pendingEnrichments => _pendingEnrichments;

  /// Completes when the current drain (if any) and queued enrichments finish.
  Future<void> get idle async {
    await _draining?.future;
    await _enrichmentChain;
  }

  /// Drains the native queue. Safe to call from any trigger at any time.
  Future<void> flush() {
    final active = _draining;
    if (active != null) {
      _rerunRequested = true;
      return active.future;
    }
    final completer = Completer<void>();
    _draining = completer;
    unawaited(_runDrain(completer));
    return completer.future;
  }

  Future<void> _runDrain(Completer<void> completer) async {
    try {
      do {
        _rerunRequested = false;
        await _drainOnce();
      } while (_rerunRequested);
    } catch (e, st) {
      Log.error('Scanner flush failed', error: e, stackTrace: st);
    } finally {
      _draining = null;
      completer.complete();
    }
  }

  Future<void> _drainOnce() async {
    _FlushContext? ctx;
    var changed = false;
    for (var batch = 0; batch < _maxBatchesPerDrain; batch++) {
      final notifications = await _source.getPending();
      if (notifications.isEmpty) break;
      ctx ??= await _loadContext();

      for (final notif in notifications) {
        try {
          changed |= await _processOne(notif, ctx);
        } catch (e, st) {
          Log.error(
            'Scanner failed on notification ${notif.nativeId}',
            error: e,
            stackTrace: st,
          );
          await _logError(notif, e);
          changed = true;
        }
        await _source.markFlushed([notif.nativeId]);
      }
    }
    if (changed) _onChanged?.call();
  }

  Future<_FlushContext> _loadContext() async {
    return _FlushContext(
      patterns: await _repo.getEnabledPatterns(),
      categoryRules: await _repo.getCategoryRules(),
      senderRules: await _repo.getSenderRules(),
      filterRules: await _repo.getEnabledFilterRules(),
      groups: await _loadGroups(),
      settings: _readSettings(),
    );
  }

  Future<List<DraftTransaction>> _recentDrafts(
    _FlushContext ctx,
    String sender,
  ) async {
    return ctx.recentBySender[sender] ??= await _repo.getRecentDraftsForSender(
      sender,
    );
  }

  /// Returns true when the notification changed local data.
  Future<bool> _processOne(
    CapturedNotification notif,
    _FlushContext ctx,
  ) async {
    final alreadyLogged = await _repo.hasNotificationLog(
      senderPackage: notif.senderPackage,
      postedAt: notif.postedAt,
      rawText: notif.body,
    );
    if (alreadyLogged) return false;

    final sender = ctx.sender(notif.senderPackage);
    final decision = evaluateSenderFilters(
      packageName: notif.senderPackage,
      text: notif.body,
      senderTitle: notif.senderTitle,
      sender: sender,
      rules: ctx.filterRules,
    );
    if (!decision.allowed) {
      await _repo.insertLogIfAbsent(
        _baseLog(
          notif,
          outcome: ScannerLogOutcome.ignoredFilter,
          reason: decision.reason,
        ),
      );
      final rule = decision.matchedRule;
      if (rule != null) await _repo.incrementFilterRuleMatchCount(rule.id);
      return true;
    }

    final result = TransactionParser.parse(
      notif.body,
      fallbackCurrency: ctx.settings.fallbackCurrency,
      customPatterns: ctx.patterns,
      notificationDate: notif.postedAt,
      senderPackage: notif.senderPackage,
      defaultIntent:
          sender?.defaultIntent == null ||
              sender!.defaultIntent == ScannerTransactionIntent.auto
          ? ctx.settings.defaultIntent
          : sender.defaultIntent!,
    );

    if (result.skipReason == ParseSkipReason.otp) {
      await _repo.insertLogIfAbsent(
        _baseLog(notif, outcome: ScannerLogOutcome.ignoredOtp, reason: 'otp'),
      );
      return true;
    }

    if (result.amountCents == null || result.amountCents == 0) {
      await _repo.insertLogIfAbsent(
        _baseLog(
          notif,
          outcome: ScannerLogOutcome.ignoredNoAmount,
          reason: 'no_amount',
        ).copyWithFields(
          merchantName: result.merchantName,
          placeName: result.placeName,
        ),
      );
      return true;
    }

    final category = ctx.settings.categorize
        ? (result.suggestedCategory ??
              suggestCategory(
                merchant: result.merchantName,
                place: result.placeName,
                senderTitle: notif.senderTitle,
                rawText: notif.body,
                extraRules: ctx.categoryRules,
              ))
        : null;

    final targetId = resolveScannerDestination(
      senderTargetGroupId: sender?.targetGroupId,
      draftTargetGroupId: null,
      defaultGroupId: ctx.settings.defaultGroupId,
      groups: ctx.groups,
    );

    final draft = DraftTransaction(
      id: _uuid.v4(),
      targetGroupId: targetId,
      amountCents: result.amountCents!,
      currencyCode: result.currencyCode ?? ctx.settings.fallbackCurrency,
      convertedAmountCents: result.convertedAmountCents,
      convertedCurrencyCode: result.convertedCurrencyCode,
      conversionRate: result.conversionRate,
      feeAmountCents: result.feeAmountCents,
      feeCurrencyCode: result.feeCurrencyCode,
      intent: result.intent,
      cardLastFour: result.cardLastFour,
      merchantName: result.merchantName,
      merchantCategory: category,
      placeName: result.placeName,
      fieldSpans: result.fieldSpans,
      transactionDate: result.transactionDate ?? notif.postedAt,
      capturedAt: notif.capturedAt,
      latitude: notif.latitude,
      longitude: notif.longitude,
      locationAddress: notif.locationAddress,
      rawNotificationText: notif.body,
      senderPackage: notif.senderPackage,
      senderTitle: notif.senderTitle,
      matchedPatternId: result.matchedPatternId,
      confidence: result.confidence,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final existing = await _recentDrafts(ctx, notif.senderPackage);
    final isDupe = DuplicateDetector.isDuplicate(draft, existing);
    final saved = await _repo.insertDraft(
      isDupe ? draft.copyWith(status: DraftStatus.duplicate) : draft,
    );
    existing.add(saved);

    final log = await _repo.insertLogIfAbsent(
      _baseLog(
        notif,
        outcome: isDupe
            ? ScannerLogOutcome.ignoredDuplicate
            : ScannerLogOutcome.pending,
        reason: isDupe ? 'duplicate' : null,
      ).copyWithFields(
        amountCents: draft.amountCents,
        currencyCode: draft.currencyCode,
        convertedAmountCents: draft.convertedAmountCents,
        convertedCurrencyCode: draft.convertedCurrencyCode,
        conversionRate: draft.conversionRate,
        feeAmountCents: draft.feeAmountCents,
        feeCurrencyCode: draft.feeCurrencyCode,
        merchantName: draft.merchantName,
        placeName: draft.placeName,
        draftId: saved.id,
        targetGroupId: targetId,
      ),
    );
    if (log == null) {
      // Another drain logged this capture between our check and insert. Drop
      // the draft we just created so the user does not see it twice.
      await _repo.deleteDraft(saved.id);
      existing.remove(saved);
      return false;
    }

    if (result.matchedPatternId != null) {
      await _repo.incrementPatternSuccess(result.matchedPatternId!);
    }
    await _repo.incrementSenderMatchCount(notif.senderPackage);

    if (isDupe) return true;

    final enricher = _enricher;
    if (enricher != null && enricher.shouldEnrich(result)) {
      _scheduleEnrichment(saved, result, ctx);
    } else {
      await _maybeAutoConfirm(saved, ctx.settings.autoConfirmThreshold);
    }
    return true;
  }

  void _scheduleEnrichment(
    DraftTransaction saved,
    ParseResult regexResult,
    _FlushContext ctx,
  ) {
    final enricher = _enricher;
    if (enricher == null) return;
    _pendingEnrichments++;
    _enrichmentChain = _enrichmentChain.then((_) async {
      try {
        final enriched = await enricher.enrich(
          saved.rawNotificationText,
          regexResult,
        );
        final category = ctx.settings.categorize
            ? (enriched.suggestedCategory ??
                  saved.merchantCategory ??
                  suggestCategory(
                    merchant: enriched.merchantName,
                    place: enriched.placeName,
                    senderTitle: saved.senderTitle,
                    rawText: saved.rawNotificationText,
                    extraRules: ctx.categoryRules,
                  ))
            : null;
        final updated = saved.copyWith(
          merchantName: enriched.merchantName ?? saved.merchantName,
          merchantCategory: category,
          placeName: enriched.placeName ?? saved.placeName,
          intent: enriched.intent,
          currencyCode: enriched.currencyCode ?? saved.currencyCode,
          transactionDate: enriched.transactionDate ?? saved.transactionDate,
          confidence: enriched.confidence,
        );
        final stillPending = await _repo.updateDraftEnrichmentIfPending(
          updated,
        );
        if (!stillPending) return;
        await _maybeAutoConfirm(updated, ctx.settings.autoConfirmThreshold);
        _onChanged?.call();
      } catch (e, st) {
        Log.warning(
          'Scanner AI enrichment failed for ${saved.id}',
          error: e,
          stackTrace: st,
        );
        await _maybeAutoConfirm(saved, ctx.settings.autoConfirmThreshold);
      } finally {
        _pendingEnrichments--;
      }
    });
  }

  Future<void> _maybeAutoConfirm(
    DraftTransaction draft,
    double? threshold,
  ) async {
    if (!shouldAutoConfirmDraft(draft, threshold)) return;
    final confirmed = await _confirmDraft(draft.id);
    if (!confirmed) {
      Log.warning(
        'Automatic scanner confirmation failed; keeping draft pending',
      );
    }
  }

  Future<void> _logError(CapturedNotification notif, Object error) async {
    try {
      await _repo.insertLogIfAbsent(
        _baseLog(
          notif,
          outcome: ScannerLogOutcome.ignoredError,
          reason: error.runtimeType.toString(),
        ),
      );
    } catch (e, st) {
      Log.error('Scanner could not log failure', error: e, stackTrace: st);
    }
  }

  ScannerNotificationLog _baseLog(
    CapturedNotification notif, {
    required ScannerLogOutcome outcome,
    String? reason,
  }) {
    final now = DateTime.now();
    return ScannerNotificationLog(
      id: _uuid.v4(),
      senderPackage: notif.senderPackage,
      senderTitle: notif.senderTitle,
      rawText: notif.body,
      postedAt: notif.postedAt,
      capturedAt: notif.capturedAt,
      outcome: outcome,
      reason: reason,
      latitude: notif.latitude,
      longitude: notif.longitude,
      locationAddress: notif.locationAddress,
      createdAt: now,
      updatedAt: now,
    );
  }
}
