import '../domain/draft_transaction.dart';
import '../domain/transaction_intent.dart';

/// Minimum confidence shown as "high confidence" throughout scanner review.
const scannerHighConfidenceThreshold = 0.7;

/// Converts the settings value to a confidence fraction.
///
/// `null` means automatic confirmation is disabled. Values below the high
/// confidence floor are rejected so this feature cannot silently confirm
/// poorly parsed transactions.
double? scannerAutoConfirmThresholdFromStorage(Object? value) {
  final raw = value?.toString().trim().toLowerCase();
  if (raw == null || raw.isEmpty || raw == 'off') return null;

  final percent = int.tryParse(raw);
  if (percent == null || percent < 70 || percent > 100) return null;
  return percent / 100;
}

bool isHighConfidenceDraft(DraftTransaction draft) =>
    draft.confidence >= scannerHighConfidenceThreshold;

bool shouldAutoConfirmDraft(
  DraftTransaction draft,
  double? autoConfirmThreshold,
) {
  if (autoConfirmThreshold == null || draft.confidence < autoConfirmThreshold) {
    return false;
  }

  // A confidence score cannot make an unresolved transaction intent safe to
  // add. Keep those drafts available for manual review instead.
  return draft.intent != ScannerTransactionIntent.auto &&
      !draft.intent.isPending;
}
