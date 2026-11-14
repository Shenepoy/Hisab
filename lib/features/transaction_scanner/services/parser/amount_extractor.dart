/// Amount detection and numeric normalisation, including Eastern Arabic
/// digits and both `1,234.56` and `1.234,56` separators.
class AmountExtractor {
  AmountExtractor._();

  static const arabicDigits = <String, String>{
    '\u0660': '0',
    '\u0661': '1',
    '\u0662': '2',
    '\u0663': '3',
    '\u0664': '4',
    '\u0665': '5',
    '\u0666': '6',
    '\u0667': '7',
    '\u0668': '8',
    '\u0669': '9',
    '\u066B': '.',
    '\u066C': ',',
  };

  static final _amountPatterns = <RegExp>[
    RegExp(r'(?<![\d.,])(\d{1,3}(?:,\d{3})*\.\d{1,2})(?![\d])'),
    RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})*,\d{1,2})(?![\d])'),
    RegExp(r'(?<![\d.,])(\d+\.\d{1,2})(?![\d])'),
    RegExp(r'(?<![\d.,])(\d+,\d{1,2})(?![\d])'),
    RegExp(r'(?<![\d.,])(\d{2,})(?![\d])'),
  ];

  /// Amounts introduced by a label such as "Amount", "Paid", or "المبلغ" are
  /// preferred over bare numbers so balances and reference ids lose.
  static final _labeledAmountPatterns = <RegExp>[
    RegExp(
      r'(?:\b(?:amount|paid|purchase|payment|charged|debit|refund|return|spent)\b|'
      r'المبلغ(?!\s*(?:المستحق|المطلوب))|(?:^|[\s:])مبلغ|فيزا|شراء)'
      r'[^\d\r\n]{0,40}'
      r'(\d{1,3}(?:[,\s]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)',
      caseSensitive: false,
    ),
  ];

  static Match? firstAmountMatch(String body) {
    for (final pattern in _labeledAmountPatterns) {
      final match = pattern.firstMatch(body);
      if (match == null) continue;
      final cents = parseAmountToCents(match.group(1) ?? match.group(0)!);
      if (cents != null && cents > 0) return match;
    }
    for (final pattern in _amountPatterns) {
      final match = pattern.firstMatch(body);
      if (match == null) continue;
      final cents = parseAmountToCents(match.group(1) ?? match.group(0)!);
      if (cents != null && cents > 0) return match;
    }
    return null;
  }

  static String normalizeDigits(String raw) {
    var s = raw;
    for (final entry in arabicDigits.entries) {
      s = s.replaceAll(entry.key, entry.value);
    }
    return s;
  }

  static int? parseAmountToCents(String raw) {
    var s = normalizeDigits(raw).replaceAll(RegExp(r'[^\d.,]'), '');
    if (s.isEmpty) return null;

    final lastComma = s.lastIndexOf(',');
    final lastDot = s.lastIndexOf('.');

    double? value;
    if (lastComma > lastDot) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
      value = double.tryParse(s);
    } else {
      s = s.replaceAll(',', '');
      value = double.tryParse(s);
    }

    if (value == null || value <= 0) return null;
    return (value * 100).round();
  }

  static double? parseDecimal(String raw) {
    return double.tryParse(normalizeDigits(raw).replaceAll(',', '.'));
  }
}
