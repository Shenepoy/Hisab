/// Normalizes sender names so "Al Rajhi" matches "AlRajhiBank" / "AL-RAJHI".
String scannerNormalizeToken(String value) {
  return value.toLowerCase().replaceAll(RegExp(r'[\s_\-.\u0640]'), '');
}

/// Case-insensitive, punctuation-insensitive substring match.
bool scannerNormalizedContains(String haystack, String needle) {
  final normalizedNeedle = scannerNormalizeToken(needle);
  if (normalizedNeedle.isEmpty) return false;
  return scannerNormalizeToken(haystack).contains(normalizedNeedle);
}

/// First non-empty line, used when an SMS notification has no title extra.
String scannerFirstLine(String text) {
  return text
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((line) => line.isNotEmpty, orElse: () => '');
}
