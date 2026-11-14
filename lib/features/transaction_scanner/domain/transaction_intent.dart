/// The financial meaning inferred from a notification before user review.
///
/// [auto] is used only by saved patterns. Drafts always store a concrete
/// intent, defaulting to [expense] for rows created by older app versions.
enum ScannerTransactionIntent {
  auto,
  expense,
  income,
  refund,
  transferIncoming,
  transferOutgoing,
  fee,
  cashWithdrawal,
  deposit,
  pending,
  other;

  static ScannerTransactionIntent fromStorage(
    String? value, {
    ScannerTransactionIntent fallback = ScannerTransactionIntent.expense,
  }) {
    switch (value) {
      case 'auto':
        return auto;
      case 'expense':
        return expense;
      case 'income':
        return income;
      case 'refund':
        return refund;
      case 'transfer_in':
        return transferIncoming;
      case 'transfer_out':
        return transferOutgoing;
      case 'fee':
        return fee;
      case 'cash_withdrawal':
        return cashWithdrawal;
      case 'deposit':
        return deposit;
      case 'pending':
        return pending;
      case 'other':
        return other;
      default:
        return fallback;
    }
  }

  String get storageName {
    switch (this) {
      case auto:
        return 'auto';
      case expense:
        return 'expense';
      case income:
        return 'income';
      case refund:
        return 'refund';
      case transferIncoming:
        return 'transfer_in';
      case transferOutgoing:
        return 'transfer_out';
      case fee:
        return 'fee';
      case cashWithdrawal:
        return 'cash_withdrawal';
      case deposit:
        return 'deposit';
      case pending:
        return 'pending';
      case other:
        return 'other';
    }
  }

  String get labelKey {
    switch (this) {
      case auto:
        return 'scanner_intent_auto';
      case expense:
        return 'scanner_intent_expense';
      case income:
        return 'scanner_intent_income';
      case refund:
        return 'scanner_intent_refund';
      case transferIncoming:
        return 'scanner_intent_transfer_in';
      case transferOutgoing:
        return 'scanner_intent_transfer_out';
      case fee:
        return 'scanner_intent_fee';
      case cashWithdrawal:
        return 'scanner_intent_cash_withdrawal';
      case deposit:
        return 'scanner_intent_deposit';
      case pending:
        return 'scanner_intent_pending';
      case other:
        return 'scanner_intent_other';
    }
  }

  bool get isIncoming =>
      this == income ||
      this == refund ||
      this == transferIncoming ||
      this == deposit;

  bool get isPending => this == pending;

  int signedAmount(int cents) => isIncoming ? -cents.abs() : cents.abs();
}
