import '../../domain/transaction_intent.dart';
import 'parse_models.dart';

/// Keyword-based intent classification in English and Arabic.
class IntentClassifier {
  IntentClassifier._();

  static final _pending = RegExp(
    r'\b(?:pending|authorization|authorisation|preauthori[sz]ation|hold)\b|معلّق|معلق|قيد التنفيذ',
    caseSensitive: false,
  );

  static final _refund = RegExp(
    r'\b(?:refund(?:ed)?|return(?:ed)?|reversal|reversed|chargeback|cashback|adjustment|credit adjustment)\b|استرداد|استرجاع|إرجاع|ارجاع|مرتجع|عكس|تعديل|تسوية',
    caseSensitive: false,
  );

  static final _transferIncoming = RegExp(
    r'\b(?:transfer received|received transfer|incoming transfer|credited by)\b|تحويل وارد|حوالة واردة|تم إيداع|تم ايداع',
    caseSensitive: false,
  );

  static final _transferOutgoing = RegExp(
    r'\b(?:transfer sent|sent transfer|outgoing transfer|transferred to|wire transfer)\b|تحويل صادر|حوالة صادرة|تم تحويل|تحويل إلى|تحويل الى',
    caseSensitive: false,
  );

  static final _income = RegExp(
    r'\b(?:salary|payroll|income|credited|credit received|received payment|payment received)\b|راتب|دخل|إيراد|استلمت',
    caseSensitive: false,
  );

  static final _fee = RegExp(
    r'\b(?:fee|fees|service charge|commission|surcharge|interest charge|interest)\b|رسوم|عمولة|مصاريف|فائدة|فوائد',
    caseSensitive: false,
  );

  static final _cashWithdrawal = RegExp(
    r'\b(?:cash withdrawal|withdrawal|atm)\b|سحب نقدي|سحب من الصراف|صراف آلي|صراف الي',
    caseSensitive: false,
  );

  static final _deposit = RegExp(
    r'\b(?:cash deposit|deposit)\b|إيداع|ايداع',
    caseSensitive: false,
  );

  static final _expense = RegExp(
    r'\b(?:purchase|purchased|payment|paid|pay|debit|debited|spent|spend|buy|bought|shopping|card purchase)\b|'
    r'شراء|مشتريات|دفع|مدفوع|خصم|مخصوم|سداد|عملية شراء|معاملة شراء',
    caseSensitive: false,
  );

  /// Lines that usually start a new message inside a pasted export.
  static final batchStartLine = RegExp(
    r'^[ \t]*(?:purchase|purchased|payment|paid|debit|debited|spent|buy|bought|'
    r'transfer|refund|refunded|return|reversal|withdrawal|deposit|fee|'
    r'cash|credit|card purchase|'
    r'شراء|تم خصم|خصم|دفع|مشتريات|'
    r'تحويل|حوالة|استرداد|إرجاع|ارجاع|'
    r'سحب|إيداع|ايداع|رسوم|عملية)',
    caseSensitive: false,
    multiLine: true,
  );

  /// Rules are ordered from the most specific state to the broad purchase
  /// fallback, so e.g. "refund for a purchase" remains a refund.
  static final _rules = <MapEntry<ScannerTransactionIntent, RegExp>>[
    MapEntry(ScannerTransactionIntent.pending, _pending),
    MapEntry(ScannerTransactionIntent.refund, _refund),
    MapEntry(ScannerTransactionIntent.transferIncoming, _transferIncoming),
    MapEntry(ScannerTransactionIntent.transferOutgoing, _transferOutgoing),
    MapEntry(ScannerTransactionIntent.income, _income),
    MapEntry(ScannerTransactionIntent.fee, _fee),
    MapEntry(ScannerTransactionIntent.cashWithdrawal, _cashWithdrawal),
    MapEntry(ScannerTransactionIntent.deposit, _deposit),
    MapEntry(ScannerTransactionIntent.expense, _expense),
  ];

  /// Returns both the detected intent and the evidence used to choose it.
  static IntentInference infer(
    String body, {
    ScannerTransactionIntent defaultIntent = ScannerTransactionIntent.expense,
  }) {
    for (final rule in _rules) {
      final match = rule.value.firstMatch(body);
      if (match != null) {
        return IntentInference(intent: rule.key, keyword: match.group(0));
      }
    }

    final fallback = defaultIntent == ScannerTransactionIntent.auto
        ? ScannerTransactionIntent.expense
        : defaultIntent;
    return IntentInference(intent: fallback, usedDefault: true);
  }
}
