import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/amount_text.dart';

/// One amount in a [SummaryMetrics] strip.
typedef SummaryMetric = ({String labelKey, int amountCents, Color? color});

/// Labelled amounts side by side, used at the top of groups and lists.
class SummaryMetrics extends StatelessWidget {
  const SummaryMetrics({
    super.key,
    required this.currencyCode,
    required this.metrics,
  });

  final String currencyCode;
  final List<SummaryMetric> metrics;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final metric in metrics)
          Expanded(
            key: ValueKey('metric_${metric.labelKey}'),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    metric.labelKey.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: AmountText(
                      CurrencyFormatter.formatCents(
                        metric.amountCents,
                        currencyCode,
                      ),
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: metric.color,
                      ),
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
