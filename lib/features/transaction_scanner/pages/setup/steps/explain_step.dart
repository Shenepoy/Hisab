import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import 'setup_step_widgets.dart';

class UnsupportedScannerStep extends StatelessWidget {
  final VoidCallback onClose;

  const UnsupportedScannerStep({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle(
          'scanner_android_only_title'.tr(),
          icon: Icons.phone_android_outlined,
        ),
        const SizedBox(height: 12),
        Text(
          'scanner_android_only_body'.tr(),
          style: theme.textTheme.bodyLarge,
        ),
        const Spacer(),
        SetupContinueButton(onPressed: onClose, label: 'cancel'.tr()),
      ],
    );
  }
}

class ExplainStep extends StatelessWidget {
  final VoidCallback onNext;

  const ExplainStep({super.key, required this.onNext});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle(
          'scanner_setup_explain_title'.tr(),
          icon: Icons.document_scanner_outlined,
        ),
        const SizedBox(height: 12),
        Text(
          'scanner_setup_explain_body'.tr(),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        SetupBullet(
          icon: Icons.lock_outline,
          text: 'scanner_setup_privacy'.tr(),
        ),
        SetupBullet(
          icon: Icons.filter_alt_outlined,
          text: 'scanner_setup_filter'.tr(),
        ),
        SetupBullet(
          icon: Icons.visibility_outlined,
          text: 'scanner_setup_review'.tr(),
        ),
        SetupBullet(
          icon: Icons.history,
          text: 'scanner_setup_history_hint'.tr(),
        ),
        const Spacer(),
        SetupContinueButton(onPressed: onNext),
      ],
    );
  }
}
