import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/transaction_intent.dart';
import '../services/transaction_parser.dart';
import 'transaction_intent_icon.dart';

/// Header card on the draft review screen: title, date, card, confidence,
/// intent badge, and the evidence behind the inferred intent.
class DraftReviewSummaryCard extends StatelessWidget {
  final String title;
  final String date;
  final String time;
  final String? cardLastFour;
  final double confidence;
  final ScannerTransactionIntent intent;
  final IntentInference intentInference;

  const DraftReviewSummaryCard({
    super.key,
    required this.title,
    required this.date,
    required this.time,
    required this.cardLastFour,
    required this.confidence,
    required this.intent,
    required this.intentInference,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final confidencePercent = (confidence * 100).round().clamp(0, 100);
    final summaryColor = colorScheme.primaryContainer.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.32 : 0.62,
    );

    return Card(
      color: summaryColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'scanner_detail_review'.tr(),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _IntentBadge(intent: intent),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MetadataPill(icon: Icons.calendar_today_outlined, label: date),
                _MetadataPill(icon: Icons.schedule_outlined, label: time),
                if (cardLastFour?.isNotEmpty == true)
                  _MetadataPill(
                    icon: Icons.credit_card_outlined,
                    label: '•••• $cardLastFour',
                  ),
                if (confidence > 0)
                  _MetadataPill(
                    icon: Icons.auto_awesome_outlined,
                    label:
                        '$confidencePercent% ${'scanner_confidence_fields'.tr()}',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'scanner_confidence_note'.tr(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onPrimaryContainer.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 8),
            _IntentEvidence(intent: intent, inference: intentInference),
          ],
        ),
      ),
    );
  }
}

class _IntentEvidence extends StatelessWidget {
  final ScannerTransactionIntent intent;
  final IntentInference inference;

  const _IntentEvidence({required this.intent, required this.inference});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasKeyword = inference.keyword?.trim().isNotEmpty == true;
    final manuallyOverridden = intent != inference.intent;
    final label = manuallyOverridden
        ? 'scanner_intent_manual_override'.tr(
            args: [intent.labelKey.tr(), inference.intent.labelKey.tr()],
          )
        : hasKeyword
        ? 'scanner_intent_keyword'.tr(args: [inference.keyword!.trim()])
        : 'scanner_intent_default_fallback'.tr(args: [intent.labelKey.tr()]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          manuallyOverridden
              ? Icons.edit_outlined
              : hasKeyword
              ? Icons.key_outlined
              : Icons.settings_suggest_outlined,
          size: 16,
          color: colorScheme.onPrimaryContainer.withValues(alpha: 0.78),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onPrimaryContainer.withValues(alpha: 0.82),
            ),
          ),
        ),
      ],
    );
  }
}

class _IntentBadge extends StatelessWidget {
  final ScannerTransactionIntent intent;

  const _IntentBadge({required this.intent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 112),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.78 : 0.92,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            transactionIntentIcon(intent),
            size: 16,
            color: colorScheme.onPrimaryContainer,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              intent.labelKey.tr(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetadataPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}
