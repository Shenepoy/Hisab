import 'amount_extractor.dart';
import 'parse_models.dart';

/// Currency detection from ISO codes, symbols, and Arabic names.
class CurrencyExtractor {
  CurrencyExtractor._();

  static const aliases = <String, String>{
    'الريال السعودي': 'SAR',
    'ريال سعودي': 'SAR',
    'ريال سعودى': 'SAR',
    'ريال': 'SAR',
    'دولار أمريكي': 'USD',
    'دولار امريكي': 'USD',
    'دولار': 'USD',
    'يورو': 'EUR',
    'جنيه إسترليني': 'GBP',
    'جنيه استرليني': 'GBP',
  };

  static const symbols = <String, String>{
    r'$': 'USD',
    '\u20AC': 'EUR', // €
    '\u00A3': 'GBP', // £
    '\u00A5': 'JPY', // ¥
    '\u20B9': 'INR', // ₹
    '\u20A9': 'KRW', // ₩
    '\u20BA': 'TRY', // ₺
    '\u20BD': 'RUB', // ₽
    '\u20B4': 'UAH', // ₴
    '\u20A6': 'NGN', // ₦
    '\u20A8': 'PKR', // ₨
    '\u20B1': 'PHP', // ₱
    '\u0631.\u0633': 'SAR', // ر.س
    '\u0631.\u0639': 'OMR', // ر.ع
    '\u062F.\u0625': 'AED', // د.إ
    '\u062F.\u0643': 'KWD', // د.ك
    '\u062F.\u0628': 'BHD', // د.ب
    '\u0631.\u0642': 'QAR', // ر.ق
    '\u062C.\u0645': 'EGP', // ج.م
    'R': 'ZAR',
    'RM': 'MYR',
    'Rp': 'IDR',
    'kr': 'SEK',
    'CHF': 'CHF',
  };

  static final isoCodes = RegExp(
    r'\b(USD|EUR|GBP|JPY|INR|SAR|AED|KWD|BHD|OMR|QAR|EGP|TRY|CHF|CAD|AUD|NZD|SGD|HKD|MYR|IDR|PHP|THB|KRW|ZAR|BRL|MXN|PLN|CZK|HUF|SEK|NOK|DKK|NGN|KES|MAD|TND|IQD|LBP|YER|JOD|PKR|BDT|RUB|UAH)\b',
  );

  static final _alpha = RegExp(r'^[A-Za-z]+$');

  static RegExp _symbolPattern(String symbol, {bool caseSensitive = true}) {
    final escaped = RegExp.escape(symbol);
    return RegExp(
      _alpha.hasMatch(symbol) ? '(?<![A-Za-z])$escaped(?![A-Za-z])' : escaped,
      caseSensitive: caseSensitive,
    );
  }

  /// Earliest currency mention in the body (longest wins on ties).
  static Match? firstCurrencyMatch(String body) {
    final matches = <Match>[];
    for (final alias in aliases.keys) {
      final match = RegExp(RegExp.escape(alias)).firstMatch(body);
      if (match != null) matches.add(match);
    }
    final iso = isoCodes.firstMatch(body);
    if (iso != null) matches.add(iso);

    for (final symbol in symbols.keys) {
      final match = _symbolPattern(symbol).firstMatch(body);
      if (match != null) matches.add(match);
    }
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return (b.end - b.start).compareTo(a.end - a.start);
    });
    return matches.first;
  }

  /// ISO code for any currency mentioned in [body], or null.
  static String? extractCurrency(String body) {
    final sortedAliases = aliases.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final alias in sortedAliases) {
      if (body.contains(alias)) return aliases[alias];
    }

    final isoMatch = isoCodes.firstMatch(body);
    if (isoMatch != null) return isoMatch.group(1)?.toUpperCase();

    final sortedSymbols = symbols.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final symbol in sortedSymbols) {
      if (_symbolPattern(symbol, caseSensitive: false).hasMatch(body)) {
        return symbols[symbol];
      }
    }
    return null;
  }

  /// Amount plus currency inside a short snippet such as `(94.83 SAR)`.
  static ParsedCurrencyAmount? parseCurrencyAmount(String text) {
    final amountMatch = AmountExtractor.firstAmountMatch(text);
    if (amountMatch == null) return null;
    final amount = AmountExtractor.parseAmountToCents(
      amountMatch.group(1) ?? amountMatch.group(0)!,
    );
    if (amount == null || amount <= 0) return null;
    final rawCurrency = capturedOrWhole(firstCurrencyMatch(text));
    return ParsedCurrencyAmount(
      amount,
      rawCurrency == null ? null : extractCurrency(rawCurrency),
    );
  }
}
