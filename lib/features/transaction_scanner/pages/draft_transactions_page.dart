import 'package:easy_localization/easy_localization.dart';
import 'package:hisab/core/widgets/hisab_logo_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/constrained_content.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../../../core/widgets/user_text.dart';
import '../domain/draft_transaction.dart';
import '../providers/scanner_providers.dart';
import 'draft_transaction_detail_page.dart';

class DraftTransactionsPage extends ConsumerWidget {
  const DraftTransactionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draftsAsync = ref.watch(pendingDraftsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('scanner_pending_title'.tr()),
        actions: [
          if (draftsAsync.asData?.value.isNotEmpty == true)
            TextButton.icon(
              onPressed: () => _confirmAll(context, ref),
              icon: const Icon(Icons.done_all),
              label: Text('scanner_confirm_all'.tr()),
            ),
        ],
      ),
      body: ConstrainedContent(
        child: draftsAsync.when(
          loading: () => const Center(child: HisabLogoLoader()),
          error: (e, _) => Center(
            child: Text('error_with_details'.tr(namedArgs: {'details': '$e'})),
          ),
          data: (drafts) => drafts.isEmpty
              ? _buildEmptyState(context)
              : _buildList(context, ref, drafts),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: theme.colorScheme.primary.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(
              'scanner_no_pending'.tr(),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'scanner_no_pending_subtitle'.tr(),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: drafts.length,
      itemBuilder: (context, index) {
        final draft = drafts[index];
        return _DraftCard(draft: draft);
      },
    );
  }

  Future<void> _confirmAll(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(scannerControllerProvider);
    final drafts = ref.read(pendingDraftsProvider).asData?.value ?? [];
    final highConfidence = drafts.where((d) => d.confidence >= 0.7).toList();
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

  const _DraftCard({required this.draft});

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
        color: Colors.green,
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
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DraftTransactionDetailPage(draft: draft),
              ),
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
                      UserText(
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
                Text(
                  '${isNegative ? '+' : ''}${_formatAmount(draft.amountCents.abs(), draft.currencyCode)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isNegative ? Colors.green : colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatAmount(int cents, String currency) {
    final whole = cents ~/ 100;
    final frac = cents % 100;
    return '$currency $whole.${frac.toString().padLeft(2, '0')}';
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
    final color = confidence >= 0.7
        ? Colors.green
        : confidence >= 0.4
        ? Colors.orange
        : Colors.red;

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
