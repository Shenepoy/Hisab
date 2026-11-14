import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/utils/currency_formatter.dart';

/// Editable original amount plus the optional converted charge block.
class DraftAmountSection extends StatelessWidget {
  final TextEditingController amountController;
  final String currencyCode;
  final VoidCallback onCurrencyTap;
  final TextEditingController convertedAmountController;
  final String? convertedCurrencyCode;
  final VoidCallback? onConvertedCurrencyTap;
  final ValueChanged<String>? onAmountChanged;
  final ValueChanged<String>? onConvertedAmountChanged;
  final int? convertedAmountCents;
  final double? conversionRate;
  final int? feeAmountCents;
  final String? feeCurrencyCode;

  const DraftAmountSection({
    super.key,
    required this.amountController,
    required this.currencyCode,
    required this.onCurrencyTap,
    required this.convertedAmountController,
    required this.convertedCurrencyCode,
    this.onConvertedCurrencyTap,
    this.onAmountChanged,
    this.onConvertedAmountChanged,
    required this.convertedAmountCents,
    required this.conversionRate,
    required this.feeAmountCents,
    required this.feeCurrencyCode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasConversion =
        convertedAmountCents != null && convertedCurrencyCode != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AmountRow(
          controller: amountController,
          onChanged: onAmountChanged,
          currencyCode: currencyCode,
          onCurrencyTap: onCurrencyTap,
        ),
        if (hasConversion) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surface.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.currency_exchange_outlined,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'scanner_actual_charge'.tr(),
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _AmountRow(
                  controller: convertedAmountController,
                  onChanged: onConvertedAmountChanged,
                  currencyCode: convertedCurrencyCode!,
                  onCurrencyTap: onConvertedCurrencyTap,
                ),
                if (conversionRate != null || feeAmountCents != null) ...[
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (conversionRate != null)
                        SafaehMetaChip(
                          compact: true,
                          icon: Icons.swap_horiz,
                          label:
                              '${'scanner_conversion_rate'.tr()} '
                              '${conversionRate!.toStringAsFixed(4)}',
                        ),
                      if (feeAmountCents != null)
                        SafaehMetaChip(
                          compact: true,
                          icon: Icons.add_card_outlined,
                          label:
                              '${'scanner_fee'.tr()} '
                              '${CurrencyFormatter.formatCents(feeAmountCents!.abs(), feeCurrencyCode ?? convertedCurrencyCode!)}',
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AmountRow extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String currencyCode;
  final VoidCallback? onCurrencyTap;

  const _AmountRow({
    required this.controller,
    required this.onChanged,
    required this.currencyCode,
    required this.onCurrencyTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'scanner_amount'.tr(),
              prefixIcon: const Icon(Icons.edit_outlined),
              filled: true,
              fillColor: colorScheme.surface,
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _CurrencyBadge(code: currencyCode, onTap: onCurrencyTap),
        ),
      ],
    );
  }
}

class _CurrencyBadge extends StatelessWidget {
  final String code;
  final VoidCallback? onTap;

  const _CurrencyBadge({required this.code, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                code,
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                Icon(
                  Icons.arrow_drop_down,
                  size: 18,
                  color: colorScheme.onSecondaryContainer,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
