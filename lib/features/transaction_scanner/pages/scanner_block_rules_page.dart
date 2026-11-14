import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/route_paths.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../domain/scanner_filter_rule.dart';
import '../providers/scanner_providers.dart';
import '../widgets/filter_rule_editor.dart';
import '../widgets/scanner_empty_state.dart';
import '../widgets/scanner_rule_list_scaffold.dart';

/// Global view of every block and allow word across senders.
class ScannerBlockRulesPage extends ConsumerWidget {
  const ScannerBlockRulesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ScannerRuleListScaffold<ScannerFilterRule>(
      title: 'scanner_block_rules_title'.tr(),
      parentPath: RoutePaths.scanner,
      currentPath: RoutePaths.scannerBlockRules,
      subtitle: 'scanner_block_rules_subtitle'.tr(),
      items: ref.watch(scannerFilterRulesProvider),
      emptyState: ScannerEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: 'scanner_block_rules_empty'.tr(),
        actionLabel: 'scanner_block_add'.tr(),
        onAction: () => _edit(context, ref),
      ),
      onAdd: () => _edit(context, ref),
      itemBuilder: (context, rule) => ScannerFilterRuleTile(
        rule: rule,
        showSender: true,
        onEdit: () => _edit(context, ref, rule),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    ScannerFilterRule? existing,
  ]) async {
    final rule = await showFilterRuleEditor(context, existing: existing);
    if (rule == null) return;
    await saveFilterRule(ref, rule);
  }
}

/// One filter rule row. Used by the global list and the sender detail page.
class ScannerFilterRuleTile extends ConsumerWidget {
  final ScannerFilterRule rule;
  final VoidCallback onEdit;
  final bool showSender;

  const ScannerFilterRuleTile({
    super.key,
    required this.rule,
    required this.onEdit,
    this.showSender = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final active = rule.enabled;
    final container = rule.isAllow
        ? theme.colorScheme.tertiaryContainer
        : theme.colorScheme.errorContainer;
    final onContainer = rule.isAllow
        ? theme.colorScheme.onTertiaryContainer
        : theme.colorScheme.onErrorContainer;
    final description = rule.appliesToWholeSender
        ? 'scanner_block_all_messages'.tr()
        : rule.isRegex
        ? '/${rule.displayWord}/'
        : '“${rule.displayWord}”';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: SafaehGlyphAvatar(
          backgroundColor: active
              ? container
              : theme.colorScheme.surfaceContainerHighest,
          foregroundColor: active
              ? onContainer
              : theme.colorScheme.onSurfaceVariant,
          icon: rule.isAllow
              ? Icons.check_circle_outline
              : rule.appliesToWholeSender
              ? Icons.person_off
              : Icons.filter_alt_off,
        ),
        title: Text(showSender ? rule.senderPackage : description),
        subtitle: Text(
          showSender
              ? description
              : (rule.isAllow
                    ? 'scanner_filter_kind_allow'.tr()
                    : 'scanner_filter_kind_block'.tr()),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${rule.matchCount}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Switch.adaptive(
              value: rule.enabled,
              onChanged: (value) =>
                  unawaited(saveFilterRule(ref, rule.copyWith(enabled: value))),
            ),
          ],
        ),
        onTap: onEdit,
        onLongPress: () => _showActions(context, ref),
      ),
    );
  }

  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final action = await showActionSheet<String>(
      context,
      title: rule.senderPackage,
      centerInFullViewport: false,
      actions: [
        if (showSender)
          SheetAction(
            value: 'sender',
            label: 'scanner_open_sender'.tr(),
            leading: const Icon(Icons.app_shortcut),
          ),
        SheetAction(
          value: 'delete',
          label: 'delete'.tr(),
          leading: const Icon(Icons.delete_outline),
          destructive: true,
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'sender':
        unawaited(
          context.push(RoutePaths.scannerSenderDetail(rule.senderPackage)),
        );
      case 'delete':
        final confirmed = await showConfirmSheet(
          context,
          title: 'scanner_block_delete'.tr(),
          content: rule.senderPackage,
          confirmLabel: 'delete'.tr(),
          isDestructive: true,
          centerInFullViewport: false,
        );
        if (confirmed == true) await deleteFilterRule(ref, rule);
      default:
        return;
    }
  }
}
