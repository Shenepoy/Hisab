import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/draft_transaction.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/services/scanner_confidence.dart';

void main() {
  final now = DateTime(2026, 1, 1);

  DraftTransaction draft({
    double confidence = 0.7,
    ScannerTransactionIntent intent = ScannerTransactionIntent.expense,
  }) {
    return DraftTransaction(
      id: 'draft',
      amountCents: 100,
      currencyCode: 'SAR',
      intent: intent,
      confidence: confidence,
      transactionDate: now,
      capturedAt: now,
      rawNotificationText: 'Purchase 1 SAR',
      senderPackage: 'com.bank',
      createdAt: now,
      updatedAt: now,
    );
  }

  group('scannerAutoConfirmThresholdFromStorage', () {
    test('turns supported percentages into fractions', () {
      expect(scannerAutoConfirmThresholdFromStorage('70'), 0.7);
      expect(scannerAutoConfirmThresholdFromStorage('95'), 0.95);
    });

    test('keeps automatic confirmation off for invalid or low values', () {
      expect(scannerAutoConfirmThresholdFromStorage('off'), isNull);
      expect(scannerAutoConfirmThresholdFromStorage('65'), isNull);
      expect(scannerAutoConfirmThresholdFromStorage('invalid'), isNull);
    });
  });

  group('shouldAutoConfirmDraft', () {
    test('requires the configured threshold', () {
      expect(shouldAutoConfirmDraft(draft(confidence: 0.85), 0.8), isTrue);
      expect(shouldAutoConfirmDraft(draft(confidence: 0.75), 0.8), isFalse);
      expect(shouldAutoConfirmDraft(draft(confidence: 0.95), null), isFalse);
    });

    test('does not auto-confirm unresolved intents', () {
      expect(
        shouldAutoConfirmDraft(
          draft(intent: ScannerTransactionIntent.pending),
          0.7,
        ),
        isFalse,
      );
      expect(
        shouldAutoConfirmDraft(
          draft(intent: ScannerTransactionIntent.auto),
          0.7,
        ),
        isFalse,
      );
    });
  });
}
