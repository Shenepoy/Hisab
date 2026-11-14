import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_settings_framework/flutter_settings_framework.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/receipt/hosted_ai.dart';
import '../../../core/receipt/receipt_nano_service.dart';
import '../../../core/receipt/receipt_scan_capability.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../../billing/providers/billing_providers.dart';
import '../../billing/widgets/billing_plus_card.dart';
import '../widgets/apply_setting.dart';

import 'package:hisab/core/settings/settings_definitions.dart';
import 'package:hisab/core/settings/providers/settings_framework_providers.dart';

const _modeLabelKeys = {
  ReceiptScanMode.off: 'receipt_scan_mode_off',
  ReceiptScanMode.local: 'receipt_scan_mode_local',
  ReceiptScanMode.nano: 'receipt_scan_mode_nano',
  ReceiptScanMode.cloud: 'receipt_scan_mode_cloud',
};

/// Returns the receipt-scanning subsection inside Automations.
List<Widget> buildReceiptAutomationSectionTiles(
  BuildContext context,
  WidgetRef ref,
  SettingsProviders settings, {
  SettingAnchorRegistry? anchors,
}) {
  Widget wrap(String key, Widget tile) => anchors?.wrap(key, tile) ?? tile;
  final mode = ref.watch(receiptScanModeProvider);
  final externalAiEnabled = ref.watch(
    settings.provider(aiExternalEnabledSettingDef),
  );
  final onDeviceAiEnabled = ref.watch(
    settings.provider(aiOnDeviceEnabledSettingDef),
  );
  final hostedReady = _hostedReady(ref, externalAiEnabled);

  return [
    wrap(
      receiptScanModeSettingDef.key,
      _receiptScanModeTile(
        context,
        ref,
        settings,
        mode,
        externalAiEnabled: externalAiEnabled,
        onDeviceAiEnabled: onDeviceAiEnabled,
        hostedReady: hostedReady,
      ),
    ),
    if (mode == ReceiptScanMode.nano && ReceiptScanCapability.supportsNano)
      wrap('receipt_nano_status', _NanoStatusTile()),
    if (mode == ReceiptScanMode.nano && !ReceiptScanCapability.supportsNano)
      ListTile(
        leading: const Icon(Icons.info_outline),
        title: Text('receipt_nano_android_only'.tr()),
        subtitle: Text('receipt_nano_falls_back_local'.tr()),
      ),
  ];
}

/// Returns the AI subsection inside Automations. It is shared by receipt
/// scanning and transaction notification parsing, so the two workflows use
/// the same explicit privacy switches. Hosted extraction is Cloud AI, not a
/// user-supplied endpoint.
List<Widget> buildAiSectionTiles(
  BuildContext context,
  WidgetRef ref,
  SettingsProviders settings, {
  required bool showScannerAi,
  SettingAnchorRegistry? anchors,
}) {
  Widget wrap(String key, Widget tile) => anchors?.wrap(key, tile) ?? tile;
  final externalAiEnabled = ref.watch(
    settings.provider(aiExternalEnabledSettingDef),
  );
  final onDeviceAiEnabled = ref.watch(
    settings.provider(aiOnDeviceEnabledSettingDef),
  );
  final hostedReady = _hostedReady(ref, externalAiEnabled);
  final billingSnapshot = ref.watch(billingSnapshotProvider).value;
  final hasPlus = billingSnapshot?.isPlus ?? false;
  final scannerAiMode = showScannerAi
      ? ref.watch(settings.provider(scannerAiModeSettingDef))
      : null;

  return [
    wrap(
      aiExternalEnabledSettingDef.key,
      SwitchSettingsTile.fromSetting(
        setting: aiExternalEnabledSettingDef,
        title: aiExternalEnabledSettingDef.titleKey.tr(),
        subtitle: externalAiEnabled
            ? _externalAiEnabledSubtitle(ref)
            : aiExternalEnabledSettingDef.subtitleKey!.tr(),
        value: externalAiEnabled,
        onChanged: (value) => unawaited(
          applySetting(ref, settings, aiExternalEnabledSettingDef, value),
        ),
      ),
    ),
    wrap(
      aiOnDeviceEnabledSettingDef.key,
      SwitchSettingsTile.fromSetting(
        setting: aiOnDeviceEnabledSettingDef,
        title: aiOnDeviceEnabledSettingDef.titleKey.tr(),
        subtitle: ReceiptScanCapability.supportsNano
            ? aiOnDeviceEnabledSettingDef.subtitleKey!.tr()
            : 'ai_on_device_unavailable'.tr(),
        value: onDeviceAiEnabled,
        onChanged: ReceiptScanCapability.supportsNano
            ? (value) => unawaited(
                applySetting(ref, settings, aiOnDeviceEnabledSettingDef, value),
              )
            : null,
        enabled: ReceiptScanCapability.supportsNano,
      ),
    ),
    if (ReceiptScanCapability.supportsNano)
      wrap('receipt_nano_status', _NanoStatusTile()),
    if (!hasPlus)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: SafaehInlineBanner(
          message: 'ai_hosted_plus_required'.tr(),
          detail: 'ai_hosted_plus_required_description'.tr(),
          tone: SafaehBannerTone.info,
          icon: Icons.workspace_premium_outlined,
          actions: [
            FilledButton.tonal(
              onPressed: () => showBillingPlusSheet(context, ref),
              child: Text('hisab_plus_upgrade'.tr()),
            ),
          ],
        ),
      )
    else
      ListTile(
        leading: const Icon(Icons.cloud_outlined),
        title: Text('ai_hosted_daily_usage'.tr()),
        subtitle: Text(
          'ai_hosted_daily_usage_value'.tr(
            namedArgs: {
              'remaining': '${billingSnapshot?.aiCallsRemaining ?? 30}',
              'limit': '${billingSnapshot?.aiCallsLimit ?? 30}',
            },
          ),
        ),
      ),
    if (showScannerAi)
      wrap(
        scannerAiModeSettingDef.key,
        _scannerAiModeTile(
          context,
          ref,
          settings,
          scannerAiMode!,
          externalAiEnabled: externalAiEnabled,
          onDeviceAiEnabled: onDeviceAiEnabled,
          hostedReady: hostedReady,
        ),
      ),
  ];
}

bool _hostedReady(WidgetRef ref, bool externalAiEnabled) {
  final hasPlus = ref.watch(billingSnapshotProvider).value?.isPlus ?? false;
  final user = ref.watch(currentUserProvider);
  return hostedAiAvailable(
    externalEnabled: externalAiEnabled,
    localOnly: ref.watch(effectiveLocalOnlyProvider),
    signedIn: user != null,
    hasPlus: hasPlus,
    isGuest: user?.isDeviceGuest ?? false,
  );
}

String _externalAiEnabledSubtitle(WidgetRef ref) {
  final localOnly = ref.watch(effectiveLocalOnlyProvider);
  final user = ref.watch(currentUserProvider);
  final signedIn = user != null;
  if (hostedAiSessionReady(
    localOnly: localOnly,
    signedIn: signedIn,
    isGuest: user?.isDeviceGuest ?? false,
  )) {
    if (!(ref.watch(billingSnapshotProvider).value?.isPlus ?? false)) {
      return 'ai_hosted_plus_required'.tr();
    }
    return 'ai_external_ready'.tr();
  }
  if (localOnly) return 'ai_external_needs_online'.tr();
  return 'ai_external_needs_account'.tr();
}

String? _cloudModeSubtitle({
  required bool externalAiEnabled,
  required bool hostedReady,
  required bool localOnly,
  required bool signedIn,
  required bool hasPlus,
}) {
  if (!externalAiEnabled) return 'ai_enable_external_first'.tr();
  if (hostedReady) return null;
  if (!hasPlus) return 'ai_hosted_plus_required'.tr();
  if (localOnly) return 'ai_external_needs_online'.tr();
  if (!signedIn) return 'ai_external_needs_account'.tr();
  return 'ai_external_needs_account'.tr();
}

/// Lock glyph for the cloud row when Plus — not a toggle or connectivity —
/// is what keeps it disabled.
Widget? _cloudModeLock({
  required bool externalAiEnabled,
  required bool hostedReady,
  required bool hasPlus,
}) {
  if (!externalAiEnabled || hostedReady || hasPlus) return null;
  return const Icon(Icons.lock_outline, size: 18);
}

Widget _receiptScanModeTile(
  BuildContext context,
  WidgetRef ref,
  SettingsProviders settings,
  String value, {
  required bool externalAiEnabled,
  required bool onDeviceAiEnabled,
  required bool hostedReady,
}) {
  final modes = ReceiptScanCapability.availableModes();
  final localOnly = ref.watch(effectiveLocalOnlyProvider);
  final signedIn = ref.watch(currentUserProvider) != null;
  final hasPlus = ref.watch(billingSnapshotProvider).value?.isPlus ?? false;
  // Keep showing the stored mode label even if this platform can't offer it
  // in the picker (e.g. Nano on iOS) — the note tile explains the fallback.
  final labelKey =
      _modeLabelKeys[value] ?? _modeLabelKeys[ReceiptScanMode.off]!;
  final pickerSelected = modes.contains(value) ? value : ReceiptScanMode.local;
  return ListTile(
    leading: Icon(receiptScanModeSettingDef.icon),
    title: Text('receipt_scan_mode'.tr()),
    subtitle: Text(labelKey.tr()),
    onTap: () async {
      final chosen = await showOptionPickerSheet<String>(
        context,
        title: 'receipt_scan_mode'.tr(),
        centerInFullViewport: false,
        selected: pickerSelected,
        options: [
          for (final option in modes)
            SheetPickerOption(
              value: option,
              label: (_modeLabelKeys[option] ?? option).tr(),
              subtitle: switch (option) {
                ReceiptScanMode.cloud => _cloudModeSubtitle(
                  externalAiEnabled: externalAiEnabled,
                  hostedReady: hostedReady,
                  localOnly: localOnly,
                  signedIn: signedIn,
                  hasPlus: hasPlus,
                ),
                ReceiptScanMode.nano when !onDeviceAiEnabled =>
                  'ai_enable_on_device_first'.tr(),
                _ => null,
              },
              trailing: option == ReceiptScanMode.cloud
                  ? _cloudModeLock(
                      externalAiEnabled: externalAiEnabled,
                      hostedReady: hostedReady,
                      hasPlus: hasPlus,
                    )
                  : null,
              enabled: switch (option) {
                ReceiptScanMode.cloud => hostedReady,
                ReceiptScanMode.nano =>
                  onDeviceAiEnabled && ReceiptScanCapability.supportsNano,
                _ => true,
              },
            ),
        ],
      );
      if (chosen != null && context.mounted) {
        await applySetting(ref, settings, receiptScanModeSettingDef, chosen);
      }
    },
  );
}

Widget _scannerAiModeTile(
  BuildContext context,
  WidgetRef ref,
  SettingsProviders settings,
  String value, {
  required bool externalAiEnabled,
  required bool onDeviceAiEnabled,
  required bool hostedReady,
}) {
  final localOnly = ref.watch(effectiveLocalOnlyProvider);
  final signedIn = ref.watch(currentUserProvider) != null;
  final hasPlus = ref.watch(billingSnapshotProvider).value?.isPlus ?? false;
  final selected = const ['off', 'nano', 'cloud'].contains(value)
      ? value
      : 'off';
  return ListTile(
    leading: Icon(scannerAiModeSettingDef.icon),
    title: Text(scannerAiModeSettingDef.titleKey.tr()),
    subtitle: Text(('scanner_ai_mode_$selected').tr()),
    onTap: () async {
      final chosen = await showOptionPickerSheet<String>(
        context,
        title: scannerAiModeSettingDef.titleKey.tr(),
        centerInFullViewport: false,
        selected: selected,
        options: [
          SheetPickerOption(value: 'off', label: 'scanner_ai_mode_off'.tr()),
          SheetPickerOption(
            value: 'nano',
            label: 'scanner_ai_mode_nano'.tr(),
            subtitle: !onDeviceAiEnabled
                ? 'ai_enable_on_device_first'.tr()
                : (!ReceiptScanCapability.supportsNano
                      ? 'ai_on_device_unavailable'.tr()
                      : null),
            enabled: onDeviceAiEnabled && ReceiptScanCapability.supportsNano,
          ),
          SheetPickerOption(
            value: 'cloud',
            label: 'scanner_ai_mode_cloud'.tr(),
            subtitle: _cloudModeSubtitle(
              externalAiEnabled: externalAiEnabled,
              hostedReady: hostedReady,
              localOnly: localOnly,
              signedIn: signedIn,
              hasPlus: hasPlus,
            ),
            trailing: _cloudModeLock(
              externalAiEnabled: externalAiEnabled,
              hostedReady: hostedReady,
              hasPlus: hasPlus,
            ),
            enabled: hostedReady,
          ),
        ],
      );
      if (chosen != null && context.mounted) {
        await applySetting(ref, settings, scannerAiModeSettingDef, chosen);
      }
    },
  );
}

class _NanoStatusTile extends StatefulWidget {
  @override
  State<_NanoStatusTile> createState() => _NanoStatusTileState();
}

class _NanoStatusTileState extends State<_NanoStatusTile> {
  NanoFeatureStatus? _status;
  bool _busy = false;

  String _statusLabel(NanoFeatureStatus? status) {
    switch (status) {
      case NanoFeatureStatus.available:
        return 'receipt_nano_status_available'.tr();
      case NanoFeatureStatus.downloadable:
        return 'receipt_nano_status_downloadable'.tr();
      case NanoFeatureStatus.downloading:
        return 'receipt_nano_status_downloading'.tr();
      case NanoFeatureStatus.unavailable:
        return 'receipt_nano_status_unavailable'.tr();
      case null:
        return 'receipt_nano_status_unknown'.tr();
    }
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final status = await checkNanoStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = NanoFeatureStatus.unavailable;
        _busy = false;
      });
      context.showError('receipt_nano_check_failed'.tr());
    }
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _status = NanoFeatureStatus.downloading;
    });
    try {
      await downloadNanoFeature();
      final status = await checkNanoStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _busy = false;
      });
      if (status == NanoFeatureStatus.available) {
        context.showSuccess('receipt_nano_download_done'.tr());
      } else {
        context.showToast('receipt_nano_download_pending'.tr());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = NanoFeatureStatus.downloadable;
        _busy = false;
      });
      context.showError('receipt_nano_download_failed'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    final canDownload = _status == NanoFeatureStatus.downloadable && !_busy;
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.memory),
          title: Text('receipt_nano_status'.tr()),
          subtitle: Text(_statusLabel(_status)),
          trailing: _busy
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : SizedBox(
                  width: 112,
                  child: TextButton(
                    onPressed: _check,
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    child: Text(
                      'receipt_nano_check_device'.tr(),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
        ),
        if (canDownload)
          ListTile(
            leading: const Icon(Icons.download),
            title: Text('receipt_nano_download'.tr()),
            onTap: _download,
          ),
      ],
    );
  }
}
