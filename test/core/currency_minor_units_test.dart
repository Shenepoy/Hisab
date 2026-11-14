import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/utils/currency_helpers.dart';

void main() {
  test('trailing .00 stays a fraction for zero-decimal currencies', () {
    expect(CurrencyHelpers.parseMajorToMinor('25.00', 'JPY'), 25);
    expect(CurrencyHelpers.parseMajorToMinor('25', 'JPY'), 25);
    expect(CurrencyHelpers.formatMinorAsMajorInput(25, 'JPY'), '25');
  });

  test('two-decimal currencies still store cents', () {
    expect(CurrencyHelpers.parseMajorToMinor('25.00', 'SAR'), 2500);
    expect(CurrencyHelpers.formatMinorAsMajorInput(2500, 'SAR'), '25.00');
  });

  test('three-decimal currencies keep the third digit', () {
    expect(CurrencyHelpers.parseMajorToMinor('1.500', 'KWD'), 1500);
    expect(CurrencyHelpers.formatMinorAsMajorInput(1500, 'KWD'), '1.500');
  });
}
