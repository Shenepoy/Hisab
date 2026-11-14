import '../domain/scanner_filter_rule.dart';
import '../domain/sender_rule.dart';
import '../repository/scanner_repository.dart';
import '../utils/suggested_apps.dart';

/// Replaces plain (non-regex) word filters for one sender.
///
/// Regex rules and whole-sender blocks are left alone. Messaging packages
/// switch to allow-list mode when any bank name is set.
Future<void> replacePlainWordFilters({
  required ScannerRepository repo,
  required String packageName,
  Set<String>? allowWords,
  required Set<String> blockWords,
  required DateTime now,
}) async {
  final existing = await repo.getFilterRules(packageName: packageName);
  final wantedAllow = allowWords
      ?.map((w) => w.trim())
      .where((w) => w.isNotEmpty)
      .toSet();
  final wantedBlock = blockWords
      .map((w) => w.trim())
      .where((w) => w.isNotEmpty)
      .toSet();

  for (final rule in existing) {
    if (rule.isRegex || rule.appliesToWholeSender) continue;
    final word = rule.displayWord;
    final keep = rule.isAllow
        ? (wantedAllow == null || wantedAllow.contains(word))
        : wantedBlock.contains(word);
    if (!keep) {
      await repo.deleteFilterRule(rule.id);
    }
  }

  if (wantedAllow != null) {
    for (final word in wantedAllow) {
      await repo.upsertFilterRule(
        ScannerFilterRule(
          id: '',
          senderPackage: packageName,
          word: word,
          kind: ScannerFilterKind.allow,
          createdAt: now,
        ),
      );
    }
  }

  for (final word in wantedBlock) {
    await repo.upsertFilterRule(
      ScannerFilterRule(
        id: '',
        senderPackage: packageName,
        word: word,
        kind: ScannerFilterKind.block,
        createdAt: now,
      ),
    );
  }

  if (wantedAllow != null && isMessagingScannerPackage(packageName)) {
    final sender = await repo.getSenderRuleByPackage(packageName);
    if (sender != null) {
      await repo.updateSenderRule(
        sender.copyWith(
          filterMode: wantedAllow.isEmpty
              ? SenderFilterMode.all
              : SenderFilterMode.allowWords,
        ),
      );
    }
  }
}
