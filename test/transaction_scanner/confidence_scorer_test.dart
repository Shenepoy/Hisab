import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_pattern.dart';
import 'package:hisab/features/transaction_scanner/services/parser/confidence_scorer.dart';
import 'package:hisab/features/transaction_scanner/services/scanner_confidence.dart';
import 'package:hisab/features/transaction_scanner/services/transaction_parser.dart';

void main() {
  group('ConfidenceScorer', () {
    test('amount alone is penalised below the high-confidence gate', () {
      final score = ConfidenceScorer.score(const ConfidenceSignals());
      expect(score, closeTo(0.25, 0.0001));
      expect(score, lessThan(scannerHighConfidenceThreshold));
    });

    test('adds fixed weights per corroborating field', () {
      final score = ConfidenceScorer.score(
        const ConfidenceSignals(
          hasCurrency: true,
          hasMerchant: true,
          hasDate: true,
          hasIntentEvidence: true,
        ),
      );
      expect(score, closeTo(0.85, 0.0001));
    });

    test('sender-bound templates score higher than global ones', () {
      const base = ConfidenceSignals(hasCurrency: true, hasMerchant: true);
      final global = ConfidenceScorer.score(base);
      final sender = ConfidenceScorer.score(
        const ConfidenceSignals(
          hasCurrency: true,
          hasMerchant: true,
          fromSenderTemplate: true,
        ),
      );
      expect(
        sender - global,
        closeTo(ConfidenceScorer.senderTemplateBonus, 1e-9),
      );
    });

    test('never exceeds 1.0', () {
      final score = ConfidenceScorer.score(
        const ConfidenceSignals(
          hasCurrency: true,
          hasMerchant: true,
          hasCard: true,
          hasDate: true,
          hasPlace: true,
          hasIntentEvidence: true,
          fromSenderTemplate: true,
        ),
      );
      expect(score, 1.0);
    });
  });

  group('TransactionParser template ordering', () {
    const body = 'Paid SAR 40.00 at Cafe Nero';

    test('sender-bound template wins over a global template', () {
      final now = DateTime(2026);
      final global = ScannerPattern(
        id: 'global',
        name: 'global',
        senderMatch: '*',
        amountRegex: r'SAR\s+(\d+\.\d{2})',
        createdAt: now,
      );
      final sender = ScannerPattern(
        id: 'sender',
        name: 'sender',
        senderMatch: 'com.bank',
        amountRegex: r'SAR\s+(\d+\.\d{2})',
        merchantRegex: r'at\s+(.+)$',
        createdAt: now,
      );

      final result = TransactionParser.parse(
        body,
        customPatterns: [global, sender],
        senderPackage: 'com.bank',
      );
      expect(result.matchedPatternId, 'sender');
      expect(result.merchantName, 'Cafe Nero');
    });

    test('sender-bound template does not apply to other senders', () {
      final sender = ScannerPattern(
        id: 'sender',
        name: 'sender',
        senderMatch: 'com.bank',
        amountRegex: r'SAR\s+(\d+\.\d{2})',
        createdAt: DateTime(2026),
      );
      final result = TransactionParser.parse(
        body,
        customPatterns: [sender],
        senderPackage: 'com.other',
      );
      expect(result.matchedPatternId, isNull);
      expect(result.amountCents, 4000);
    });
  });
}
