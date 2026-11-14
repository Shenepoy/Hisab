import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/utils/user_text.dart';
import '../../../domain/field_span.dart';
import '../../../domain/transaction_intent.dart';
import '../../../utils/sample_notifications.dart';
import '../../../widgets/draft_field_editors.dart';
import '../../../widgets/notification_annotator.dart';
import 'setup_step_widgets.dart';

class TeachStep extends StatelessWidget {
  final String body;
  final List<FieldSpan> spans;
  final ScannerTransactionIntent intent;
  final ValueChanged<ScannerTransactionIntent> onIntent;
  final ValueChanged<String> onUseSample;
  final ValueChanged<List<FieldSpan>> onSpans;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  const TeachStep({
    super.key,
    required this.body,
    required this.spans,
    required this.intent,
    required this.onIntent,
    required this.onUseSample,
    required this.onSpans,
    required this.onSkip,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extracted = valuesFromSpans(body, spans);
    final extractedValues = [
      if (extracted.amountCents != null)
        '${(extracted.amountCents! / 100).toStringAsFixed(2)} ${extracted.currency ?? ''}',
      if (extracted.merchant != null) extracted.merchant!,
      if (extracted.place != null) extracted.place!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle('scanner_setup_teach_title'.tr()),
        const SizedBox(height: 8),
        Text(
          'scanner_setup_teach_body'.tr(),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilterChip(
              label: Text('scanner_sample_en'.tr()),
              selected: body == scannerSampleNotificationEn,
              onSelected: (_) => onUseSample(scannerSampleNotificationEn),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: Text('scanner_sample_ar'.tr()),
              selected: body == scannerSampleNotificationAr,
              onSelected: (_) => onUseSample(scannerSampleNotificationAr),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              NotificationAnnotator(
                title: 'scanner_sample_notification'.tr(),
                body: body,
                spans: spans,
                onSpansChanged: onSpans,
                selectedIntent: intent,
              ),
              const SizedBox(height: 8),
              _ExtractedFieldsPreview(
                values: extractedValues,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              DraftIntentDropdown(value: intent, onChanged: onIntent),
            ],
          ),
        ),
        TextButton(onPressed: onSkip, child: Text('scanner_setup_skip'.tr())),
        SetupContinueButton(onPressed: onNext),
      ],
    );
  }
}

class _ExtractedFieldsPreview extends StatelessWidget {
  final List<String> values;
  final TextStyle? style;

  const _ExtractedFieldsPreview({required this.values, required this.style});

  @override
  Widget build(BuildContext context) {
    final children = <InlineSpan>[];
    for (var i = 0; i < values.length; i++) {
      if (i > 0) children.add(const TextSpan(text: ' · '));
      // Keep each extracted value together when Arabic and Latin fields share
      // one preview line. The isolates are display-only; stored values remain
      // unchanged.
      children.add(TextSpan(text: isolateBidi(values[i])));
    }
    return Text.rich(
      TextSpan(children: children),
      style: style,
      textDirection: Directionality.of(context),
    );
  }
}
