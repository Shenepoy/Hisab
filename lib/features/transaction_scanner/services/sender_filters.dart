import '../domain/scanner_filter_rule.dart';
import '../domain/sender_rule.dart';
import '../utils/suggested_apps.dart';

/// Why a notification was dropped by sender filters.
enum SenderFilterVerdict { allowed, blockedSender, blockedWord, notAllowed }

class SenderFilterDecision {
  final SenderFilterVerdict verdict;
  final ScannerFilterRule? matchedRule;

  const SenderFilterDecision(this.verdict, {this.matchedRule});

  bool get allowed => verdict == SenderFilterVerdict.allowed;

  /// Stable reason string stored on the notification log.
  String? get reason {
    switch (verdict) {
      case SenderFilterVerdict.allowed:
        return null;
      case SenderFilterVerdict.blockedSender:
        return 'blocked_sender';
      case SenderFilterVerdict.blockedWord:
        return 'blocked_word';
      case SenderFilterVerdict.notAllowed:
        return 'not_in_allow_list';
    }
  }
}

/// Applies block rules first, then the sender's allow-list mode.
SenderFilterDecision evaluateSenderFilters({
  required String packageName,
  required String text,
  String? senderTitle,
  required SenderRule? sender,
  required List<ScannerFilterRule> rules,
}) {
  final forSender = rules.where(
    (r) => r.enabled && r.senderPackage == packageName,
  );

  for (final rule in forSender.where((r) => r.isBlock)) {
    if (rule.matches(
      packageName: packageName,
      text: text,
      senderTitle: senderTitle,
    )) {
      return SenderFilterDecision(
        rule.appliesToWholeSender
            ? SenderFilterVerdict.blockedSender
            : SenderFilterVerdict.blockedWord,
        matchedRule: rule,
      );
    }
  }

  if (sender?.filterMode == SenderFilterMode.allowWords) {
    final allowRules = forSender.where((r) => r.isAllow).toList();
    if (allowRules.isEmpty) {
      // Allow-list mode with no rules would silently drop everything; treat
      // it as "all" so a half-configured sender still produces drafts.
      return const SenderFilterDecision(SenderFilterVerdict.allowed);
    }
    for (final rule in allowRules) {
      if (rule.matches(
        packageName: packageName,
        text: text,
        senderTitle: senderTitle,
      )) {
        return SenderFilterDecision(
          SenderFilterVerdict.allowed,
          matchedRule: rule,
        );
      }
    }
    return const SenderFilterDecision(SenderFilterVerdict.notAllowed);
  }

  return const SenderFilterDecision(SenderFilterVerdict.allowed);
}

/// Plain (non-regex) block words per package, for the native capture layer.
Map<String, List<String>> nativeBlockWordsByPackage(
  List<ScannerFilterRule> rules,
) {
  final out = <String, List<String>>{};
  for (final rule in rules) {
    if (!rule.enabled || !rule.isBlock || rule.isRegex) continue;
    final word = rule.word?.trim();
    if (word == null || word.isEmpty) continue;
    out.putIfAbsent(rule.senderPackage, () => []).add(word);
  }
  return out;
}

/// Plain allow words for messaging packages, pushed to the native listener
/// so SMS that is not from a whitelisted bank is dropped before the queue.
Map<String, List<String>> nativeAllowWordsByPackage(
  List<ScannerFilterRule> rules,
) {
  final out = <String, List<String>>{};
  for (final rule in rules) {
    if (!rule.enabled || !rule.isAllow || rule.isRegex) continue;
    if (!isMessagingScannerPackage(rule.senderPackage)) continue;
    final word = rule.word?.trim();
    if (word == null || word.isEmpty) continue;
    out.putIfAbsent(rule.senderPackage, () => []).add(word);
  }
  return out;
}
