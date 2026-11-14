import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/auth/auth_providers.dart';
import '../../../../../core/receipt/hosted_ai.dart';
import '../../../../../core/receipt/receipt_scan_capability.dart';
import '../../../../../core/settings/providers/settings_framework_providers.dart';
import '../../../../../core/settings/settings_definitions.dart';
import '../../../../billing/providers/billing_providers.dart';
import 'setup_step_widgets.dart';

class AiStep extends ConsumerWidget {
  final bool categorize;
  final String aiMode;
  final ValueChanged<bool> onCategorize;
  final ValueChanged<String> onAiMode;
  final VoidCallback onNext;

  const AiStep({
    super.key,
    required this.categorize,
    required this.aiMode,
    required this.onCategorize,
    required this.onAiMode,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(hisabSettingsProvidersProvider);
    final externalAiEnabled =
        settings?.controller.get(aiExternalEnabledSettingDef) == true;
    final onDeviceAiEnabled =
        settings?.controller.get(aiOnDeviceEnabledSettingDef) == true;
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    final user = ref.watch(currentUserProvider);
    final signedIn = user != null;
    final cloudSelectable = hostedAiAvailable(
      externalEnabled: externalAiEnabled,
      localOnly: localOnly,
      signedIn: signedIn,
      hasPlus: ref.watch(billingSnapshotProvider).value?.isPlus ?? false,
      isGuest: user?.isDeviceGuest ?? false,
    );
    final nanoSelectable =
        onDeviceAiEnabled && ReceiptScanCapability.supportsNano;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle('scanner_setup_ai_title'.tr()),
        const SizedBox(height: 8),
        Text('scanner_setup_ai_body'.tr(), style: theme.textTheme.bodyMedium),
        SwitchListTile.adaptive(
          value: categorize,
          onChanged: onCategorize,
          title: Text('scanner_categorize_enabled'.tr()),
          subtitle: Text('scanner_categorize_enabled_subtitle'.tr()),
        ),
        RadioGroup<String>(
          groupValue: aiMode,
          onChanged: (v) => onAiMode(v ?? 'off'),
          child: Column(
            children: [
              RadioListTile<String>(
                value: 'off',
                title: Text('scanner_ai_mode_off'.tr()),
              ),
              RadioListTile<String>(
                value: 'nano',
                enabled: nanoSelectable,
                title: Text('scanner_ai_mode_nano'.tr()),
                subtitle: !onDeviceAiEnabled
                    ? Text('ai_enable_on_device_first'.tr())
                    : (!ReceiptScanCapability.supportsNano
                          ? Text('ai_on_device_unavailable'.tr())
                          : null),
              ),
              RadioListTile<String>(
                value: 'cloud',
                enabled: cloudSelectable,
                title: Text('scanner_ai_mode_cloud'.tr()),
                subtitle: Text(
                  _cloudSubtitle(
                    cloudSelectable: cloudSelectable,
                    externalAiEnabled: externalAiEnabled,
                    localOnly: localOnly,
                    hasPlus:
                        ref.watch(billingSnapshotProvider).value?.isPlus ??
                        false,
                  ),
                ),
                secondary: cloudSelectable
                    ? null
                    : const Icon(Icons.lock_outline, size: 18),
              ),
            ],
          ),
        ),
        const Spacer(),
        SetupContinueButton(onPressed: onNext),
      ],
    );
  }

  String _cloudSubtitle({
    required bool cloudSelectable,
    required bool externalAiEnabled,
    required bool localOnly,
    required bool hasPlus,
  }) {
    if (cloudSelectable) return 'scanner_ai_cloud_privacy'.tr();
    if (!externalAiEnabled) return 'ai_enable_external_first'.tr();
    if (!hasPlus) return 'ai_hosted_plus_required'.tr();
    if (localOnly) return 'ai_external_needs_online'.tr();
    return 'ai_external_needs_account'.tr();
  }
}
