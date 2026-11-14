import 'transaction_intent.dart';

/// How word filters apply to a whitelisted sender.
enum SenderFilterMode {
  /// Every captured notification is parsed unless a block rule matches.
  all,

  /// Only notifications matching an enabled allow rule are parsed.
  allowWords,

  /// Same as [all]; kept distinct so the UI can highlight that the sender has
  /// block words configured.
  blockWords;

  static SenderFilterMode fromStorage(String? value) {
    switch (value) {
      case 'allow_words':
        return allowWords;
      case 'block_words':
        return blockWords;
      default:
        return all;
    }
  }

  String get storageName {
    switch (this) {
      case all:
        return 'all';
      case allowWords:
        return 'allow_words';
      case blockWords:
        return 'block_words';
    }
  }

  String get labelKey {
    switch (this) {
      case all:
        return 'scanner_filter_mode_all';
      case allowWords:
        return 'scanner_filter_mode_allow_words';
      case blockWords:
        return 'scanner_filter_mode_block_words';
    }
  }
}

/// A whitelist entry for a notification sender.
class SenderRule {
  final String id;
  final String packageName;
  final String? senderLabel;
  final String? senderNumber;
  final String? targetGroupId;
  final ScannerTransactionIntent? defaultIntent;
  final SenderFilterMode filterMode;
  final String? notes;
  final bool enabled;
  final int matchCount;
  final DateTime createdAt;

  const SenderRule({
    required this.id,
    required this.packageName,
    this.senderLabel,
    this.senderNumber,
    this.targetGroupId,
    this.defaultIntent,
    this.filterMode = SenderFilterMode.all,
    this.notes,
    this.enabled = true,
    this.matchCount = 0,
    required this.createdAt,
  });

  SenderRule copyWith({
    String? id,
    String? packageName,
    String? senderLabel,
    String? senderNumber,
    String? targetGroupId,
    ScannerTransactionIntent? defaultIntent,
    SenderFilterMode? filterMode,
    String? notes,
    bool? enabled,
    int? matchCount,
    DateTime? createdAt,
    bool clearTargetGroupId = false,
    bool clearDefaultIntent = false,
  }) {
    return SenderRule(
      id: id ?? this.id,
      packageName: packageName ?? this.packageName,
      senderLabel: senderLabel ?? this.senderLabel,
      senderNumber: senderNumber ?? this.senderNumber,
      targetGroupId: clearTargetGroupId
          ? null
          : (targetGroupId ?? this.targetGroupId),
      defaultIntent: clearDefaultIntent
          ? null
          : (defaultIntent ?? this.defaultIntent),
      filterMode: filterMode ?? this.filterMode,
      notes: notes ?? this.notes,
      enabled: enabled ?? this.enabled,
      matchCount: matchCount ?? this.matchCount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Display name: user label, or cleaned-up package name.
  String get displayName {
    if (senderLabel != null && senderLabel!.isNotEmpty) return senderLabel!;
    final parts = packageName.split('.');
    return parts.length > 1 ? parts.last : packageName;
  }
}
