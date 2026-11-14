/// Outcome of a captured notification from a watched app.
enum ScannerLogOutcome {
  pending,
  added,
  dismissed,
  ignoredOtp,
  ignoredNoAmount,
  ignoredDuplicate,
  ignoredFilter,
  ignoredError;

  static ScannerLogOutcome fromString(String s) {
    switch (s) {
      case 'ignored_error':
        return ScannerLogOutcome.ignoredError;
      case 'pending':
        return ScannerLogOutcome.pending;
      case 'added':
        return ScannerLogOutcome.added;
      case 'dismissed':
        return ScannerLogOutcome.dismissed;
      case 'ignored_otp':
        return ScannerLogOutcome.ignoredOtp;
      case 'ignored_no_amount':
        return ScannerLogOutcome.ignoredNoAmount;
      case 'ignored_duplicate':
        return ScannerLogOutcome.ignoredDuplicate;
      case 'ignored_filter':
        return ScannerLogOutcome.ignoredFilter;
      default:
        return ScannerLogOutcome.pending;
    }
  }

  String get storageName {
    switch (this) {
      case ScannerLogOutcome.pending:
        return 'pending';
      case ScannerLogOutcome.added:
        return 'added';
      case ScannerLogOutcome.dismissed:
        return 'dismissed';
      case ScannerLogOutcome.ignoredOtp:
        return 'ignored_otp';
      case ScannerLogOutcome.ignoredNoAmount:
        return 'ignored_no_amount';
      case ScannerLogOutcome.ignoredDuplicate:
        return 'ignored_duplicate';
      case ScannerLogOutcome.ignoredFilter:
        return 'ignored_filter';
      case ScannerLogOutcome.ignoredError:
        return 'ignored_error';
    }
  }

  bool get isIgnored =>
      this == ScannerLogOutcome.dismissed ||
      this == ScannerLogOutcome.ignoredOtp ||
      this == ScannerLogOutcome.ignoredNoAmount ||
      this == ScannerLogOutcome.ignoredDuplicate ||
      this == ScannerLogOutcome.ignoredFilter ||
      this == ScannerLogOutcome.ignoredError;

  String get reasonKey {
    switch (this) {
      case ScannerLogOutcome.pending:
        return 'scanner_log_pending';
      case ScannerLogOutcome.added:
        return 'scanner_log_added';
      case ScannerLogOutcome.dismissed:
        return 'scanner_log_dismissed';
      case ScannerLogOutcome.ignoredOtp:
        return 'scanner_log_otp';
      case ScannerLogOutcome.ignoredNoAmount:
        return 'scanner_log_no_amount';
      case ScannerLogOutcome.ignoredDuplicate:
        return 'scanner_log_duplicate';
      case ScannerLogOutcome.ignoredFilter:
        return 'scanner_log_filtered';
      case ScannerLogOutcome.ignoredError:
        return 'scanner_log_error';
    }
  }
}

/// Local history row for a notification the scanner saw.
class ScannerNotificationLog {
  final String id;
  final String senderPackage;
  final String? senderTitle;
  final String rawText;
  final DateTime postedAt;
  final DateTime capturedAt;
  final ScannerLogOutcome outcome;
  final String? reason;
  final int? amountCents;
  final String? currencyCode;
  final int? convertedAmountCents;
  final String? convertedCurrencyCode;
  final double? conversionRate;
  final int? feeAmountCents;
  final String? feeCurrencyCode;
  final String? merchantName;
  final String? placeName;
  final double? latitude;
  final double? longitude;
  final String? locationAddress;
  final String? draftId;
  final String? createdExpenseId;
  final String? targetGroupId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScannerNotificationLog({
    required this.id,
    required this.senderPackage,
    this.senderTitle,
    required this.rawText,
    required this.postedAt,
    required this.capturedAt,
    required this.outcome,
    this.reason,
    this.amountCents,
    this.currencyCode,
    this.convertedAmountCents,
    this.convertedCurrencyCode,
    this.conversionRate,
    this.feeAmountCents,
    this.feeCurrencyCode,
    this.merchantName,
    this.placeName,
    this.latitude,
    this.longitude,
    this.locationAddress,
    this.draftId,
    this.createdExpenseId,
    this.targetGroupId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Fills parsed transaction fields on a freshly built log row.
  ScannerNotificationLog copyWithFields({
    int? amountCents,
    String? currencyCode,
    int? convertedAmountCents,
    String? convertedCurrencyCode,
    double? conversionRate,
    int? feeAmountCents,
    String? feeCurrencyCode,
    String? merchantName,
    String? placeName,
    String? draftId,
    String? targetGroupId,
  }) {
    return ScannerNotificationLog(
      id: id,
      senderPackage: senderPackage,
      senderTitle: senderTitle,
      rawText: rawText,
      postedAt: postedAt,
      capturedAt: capturedAt,
      outcome: outcome,
      reason: reason,
      amountCents: amountCents ?? this.amountCents,
      currencyCode: currencyCode ?? this.currencyCode,
      convertedAmountCents: convertedAmountCents ?? this.convertedAmountCents,
      convertedCurrencyCode:
          convertedCurrencyCode ?? this.convertedCurrencyCode,
      conversionRate: conversionRate ?? this.conversionRate,
      feeAmountCents: feeAmountCents ?? this.feeAmountCents,
      feeCurrencyCode: feeCurrencyCode ?? this.feeCurrencyCode,
      merchantName: merchantName ?? this.merchantName,
      placeName: placeName ?? this.placeName,
      latitude: latitude,
      longitude: longitude,
      locationAddress: locationAddress,
      draftId: draftId ?? this.draftId,
      createdExpenseId: createdExpenseId,
      targetGroupId: targetGroupId ?? this.targetGroupId,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  ScannerNotificationLog copyWith({
    String? id,
    ScannerLogOutcome? outcome,
    String? reason,
    String? draftId,
    String? createdExpenseId,
    String? targetGroupId,
    DateTime? updatedAt,
  }) {
    return ScannerNotificationLog(
      id: id ?? this.id,
      senderPackage: senderPackage,
      senderTitle: senderTitle,
      rawText: rawText,
      postedAt: postedAt,
      capturedAt: capturedAt,
      outcome: outcome ?? this.outcome,
      reason: reason ?? this.reason,
      amountCents: amountCents,
      currencyCode: currencyCode,
      convertedAmountCents: convertedAmountCents,
      convertedCurrencyCode: convertedCurrencyCode,
      conversionRate: conversionRate,
      feeAmountCents: feeAmountCents,
      feeCurrencyCode: feeCurrencyCode,
      merchantName: merchantName,
      placeName: placeName,
      latitude: latitude,
      longitude: longitude,
      locationAddress: locationAddress,
      draftId: draftId ?? this.draftId,
      createdExpenseId: createdExpenseId ?? this.createdExpenseId,
      targetGroupId: targetGroupId ?? this.targetGroupId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
