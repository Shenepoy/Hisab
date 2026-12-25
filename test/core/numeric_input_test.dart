import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/utils/numeric_input.dart';

void main() {
  test('reads whole amounts in Western, Arabic, and Persian digits', () {
    for (final text in [
      '1500',
      ' 1500 ',
      '1,500',
      '١٥٠٠',
      '١٬٥٠٠',
      '۱۵۰۰',
      '۱٬۵۰۰',
    ]) {
      expect(parseWholeAmount(text), 1500, reason: text);
    }
    expect(parseWholeAmount('0'), 0);
    expect(parseWholeAmount('1,234,567'), 1234567);
    expect(parseWholeAmount('$maxWholeAmount'), maxWholeAmount);
  });

  test('rejects anything that would be stored as a different amount', () {
    for (final text in [
      '',
      'abc',
      '12.50',
      '١٢٫٥٠',
      '12,50',
      '1,2,3',
      '-5',
      '0x1F',
      '${maxWholeAmount + 1}',
      '99999999999999999999',
    ]) {
      expect(parseWholeAmount(text), isNull, reason: text);
    }
  });

  test('rewrites only the digits of a date', () {
    expect(toWesternDigits('٢٥ ديسمبر ٢٠٢٦'), '25 ديسمبر 2026');
    expect(toWesternDigits('25 December 2026'), '25 December 2026');
  });
}
