import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/services/transaction_parser.dart';

/// Fixture-driven regression corpus. Each entry is a realistic notification
/// from one of the suggested GCC / wallet senders plus the fields the parser
/// must extract, so a regex change that breaks one bank is visible by name.
void main() {
  final file = File(
    'test/transaction_scanner/fixtures/bank_notifications.json',
  );
  final fixtures = (jsonDecode(file.readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();

  group('parser corpus', () {
    for (final fixture in fixtures) {
      test(fixture['name'] as String, () {
        final expected = fixture['expect'] as Map<String, dynamic>;
        final result = TransactionParser.parse(
          fixture['body'] as String,
          senderPackage: fixture['sender'] as String?,
        );

        if (expected.containsKey('skipReason')) {
          expect(
            result.skipReason.name,
            expected['skipReason'],
            reason: 'skip reason',
          );
          expect(result.amountCents, isNull);
          return;
        }

        expect(result.skipReason, ParseSkipReason.none);
        if (expected.containsKey('amountCents')) {
          expect(result.amountCents, expected['amountCents'], reason: 'amount');
        }
        if (expected.containsKey('currencyCode')) {
          expect(
            result.currencyCode,
            expected['currencyCode'],
            reason: 'currency',
          );
        }
        if (expected.containsKey('convertedAmountCents')) {
          expect(
            result.convertedAmountCents,
            expected['convertedAmountCents'],
            reason: 'converted amount',
          );
        }
        if (expected.containsKey('convertedCurrencyCode')) {
          expect(
            result.convertedCurrencyCode,
            expected['convertedCurrencyCode'],
            reason: 'converted currency',
          );
        }
        if (expected.containsKey('cardLastFour')) {
          expect(result.cardLastFour, expected['cardLastFour'], reason: 'card');
        }
        if (expected.containsKey('merchantContains')) {
          expect(
            result.merchantName?.toLowerCase(),
            contains(expected['merchantContains'] as String),
            reason: 'merchant',
          );
        }
        if (expected.containsKey('intent')) {
          expect(
            result.intent,
            ScannerTransactionIntent.fromStorage(expected['intent'] as String),
            reason: 'intent',
          );
        }
        if (expected.containsKey('minConfidence')) {
          expect(
            result.confidence,
            greaterThanOrEqualTo((expected['minConfidence'] as num).toDouble()),
            reason: 'confidence floor',
          );
        }
        if (expected.containsKey('maxConfidence')) {
          expect(
            result.confidence,
            lessThanOrEqualTo((expected['maxConfidence'] as num).toDouble()),
            reason: 'confidence ceiling',
          );
        }
      });
    }
  });
}
