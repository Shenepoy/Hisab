import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/draft_transaction.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_filter_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_row_mappers.dart';

void main() {
  group('scannerParseBool', () {
    test('handles bool, int, and string forms', () {
      expect(scannerParseBool(true), isTrue);
      expect(scannerParseBool(1), isTrue);
      expect(scannerParseBool('1'), isTrue);
      expect(scannerParseBool(false), isFalse);
      expect(scannerParseBool(0), isFalse);
      expect(scannerParseBool(null), isFalse);
    });
  });

  group('draftTransactionFromRow', () {
    test('maps columns into DraftTransaction', () {
      final draft = draftTransactionFromRow({
        'id': 'd1',
        'personal_group_id': 'g1',
        'amount_cents': 2500,
        'currency_code': 'SAR',
        'converted_amount_cents': 2370,
        'converted_currency_code': 'SAR',
        'conversion_rate': 0.948,
        'fee_amount_cents': 15,
        'fee_currency_code': 'SAR',
        'card_last_four': '1234',
        'merchant_name': 'Cafe',
        'merchant_category': null,
        'transaction_date': '2026-01-02T10:00:00.000Z',
        'captured_at': '2026-01-02T10:01:00.000Z',
        'latitude': 24.7,
        'longitude': 46.7,
        'location_address': 'Riyadh, Saudi Arabia',
        'raw_notification_text': 'Paid 25.00',
        'sender_package': 'com.bank',
        'sender_title': 'Bank',
        'status': 'pending',
        'matched_pattern_id': null,
        'confidence': 0.8,
        'created_expense_id': null,
        'created_at': '2026-01-02T10:01:00.000Z',
        'updated_at': '2026-01-02T10:01:00.000Z',
      });

      expect(draft.id, 'd1');
      expect(draft.targetGroupId, 'g1');
      expect(draft.amountCents, 2500);
      expect(draft.currencyCode, 'SAR');
      expect(draft.convertedAmountCents, 2370);
      expect(draft.convertedCurrencyCode, 'SAR');
      expect(draft.conversionRate, 0.948);
      expect(draft.feeAmountCents, 15);
      expect(draft.feeCurrencyCode, 'SAR');
      expect(draft.intent, ScannerTransactionIntent.expense);
      expect(draft.merchantName, 'Cafe');
      expect(draft.status, DraftStatus.pending);
      expect(draft.confidence, 0.8);
      expect(draft.hasLocation, isTrue);
      expect(draft.locationAddress, 'Riyadh, Saudi Arabia');
    });
  });

  group('senderRuleFromRow / scannerPatternFromRow', () {
    test('maps enabled flags from integers', () {
      final rule = senderRuleFromRow({
        'id': 'r1',
        'package_name': 'com.bank',
        'sender_label': 'Bank',
        'sender_number': null,
        'enabled': 1,
        'match_count': 3,
        'created_at': '2026-01-01T00:00:00.000Z',
      });
      expect(rule.enabled, isTrue);
      expect(rule.matchCount, 3);

      final pattern = scannerPatternFromRow({
        'id': 'p1',
        'name': 'Bank',
        'sender_match': 'com.bank',
        'amount_regex': r'(\d+\.\d{2})',
        'currency_regex': null,
        'card_regex': null,
        'merchant_regex': null,
        'date_regex': null,
        'date_format': null,
        'is_built_in': 0,
        'enabled': 1,
        'success_count': 2,
        'created_at': '2026-01-01T00:00:00.000Z',
      });
      expect(pattern.isBuiltIn, isFalse);
      expect(pattern.enabled, isTrue);
      expect(pattern.successCount, 2);
      expect(pattern.intent, ScannerTransactionIntent.auto);
    });
  });

  test('maps a notification filter rule with legacy defaults', () {
    final rule = scannerFilterRuleFromRow({
      'id': 'b1',
      'sender_package': 'com.bank',
      'word': 'promotion',
      'enabled': 1,
      'match_count': 4,
      'created_at': '2026-01-01T00:00:00.000Z',
    });

    expect(rule, isA<ScannerFilterRule>());
    expect(rule.senderPackage, 'com.bank');
    expect(rule.word, 'promotion');
    expect(rule.matchCount, 4);
    expect(rule.enabled, isTrue);
    expect(rule.kind, ScannerFilterKind.block);
    expect(rule.isRegex, isFalse);

    final allow = scannerFilterRuleFromRow({
      'id': 'a1',
      'sender_package': 'com.bank',
      'word': r'purchase\s+of',
      'kind': 'allow',
      'is_regex': 1,
      'enabled': 1,
      'match_count': 0,
      'created_at': '2026-01-01T00:00:00.000Z',
    });
    expect(allow.kind, ScannerFilterKind.allow);
    expect(allow.isRegex, isTrue);
  });

  test('maps new sender rule columns and tolerates their absence', () {
    final legacy = senderRuleFromRow({
      'id': 'r1',
      'package_name': 'com.bank',
      'enabled': 1,
      'match_count': 0,
      'created_at': '2026-01-01T00:00:00.000Z',
    });
    expect(legacy.filterMode, SenderFilterMode.all);
    expect(legacy.defaultIntent, isNull);

    final full = senderRuleFromRow({
      'id': 'r2',
      'package_name': 'com.bank',
      'default_intent': 'income',
      'filter_mode': 'allow_words',
      'notes': 'salary account',
      'enabled': 1,
      'match_count': 0,
      'created_at': '2026-01-01T00:00:00.000Z',
    });
    expect(full.filterMode, SenderFilterMode.allowWords);
    expect(full.defaultIntent, ScannerTransactionIntent.income);
    expect(full.notes, 'salary account');
  });

  test('prefers target_group_id over the legacy destination column', () {
    final draft = draftTransactionFromRow({
      'id': 'd2',
      'personal_group_id': 'old',
      'target_group_id': 'new',
      'amount_cents': 100,
      'currency_code': 'SAR',
      'transaction_date': '2026-01-02T10:00:00.000Z',
      'captured_at': '2026-01-02T10:01:00.000Z',
      'raw_notification_text': 'x',
      'sender_package': 'com.bank',
      'created_at': '2026-01-02T10:01:00.000Z',
      'updated_at': '2026-01-02T10:01:00.000Z',
    });
    expect(draft.targetGroupId, 'new');
  });

  test('maps a captured address on notification history', () {
    final log = notificationLogFromRow({
      'id': 'log-1',
      'sender_package': 'com.bank',
      'sender_title': 'Bank',
      'raw_text': 'Paid 25 SAR',
      'posted_at': '2026-01-02T10:00:00.000Z',
      'captured_at': '2026-01-02T10:00:01.000Z',
      'outcome': 'pending',
      'reason': null,
      'amount_cents': 2500,
      'currency_code': 'SAR',
      'merchant_name': 'Cafe',
      'place_name': null,
      'latitude': 24.7,
      'longitude': 46.7,
      'location_address': 'Riyadh, Saudi Arabia',
      'created_at': '2026-01-02T10:00:01.000Z',
      'updated_at': '2026-01-02T10:00:01.000Z',
    });

    expect(log.latitude, 24.7);
    expect(log.longitude, 46.7);
    expect(log.locationAddress, 'Riyadh, Saudi Arabia');
  });
}
