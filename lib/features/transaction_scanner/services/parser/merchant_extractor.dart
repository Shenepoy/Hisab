import '../../domain/field_span.dart';
import '../../utils/annotation_tokens.dart';

/// Merchant, card, and place detection.
class MerchantExtractor {
  MerchantExtractor._();

  static final _merchantPatterns = <RegExp>[
    RegExp(
      r'''(?:\bat|\bfrom|\bto)\s*[:：]?\s*'''
      r'''([A-Za-z][A-Za-z0-9&'./-]*(?:[ \t]+'''
      r'''(?!on\b|in\b|with\b|card\b|account\b|balance\b)'''
      r'''[A-Za-z0-9&'./-]+){0,8})(?=\s|$)''',
      caseSensitive: false,
    ),
    RegExp(
      r'''(?:paid|purchase|payment|spent|debit)\s+(?:at|to|for)\s*[:：]?\s*'''
      r'''([A-Za-z][A-Za-z0-9&'./-]*(?:[ \t]+[A-Za-z0-9&'./-]+){0,8})''',
      caseSensitive: false,
    ),
    RegExp(
      r'''(?:\u0639\u0646\u062F|\u0644\u062F\u0649|\u0645\u0646)\s*[:：]?\s*'''
      r'''([A-Za-z][A-Za-z0-9&'./-]*(?:[ \t]+[A-Za-z0-9&'./-]+){0,8})(?=\s|$)''',
      caseSensitive: false,
    ),
    // بـ / لـ / و attached to a Latin merchant: "بـStarbucks"
    RegExp(
      r'''(?:[\u0628\u0644\u0648\u0643\u0641]\u0640?)\s*[:：]?\s*'''
      r'''([A-Za-z][A-Za-z0-9&'./-]*(?:[ \t]+[A-Za-z0-9&'./-]+){0,8})(?=\s|$)''',
    ),
    RegExp(
      r'(?:\u0639\u0646\u062F|\u0644\u062F\u0649|\u0645\u0646)\s*[:：]?\s*'
      r'([^\d\r\n]{2,50}?)(?=\r?\n|$)',
    ),
    // بـكريم — particle + tatweel + Arabic merchant
    RegExp(
      r'[\u0628\u0644\u0648\u0643\u0641]\u0640\s*[:：]?\s*'
      r'([^\s\d]{2,40})',
    ),
  ];

  static final _labeledCardPatterns = <RegExp>[
    RegExp(
      r'(?:card|visa|بطاقة|فيزا|مدى)[^\d\r\n]{0,30}(\d{4})(?=\*|\b)',
      caseSensitive: false,
    ),
  ];

  static final _cardPatterns = <RegExp>[
    RegExp(
      r'(?:card|ending)\s*(?:in\s+|ending\s+|\*+)?\s*(\d{4})',
      caseSensitive: false,
    ),
    RegExp(r'(\d{4})\*'),
    RegExp(r'\*{1,}(\d{4})'),
    RegExp(r'x{1,4}(\d{4})', caseSensitive: false),
    RegExp(r'(?:ending|ends|last)\s+(\d{4})', caseSensitive: false),
  ];

  static final _placePatterns = <RegExp>[
    RegExp(
      r'(?:in|at)\s+([A-Z][A-Za-z][A-Za-z\s]{1,28}?)(?:\s+on\s|\s*[,.]|\s*$)',
    ),
    RegExp(r'(?:\u0641\u064A)\s+([^\s\d]{2,30})'),
  ];

  static Match? firstMerchantMatch(String body) {
    for (final pattern in _merchantPatterns) {
      final match = pattern.firstMatch(body);
      final raw = cleanMerchant(match?.group(1));
      if (raw != null && raw.length >= 2 && raw.length <= 50) return match;
    }
    return null;
  }

  static String? cleanMerchant(String? raw) {
    if (raw == null) return null;
    final cleaned = stripArabicAttachedParticle(
      raw.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ).replaceFirst(RegExp(r'[\s\-–—:,.]+$'), '').trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  static Match? firstCardMatch(String body) {
    for (final pattern in _labeledCardPatterns) {
      final match = pattern.firstMatch(body);
      final digits = match?.group(1);
      if (digits != null && digits.length == 4) return match;
    }
    for (final pattern in _cardPatterns) {
      final match = pattern.firstMatch(body);
      final digits = match?.group(1);
      if (digits != null && digits.length == 4) return match;
    }
    return null;
  }

  static String? extractPlace(String body, {String? merchant}) {
    for (final pattern in _placePatterns) {
      final match = pattern.firstMatch(body);
      final raw = match?.group(1)?.trim();
      if (raw == null || raw.length < 2) continue;
      if (merchant != null && raw.toLowerCase() == merchant.toLowerCase()) {
        continue;
      }
      return raw;
    }
    return null;
  }

  static List<FieldSpan> placeSpans(String body, String? place) {
    if (place == null || place.isEmpty) return const [];
    final index = body.toLowerCase().indexOf(place.toLowerCase());
    if (index < 0) return const [];
    return [
      FieldSpan(role: FieldRole.place, start: index, end: index + place.length),
    ];
  }
}
