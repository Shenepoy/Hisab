/// A local rule that prevents unwanted notifications from becoming drafts.
///
/// A rule with no [word] blocks every notification from [senderPackage]. A
/// rule with a word blocks only notifications whose text contains that word
/// or phrase, ignoring case. The package name is deliberately kept exact so a
/// block cannot unexpectedly affect a similarly named application.
class ScannerBlockRule {
  final String id;
  final String senderPackage;
  final String? word;
  final bool enabled;
  final int matchCount;
  final DateTime createdAt;

  const ScannerBlockRule({
    required this.id,
    required this.senderPackage,
    this.word,
    this.enabled = true,
    this.matchCount = 0,
    required this.createdAt,
  });

  ScannerBlockRule copyWith({
    String? id,
    String? senderPackage,
    String? word,
    bool? enabled,
    int? matchCount,
    DateTime? createdAt,
    bool clearWord = false,
  }) {
    return ScannerBlockRule(
      id: id ?? this.id,
      senderPackage: senderPackage ?? this.senderPackage,
      word: clearWord ? null : (word ?? this.word),
      enabled: enabled ?? this.enabled,
      matchCount: matchCount ?? this.matchCount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  bool matches({required String packageName, required String text}) {
    if (!enabled || senderPackage != packageName) return false;
    final needle = word?.trim();
    if (needle == null || needle.isEmpty) return true;
    return text.toLowerCase().contains(needle.toLowerCase());
  }

  bool get blocksEntireSender => word == null || word!.trim().isEmpty;

  String get displayWord => word?.trim() ?? '';
}
