import '../domain/scanner_filter_rule.dart';

/// Suggested SMS sender labels. Matching is normalized, so "Al Rajhi"
/// also matches titles such as "AlRajhiBank".
const List<String> suggestedBankNames = [
  'Al Rajhi',
  'الراجحي',
  'SNB',
  'الأهلي',
  'Riyad',
  'الرياض',
  'ANB',
  'SABB',
  'BSF',
  'Albilad',
  'البلاد',
  'Alinma',
  'الإنماء',
  'STC Pay',
];

/// Default junk that should never become a draft, including Arabic SMS copy.
const List<String> defaultScannerBlockWords = [
  'otp',
  'verification',
  'one-time password',
  'one time password',
  'security code',
  'رمز التحقق',
  'رمز التفعيل',
  'كلمة المرور لمرة واحدة',
  'maintenance',
  'صيانة',
  'marketing',
  'promo',
  'promotional',
  'advertisement',
  'تسويق',
  'عرض ترويجي',
];

/// Plain (non-regex) allow and block words already stored for a sender.
class SenderWordFilters {
  final Set<String> bankNames;
  final Set<String> blockWords;

  const SenderWordFilters({
    this.bankNames = const {},
    this.blockWords = const {},
  });
}

SenderWordFilters wordFiltersFromRules(Iterable<ScannerFilterRule> rules) {
  final bankNames = <String>{};
  final blockWords = <String>{};
  for (final rule in rules) {
    if (!rule.enabled || rule.isRegex) continue;
    final word = rule.displayWord;
    if (word.isEmpty) continue;
    if (rule.isAllow) {
      bankNames.add(word);
    } else {
      blockWords.add(word);
    }
  }
  return SenderWordFilters(bankNames: bankNames, blockWords: blockWords);
}
