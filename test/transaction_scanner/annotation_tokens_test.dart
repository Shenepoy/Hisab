import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/utils/annotation_tokens.dart';

void main() {
  group('tokenizeAnnotationBody', () {
    test('keeps ordinary words and decimal amounts together', () {
      const body = 'Paid 42.50 SAR';
      final tokens = tokenizeAnnotationBody(body);
      expect(tokens.map((t) => body.substring(t.start, t.end)).toList(), [
        'Paid',
        '42.50',
        'SAR',
      ]);
    });

    test('splits an Arabic particle attached to a Latin merchant', () {
      const body = 'Paid at بـStarbucks';
      final tokens = tokenizeAnnotationBody(body);
      expect(tokens.map((t) => body.substring(t.start, t.end)).toList(), [
        'Paid',
        'at',
        'بـ',
        'Starbucks',
      ]);
    });

    test('splits an Arabic label glued to a Latin merchant', () {
      const body = 'لدىHUNGERSTATION';
      final tokens = tokenizeAnnotationBody(body);
      expect(tokens.map((t) => body.substring(t.start, t.end)).toList(), [
        'لدى',
        'HUNGERSTATION',
      ]);
    });

    test('keeps Arabic currency punctuation in one token', () {
      const body = '150.00 ر.س';
      final tokens = tokenizeAnnotationBody(body);
      expect(tokens.map((t) => body.substring(t.start, t.end)).toList(), [
        '150.00',
        'ر.س',
      ]);
    });
  });

  group('nudgeAnnotationRange', () {
    test('moves each side by one character and rejects empty ranges', () {
      const body = 'Paid 42.50';
      final amountStart = body.indexOf('42.50');
      final amountEnd = amountStart + '42.50'.length;

      final grownStart = nudgeAnnotationRange(
        body,
        start: amountStart,
        end: amountEnd,
        startDelta: -1,
      );
      expect(body.substring(grownStart.start, grownStart.end), ' 42.50');

      final shrunkEnd = nudgeAnnotationRange(
        body,
        start: amountStart,
        end: amountEnd,
        endDelta: -1,
      );
      expect(body.substring(shrunkEnd.start, shrunkEnd.end), '42.5');

      final rejected = nudgeAnnotationRange(
        body,
        start: amountStart,
        end: amountStart + 1,
        startDelta: 1,
      );
      expect(rejected.start, amountStart);
      expect(rejected.end, amountStart + 1);
    });
  });

  group('stripArabicAttachedParticle', () {
    test('drops بـ before a Latin merchant', () {
      expect(stripArabicAttachedParticle('بـStarbucks'), 'Starbucks');
      expect(stripArabicAttachedParticle('بStarbucks'), 'Starbucks');
    });

    test('drops بـ before an Arabic merchant', () {
      expect(stripArabicAttachedParticle('بـكريم'), 'كريم');
    });

    test('leaves ordinary Arabic words intact', () {
      expect(stripArabicAttachedParticle('بريد'), 'بريد');
      expect(stripArabicAttachedParticle('Starbucks'), 'Starbucks');
    });
  });
}
