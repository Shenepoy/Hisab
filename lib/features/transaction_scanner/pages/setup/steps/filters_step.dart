import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../utils/default_scanner_filters.dart';
import '../../../widgets/scanner_word_chips.dart';
import 'setup_step_widgets.dart';

class FiltersStep extends StatelessWidget {
  final bool showBankNames;
  final Set<String> bankNames;
  final Set<String> blockWords;
  final ValueChanged<Set<String>> onBankNames;
  final ValueChanged<Set<String>> onBlockWords;
  final VoidCallback? onNext;

  const FiltersStep({
    super.key,
    required this.showBankNames,
    required this.bankNames,
    required this.blockWords,
    required this.onBankNames,
    required this.onBlockWords,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle('scanner_setup_filters_title'.tr()),
        const SizedBox(height: 8),
        Text(
          showBankNames
              ? 'scanner_setup_filters_body_sms'.tr()
              : 'scanner_setup_filters_body'.tr(),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ListView(
            children: [
              if (showBankNames) ...[
                Text(
                  'scanner_bank_names_title'.tr(),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'scanner_bank_names_subtitle'.tr(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                ScannerWordChips(
                  selected: bankNames,
                  suggestions: suggestedBankNames,
                  onChanged: onBankNames,
                  addHint: 'scanner_bank_names_add_hint'.tr(),
                ),
                if (bankNames.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'scanner_bank_names_empty_warning'.tr(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.tertiary,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
              ],
              Text(
                'scanner_ignore_words_title'.tr(),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'scanner_ignore_words_subtitle'.tr(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ScannerWordChips(
                selected: blockWords,
                suggestions: defaultScannerBlockWords,
                onChanged: onBlockWords,
                addHint: 'scanner_ignore_words_add_hint'.tr(),
              ),
            ],
          ),
        ),
        SetupContinueButton(onPressed: onNext),
      ],
    );
  }
}
