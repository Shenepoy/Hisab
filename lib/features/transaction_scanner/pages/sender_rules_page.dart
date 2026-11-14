import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/layout/responsive_sheet.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../domain/sender_rule.dart';
import '../providers/scanner_providers.dart';
import '../services/sender_word_filters.dart';
import '../utils/default_scanner_filters.dart';
import '../utils/suggested_apps.dart';
import '../widgets/scanner_empty_state.dart';
import '../widgets/scanner_rule_list_scaffold.dart';

const _uuid = Uuid();

/// Whitelisted senders. Tapping a sender opens its detail page where the
/// destination, default intent, filters, and templates live.
class SenderRulesPage extends ConsumerWidget {
  const SenderRulesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ScannerRuleListScaffold<SenderRule>(
      title: 'scanner_senders_title'.tr(),
      parentPath: RoutePaths.scanner,
      currentPath: RoutePaths.scannerSenders,
      items: ref.watch(senderRulesProvider),
      emptyState: ScannerEmptyState(
        icon: Icons.app_shortcut,
        title: 'scanner_no_senders'.tr(),
        subtitle: 'scanner_no_senders_subtitle'.tr(),
        actionLabel: 'scanner_add_sender'.tr(),
        onAction: () => showAddSenderSheet(context, ref),
      ),
      onAdd: () => showAddSenderSheet(context, ref),
      itemBuilder: (context, rule) => _SenderRuleTile(rule: rule),
    );
  }
}

/// Replaces an existing sender rule row and pushes the whitelist to the
/// native listener.
Future<void> saveSenderRule(WidgetRef ref, SenderRule rule) async {
  await ref.read(scannerRepositoryProvider).updateSenderRule(rule);
  refreshSenderRules(ref);
}

void refreshSenderRules(WidgetRef ref) {
  ref.read(scannerControllerProvider).syncSendersToNative();
}

Future<void> showAddSenderSheet(BuildContext context, WidgetRef ref) async {
  final packageController = TextEditingController();
  final labelController = TextEditingController();
  final isTablet = LayoutBreakpoints.isTabletOrWider(context);

  final saved = await showResponsiveSheet<bool>(
    context: context,
    title: 'scanner_add_sender'.tr(),
    maxHeight: MediaQuery.of(context).size.height * 0.6,
    isScrollControlled: true,
    centerInFullViewport: false,
    child: Builder(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return buildSheetShell(
          ctx,
          title: 'scanner_add_sender'.tr(),
          showTitleInBody: false,
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DecoratedBox(
              decoration: SafaehAccentSurfaces.flatPanel(cs),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: packageController,
                      decoration: InputDecoration(
                        labelText: 'scanner_package_name'.tr(),
                        hintText: 'scanner_hint_package_example'.tr(),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      autofocus: true,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: labelController,
                      decoration: InputDecoration(
                        labelText: 'scanner_sender_label'.tr(),
                        hintText: 'scanner_hint_sender_label'.tr(),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            if (!isTablet)
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('cancel'.tr()),
              ),
            FilledButton(
              onPressed: () {
                if (packageController.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: Text('scanner_add'.tr()),
            ),
          ],
        );
      },
    ),
  );

  final pkg = packageController.text.trim();
  final label = labelController.text.trim();
  packageController.dispose();
  labelController.dispose();
  if (saved != true || pkg.isEmpty) return;

  final repo = ref.read(scannerRepositoryProvider);
  final now = DateTime.now();
  await repo.upsertSenderRule(
    SenderRule(
      id: _uuid.v4(),
      packageName: pkg,
      senderLabel: label.isEmpty ? null : label,
      createdAt: now,
    ),
  );
  if (isMessagingScannerPackage(pkg)) {
    await replacePlainWordFilters(
      repo: repo,
      packageName: pkg,
      allowWords: const {},
      blockWords: defaultScannerBlockWords.toSet(),
      now: now,
    );
  }
  refreshSenderRules(ref);
  if (context.mounted) {
    unawaited(context.push(RoutePaths.scannerSenderDetail(pkg)));
  }
}

class _SenderRuleTile extends ConsumerWidget {
  final SenderRule rule;

  const _SenderRuleTile({required this.rule});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final details = <String>[
      rule.packageName,
      '${rule.matchCount} ${'scanner_matches'.tr()}',
      if (rule.filterMode == SenderFilterMode.allowWords)
        'scanner_filter_mode_allow_words'.tr(),
    ];
    return ListTile(
      leading: SafaehGlyphAvatar(
        icon: Icons.app_shortcut,
        backgroundColor: rule.enabled
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        foregroundColor: rule.enabled
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSurfaceVariant,
      ),
      title: SafaehUserText(rule.displayName),
      subtitle: Text(
        details.join('  •  '),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch.adaptive(
            value: rule.enabled,
            onChanged: (v) async {
              await ref
                  .read(scannerRepositoryProvider)
                  .updateSenderRule(rule.copyWith(enabled: v));
              refreshSenderRules(ref);
            },
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: () =>
          context.push(RoutePaths.scannerSenderDetail(rule.packageName)),
      onLongPress: () => confirmDeleteSender(context, ref, rule),
    );
  }
}

Future<bool> confirmDeleteSender(
  BuildContext context,
  WidgetRef ref,
  SenderRule rule,
) async {
  final confirmed = await showConfirmSheet(
    context,
    title: 'scanner_delete_sender'.tr(),
    content: rule.displayName,
    confirmLabel: 'delete'.tr(),
    isDestructive: true,
    centerInFullViewport: false,
  );
  if (confirmed != true) return false;
  await ref.read(scannerRepositoryProvider).deleteSenderRule(rule.id);
  refreshSenderRules(ref);
  return true;
}
