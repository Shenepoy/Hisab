import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../domain/draft_transaction.dart';
import '../providers/scanner_providers.dart';
import '../services/scanner_confidence.dart';

class DraftTransactionsPage extends ConsumerWidget {
  /// When set, only drafts routed to this group are shown.
  final String? groupId;

  const DraftTransactionsPage({super.key, this.groupId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draftsAsync = groupId == null
        ? ref.watch(pendingDraftsProvider)
        : ref.watch(pendingDraftsForGroupProvider(groupId!));
    final drafts = draftsAsync.asData?.value;
    final hasHighConfidence = drafts?.any(isHighConfidenceDraft) ?? false;
    final colorScheme = Theme.of(context).colorScheme;

    final parentPath = groupId == null || groupId!.isEmpty
        ? RoutePaths.scanner
        : RoutePaths.groupDetail(groupId!);
    final currentPath = groupId == null || groupId!.isEmpty
        ? RoutePaths.scannerPending
        : RoutePaths.scannerPendingForGroup(groupId!);
    return NavBackScope(
      parentPath: parentPath,
      currentPath: currentPath,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: NavBackButton(parentPath: parentPath),
            title: Text('scanner_pending_title'.tr()),
          ),
          floatingActionButton: drafts?.isNotEmpty == true
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: AppFab.size,
                      child: FloatingActionButton.extended(
                        onPressed: hasHighConfidence
                            ? () => _confirmAll(context, ref)
                            : null,
                        backgroundColor: hasHighConfidence
                            ? null
                            : colorScheme.surfaceContainerHighest,
                        foregroundColor: hasHighConfidence
                            ? null
                            : colorScheme.onSurfaceVariant,
                        disabledElevation: 0,
                        icon: const Icon(Icons.done_all),
                        label: Text('scanner_confirm_all'.tr()),
                      ),
                    ),
                    // Match labeled AppFab height so this control shares the
                    // same button baseline without adding a caption.
                    const SizedBox(
                      height: AppFab.labelGap + AppFab.labelLineHeight,
                    ),
                  ],
                )
              : null,
          body: SafaehContentBand(
            railAware: true,
            child: AsyncValueBuilder(
              value: draftsAsync,
              data: (context, drafts) => drafts.isEmpty
                  ? SafaehEmptyState(
                      icon: Icons.check_circle_outline,
                      title: 'scanner_no_pending'.tr(),
                      subtitle: 'scanner_no_pending_subtitle'.tr(),
                    )
                  : _buildList(context, ref, drafts),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    WidgetRef ref,
    List<DraftTransaction> drafts,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
      itemCount: drafts.length,
      itemBuilder: (context, index) {
        final draft = drafts[index];
        return _DraftCard(draft: draft, listGroupId: groupId);
      },
    );
  }

  Future<void> _confirmAll(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(scannerControllerProvider);
    final drafts = groupId == null
        ? ref.read(pendingDraftsProvider).asData?.value ?? []
        : ref.read(pendingDraftsForGroupProvider(groupId!)).asData?.value ?? [];
    final highConfidence = drafts.where(isHighConfidenceDraft).toList();
    if (highConfidence.isEmpty) return;

    final confirmed = await showConfirmSheet(
      context,
      title: 'scanner_confirm_all_title'.tr(),
      content: 'scanner_confirm_all_body'.tr(
        args: [highConfidence.length.toString()],
      ),
      confirmLabel: 'confirm'.tr(),
      centerInFullViewport: false,
    );
    if (confirmed != true) return;

    var failed = 0;
    for (final d in highConfidence) {
      final ok = await controller.confirmDraft(d.id);
      if (!ok) failed++;
    }
    if (failed > 0 && context.mounted) {
      context.showError('scanner_confirm_failed'.tr());
    }
  }
}

class _DraftCard extends ConsumerWidget {
  final DraftTransaction draft;
  final String? listGroupId;

  const _DraftCard({required this.draft, this.listGroupId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isNegative = draft.amountCents < 0;

    return Dismissible(
      key: ValueKey(draft.id),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          final ok = await ref
              .read(scannerControllerProvider)
              .confirmDraft(draft.id);
          if (!ok && context.mounted) {
            context.showError('scanner_confirm_failed'.tr());
          }
          return ok;
        }
        await ref.read(scannerControllerProvider).dismissDraft(draft.id);
        return true;
      },
      background: Container(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: colorScheme.success,
        child: const Icon(Icons.check, color: Colors.white, size: 28),
      ),
      secondaryBackground: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: colorScheme.error,
        child: const Icon(Icons.close, color: Colors.white, size: 28),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            context.push(
              RoutePaths.scannerDraftDetail(draft.id, groupId: listGroupId),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _ConfidenceIndicator(confidence: draft.confidence),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SafaehUserText(
                        draft.displayTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (draft.cardLastFour != null) ...[
                            Text(
                              '•${draft.cardLastFour}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            _formatDate(draft.transactionDate),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SafaehLtrText(
                      '${isNegative ? '+' : ''}${CurrencyFormatter.formatCents(draft.amountCents.abs(), draft.currencyCode)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isNegative
                            ? colorScheme.success
                            : colorScheme.onSurface,
                      ),
                    ),
                    if (draft.convertedAmountCents != null &&
                        draft.convertedCurrencyCode != null)
                      SafaehLtrText(
                        '→ ${CurrencyFormatter.formatCents(draft.convertedAmountCents!.abs(), draft.convertedCurrencyCode!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 60) {
      return 'time_minutes_ago'.tr(namedArgs: {'count': '${diff.inMinutes}'});
    }
    if (diff.inHours < 24) {
      return 'time_hours_ago'.tr(namedArgs: {'count': '${diff.inHours}'});
    }
    if (diff.inDays < 7) {
      return 'time_days_ago'.tr(namedArgs: {'count': '${diff.inDays}'});
    }
    return '${date.month}/${date.day}';
  }
}

class _ConfidenceIndicator extends StatelessWidget {
  final double confidence;

  const _ConfidenceIndicator({required this.confidence});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = confidence >= 0.7
        ? cs.success
        : confidence >= 0.4
        ? cs.warning
        : cs.danger;

    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: confidence,
            strokeWidth: 3,
            backgroundColor: color.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation(color),
          ),
          Text(
            '${(confidence * 100).round()}',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(fontWeight: FontWeight.w700, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
