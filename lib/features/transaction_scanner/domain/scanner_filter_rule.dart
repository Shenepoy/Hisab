import '../utils/scanner_text.dart';
import '../utils/suggested_apps.dart';

/// Whether a filter rule drops or keeps matching notifications.
enum ScannerFilterKind {
  block,
  allow;

  static ScannerFilterKind fromStorage(String? value) =>
      value == 'allow' ? allow : block;

  String get storageName => this == allow ? 'allow' : 'block';
}

/// A local rule that decides whether a captured notification may become a
/// draft.
///
/// A [ScannerFilterKind.block] rule with no [word] blocks every notification
/// from [senderPackage]. With a word (or regex) it blocks only matching text.
/// A [ScannerFilterKind.allow] rule is consulted only when the sender is in
/// allow-list mode: notifications from that sender must match at least one
/// enabled allow rule. Block rules always win over allow rules.
///
/// The package name is deliberately kept exact so a rule cannot unexpectedly
/// affect a similarly named application.
class ScannerFilterRule {
  final String id;
  final String senderPackage;
  final String? word;
  final ScannerFilterKind kind;
  final bool isRegex;
  final bool enabled;
  final int matchCount;
  final DateTime createdAt;

  const ScannerFilterRule({
    required this.id,
    required this.senderPackage,
    this.word,
    this.kind = ScannerFilterKind.block,
    this.isRegex = false,
    this.enabled = true,
    this.matchCount = 0,
    required this.createdAt,
  });

  ScannerFilterRule copyWith({
    String? id,
    String? senderPackage,
    String? word,
    ScannerFilterKind? kind,
    bool? isRegex,
    bool? enabled,
    int? matchCount,
    DateTime? createdAt,
    bool clearWord = false,
  }) {
    return ScannerFilterRule(
      id: id ?? this.id,
      senderPackage: senderPackage ?? this.senderPackage,
      word: clearWord ? null : (word ?? this.word),
      kind: kind ?? this.kind,
      isRegex: isRegex ?? this.isRegex,
      enabled: enabled ?? this.enabled,
      matchCount: matchCount ?? this.matchCount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  bool get isBlock => kind == ScannerFilterKind.block;
  bool get isAllow => kind == ScannerFilterKind.allow;

  /// Whether this allow rule should match the SMS sender name rather than
  /// the full notification body.
  bool get matchesSenderName =>
      isAllow && isMessagingScannerPackage(senderPackage);

  /// Text the rule inspects: sender title for bank-name allows on messaging
  /// apps, otherwise the full notification.
  String haystack({required String text, String? senderTitle}) {
    if (!matchesSenderName) return text;
    final title = senderTitle?.trim();
    if (title != null && title.isNotEmpty) return title;
    return scannerFirstLine(text);
  }

  /// Whether the rule's text condition matches [text] for [packageName].
  bool matches({
    required String packageName,
    required String text,
    String? senderTitle,
  }) {
    if (!enabled || senderPackage != packageName) return false;
    final needle = word?.trim();
    if (needle == null || needle.isEmpty) return true;
    final target = haystack(text: text, senderTitle: senderTitle);
    if (isRegex) {
      final regex = compiledRegex;
      if (regex == null) return false;
      return regex.hasMatch(target);
    }
    if (matchesSenderName) {
      return scannerNormalizedContains(target, needle);
    }
    return target.toLowerCase().contains(needle.toLowerCase());
  }

  /// The compiled regex, or null when [word] is not a valid pattern. Invalid
  /// user regexes never throw during a flush; they simply do not match.
  RegExp? get compiledRegex {
    final source = word?.trim();
    if (source == null || source.isEmpty) return null;
    try {
      return RegExp(source, caseSensitive: false, unicode: true);
    } on FormatException {
      return null;
    }
  }

  bool get appliesToWholeSender => word == null || word!.trim().isEmpty;

  /// Backwards-compatible name used by older block-rule call sites.
  bool get blocksEntireSender => isBlock && appliesToWholeSender;

  String get displayWord => word?.trim() ?? '';
}
