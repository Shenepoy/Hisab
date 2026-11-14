import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/route_paths.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../domain/scanner_filter_rule.dart';
import '../domain/scanner_notification_log.dart';
import '../domain/sender_rule.dart';
import '../providers/scanner_providers.dart';
import '../utils/suggested_apps.dart';
import 'filter_rule_editor.dart';
import 'scanner_log_appearance.dart';

/// History row with quick actions: catch, dismiss, teach, block, or allow.
class ScannerLogTile extends ConsumerWidget {
  final ScannerNotificationLog log;
  final bool showSender;

  /// History list filter to restore when opening a rule from this row.
  final String? historyPackage;

  const ScannerLogTile({
    super.key,
    required this.log,
    this.showSender = true,
    this.historyPackage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final look = scannerLogAppearance(log.outcome);
    final color = scannerLogToneColor(cs, look.tone);
    final canCatch = log.outcome.isIgnored;

    final preview = log.rawText.length > 60
        ? '${log.rawText.substring(0, 60)}…'
        : log.rawText;
    final extras = <String>[
      if (log.amountCents != null)
        CurrencyFormatter.formatCents(
          log.amountCents!.abs(),
          log.currencyCode ?? '',
        ),
      if (log.convertedAmountCents != null && log.convertedCurrencyCode != null)
        '→ ${CurrencyFormatter.formatCents(log.convertedAmountCents!.abs(), log.convertedCurrencyCode!)}',
      preview,
    ].where((s) => s.trim().isNotEmpty).join(' · ');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: Icon(look.icon, color: color),
        title: SafaehUserText(
          log.merchantName ??
              (showSender ? (log.senderTitle ?? log.senderPackage) : preview),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: log.outcome.reasonKey.tr(),
                style: TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
              if (extras.isNotEmpty)
                TextSpan(
                  text: ' · $extras',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => context.push(
          RoutePaths.scannerHistoryRule(log.id, packageName: historyPackage),
        ),
        onLongPress: () =>
            showLogActions(context, ref, log, historyPackage: historyPackage),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canCatch)
              IconButton(
                icon: Icon(Icons.add_task, color: cs.success),
                tooltip: 'scanner_action_catch'.tr(),
                onPressed: () => catchHistoryLog(
                  context,
                  ref,
                  log,
                  historyPackage: historyPackage,
                ),
              ),
            IconButton(
              icon: const Icon(Icons.more_vert),
              tooltip: 'scanner_log_actions'.tr(),
              onPressed: () => showLogActions(
                context,
                ref,
                log,
                historyPackage: historyPackage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Catch from history: promote when an amount is known, else teach a rule.
Future<void> catchHistoryLog(
  BuildContext context,
  WidgetRef ref,
  ScannerNotificationLog log, {
  String? historyPackage,
}) async {
  if (log.amountCents != null && log.amountCents != 0) {
    await ref.read(scannerControllerProvider).promoteLogToDraft(log);
    if (context.mounted) context.showToast('scanner_catch_saved'.tr());
    return;
  }
  if (!context.mounted) return;
  unawaited(
    context.push(
      RoutePaths.scannerHistoryRule(log.id, packageName: historyPackage),
    ),
  );
}

/// Quick-action sheet shared by the history list and sender detail page.
Future<void> showLogActions(
  BuildContext context,
  WidgetRef ref,
  ScannerNotificationLog log, {
  String? historyPackage,
}) async {
  final canCatch = log.outcome.isIgnored;
  final canDismiss =
      log.outcome != ScannerLogOutcome.dismissed &&
      log.outcome != ScannerLogOutcome.added;
  final action = await showActionSheet<String>(
    context,
    title: log.senderTitle ?? log.senderPackage,
    centerInFullViewport: false,
    actions: [
      if (canCatch)
        SheetAction(
          value: 'promote',
          label: 'scanner_action_catch'.tr(),
          leading: const Icon(Icons.add_task),
        ),
      if (canDismiss)
        SheetAction(
          value: 'dismiss',
          label: 'scanner_action_dont_catch'.tr(),
          leading: const Icon(Icons.delete_outline),
        ),
      SheetAction(
        value: 'teach',
        label: 'scanner_action_teach_template'.tr(),
        leading: const Icon(Icons.school_outlined),
      ),
      SheetAction(
        value: 'block',
        label: 'scanner_action_block_word'.tr(),
        leading: const Icon(Icons.filter_alt_off),
      ),
      if (isMessagingScannerPackage(log.senderPackage) &&
          (log.senderTitle?.trim().isNotEmpty ?? false))
        SheetAction(
          value: 'allow_bank',
          label: 'scanner_action_allow_bank'.tr(),
          leading: const Icon(Icons.account_balance_outlined),
        ),
      SheetAction(
        value: 'allow',
        label: 'scanner_action_allow_word'.tr(),
        leading: const Icon(Icons.check_circle_outline),
      ),
      SheetAction(
        value: 'sender',
        label: 'scanner_open_sender'.tr(),
        leading: const Icon(Icons.app_shortcut),
      ),
    ],
  );
  if (!context.mounted || action == null) return;

  switch (action) {
    case 'teach':
      unawaited(
        context.push(
          RoutePaths.scannerHistoryRule(log.id, packageName: historyPackage),
        ),
      );
    case 'allow_bank':
      final bank = log.senderTitle?.trim();
      if (bank == null || bank.isEmpty) return;
      await saveFilterRule(
        ref,
        ScannerFilterRule(
          id: '',
          senderPackage: log.senderPackage,
          word: bank,
          kind: ScannerFilterKind.allow,
          createdAt: DateTime.now(),
        ),
      );
      final sender = await ref
          .read(scannerRepositoryProvider)
          .getSenderRuleByPackage(log.senderPackage);
      if (sender != null && sender.filterMode != SenderFilterMode.allowWords) {
        await ref
            .read(scannerRepositoryProvider)
            .updateSenderRule(
              sender.copyWith(filterMode: SenderFilterMode.allowWords),
            );
        ref.read(scannerControllerProvider).syncSendersToNative();
      }
      if (context.mounted) context.showToast('scanner_filter_saved'.tr());
    case 'block':
    case 'allow':
      final rule = await showFilterRuleEditor(
        context,
        fixedPackage: log.senderPackage,
        initialWord: _suggestedWord(log.rawText),
        initialKind: action == 'allow'
            ? ScannerFilterKind.allow
            : ScannerFilterKind.block,
      );
      if (rule == null) return;
      await saveFilterRule(ref, rule);
      if (action == 'block') {
        await ref.read(scannerControllerProvider).markLogBlocked(log);
      }
      if (context.mounted) context.showToast('scanner_filter_saved'.tr());
    case 'dismiss':
      await ref.read(scannerControllerProvider).markLogDismissed(log);
    case 'promote':
      await catchHistoryLog(context, ref, log, historyPackage: historyPackage);
    case 'sender':
      unawaited(
        context.push(RoutePaths.scannerSenderDetail(log.senderPackage)),
      );
  }
}

/// First short line of the notification is usually the bank's own label
/// ("Purchase", "OTP", "Promo"), which is the most useful default word.
String _suggestedWord(String raw) {
  final firstLine = raw
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (firstLine.length <= 24) return firstLine;
  return '';
}
