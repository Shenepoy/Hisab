import 'package:material_ui/material_ui.dart';

import '../domain/transaction_intent.dart';

IconData transactionIntentIcon(ScannerTransactionIntent intent) {
  switch (intent) {
    case ScannerTransactionIntent.auto:
      return Icons.auto_awesome_outlined;
    case ScannerTransactionIntent.expense:
      return Icons.shopping_bag_outlined;
    case ScannerTransactionIntent.income:
      return Icons.south_west_rounded;
    case ScannerTransactionIntent.refund:
      return Icons.replay_rounded;
    case ScannerTransactionIntent.transferIncoming:
      return Icons.call_received_rounded;
    case ScannerTransactionIntent.transferOutgoing:
      return Icons.call_made_rounded;
    case ScannerTransactionIntent.fee:
      return Icons.receipt_long_outlined;
    case ScannerTransactionIntent.cashWithdrawal:
      return Icons.atm_outlined;
    case ScannerTransactionIntent.deposit:
      return Icons.savings_outlined;
    case ScannerTransactionIntent.pending:
      return Icons.schedule_outlined;
    case ScannerTransactionIntent.other:
      return Icons.tune_outlined;
  }
}
