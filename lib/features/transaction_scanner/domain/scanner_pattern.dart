import 'transaction_intent.dart';

/// A regex-based extraction template for parsing transaction notifications.
///
/// [senderMatch] is `*` for global templates or a concrete package name for a
/// template taught from one sender. [sampleText] keeps the notification the
/// template was taught from so it can be shown and re-tested later.
class ScannerPattern {
  final String id;
  final String name;
  final String senderMatch;
  final String amountRegex;
  final String? currencyRegex;
  final String? cardRegex;
  final String? merchantRegex;
  final String? dateRegex;
  final String? dateFormat;
  final String? sampleText;
  final bool isBuiltIn;
  final bool enabled;
  final int successCount;
  final ScannerTransactionIntent intent;
  final DateTime createdAt;

  const ScannerPattern({
    required this.id,
    required this.name,
    required this.senderMatch,
    required this.amountRegex,
    this.currencyRegex,
    this.cardRegex,
    this.merchantRegex,
    this.dateRegex,
    this.dateFormat,
    this.sampleText,
    this.isBuiltIn = false,
    this.enabled = true,
    this.successCount = 0,
    this.intent = ScannerTransactionIntent.auto,
    required this.createdAt,
  });

  bool get isGlobal => senderMatch.isEmpty || senderMatch == '*';

  ScannerPattern copyWith({
    String? id,
    String? name,
    String? senderMatch,
    String? amountRegex,
    String? currencyRegex,
    String? cardRegex,
    String? merchantRegex,
    String? dateRegex,
    String? dateFormat,
    String? sampleText,
    bool? isBuiltIn,
    bool? enabled,
    int? successCount,
    ScannerTransactionIntent? intent,
    DateTime? createdAt,
  }) {
    return ScannerPattern(
      id: id ?? this.id,
      name: name ?? this.name,
      senderMatch: senderMatch ?? this.senderMatch,
      amountRegex: amountRegex ?? this.amountRegex,
      currencyRegex: currencyRegex ?? this.currencyRegex,
      cardRegex: cardRegex ?? this.cardRegex,
      merchantRegex: merchantRegex ?? this.merchantRegex,
      dateRegex: dateRegex ?? this.dateRegex,
      dateFormat: dateFormat ?? this.dateFormat,
      sampleText: sampleText ?? this.sampleText,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      enabled: enabled ?? this.enabled,
      successCount: successCount ?? this.successCount,
      intent: intent ?? this.intent,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
