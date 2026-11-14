import '../domain/field_span.dart';
import '../domain/scanner_pattern.dart';
import '../domain/transaction_intent.dart';
import 'parser/amount_extractor.dart';
import 'parser/confidence_scorer.dart';
import 'parser/conversion_extractor.dart';
import 'parser/currency_extractor.dart';
import 'parser/date_extractor.dart';
import 'parser/intent_inference.dart';
import 'parser/merchant_extractor.dart';
import 'parser/otp_detector.dart';
import 'parser/parse_models.dart';

export 'parser/parse_models.dart'
    show ParseResult, ParsedNotification, IntentInference, ParseSkipReason;

/// Extracts transaction fields from notification text.
///
/// Orchestrates the extractors under `parser/`: user templates are tried
/// first (sender-bound templates before global ones), then the generic
/// English/Arabic parser. Confidence is produced by [ConfidenceScorer].
class TransactionParser {
  TransactionParser._();

  /// Finds and parses multiple pasted notifications.
  ///
  /// Blank lines are the primary boundary. When a clipboard export has lost
  /// blank lines, common transaction-intent lines such as "Purchase" or
  /// "شراء" start a new message after the previous message already contains
  /// an amount. The detector is deliberately conservative: unrecognised text
  /// stays in the same block for review instead of being silently discarded.
  static List<ParsedNotification> parseBatch(
    String body, {
    String fallbackCurrency = 'SAR',
    List<ScannerPattern> customPatterns = const [],
    String? senderPackage,
    ScannerTransactionIntent defaultIntent = ScannerTransactionIntent.expense,
  }) {
    final ranges = _splitBatch(
      body,
      customPatterns: customPatterns,
      fallbackCurrency: fallbackCurrency,
      senderPackage: senderPackage,
      defaultIntent: defaultIntent,
    );
    return [
      for (final range in ranges)
        ParsedNotification(
          text: body.substring(range.start, range.end),
          start: range.start,
          end: range.end,
          result: parse(
            body.substring(range.start, range.end),
            fallbackCurrency: fallbackCurrency,
            customPatterns: customPatterns,
            senderPackage: senderPackage,
            defaultIntent: defaultIntent,
          ),
        ),
    ];
  }

  /// Returns the message boundaries without running the full parser result.
  static List<({int start, int end})> findBatchBoundaries(String body) {
    return _splitBatch(body)
        .map((range) => (start: range.start, end: range.end))
        .toList(growable: false);
  }

  /// Public amount parser used by the annotator when a span includes symbols.
  static int? parseAmountToCents(String raw) =>
      AmountExtractor.parseAmountToCents(raw);

  /// Public currency parser for a highlighted snippet (`SAR`, `ر.س`, `$`).
  static String? extractCurrencyCode(String raw) =>
      CurrencyExtractor.extractCurrency(raw);

  /// Infers the financial intent without trusting the notification's sign.
  /// This remains a review hint because banks use inconsistent wording.
  static ScannerTransactionIntent inferIntent(
    String body, {
    ScannerTransactionIntent defaultIntent = ScannerTransactionIntent.expense,
  }) => IntentClassifier.infer(body, defaultIntent: defaultIntent).intent;

  /// Returns both the detected intent and the evidence used to choose it.
  static IntentInference inferIntentDetails(
    String body, {
    ScannerTransactionIntent defaultIntent = ScannerTransactionIntent.expense,
  }) => IntentClassifier.infer(body, defaultIntent: defaultIntent);

  /// Parse a notification body and extract transaction fields.
  static ParseResult parse(
    String body, {
    String fallbackCurrency = 'SAR',
    List<ScannerPattern> customPatterns = const [],
    DateTime? notificationDate,
    String? senderPackage,
    ScannerTransactionIntent defaultIntent = ScannerTransactionIntent.expense,
  }) {
    if (OtpDetector.isOtp(body)) {
      return const ParseResult(
        confidence: 0.0,
        skipReason: ParseSkipReason.otp,
      );
    }

    // Sender-bound templates are the most specific evidence, so they run
    // before global ones. Built-in rows from old installs are skipped: they
    // predate the generic parser's Arabic, conversion, and date support and
    // are deleted on startup; the filter only guards the first run.
    final candidates =
        customPatterns.where((p) => p.enabled && !p.isBuiltIn).toList()
          ..sort((a, b) {
            if (a.isGlobal == b.isGlobal) return 0;
            return a.isGlobal ? 1 : -1;
          });
    for (final pattern in candidates) {
      if (!_senderMatches(pattern.senderMatch, senderPackage)) continue;
      final result = _tryPattern(
        body,
        pattern,
        notificationDate,
        fallbackCurrency,
        defaultIntent,
      );
      if (result != null && result.amountCents != null) return result;
    }

    return _genericParse(
      body,
      fallbackCurrency,
      notificationDate,
      defaultIntent,
    );
  }

  static bool _senderMatches(String senderMatch, String? packageName) {
    if (senderMatch.isEmpty || senderMatch == '*') return true;
    if (packageName == null || packageName.isEmpty) return true;
    return packageName == senderMatch || packageName.contains(senderMatch);
  }

  // ── Batch splitting ──

  static List<TextRange> _splitBatch(
    String body, {
    String fallbackCurrency = 'SAR',
    List<ScannerPattern> customPatterns = const [],
    String? senderPackage,
    ScannerTransactionIntent defaultIntent = ScannerTransactionIntent.expense,
  }) {
    if (body.trim().isEmpty) return const [];

    final ranges = <TextRange>[];
    var chunkStart = 0;
    final separator = RegExp(r'\r?\n[ \t]*\r?\n+');
    void addChunk(int start, int end) {
      final range = _trimRange(body, start, end);
      if (range == null) return;
      ranges.addAll(
        _splitChunk(
          body,
          range,
          fallbackCurrency: fallbackCurrency,
          customPatterns: customPatterns,
          senderPackage: senderPackage,
          defaultIntent: defaultIntent,
        ),
      );
    }

    for (final match in separator.allMatches(body)) {
      addChunk(chunkStart, match.start);
      chunkStart = match.end;
    }
    addChunk(chunkStart, body.length);
    return ranges;
  }

  static List<TextRange> _splitChunk(
    String body,
    TextRange chunk, {
    required String fallbackCurrency,
    required List<ScannerPattern> customPatterns,
    required String? senderPackage,
    required ScannerTransactionIntent defaultIntent,
  }) {
    final starts = <int>[];
    for (final match in IntentClassifier.batchStartLine.allMatches(
      body.substring(chunk.start, chunk.end),
    )) {
      final absolute = chunk.start + match.start;
      if (absolute <= chunk.start) continue;
      final before = body.substring(chunk.start, absolute);
      final parsedBefore = parse(
        before,
        fallbackCurrency: fallbackCurrency,
        customPatterns: customPatterns,
        senderPackage: senderPackage,
        defaultIntent: defaultIntent,
      );
      if (parsedBefore.amountCents != null) starts.add(absolute);
    }

    if (starts.isEmpty) return [chunk];

    final ranges = <TextRange>[];
    var start = chunk.start;
    for (final next in starts) {
      final range = _trimRange(body, start, next);
      if (range != null) ranges.add(range);
      start = next;
    }
    final last = _trimRange(body, start, chunk.end);
    if (last != null) ranges.add(last);
    return ranges;
  }

  static TextRange? _trimRange(String body, int start, int end) {
    while (start < end && body[start].trim().isEmpty) {
      start++;
    }
    while (end > start && body[end - 1].trim().isEmpty) {
      end--;
    }
    return start == end ? null : TextRange(start, end);
  }

  // ── Template path ──

  static ParseResult? _tryPattern(
    String body,
    ScannerPattern pattern,
    DateTime? notificationDate,
    String fallbackCurrency,
    ScannerTransactionIntent defaultIntent,
  ) {
    try {
      final amountMatch = RegExp(pattern.amountRegex).firstMatch(body);
      if (amountMatch == null) return null;

      final parsedAmountCents = AmountExtractor.parseAmountToCents(
        amountMatch.group(1) ?? amountMatch.group(0)!,
      );
      if (parsedAmountCents == null || parsedAmountCents <= 0) return null;

      final intentInference = pattern.intent == ScannerTransactionIntent.auto
          ? IntentClassifier.infer(body, defaultIntent: defaultIntent)
          : IntentInference(intent: pattern.intent);
      final inferredIntent = intentInference.intent;

      String? currency;
      Match? currencyMatch;
      if (pattern.currencyRegex != null) {
        currencyMatch = RegExp(pattern.currencyRegex!).firstMatch(body);
        final rawCurrency = capturedOrWhole(currencyMatch);
        currency = rawCurrency == null
            ? null
            : (CurrencyExtractor.extractCurrency(rawCurrency) ?? rawCurrency);
      }

      String? card;
      Match? cardMatch;
      if (pattern.cardRegex != null) {
        cardMatch = RegExp(pattern.cardRegex!).firstMatch(body);
        card = cardMatch?.group(1);
      }

      String? merchant;
      Match? merchantMatch;
      if (pattern.merchantRegex != null) {
        merchantMatch = RegExp(pattern.merchantRegex!).firstMatch(body);
        merchant = MerchantExtractor.cleanMerchant(merchantMatch?.group(1));
      }

      DateTime? date;
      Match? dateMatch;
      if (pattern.dateRegex != null) {
        dateMatch = RegExp(pattern.dateRegex!).firstMatch(body);
        date = DateExtractor.tryParseDate(
          dateMatch?.group(0),
          pattern.dateFormat,
        );
      }
      final parsedDate = date == null
          ? DateExtractor.firstDateMatch(body)
          : null;
      date ??= parsedDate?.date;

      final place = MerchantExtractor.extractPlace(body, merchant: merchant);
      final conversion = ConversionExtractor.extract(
        body,
        primaryAmountCents: parsedAmountCents,
        primaryCurrency: currency,
        intent: inferredIntent,
        fallbackCurrency: fallbackCurrency,
      );

      final confidence = ConfidenceScorer.score(
        ConfidenceSignals(
          hasCurrency: currencyMatch != null,
          hasMerchant: merchant != null,
          hasCard: card != null,
          hasDate: dateMatch != null || parsedDate != null,
          hasPlace: place != null,
          hasIntentEvidence:
              intentInference.keyword != null ||
              pattern.intent != ScannerTransactionIntent.auto,
          fromSenderTemplate: !pattern.isGlobal,
        ),
      );

      final spans = <FieldSpan>[
        spanForMatch(amountMatch, FieldRole.amount),
        if (currencyMatch != null)
          spanForMatch(currencyMatch, FieldRole.currency),
        if (merchantMatch != null)
          spanForMatch(merchantMatch, FieldRole.merchant),
        if (cardMatch != null) spanForMatch(cardMatch, FieldRole.card),
        if (dateMatch != null)
          spanForWholeMatch(dateMatch, FieldRole.date)
        else if (parsedDate != null)
          FieldSpan(
            role: FieldRole.date,
            start: parsedDate.start,
            end: parsedDate.end,
          ),
        ...MerchantExtractor.placeSpans(body, place),
      ];

      return ParseResult(
        amountCents: inferredIntent.signedAmount(parsedAmountCents),
        currencyCode: currency,
        convertedAmountCents: conversion.amountCents,
        convertedCurrencyCode: conversion.currencyCode,
        conversionRate: conversion.rate,
        feeAmountCents: conversion.feeAmountCents,
        feeCurrencyCode: conversion.feeCurrencyCode,
        cardLastFour: card,
        merchantName: merchant,
        placeName: place,
        transactionDate: date ?? notificationDate,
        confidence: confidence,
        matchedPatternId: pattern.id,
        fieldSpans: spans,
        intent: inferredIntent,
      );
    } catch (_) {
      return null;
    }
  }

  // ── Generic path ──

  static ParseResult _genericParse(
    String body,
    String fallbackCurrency,
    DateTime? notificationDate,
    ScannerTransactionIntent defaultIntent,
  ) {
    final amountMatch = AmountExtractor.firstAmountMatch(body);
    final amountCents = amountMatch == null
        ? null
        : AmountExtractor.parseAmountToCents(
            amountMatch.group(1) ?? amountMatch.group(0)!,
          );
    final currencyMatch = CurrencyExtractor.firstCurrencyMatch(body);
    final rawCurrency = capturedOrWhole(currencyMatch);
    var currency = rawCurrency == null
        ? null
        : CurrencyExtractor.extractCurrency(rawCurrency);
    currency ??= CurrencyExtractor.extractCurrency(body) ?? fallbackCurrency;
    final cardMatch = MerchantExtractor.firstCardMatch(body);
    final card = cardMatch?.group(1);
    final merchantMatch = MerchantExtractor.firstMerchantMatch(body);
    final merchant = MerchantExtractor.cleanMerchant(merchantMatch?.group(1));
    final place = MerchantExtractor.extractPlace(body, merchant: merchant);
    final intentInference = IntentClassifier.infer(
      body,
      defaultIntent: defaultIntent,
    );
    final intent = intentInference.intent;
    final parsedDate = DateExtractor.firstDateMatch(body);

    if (amountCents == null || amountCents <= 0) {
      return ParseResult(
        currencyCode: currency,
        merchantName: merchant,
        placeName: place,
        transactionDate: parsedDate?.date ?? notificationDate,
        skipReason: ParseSkipReason.noAmount,
      );
    }

    final confidence = ConfidenceScorer.score(
      ConfidenceSignals(
        hasCurrency: currencyMatch != null,
        hasMerchant: merchant != null,
        hasCard: card != null,
        hasDate: parsedDate != null,
        hasPlace: place != null,
        hasIntentEvidence: intentInference.keyword != null,
      ),
    );

    final conversion = ConversionExtractor.extract(
      body,
      primaryAmountCents: amountCents,
      primaryCurrency: currency,
      intent: intent,
      fallbackCurrency: fallbackCurrency,
    );

    final spans = <FieldSpan>[
      if (amountMatch != null) spanForMatch(amountMatch, FieldRole.amount),
      if (currencyMatch != null)
        spanForMatch(currencyMatch, FieldRole.currency),
      if (merchantMatch != null)
        spanForMatch(merchantMatch, FieldRole.merchant),
      if (cardMatch != null) spanForMatch(cardMatch, FieldRole.card),
      if (parsedDate != null)
        FieldSpan(
          role: FieldRole.date,
          start: parsedDate.start,
          end: parsedDate.end,
        ),
      ...MerchantExtractor.placeSpans(body, place),
    ];

    return ParseResult(
      amountCents: intent.signedAmount(amountCents),
      currencyCode: currency,
      convertedAmountCents: conversion.amountCents,
      convertedCurrencyCode: conversion.currencyCode,
      conversionRate: conversion.rate,
      feeAmountCents: conversion.feeAmountCents,
      feeCurrencyCode: conversion.feeCurrencyCode,
      cardLastFour: card,
      merchantName: merchant,
      placeName: place,
      transactionDate: parsedDate?.date ?? notificationDate,
      confidence: confidence,
      fieldSpans: spans,
      intent: intent,
    );
  }
}
