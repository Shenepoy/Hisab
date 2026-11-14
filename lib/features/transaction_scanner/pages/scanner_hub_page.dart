import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/receipt/on_device_ai_quota.dart';
import '../../../core/settings/providers/settings_framework_providers.dart';
import '../../billing/widgets/billing_plus_card.dart';
import '../providers/scanner_providers.dart';

/// Entry point for the Transaction Scanner feature.
class ScannerHubPage extends ConsumerWidget {
  const ScannerHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<bool>(onDeviceAiLimitReachedProvider, (previous, next) {
      if (next != true) return;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!context.mounted) return;
        ref.read(onDeviceAiLimitReachedProvider.notifier).set(false);
        await showBillingPlusSheet(context, ref);
      });
    });
    final isEnabled = ref.watch(scannerEnabledProvider);
    final pendingCount =
        ref.watch(pendingDraftCountProvider).asData?.value ?? 0;
    final summary = ref.watch(scannerLogSummaryProvider).asData?.value;
    final enabledSenders =
        ref
            .watch(senderRulesProvider)
            .asData
            ?.value
            .where((r) => r.enabled)
            .length ??
        0;

    return NavBackScope(
      parentPath: RoutePaths.settings,
      currentPath: RoutePaths.scanner,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: const NavBackButton(parentPath: RoutePaths.settings),
            title: Text('scanner_hub_title'.tr()),
          ),
          body: SafaehContentBand(
            railAware: true,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!isEnabled) ...[
                  _StatusCard(
                    icon: Icons.document_scanner_outlined,
                    title: 'scanner_disabled_title'.tr(),
                    subtitle: 'scanner_disabled_subtitle'.tr(),
                    action: FilledButton.icon(
                      onPressed: () => _openSetup(context),
                      icon: const Icon(Icons.play_arrow),
                      label: Text('scanner_enable'.tr()),
                    ),
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  _StatusCard(
                    icon: Icons.check_circle,
                    iconColor: Theme.of(context).colorScheme.success,
                    title: 'scanner_active_title'.tr(),
                    subtitle: pendingCount > 0
                        ? 'scanner_pending_count'.tr(
                            args: [pendingCount.toString()],
                          )
                        : summary != null
                        ? 'scanner_summary_24h'.tr(
                            namedArgs: {
                              'added': '${summary.added}',
                              'ignored': '${summary.ignored}',
                            },
                          )
                        : 'scanner_no_pending'.tr(),
                    action: pendingCount > 0
                        ? FilledButton.icon(
                            onPressed: () => _openReview(context),
                            icon: const Icon(Icons.checklist),
                            label: Text('scanner_review'.tr()),
                          )
                        : null,
                  ),
                  const SizedBox(height: 16),
                  if (enabledSenders == 0) ...[
                    _StatusCard(
                      icon: Icons.app_shortcut,
                      iconColor: Theme.of(context).colorScheme.warning,
                      title: 'scanner_no_enabled_senders'.tr(),
                      subtitle: 'scanner_no_enabled_senders_subtitle'.tr(),
                      action: FilledButton.icon(
                        onPressed: () =>
                            context.push(RoutePaths.scannerSenders),
                        icon: const Icon(Icons.add),
                        label: Text('scanner_add_sender'.tr()),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
                _NavTile(
                  icon: Icons.checklist,
                  title: 'scanner_pending_title'.tr(),
                  subtitle: '$pendingCount ${'scanner_pending_items'.tr()}',
                  badge: pendingCount,
                  onTap: () => _openReview(context),
                ),
                _NavTile(
                  icon: Icons.app_shortcut,
                  title: 'scanner_senders_title'.tr(),
                  subtitle: 'scanner_senders_hub_subtitle'.tr(
                    namedArgs: {'count': '$enabledSenders'},
                  ),
                  onTap: () => context.push(RoutePaths.scannerSenders),
                ),
                _NavTile(
                  icon: Icons.history,
                  title: 'scanner_history_title'.tr(),
                  subtitle: 'scanner_history_subtitle'.tr(),
                  onTap: () => context.push(RoutePaths.scannerHistory),
                ),
                _NavTile(
                  icon: Icons.content_paste_search,
                  title: 'scanner_bulk_import_title'.tr(),
                  subtitle: 'scanner_bulk_import_subtitle'.tr(),
                  onTap: () => context.push(RoutePaths.scannerBulkImport),
                ),
                _NavTile(
                  icon: Icons.pattern,
                  title: 'scanner_patterns_title'.tr(),
                  subtitle: 'scanner_patterns_subtitle'.tr(),
                  onTap: () => context.push(RoutePaths.scannerPatterns),
                ),
                _NavTile(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'scanner_block_rules_title'.tr(),
                  subtitle: 'scanner_block_rules_hub_subtitle'.tr(),
                  onTap: () => context.push(RoutePaths.scannerBlockRules),
                ),
                _NavTile(
                  icon: Icons.tune,
                  title: 'scanner_reconfigure'.tr(),
                  subtitle: 'scanner_reconfigure_subtitle'.tr(),
                  onTap: () => _openSetup(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSetup(BuildContext context) {
    context.push(RoutePaths.scannerSetup);
  }

  void _openReview(BuildContext context) {
    context.push(RoutePaths.scannerPending);
  }
}

class _StatusCard extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final Widget? action;

  const _StatusCard({
    required this.icon,
    this.iconColor,
    required this.title,
    required this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 28,
                  color: iconColor ?? theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badge;
  final VoidCallback onTap;

  const _NavTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.badge = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badge > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                badge > 99 ? '99+' : '$badge',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
      onTap: onTap,
    );
  }
}
