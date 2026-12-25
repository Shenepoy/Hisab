const _easternDigits = '٠١٢٣٤٥٦٧٨٩';
const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';
final _nonWesternDigit = RegExp('[$_easternDigits$_persianDigits]');
final _groupedWholeNumber = RegExp(r'^\+?\d{1,3}(,\d{3})+$');

/// Largest whole amount that still fits the ledger once scaled to minor units.
const int maxWholeAmount = 1000000000000;

/// Rewrites Arabic and Persian digits as 0-9, leaving other text alone.
///
/// Amounts always use Western digits, so dates shown beside them do too.
String toWesternDigits(String text) =>
    text.replaceAllMapped(_nonWesternDigit, (match) {
      final digit = match[0]!;
      final eastern = _easternDigits.indexOf(digit);
      return '${eastern >= 0 ? eastern : _persianDigits.indexOf(digit)}';
    });

/// Parses a whole amount of zero or more, typed with Western, Arabic, or
/// Persian digits. Commas count only as thousands separators, so `12,50` is
/// rejected instead of being read as 1250.
///
/// Returns null when [value] is not such a number. Callers must treat null as
/// invalid input, never as "no amount".
int? parseWholeAmount(String value) {
  final western = toWesternDigits(value.trim()).replaceAll('٬', ',');
  final amount = int.tryParse(
    _groupedWholeNumber.hasMatch(western)
        ? western.replaceAll(',', '')
        : western,
    radix: 10,
  );
  return amount == null || amount < 0 || amount > maxWholeAmount
      ? null
      : amount;
}
