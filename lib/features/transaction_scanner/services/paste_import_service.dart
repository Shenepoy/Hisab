import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/group.dart';
import '../domain/draft_transaction.dart';
import '../domain/scanner_notification_log.dart';
import '../repository/scanner_repository.dart';
import '../utils/scanner_destination.dart';
import 'category_rules.dart';
import 'duplicate_detector.dart';
import 'scanner_confidence.dart';
import 'transaction_parser.dart';

const _uuid = Uuid();

/// Sender package used for notifications the user pasted by hand.
const manualPasteSenderPackage = 'manual.paste';

/// Stores results from the bulk paste tool as normal pending drafts.
///
/// Pasted messages do not have an Android sender package, so they use a
/// clearly marked local source. They still follow the same destination,
/// category, duplicate, and review workflow as captured notifications.
class PasteImportService {
  final ScannerRepository _repo;
  final Future<List<Group>> Function() _loadGroups;
  final String Function() _defaultGroupId;
  final String Function() _fallbackCurrency;
  final double? Function() _autoConfirmThreshold;
  final Future<bool> Function(String draftId) _confirmDraft;

  /// Localised title shown for pasted rows; resolved by the caller so this
  /// service stays free of the translation layer.
  final String Function() _senderTitle;

  PasteImportService({
    required ScannerRepository repo,
    required Future<List<Group>> Function() loadGroups,
    required String Function() defaultGroupId,
    required String Function() fallbackCurrency,
    required double? Function() autoConfirmThreshold,
    required Future<bool> Function(String draftId) confirmDraft,
    required String Function() senderTitle,
  }) : _repo = repo,
       _loadGroups = loadGroups,
       _defaultGroupId = defaultGroupId,
       _fallbackCurrency = fallbackCurrency,
       _autoConfirmThreshold = autoConfirmThreshold,
       _confirmDraft = confirmDraft,
       _senderTitle = senderTitle;

  /// Returns the number of new (non-duplicate) drafts created.
  Future<int> import(List<ParsedNotification> messages) async {
    final valid = messages
        .where(
          (message) =>
              message.result.amountCents != null &&
              message.result.amountCents != 0 &&
              message.result.skipReason == ParseSkipReason.none,
        )
        .toList(growable: false);
    if (valid.isEmpty) return 0;

    final defaultCurrency = _fallbackCurrency();
    final defaultGroupId = _defaultGroupId();
    final threshold = _autoConfirmThreshold();
    final senderTitle = _senderTitle();
    final groups = await _loadGroups();
    final extraRules = await _repo.getCategoryRules();
    final existingDrafts = await _repo.getRecentDraftsForSender(
      manualPasteSenderPackage,
      limit: 200,
    );
    var imported = 0;

    for (final message in valid) {
      final result = message.result;
      final now = DateTime.now();
      final targetId = resolveScannerDestination(
        defaultGroupId: defaultGroupId,
        senderTargetGroupId: null,
        draftTargetGroupId: null,
        groups: groups,
      );
      final category =
          result.suggestedCategory ??
          suggestCategory(
            merchant: result.merchantName,
            place: result.placeName,
            senderTitle: senderTitle,
            rawText: message.text,
            extraRules: extraRules,
          );
      final draft = DraftTransaction(
        id: _uuid.v4(),
        targetGroupId: targetId,
        amountCents: result.amountCents!,
        currencyCode: result.currencyCode ?? defaultCurrency,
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
        transactionDate: result.transactionDate ?? now,
        capturedAt: now,
        rawNotificationText: message.text,
        senderPackage: manualPasteSenderPackage,
        senderTitle: senderTitle,
        matchedPatternId: result.matchedPatternId,
        confidence: result.confidence,
        createdAt: now,
        updatedAt: now,
      );
      final isDuplicate = DuplicateDetector.isDuplicate(draft, existingDrafts);
      final saved = await _repo.insertDraft(
        isDuplicate ? draft.copyWith(status: DraftStatus.duplicate) : draft,
      );
      existingDrafts.add(saved);
      await _repo.insertLog(
        ScannerNotificationLog(
          id: _uuid.v4(),
          senderPackage: manualPasteSenderPackage,
          senderTitle: senderTitle,
          rawText: message.text,
          postedAt: result.transactionDate ?? now,
          capturedAt: now,
          outcome: isDuplicate
              ? ScannerLogOutcome.ignoredDuplicate
              : ScannerLogOutcome.pending,
          reason: isDuplicate ? 'duplicate' : null,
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
          createdAt: now,
          updatedAt: now,
        ),
      );
      if (isDuplicate) continue;
      imported++;

      if (shouldAutoConfirmDraft(saved, threshold)) {
        final confirmed = await _confirmDraft(saved.id);
        if (!confirmed) {
          Log.warning(
            'Automatic scanner confirmation failed; keeping draft pending',
          );
        }
      }
    }

    return imported;
  }
}
