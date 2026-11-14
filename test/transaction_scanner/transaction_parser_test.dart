import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/field_span.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_pattern.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/services/transaction_parser.dart';

void main() {
  group('TransactionParser.parse', () {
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
      expect(result.intent, ScannerTransactionIntent.refund);
    });

    test('creates a currency span for Arabic SAR notation', () {
      const body = 'تم خصم 150.00 ر.س لدى كريم في الرياض';
      final result = TransactionParser.parse(body);
      final currencySpan = result.fieldSpans
          .where((s) => s.role == FieldRole.currency)
          .single;

      expect(result.currencyCode, 'SAR');
      expect(body.substring(currencySpan.start, currencySpan.end), 'ر.س');
    });

    test('normalizes Arabic currency in a saved pattern', () {
      const body = 'تم خصم 150.00 ر.س لدى كريم';
      final result = TransactionParser.parse(
        body,
        customPatterns: [
          ScannerPattern(
            id: 'arabic-bank',
            name: 'Arabic bank',
            senderMatch: '*',
            amountRegex: r'(\d+\.\d{2})',
            currencyRegex: r'(ر\.س)',
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
      );

      expect(result.currencyCode, 'SAR');
      final currencySpan = result.fieldSpans
          .where((s) => s.role == FieldRole.currency)
          .single;
      expect(body.substring(currencySpan.start, currencySpan.end), 'ر.س');
    });

    test('infers transfer direction, fees, withdrawals, and deposits', () {
      expect(
        TransactionParser.parse('Transfer received 100.00 SAR').intent,
        ScannerTransactionIntent.transferIncoming,
      );
      expect(
        TransactionParser.parse('Transfer sent 100.00 SAR').intent,
        ScannerTransactionIntent.transferOutgoing,
      );
      expect(
        TransactionParser.parse('Salary credited 100.00 SAR').intent,
        ScannerTransactionIntent.income,
      );
      expect(
        TransactionParser.parse('ATM cash withdrawal 100.00 SAR').intent,
        ScannerTransactionIntent.cashWithdrawal,
      );
      expect(
        TransactionParser.parse('Service fee 5.00 SAR').intent,
        ScannerTransactionIntent.fee,
      );
      expect(
        TransactionParser.parse('Interest charge 5.00 SAR').intent,
        ScannerTransactionIntent.fee,
      );
      expect(
        TransactionParser.parse('Cash deposit 100.00 SAR').intent,
        ScannerTransactionIntent.deposit,
      );
      expect(
        TransactionParser.parse('Adjustment 10.00 SAR').intent,
        ScannerTransactionIntent.refund,
      );
    });

    test('uses purchase keywords for expenses and exposes the evidence', () {
      final inference = TransactionParser.inferIntentDetails(
        'شراء إنترنت 100 SAR',
      );

      expect(inference.intent, ScannerTransactionIntent.expense);
      expect(inference.keyword, contains('شراء'));
      expect(inference.usedDefault, isFalse);
    });

    test('uses the configured default when no intent keyword is present', () {
      final result = TransactionParser.parse(
        '100.00 SAR from Store',
        defaultIntent: ScannerTransactionIntent.income,
      );
      final inference = TransactionParser.inferIntentDetails(
        '100.00 SAR from Store',
        defaultIntent: ScannerTransactionIntent.income,
      );

      expect(result.intent, ScannerTransactionIntent.income);
      expect(result.amountCents, -10000);
      expect(inference.keyword, isNull);
      expect(inference.usedDefault, isTrue);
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

    test('parses Arabic internet purchase with an adjacent merchant label', () {
      final result = TransactionParser.parse('''شراء إنترنت
فيزا34.27 SAR
رصيد35.79
لدىHUNGERSTATION
2026-09-13 18:53''');

      expect(result.amountCents, 3427);
      expect(result.currencyCode, 'SAR');
      expect(result.merchantName, 'HUNGERSTATION');
      expect(result.transactionDate, DateTime(2026, 9, 13, 18, 53));
    });

    test('uses the original foreign amount and message conversion amount', () {
      final result = TransactionParser.parse(''' شراء نقاط البيع دولية
فيزا
المبلغ100 MYR (94.83 SAR)  الصرف ≈ 0.9483
الرصيد 959.97
لدى: SUNWAY LOST WORLD WATER
2026-05-30 06:12''');

      expect(result.amountCents, 10000);
      expect(result.currencyCode, 'MYR');
      expect(result.convertedAmountCents, 9483);
      expect(result.convertedCurrencyCode, 'SAR');
      expect(result.conversionRate, closeTo(0.9483, 0.00001));
      expect(result.merchantName, 'SUNWAY LOST WORLD WATER');
      expect(result.transactionDate, DateTime(2026, 5, 30, 6, 12));
      expect(result.confidence, closeTo(0.85, 0.00001));
    });

    test(
      'does not let a legacy built-in pattern hide richer generic fields',
      () {
        final result = TransactionParser.parse(
          ''' شراء نقاط البيع دولية
فيزا
المبلغ100 MYR (94.83 SAR)  الصرف ≈ 0.9483
لدى: SUNWAY LOST WORLD WATER
2026-05-30 06:12''',
          customPatterns: [
            ScannerPattern(
              id: 'legacy-built-in',
              name: 'Legacy built-in',
              senderMatch: '*',
              amountRegex: r'(\d+\.\d{2})',
              isBuiltIn: true,
              createdAt: DateTime(2026, 1, 1),
            ),
          ],
        );

        expect(result.amountCents, 10000);
        expect(result.convertedAmountCents, 9483);
        expect(result.merchantName, 'SUNWAY LOST WORLD WATER');
      },
    );

    test('parses a short merchant and Arabic purchase date', () {
      final result = TransactionParser.parse('''شراء نقاط البيع
 فيزا 15.00 SAR
رصيد 51.96
لدى AL
2026-07-18 05:37''');

      expect(result.amountCents, 1500);
      expect(result.currencyCode, 'SAR');
      expect(result.merchantName, 'AL');
      expect(result.transactionDate, DateTime(2026, 7, 18, 5, 37));
    });

    test('prefers the labeled card over an account number', () {
      final result = TransactionParser.parse('''شراء عبر الإنترنت
بطاقة ائتمانية **4567
مبلغ SAR 67.08
من Amazon Now
حساب **6000
SA
في 2026-09-14 00:25
رصيد 11,390.86 SAR''');

      expect(result.amountCents, 6708);
      expect(result.currencyCode, 'SAR');
      expect(result.cardLastFour, '4567');
      expect(result.merchantName, 'Amazon Now');
      expect(result.transactionDate, DateTime(2026, 9, 14, 0, 25));
    });

    test('parses Arabic Saudi-riyal wording and trailing-star cards', () {
      final result = TransactionParser.parse('''شراء عبر Google Pay
مبلغ: ريال سعودى 171
بطاقة مدى: 5678*
حساب: *6000
من: LAND MARK FOOD
في 2026-09-13 18:49''');

      expect(result.amountCents, 17100);
      expect(result.currencyCode, 'SAR');
      expect(result.cardLastFour, '5678');
      expect(result.merchantName, 'LAND MARK FOOD');
      expect(result.transactionDate, DateTime(2026, 9, 13, 18, 49));
    });

    test(
      'parses time-before-date and due amount in an international purchase',
      () {
        final result = TransactionParser.parse(
          '''شراء دولي إنترنت USD 84.30 - google pay
بطاقة ائتمانية **4567
حساب **6000
من aliexpress- الولايات المتحدة
في 07:32 2026-09-13
رسوم SAR 7.28
سعر صرف 3.76
المبلغ المستحق SAR 323.95
رصيد SAR 10,457.94''',
        );

        expect(result.amountCents, 8430);
        expect(result.currencyCode, 'USD');
        expect(result.convertedAmountCents, 32395);
        expect(result.convertedCurrencyCode, 'SAR');
        expect(result.conversionRate, closeTo(3.76, 0.00001));
        expect(result.feeAmountCents, 728);
        expect(result.feeCurrencyCode, 'SAR');
        expect(result.cardLastFour, '4567');
        expect(result.merchantName, 'aliexpress');
        expect(result.transactionDate, DateTime(2026, 9, 13, 7, 32));
      },
    );

    test('strips a بـ particle attached to a Latin merchant', () {
      final result = TransactionParser.parse('Purchase 12.00 SAR بـStarbucks');
      expect(result.amountCents, 1200);
      expect(result.merchantName, 'Starbucks');
    });

    test('strips a بـ particle attached to an Arabic merchant', () {
      final result = TransactionParser.parse('تم خصم 12.00 ر.س بـكريم');
      expect(result.amountCents, 1200);
      expect(result.merchantName, 'كريم');
    });

    test('parses a YY-MM-DD date after the time', () {
      final result = TransactionParser.parse('''شراء إنترنت 100 SAR
بطاقة 1234* مدى
حساب *6000
من barq
في 04:01 26-09-13''');

      expect(result.amountCents, 10000);
      expect(result.currencyCode, 'SAR');
      expect(result.cardLastFour, '1234');
      expect(result.merchantName, 'barq');
      expect(result.transactionDate, DateTime(2026, 9, 13, 4, 1));
    });
  });

  group('TransactionParser.parseBatch', () {
    test('finds blank-line separated messages and parses each one', () {
      const body = '''شراء إنترنت
فيزا34.27 SAR
لدىHUNGERSTATION
2026-09-13 18:53

شراء نقاط البيع دولية
المبلغ100 MYR (94.83 SAR)
لدى: SUNWAY LOST WORLD WATER
2026-05-30 06:12

شراء نقاط البيع
فيزا 15.00 SAR
لدى AL
2026-07-18 05:37''';

      final messages = TransactionParser.parseBatch(body);

      expect(messages, hasLength(3));
      expect(messages[0].result.amountCents, 3427);
      expect(messages[1].result.amountCents, 10000);
      expect(messages[1].result.convertedAmountCents, 9483);
      expect(messages[1].result.convertedCurrencyCode, 'SAR');
      expect(messages[2].result.amountCents, 1500);
      expect(
        body.substring(messages[0].start, messages[0].end),
        messages[0].text,
      );
      expect(
        body.substring(messages[2].start, messages[2].end),
        messages[2].text,
      );
    });

    test('uses transaction header lines when blank lines are missing', () {
      const body = '''شراء إنترنت 34.27 SAR لدى HUNGERSTATION
2026-09-13 18:53
  شراء نقاط البيع 15.00 SAR لدى AL
2026-07-18 05:37''';

      final messages = TransactionParser.parseBatch(body);

      expect(messages, hasLength(2));
      expect(messages.map((m) => m.result.amountCents), [3427, 1500]);
    });

    test('keeps an unrecognised block intact for manual review', () {
      const body = 'Card notification without a recognised header\n42.00 SAR';

      final messages = TransactionParser.parseBatch(body);

      expect(messages, hasLength(1));
      expect(messages.single.result.amountCents, 4200);
    });
  });
}
