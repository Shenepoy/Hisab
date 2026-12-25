import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/utils/even_split.dart';

void main() {
  test('gives leftover cents to the first rows', () {
    expect(splitCentsByUnits(5000, [1, 1, 1]), [1667, 1667, 1666]);
    expect(splitCentsByUnits(10000, [1, 1, 1]), [3334, 3333, 3333]);
    expect(splitCentsByUnits(100, [2, 1]), [67, 33]);
  });

  test('always adds up to the total', () {
    for (var total = 0; total < 250; total++) {
      for (final units in [
        [1],
        [1, 1, 1],
        [3, 1, 2],
        [1, 1, 1, 1, 1, 1, 1],
      ]) {
        final parts = splitCentsByUnits(total, units);
        expect(parts.reduce((a, b) => a + b), total, reason: '$total $units');
        expect(parts.every((cents) => cents >= 0), isTrue);
      }
    }
  });

  test('handles nobody included', () {
    expect(splitCentsByUnits(100, []), isEmpty);
    expect(splitCentsByUnits(100, [0]), [0]);
  });
}
