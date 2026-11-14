import '../../domain/field_span.dart';
import '../../domain/transaction_intent.dart';

/// Why a notification was not turned into a draft.
enum ParseSkipReason { none, otp, noAmount }

/// Result of parsing a notification body for transaction data.
class ParseResult {
  final int? amountCents;
  final String? currencyCode;

  /// The amount charged in the statement/base currency, when the notification
  /// includes an explicit conversion or amount-due line.
  final int? convertedAmountCents;
  final String? convertedCurrencyCode;

  /// The converted-currency amount per one unit of the original currency.
  final double? conversionRate;
  final int? feeAmountCents;
  final String? feeCurrencyCode;
  final String? cardLastFour;
  final String? merchantName;
  final String? placeName;
  final DateTime? transactionDate;
  final double confidence;
  final String? matchedPatternId;
  final List<FieldSpan> fieldSpans;
  final ParseSkipReason skipReason;
  final String? suggestedCategory;
  final ScannerTransactionIntent intent;

  const ParseResult({
    this.amountCents,
    this.currencyCode,
    this.convertedAmountCents,
    this.convertedCurrencyCode,
    this.conversionRate,
    this.feeAmountCents,
    this.feeCurrencyCode,
    this.cardLastFour,
    this.merchantName,
    this.placeName,
    this.transactionDate,
    this.confidence = 0.0,
    this.matchedPatternId,
    this.fieldSpans = const [],
    this.skipReason = ParseSkipReason.none,
    this.suggestedCategory,
    this.intent = ScannerTransactionIntent.expense,
  });
}

/// One message found inside a pasted notification batch.
///
/// [start] and [end] refer to offsets in the original pasted string. They
/// make the boundary detector testable and let the UI show exactly which text
/// was treated as one message.
class ParsedNotification {
  final String text;
  final int start;
  final int end;
  final ParseResult result;

  const ParsedNotification({
    required this.text,
    required this.start,
    required this.end,
    required this.result,
  });
}

/// The result of classifying a notification's financial meaning.
///
/// A keyword match is deliberately kept separate from the extraction
/// confidence score. A notification can have perfectly parsed amount fields
/// while still using the configured fallback intent because it contains no
/// intent keyword.
class IntentInference {
  final ScannerTransactionIntent intent;
  final String? keyword;
  final bool usedDefault;

  const IntentInference({
    required this.intent,
    this.keyword,
    this.usedDefault = false,
  });
}

/// A date found in the body together with its character range.
class ParsedDate {
  final DateTime date;
  final int start;
  final int end;

  const ParsedDate(this.date, this.start, this.end);
}

class ParsedCurrencyAmount {
  final int amountCents;
  final String? currencyCode;

  const ParsedCurrencyAmount(this.amountCents, this.currencyCode);
}

class ConversionInfo {
  final int? amountCents;
  final String? currencyCode;
  final double? rate;
  final int? feeAmountCents;
  final String? feeCurrencyCode;

  const ConversionInfo({
    this.amountCents,
    this.currencyCode,
    this.rate,
    this.feeAmountCents,
    this.feeCurrencyCode,
  });

  static const none = ConversionInfo();
}

class TextRange {
  final int start;
  final int end;

  const TextRange(this.start, this.end);
}

/// Span helpers shared by the template and generic paths.
FieldSpan spanForMatch(Match match, FieldRole role) {
  final full = match.group(0);
  final captured = match.groupCount >= 1 ? match.group(1) : null;
  if (full != null && captured != null && captured.isNotEmpty) {
    final offset = full.indexOf(captured);
    if (offset >= 0) {
      return FieldSpan(
        role: role,
        start: match.start + offset,
        end: match.start + offset + captured.length,
      );
    }
  }
  return FieldSpan(role: role, start: match.start, end: match.end);
}

FieldSpan spanForWholeMatch(Match match, FieldRole role) {
  return FieldSpan(role: role, start: match.start, end: match.end);
}

/// First capture group when present, otherwise the whole match.
String? capturedOrWhole(Match? match) {
  if (match == null) return null;
  return match.groupCount >= 1 ? match.group(1) : match.group(0);
}
