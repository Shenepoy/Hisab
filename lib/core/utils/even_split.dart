/// Splits [totalCents] evenly over rows of [units] people. Leftover cents go to
/// the first rows, one per person, so the parts always add up to the total.
List<int> splitCentsByUnits(int totalCents, List<int> units) {
  final totalUnits = units.fold<int>(0, (sum, count) => sum + count);
  if (totalUnits <= 0) return List.filled(units.length, 0);
  final each = totalCents ~/ totalUnits;
  var remainder = totalCents - each * totalUnits;
  return [
    for (final count in units)
      () {
        final extra = remainder.clamp(0, count);
        remainder -= extra;
        return each * count + extra;
      }(),
  ];
}
