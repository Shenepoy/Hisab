import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/field_span.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_pattern.dart';
import 'package:hisab/features/transaction_scanner/services/transaction_parser.dart';

void main() {
  group('TransactionParser.parse', () {
    test('a rule that only marks the amount still finds the shop and card', () {
      final result = TransactionParser.parse(
        'Purchase of 86.50 SAR at Starbucks on 27/12/2026. Card ending 1234',
        customPatterns: [
          ScannerPattern(
            id: 'amount-only',
            name: 'Amount',
            senderMatch: '*',
            amountRegex: r'of ([\d.]+)',
            createdAt: DateTime(2026),
          ),
        ],
      );
      expect(result.matchedPatternId, 'amount-only');
      expect(result.amountCents, 8650);
      expect(result.merchantName, 'Starbucks');
      expect(result.cardLastFour, '1234');
    });

    test('skips OTP / verification messages', () {
      final result = TransactionParser.parse(
        'Your OTP is 123456. Do not share this security code.',
      );
      expect(result.amountCents, isNull);
      expect(result.confidence, 0);
    });

    test('extracts USD amount, card, and merchant', () {
      final result = TransactionParser.parse(
        'Purchase of \$42.50 at Starbucks on card ending 1234',
        fallbackCurrency: 'SAR',
      );
      expect(result.amountCents, 4250);
      expect(result.currencyCode, 'USD');
      expect(result.cardLastFour, '1234');
      expect(result.merchantName, isNotNull);
      expect(result.merchantName!.toLowerCase(), contains('starbucks'));
      expect(result.confidence, greaterThan(0.5));
    });

    test('uses fallback currency when none in body', () {
      final result = TransactionParser.parse(
        'Paid 15.00 at Cafe Mocha',
        fallbackCurrency: 'SAR',
      );
      expect(result.amountCents, 1500);
      expect(result.currencyCode, 'SAR');
    });

    test('parses European decimal comma amounts', () {
      // Avoid thousands separators — the generic extractor prefers the first
      // `\d+\.\d{1,2}` match, which would truncate "1.234,56".
      final result = TransactionParser.parse(
        'Debit EUR 12,50 at Market',
        fallbackCurrency: 'SAR',
      );
      expect(result.amountCents, 1250);
      expect(result.currencyCode, 'EUR');
    });

    test('treats refund keywords as negative amounts', () {
      final result = TransactionParser.parse(
        'Refund of \$20.00 from Amazon',
        fallbackCurrency: 'USD',
      );
      expect(result.amountCents, -2000);
    });

    test('prefers matching custom pattern when enabled', () {
      final pattern = ScannerPattern(
        id: 'custom-1',
        name: 'Bank X',
        senderMatch: 'com.bank.x',
        amountRegex: r'AMT:(\d+\.\d{2})',
        currencyRegex: r'CUR:([A-Z]{3})',
        isBuiltIn: false,
        enabled: true,
        createdAt: DateTime(2026, 1, 1),
      );
      final result = TransactionParser.parse(
        'TXN AMT:99.99 CUR:AED CARD ****9999',
        customPatterns: [pattern],
      );
      expect(result.amountCents, 9999);
      expect(result.currencyCode, 'AED');
      expect(result.matchedPatternId, 'custom-1');
    });

    test('amount span covers the numeric capture not the currency prefix', () {
      const body = 'Purchase of SAR 42.50 at Starbucks';
      final result = TransactionParser.parse(
        body,
        customPatterns: [
          ScannerPattern(
            id: 'en-prefix',
            name: 'EN',
            senderMatch: '*',
            amountRegex:
                r'(?:SAR|USD|EUR|GBP|AED)\s*(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?)',
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
      );
      final span = result.fieldSpans
          .where((s) => s.role == FieldRole.amount)
          .first;
      expect(body.substring(span.start, span.end), '42.50');
    });

    test('skips a sender-scoped pattern for a different package', () {
      final pattern = ScannerPattern(
        id: 'bank-only',
        name: 'Bank X',
        senderMatch: 'com.bank.x',
        amountRegex: r'AMT:(\d+\.\d{2})',
        createdAt: DateTime(2026, 1, 1),
      );
      final result = TransactionParser.parse(
        'TXN AMT:99.99 extra',
        customPatterns: [pattern],
        senderPackage: 'com.other.app',
        fallbackCurrency: 'SAR',
      );
      expect(result.matchedPatternId, isNull);
    });

    test('ignores disabled custom patterns', () {
      final pattern = ScannerPattern(
        id: 'disabled',
        name: 'Off',
        senderMatch: '*',
        amountRegex: r'AMT:(\d+\.\d{2})',
        enabled: false,
        createdAt: DateTime(2026, 1, 1),
      );
      final result = TransactionParser.parse(
        'AMT:10.00 random text without clear merchant',
        customPatterns: [pattern],
        fallbackCurrency: 'SAR',
      );
      expect(result.matchedPatternId, isNull);
    });
  });
}
