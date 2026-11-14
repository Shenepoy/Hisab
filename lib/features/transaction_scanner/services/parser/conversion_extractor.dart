import '../../domain/transaction_intent.dart';
import 'amount_extractor.dart';
import 'currency_extractor.dart';
import 'parse_models.dart';

/// Foreign-currency conversion, exchange rate, and fee lines.
class ConversionExtractor {
  ConversionExtractor._();

  static final _dueLine = RegExp(
    r'(?:المبلغ\s+(?:المستحق|المطلوب)|'
    r'(?:amount|total)\s+(?:due|charged|payable)|charged\s+amount)[^\r\n]*',
    caseSensitive: false,
  );
  static final _parenthesised = RegExp(r'\(([^)]*)\)');
  static final _rate = RegExp(
    r'(?:سعر\s*الصرف|سعر\s*صرف|الصرف|exchange\s*rate|rate)'
    r'\s*(?:[:=≈~\-]\s*|\s+)'
    r'([0-9]+(?:[.,][0-9]+)?)',
    caseSensitive: false,
  );
  static final _feeLine = RegExp(
    r'(?:رسوم|fee(?:s)?|service\s+charge|commission)[^\r\n]*',
    caseSensitive: false,
  );

  static ConversionInfo extract(
    String body, {
    required int primaryAmountCents,
    required String? primaryCurrency,
    required ScannerTransactionIntent intent,
    required String fallbackCurrency,
  }) {
    ParsedCurrencyAmount? converted;

    final dueMatch = _dueLine.firstMatch(body);
    if (dueMatch != null) {
      converted = CurrencyExtractor.parseCurrencyAmount(dueMatch.group(0)!);
    }

    if (converted == null) {
      for (final match in _parenthesised.allMatches(body)) {
        final parsed = CurrencyExtractor.parseCurrencyAmount(match.group(1)!);
        if (parsed != null) {
          converted = parsed;
          break;
        }
      }
    }

    final rateMatch = _rate.firstMatch(body);
    final rate = rateMatch == null
        ? null
        : AmountExtractor.parseDecimal(rateMatch.group(1)!);

    final feeMatch = _feeLine.firstMatch(body);
    final fee = feeMatch == null
        ? null
        : CurrencyExtractor.parseCurrencyAmount(feeMatch.group(0)!);

    var convertedAmount = converted?.amountCents;
    var convertedCurrency = converted?.currencyCode;
    if (convertedAmount == null && rate != null && rate > 0) {
      convertedAmount = (primaryAmountCents * rate).round();
      convertedCurrency = fallbackCurrency;
    }

    var effectiveRate = rate;
    if (effectiveRate == null &&
        convertedAmount != null &&
        primaryAmountCents > 0 &&
        convertedCurrency != null &&
        convertedCurrency != primaryCurrency) {
      effectiveRate = convertedAmount / primaryAmountCents;
    }

    if (convertedAmount == null && fee == null && effectiveRate == null) {
      return ConversionInfo.none;
    }

    return ConversionInfo(
      amountCents: convertedAmount == null
          ? null
          : intent.signedAmount(convertedAmount),
      currencyCode: convertedCurrency,
      rate: effectiveRate,
      feeAmountCents: fee?.amountCents,
      feeCurrencyCode: fee?.currencyCode,
    );
  }
}
