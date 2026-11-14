import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:feedback/feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:safaeh/safaeh.dart';
import 'package:upgrader/upgrader.dart';

import '../../features/billing/providers/billing_providers.dart';
import '../../features/billing/widgets/billing_plus_card.dart';
import '../../features/expenses/camera/receipt_camera_debug.dart';
import '../../features/settings/feedback_handler.dart';
import '../database/sync_errors.dart';
import 'debug_l10n_edit_overlay.dart';
import 'debug_l10n_overrides.dart';
import 'debug_onboarding_design.dart';
import '../settings/providers/settings_framework_providers.dart';
import '../settings/settings_definitions.dart';
import '../celebration/celebration_controller.dart';
import '../celebration/celebration_dedupe.dart';
import '../celebration/celebration_kind.dart';
import '../database/database_providers.dart';
import '../layout/responsive_sheet.dart';
import '../navigation/route_paths.dart';
import '../platform/screenshot_report_support.dart';
import '../platform/ui_perf.dart';
import '../services/connectivity_service.dart';
import '../receipt/on_device_ai_quota.dart';
import '../theme/safaeh_theme.dart';
import '../widgets/app_fab.dart';
import '../widgets/error_content.dart';
import '../widgets/sheet_helpers.dart';
import '../update/app_update_models.dart';
import '../update/app_update_providers.dart';
import '../update/app_update_sheet.dart';
import '../widgets/toast.dart';
import 'debug_billing.dart';
import 'dev_mcp/dev_mcp_status.dart';
import 'integration_test_mode.dart';

/// Consumes Android back while the debug sheet is open.
///
/// The navigator can briefly be null while the sheet is mounting or closing;
/// the event must still be consumed in that state so it cannot fall through to
/// the app route stack or Android's process-exit behavior.
bool consumeDebugMenuBack({
  required bool menuOpen,
  required NavigatorState? navigator,
}) {
  if (!menuOpen) return false;
  if (navigator == null) return true;
  navigator.pop();
  return true;
}

/// Async package-name check (Android `.debug` suffix) for non-`kDebugMode` builds.
final packageIsDebugBuildProvider = FutureProvider<bool>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return info.packageName.contains('.debug');
  } catch (_) {
    return false;
  }
});

/// Whether the debug menu FAB should be shown.
///
/// Synchronous for `kDebugMode` so the first frame is not blank while a
/// [FutureProvider] loads (important on web-server).
final showDebugMenuProvider = Provider<bool>((ref) {
  if (isIntegrationTestMode) return false;
  if (kDebugMode) return true;
  return ref.watch(packageIsDebugBuildProvider).asData?.value ?? false;
});

/// Opens the debug menu sheet on [navigatorKey].
///
/// Returns immediately when the navigator or [localeContext] is not mounted,
/// so a missing navigator on the first frames does not stick the menu shut.
/// [localeContext] must have [EasyLocalization] (e.g. MaterialApp builder).
Future<void> openDebugMenuSheet({
  required Upgrader upgrader,
  required GlobalKey<NavigatorState> navigatorKey,
  required BuildContext? localeContext,
}) async {
  final navContext = navigatorKey.currentContext;
  final locContext = localeContext;
  if (navContext == null ||
      !navContext.mounted ||
      locContext == null ||
      !locContext.mounted) {
    return;
  }
  await showResponsiveSheet<void>(
    context: navContext,
    title: 'debug_menu_title'.tr(),
    isScrollControlled: true,
    centerInFullViewport: false,
    child: EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('ar')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: locContext.locale,
      assetLoader: const DebugL10nAssetLoader(),
      child: _DebugMenuSheet(upgrader: upgrader, hostContext: navContext),
    ),
  );
}

class _DebugMenuSheet extends ConsumerStatefulWidget {
  const _DebugMenuSheet({required this.upgrader, required this.hostContext});

  final Upgrader upgrader;

  /// Navigator context outside this sheet — used after the sheet closes so
  /// celebrations / toasts still have a mounted Overlay.
  final BuildContext hostContext;

  @override
  ConsumerState<_DebugMenuSheet> createState() => _DebugMenuSheetState();
}

class _DebugMenuSheetState extends ConsumerState<_DebugMenuSheet> {
  String? _statusMessage;
  Future<PackageInfo>? _packageInfoFuture;
  final _scrollController = ScrollController();

  static const _celebrationLabels = <CelebrationKind, String>{
    CelebrationKind.firstExpense: 'Forest — first expense',
    CelebrationKind.newExpense: 'Plants — new expense',
    CelebrationKind.settlement: 'Sea — settlement',
    CelebrationKind.personJoined: 'Jungle — person joined',
    CelebrationKind.personLeft: 'Sky — person left',
    CelebrationKind.newGroup: 'Grove — new group',
    CelebrationKind.newPersonalList: 'Dusk — personal list',
  };

  @override
  void initState() {
    super.initState();
    _packageInfoFuture = PackageInfo.fromPlatform();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _setStatus(String msg) {
    if (mounted) setState(() => _statusMessage = msg);
  }

  Future<void> _openPaymentGate() async {
    try {
      final snapshot = await ref.read(billingSnapshotProvider.future);
      if (!mounted) return;
      await showBillingPlusSheet(context, ref, snapshot: snapshot);
    } catch (error) {
      _setStatus('Billing check failed: $error');
    }
  }

  Future<void> _refreshBillingSnapshot() async {
    ref.invalidate(billingSnapshotProvider);
    try {
      await ref.read(billingSnapshotProvider.future);
      _setStatus('Billing snapshot refreshed');
    } catch (error) {
      _setStatus('Billing refresh failed: $error');
    }
  }

  void _setBillingMode(DebugBillingMode value) {
    ref.read(debugBillingModeProvider.notifier).state = value;
    if (value == DebugBillingMode.actual) {
      ref.read(debugBillingEntitlementOverrideProvider.notifier).state =
          DebugBillingEntitlementOverride.actual;
    } else if (ref.read(debugFakePurchaseRecordedProvider)) {
      ref.read(debugBillingEntitlementOverrideProvider.notifier).state =
          DebugBillingEntitlementOverride.active;
    } else if (ref.read(debugBillingEntitlementOverrideProvider) ==
        DebugBillingEntitlementOverride.actual) {
      ref.read(debugBillingEntitlementOverrideProvider.notifier).state =
          DebugBillingEntitlementOverride.free;
    }
    ref.invalidate(billingSnapshotProvider);
    ref.invalidate(billingOffersProvider);
    _setStatus('Billing backend: ${_billingModeLabel(value)}');
  }

  void _setBillingOverride(DebugBillingEntitlementOverride value) {
    if (value == DebugBillingEntitlementOverride.actual &&
        ref.read(debugBillingModeProvider) == DebugBillingMode.localFake) {
      _setBillingMode(DebugBillingMode.actual);
      return;
    }
    ref.read(debugBillingEntitlementOverrideProvider.notifier).state = value;
    if (ref.read(debugBillingModeProvider) == DebugBillingMode.localFake) {
      ref.read(debugFakePurchaseRecordedProvider.notifier).state =
          value == DebugBillingEntitlementOverride.active ||
          value == DebugBillingEntitlementOverride.grace ||
          value == DebugBillingEntitlementOverride.pastDue ||
          value == DebugBillingEntitlementOverride.expired;
    }
    ref.invalidate(billingSnapshotProvider);
    _setStatus('Billing state: ${_billingOverrideLabel(value)}');
  }

  void _setQuotaBlock(DebugQuotaBlock value) {
    ref.read(debugQuotaBlockProvider.notifier).state = value;
    ref
        .read(syncErrorKindProvider.notifier)
        .set(
          value == DebugQuotaBlock.none ? null : CloudErrorKind.quotaExceeded,
        );
    _setStatus(
      value == DebugQuotaBlock.none
          ? 'Quota blocking cleared'
          : 'Simulating ${_quotaBlockLabel(value)} quota block — trigger sync to test the outbox gate',
    );
  }

  void _setSheetSurface(SheetSurfacePreset? value) {
    ref.read(debugSheetSurfaceProvider.notifier).state = value;
    _setStatus(
      'Sheet surface: ${_sheetSurfaceLabel(value)} — reopen a sheet to preview',
    );
  }

  void _clearBillingDebugState() {
    ref.read(debugBillingModeProvider.notifier).state = DebugBillingMode.actual;
    ref.read(debugBillingEntitlementOverrideProvider.notifier).state =
        DebugBillingEntitlementOverride.actual;
    ref.read(debugFakePurchaseRecordedProvider.notifier).state = false;
    ref.read(debugSheetSurfaceProvider.notifier).state = null;
    _setQuotaBlock(DebugQuotaBlock.none);
    ref.invalidate(billingSnapshotProvider);
    ref.invalidate(billingOffersProvider);
    _setStatus('Billing and quota test overrides cleared');
  }

  String _billingModeLabel(DebugBillingMode value) {
    return switch (value) {
      DebugBillingMode.actual => 'Actual backend',
      DebugBillingMode.localFake => 'Local fake checkout',
    };
  }

  String _billingOverrideLabel(DebugBillingEntitlementOverride value) {
    return switch (value) {
      DebugBillingEntitlementOverride.actual => 'Actual server state',
      DebugBillingEntitlementOverride.free => 'Free / gated',
      DebugBillingEntitlementOverride.active => 'Plus active',
      DebugBillingEntitlementOverride.grace => 'Plus grace period',
      DebugBillingEntitlementOverride.pastDue => 'Plus past due',
      DebugBillingEntitlementOverride.expired => 'Plus expired',
      DebugBillingEntitlementOverride.unavailable => 'Billing unavailable',
    };
  }

  String _quotaBlockLabel(DebugQuotaBlock value) {
    return switch (value) {
      DebugQuotaBlock.none => 'no',
      DebugQuotaBlock.groups => 'group creation',
      DebugQuotaBlock.people => 'people',
      DebugQuotaBlock.expenses => 'expense',
      DebugQuotaBlock.receipts => 'receipt storage',
    };
  }

  String _sheetSurfaceLabel(SheetSurfacePreset? value) {
    return switch (value) {
      null => 'Default',
      SheetSurfacePreset.solid => 'Solid',
      SheetSurfacePreset.tunedGlass => 'Tuned glass',
      SheetSurfacePreset.translucent => 'Translucent',
      SheetSurfacePreset.glass => 'Glass',
    };
  }

  /// Pop the sheet, then run [action] with objects captured *before* dispose.
  Future<void> _closeThen(void Function(BuildContext host) action) async {
    final host = widget.hostContext;
    Navigator.of(context, rootNavigator: true).pop();
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!host.mounted) return;
    action(host);
  }

  Future<void> _testUpdatePermission() async {
    final host = widget.hostContext;
    Navigator.of(context, rootNavigator: true).pop();
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!host.mounted) return;
    final controller = ref.read(appUpdateControllerProvider.notifier);
    await controller.debugSeedKeptApk();
    if (!host.mounted) return;
    await showAppUpdateSheet(host, ref);
  }

  Future<void> _forceUpgradeDialog() async {
    final host = widget.hostContext;
    Navigator.of(context, rootNavigator: true).pop();
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!host.mounted) return;
    final controller = ref.read(appUpdateControllerProvider.notifier);
    await controller.check(manual: true);
    if (!host.mounted) return;
    final state = ref.read(appUpdateControllerProvider);
    if (state.phase == AppUpdatePhase.available || state.showAppBarAction) {
      await showAppUpdateSheet(host, ref);
      return;
    }
    host.showToast(
      state.phase == AppUpdatePhase.error
          ? (state.errorMessage ?? 'could_not_check_for_updates').tr()
          : 'no_update_available'.tr(),
    );
  }

  Future<void> _triggerSync() async {
    _setStatus('Syncing…');
    try {
      await ref.read(dataSyncServiceProvider.notifier).syncNow();
      final errorKind = ref.read(syncErrorKindProvider);
      _setStatus(
        errorKind == CloudErrorKind.quotaExceeded
            ? 'Sync blocked by simulated quota — local data remains queued'
            : 'Sync complete',
      );
    } catch (e) {
      _setStatus('Sync failed: $e');
    }
  }

  void _resetOnboarding() {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) {
      _setStatus('Settings not available');
      return;
    }
    unawaited(
      ref
          .read(settings.provider(onboardingCompletedSettingDef).notifier)
          .set(false),
    );
    _setStatus('Onboarding reset — restart the app');
  }

  Future<void> _openInviteByToken() async {
    final token = await showTextInputSheet(
      context,
      title: 'Open invite by token',
      hint: 'Paste invite token',
    );
    if (token != null && token.isNotEmpty && mounted) {
      final host = widget.hostContext;
      Navigator.of(context, rootNavigator: true).pop();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (host.mounted) {
        GoRouter.of(host).go(RoutePaths.inviteAccept(token));
      }
    }
  }

  void _showErrorUI() {
    showResponsiveSheet<void>(
      context: context,
      title: 'Error (debug)',
      isScrollControlled: true,
      centerInFullViewport: false,
      child: Builder(
        builder: (sheetContext) => SingleChildScrollView(
          child: ErrorContentWidget(
            message: 'Sample error for testing the error UI. Use Share/Report to verify actions.',
            onRetry: () => Navigator.of(sheetContext).pop(),
            details: 'Debug-triggered sample error.\nStack trace omitted.',
          ),
        ),
      ),
    );
  }

  Future<void> _waitForCelebrationIdle() async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      if (ref.read(celebrationControllerProvider) == null) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> _playCelebration(CelebrationKind kind) async {
    // Capture before pop — sheet State (and [ref]) is disposed after close.
    final bus = ref.read(celebrationControllerProvider.notifier);
    await _closeThen((_) => bus.request(kind));
  }

  Future<void> _playAllCelebrations() async {
    final bus = ref.read(celebrationControllerProvider.notifier);
    final host = widget.hostContext;
    Navigator.of(context, rootNavigator: true).pop();
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!host.mounted) return;

    // Play one-by-one: production queue only keeps ~2 pending items.
    for (final kind in CelebrationKind.values) {
      if (!host.mounted) return;
      bus.request(kind);
      await _waitForCelebrationIdle();
      await Future<void>.delayed(const Duration(milliseconds: 180));
    }
  }

  Future<void> _clearCelebrationDedupe() async {
    await CelebrationDedupe.instance.debugClearAll();
    _setStatus('Celebration dedupe cleared');
  }

  Future<void> _setExtraAnimations(bool enabled) async {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) {
      _setStatus('Settings not available');
      return;
    }
    await ref
        .read(settings.provider(extraAnimationsEnabledSettingDef).notifier)
        .set(enabled);
    _setStatus(enabled ? 'Extra animations ON' : 'Extra animations OFF');
  }

  Future<void> _setScreenshotPrompt(bool enabled) async {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) {
      _setStatus('Settings not available');
      return;
    }
    await ref
        .read(
          settings.provider(screenshotReportPromptEnabledSettingDef).notifier,
        )
        .set(enabled);
    _setStatus(
      enabled ? 'Screenshot report prompt ON' : 'Screenshot report prompt OFF',
    );
  }

  Future<void> _setL10nEditMode(bool enabled) async {
    ref.read(debugL10nEditModeProvider.notifier).state = enabled;
    DebugL10nOverrides.instance.editMode = enabled;
    await DebugL10nOverrides.instance.save();
    _setStatus(
      enabled
          ? 'Localization edit mode ON — long-press text to edit'
          : 'Localization edit mode OFF',
    );
  }

  Future<void> _exportL10nOverrides() async {
    final store = DebugL10nOverrides.instance;
    final json = store.exportJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    _setStatus(
      store.overrideCount == 0
          ? 'No localization overrides to export'
          : 'Overrides copied to clipboard',
    );
    await showDebugL10nExportSheet(context, json: json);
  }

  Future<void> _clearL10nOverrides() async {
    await DebugL10nOverrides.instance.clearAll();
    if (widget.hostContext.mounted) {
      await DebugL10nOverrides.instance.reloadUi(widget.hostContext.locale);
    }
    _setStatus('Localization overrides cleared');
  }

  Future<void> _reloadTranslations() async {
    if (widget.hostContext.mounted) {
      await DebugL10nOverrides.instance.reloadUi(widget.hostContext.locale);
    }
    _setStatus('Translations reloaded');
  }

  Future<void> _simulateScreenshotPrompt() async {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (supportsScreenshotReportPrompt &&
        settings != null &&
        !ref.read(screenshotReportPromptEnabledProvider)) {
      await ref
          .read(
            settings.provider(screenshotReportPromptEnabledSettingDef).notifier,
          )
          .set(true);
    }
    final message = 'screenshot_report_prompt_message'.tr();
    final actionLabel = 'report_issue'.tr();
    await _closeThen((host) {
      host.showPromptWithAction(
        message,
        actionLabel: actionLabel,
        onAction: () {
          if (!host.mounted) return;
          try {
            BetterFeedback.of(host).hide();
            BetterFeedback.of(host)
                .show((feedback) => handleFeedback(host, feedback: feedback));
          } catch (e) {
            Log.debug('BetterFeedback show from debug menu failed', error: e);
          }
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final extrasOn = ref.watch(extraAnimationsEnabledProvider);
    final screenshotOn = ref.watch(screenshotReportPromptEnabledProvider);
    final reduced = UiPerf.preferReducedChromeMotion;
    final syncOverride = ref.watch(debugSyncStatusOverrideProvider);
    final receiptCameraMock = ref.watch(debugReceiptCameraMockProvider);
    final billingMode = ref.watch(debugBillingModeProvider);
    final billingOverride = ref.watch(debugBillingEntitlementOverrideProvider);
    final quotaBlock = ref.watch(debugQuotaBlockProvider);
    final sheetSurface = ref.watch(debugSheetSurfaceProvider);
    final billingSnapshot = ref.watch(billingSnapshotProvider);
    final onboardingDesign = ref.watch(debugOnboardingDesignProvider);
    final l10nEditMode = ref.watch(debugL10nEditModeProvider);
    final l10nOverrideCount = DebugL10nOverrides.instance.overrideCount;

    return SafeArea(
      bottom: false,
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        interactive: true,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FutureBuilder<PackageInfo>(
                future: _packageInfoFuture,
                builder: (context, snapshot) => _DebugIdentityCard(
                  info: snapshot.data,
                  reducedMotion: reduced,
                ),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<DevMcpStatus>(
                valueListenable: devMcpStatusListenable,
                builder: (context, mcp, _) {
                  final subtitle = mcp.running
                      ? 'Running on :${mcp.port ?? 7447}'
                      : (mcp.error == null
                            ? 'Stopped'
                            : 'Stopped — ${mcp.error}');
                  return SafaehDebugSectionCard(
                    icon: Icons.hub_outlined,
                    title: 'Dev MCP',
                    subtitle: subtitle,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (mcp.url != null)
                          Text(
                            mcp.url!,
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        SafaehDebugActionTile(
                          icon: Icons.copy,
                          label: 'Copy adb forward',
                          subtitle: mcp.adbForwardCommand,
                          onTap: () async {
                            await Clipboard.setData(
                              ClipboardData(text: mcp.adbForwardCommand),
                            );
                            _setStatus('Copied ${mcp.adbForwardCommand}');
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              const SafaehDebugGroupLabel('Quick actions'),
              const SizedBox(height: 8),
              SafaehDebugQuickActionGrid(
                children: [
                  SafaehDebugQuickActionTile(
                    icon: Icons.workspace_premium_outlined,
                    label: 'Payment gate',
                    hint: 'Open Plus and billing UI',
                    onTap: () => unawaited(_openPaymentGate()),
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.sync,
                    label: 'Trigger sync',
                    hint: 'Run one sync attempt',
                    onTap: () => unawaited(_triggerSync()),
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.restart_alt,
                    label: 'Reset onboarding',
                    hint: 'Show it on next restart',
                    onTap: _resetOnboarding,
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.system_update_outlined,
                    label: 'Force upgrade',
                    hint: 'Show the update dialog',
                    onTap: () => unawaited(_forceUpgradeDialog()),
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.install_mobile_outlined,
                    label: 'Test APK permission',
                    hint: 'Seed a kept APK and open the install sheet',
                    onTap: () => unawaited(_testUpdatePermission()),
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.error_outline,
                    label: 'Show error UI',
                    hint: 'Preview recovery actions',
                    onTap: _showErrorUI,
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.link,
                    label: 'Invite token',
                    hint: 'Open a pasted invite',
                    onTap: () => unawaited(_openInviteByToken()),
                  ),
                  SafaehDebugQuickActionTile(
                    icon: Icons.translate,
                    label: 'L10n edit mode',
                    hint: l10nEditMode
                        ? 'On — long-press text to edit'
                        : 'Edit strings on any page',
                    onTap: () => unawaited(_setL10nEditMode(!l10nEditMode)),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              SafaehDebugSectionCard(
                icon: Icons.workspace_premium_outlined,
                title: 'Payments & quota gates',
                subtitle:
                    '${_billingModeLabel(billingMode)} · ${_billingOverrideLabel(billingOverride)}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SafaehDebugGroupLabel('Billing backend'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final value in DebugBillingMode.values)
                          FilterChip(
                            label: Text(_billingModeLabel(value)),
                            selected: billingMode == value,
                            onSelected: (_) => _setBillingMode(value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const SafaehDebugGroupLabel('Sheet surface'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilterChip(
                          label: const Text('Default'),
                          selected: sheetSurface == null,
                          onSelected: (_) => _setSheetSurface(null),
                        ),
                        for (final value in SheetSurfacePreset.values)
                          FilterChip(
                            label: Text(_sheetSurfaceLabel(value)),
                            selected: sheetSurface == value,
                            onSelected: (_) => _setSheetSurface(value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    billingSnapshot.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (error, _) => Text(
                        'Billing check error: $error',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.error,
                        ),
                      ),
                      data: (snapshot) => SafaehDebugSnapshotCard(
                        title:
                            '${snapshot.plan.name} · ${snapshot.status.name}',
                        details:
                            '${snapshot.source.name} · configured=${snapshot.configured} · '
                            'Plus=${snapshot.isPlus} · groups=${snapshot.usage.groups.length} · '
                            'receipts=${snapshot.usage.receiptBytes} bytes',
                      ),
                    ),
                    SafaehDebugActionTile(
                      icon: Icons.refresh,
                      label: 'Refresh billing checks',
                      subtitle: 'Fetch the server snapshot again',
                      onTap: () => unawaited(_refreshBillingSnapshot()),
                    ),
                    const SafaehDebugGroupLabel('Entitlement override'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final value
                            in DebugBillingEntitlementOverride.values)
                          FilterChip(
                            label: Text(_billingOverrideLabel(value)),
                            selected: billingOverride == value,
                            onSelected: (_) => _setBillingOverride(value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const SafaehDebugGroupLabel('Simulated hosted blocking'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final value in DebugQuotaBlock.values)
                          FilterChip(
                            label: Text(
                              value == DebugQuotaBlock.none
                                  ? 'Clear block'
                                  : _quotaBlockLabel(value),
                            ),
                            selected: quotaBlock == value,
                            onSelected: (_) => _setQuotaBlock(value),
                          ),
                      ],
                    ),
                    SafaehDebugActionTile(
                      icon: Icons.cleaning_services_outlined,
                      label: 'Clear billing test state',
                      subtitle: 'Restore real billing and quota checks',
                      onTap: _clearBillingDebugState,
                    ),
                    SafaehDebugActionTile(
                      icon: Icons.memory,
                      label: 'Reset on-device AI counter',
                      subtitle: 'Restore the three Free Nano calls',
                      onTap: () async {
                        await onDeviceAiQuota.reset();
                        ref
                            .read(onDeviceAiLimitReachedProvider.notifier)
                            .set(false);
                        _setStatus('On-device AI counter reset');
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.celebration_outlined,
                title: 'Celebrations',
                subtitle: 'Preview every celebration overlay',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'The menu closes before the overlay plays. This bypasses the Extra animations setting.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final kind in CelebrationKind.values)
                          ActionChip(
                            avatar: Icon(_iconForCelebration(kind), size: 16),
                            label: Text(_celebrationLabels[kind] ?? kind.name),
                            onPressed: () => unawaited(_playCelebration(kind)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () => unawaited(_playAllCelebrations()),
                          icon: const Icon(Icons.playlist_play, size: 18),
                          label: const Text('Play all'),
                        ),
                        TextButton.icon(
                          onPressed: () => unawaited(_clearCelebrationDedupe()),
                          icon: const Icon(
                            Icons.cleaning_services_outlined,
                            size: 18,
                          ),
                          label: const Text('Clear dedupe'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.animation,
                title: 'Animations',
                subtitle: extrasOn ? 'Extra effects on' : 'Extra effects off',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.animation, size: 22),
                      title: const Text('Extra animations'),
                      subtitle: Text(
                        extrasOn
                            ? 'FAB nature + event celebrations'
                            : 'Press scale only',
                      ),
                      value: extrasOn,
                      onChanged: (v) => unawaited(_setExtraAnimations(v)),
                    ),
                    if (reduced)
                      Text(
                        'Reduced motion is active; in-app FAB effects stay muted, but celebration previews remain available.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.tertiary,
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      extrasOn
                          ? 'Tap the preview to cycle through the nature effects.'
                          : 'Turn on Extra animations to preview nature effects.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: AppFab(
                        icon: Icons.add,
                        tooltip: 'Debug FAB',
                        heroTag: 'debugMenuAppFabPreview',
                        previewAmbientBloom: true,
                        onPressed: () => _setStatus('FAB pressed (leaf burst)'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.screenshot_monitor,
                title: 'Screenshot report',
                subtitle: screenshotOn ? 'Prompt enabled' : 'Prompt disabled',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!supportsScreenshotReportPrompt)
                      Text(
                        'OS screenshot detection is available on iOS and Android. The prompt can still be simulated here.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (supportsScreenshotReportPrompt)
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        secondary: const Icon(
                          Icons.screenshot_monitor,
                          size: 22,
                        ),
                        title: const Text('Screenshot → report prompt'),
                        value: screenshotOn,
                        onChanged: (v) => unawaited(_setScreenshotPrompt(v)),
                      ),
                    SafaehDebugActionTile(
                      icon: Icons.notification_important_outlined,
                      label: 'Simulate screenshot prompt',
                      subtitle: supportsScreenshotReportPrompt
                          ? 'Shows the toast and Report action'
                          : 'Shows the toast UI on this platform',
                      onTap: () => unawaited(_simulateScreenshotPrompt()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.receipt_long_outlined,
                title: 'Receipt camera',
                subtitle: receiptCameraMock
                    ? 'Mock preview on'
                    : 'Using device camera / file picker',
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.receipt_long_outlined, size: 22),
                  title: const Text('Mock camera preview'),
                  subtitle: Text(
                    receiptCameraMock
                        ? 'Animated fake receipt for desktop and mobile'
                        : 'Real camera on phone; file picker on desktop',
                  ),
                  value: receiptCameraMock,
                  onChanged: (v) {
                    ref.read(debugReceiptCameraMockProvider.notifier).state = v;
                    _setStatus(
                      v
                          ? 'Mock camera ON — open expense → Camera'
                          : 'Mock camera OFF',
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.auto_awesome_outlined,
                title: 'Onboarding design',
                subtitle: onboardingDesign.displayName,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Choose a Safaeh preset for the next onboarding or auth preview.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final value in SafaehOnboardingDesign.values)
                          FilterChip(
                            label: Text(value.displayName),
                            selected: onboardingDesign == value,
                            onSelected: (_) {
                              ref
                                      .read(
                                        debugOnboardingDesignProvider.notifier,
                                      )
                                      .state =
                                  value;
                              _setStatus(
                                'Onboarding design: ${value.displayName}',
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.translate,
                title: 'Localization editor',
                subtitle: l10nEditMode
                    ? 'Edit mode on · $l10nOverrideCount override${l10nOverrideCount == 1 ? '' : 's'}'
                    : '$l10nOverrideCount override${l10nOverrideCount == 1 ? '' : 's'} saved',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.translate, size: 22),
                      title: const Text('Edit mode'),
                      subtitle: const Text(
                        'Long-press any text on a page to change en/ar',
                      ),
                      value: l10nEditMode,
                      onChanged: (v) => unawaited(_setL10nEditMode(v)),
                    ),
                    SafaehDebugActionTile(
                      icon: Icons.ios_share,
                      label: 'Export overrides',
                      subtitle:
                          'Copy and share a JSON diff for en.json / ar.json',
                      onTap: () => unawaited(_exportL10nOverrides()),
                    ),
                    SafaehDebugActionTile(
                      icon: Icons.cleaning_services_outlined,
                      label: 'Clear all overrides',
                      subtitle: 'Restore bundled translations',
                      onTap: () => unawaited(_clearL10nOverrides()),
                    ),
                    SafaehDebugActionTile(
                      icon: Icons.refresh,
                      label: 'Reload translations',
                      subtitle:
                          'Re-run the asset loader with current overrides',
                      onTap: () => unawaited(_reloadTranslations()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SafaehDebugSectionCard(
                icon: Icons.sync,
                title: 'debug_sync_status_override'.tr(),
                subtitle: syncOverride?.name ?? 'Automatic',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Preview the status shown by the sync indicator without changing the backend.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final entry in const [
                          (SyncStatus.connected, 'Connected'),
                          (SyncStatus.syncing, 'Syncing'),
                          (SyncStatus.offline, 'Offline'),
                          (SyncStatus.localOnly, 'Local only'),
                        ])
                          FilterChip(
                            label: Text(entry.$2),
                            selected: syncOverride == entry.$1,
                            onSelected: (_) {
                              ref
                                  .read(
                                    debugSyncStatusOverrideProvider.notifier,
                                  )
                                  .state = entry
                                  .$1;
                            },
                          ),
                        FilterChip(
                          label: const Text('Clear'),
                          selected: syncOverride == null,
                          onSelected: (_) {
                            ref
                                    .read(
                                      debugSyncStatusOverrideProvider.notifier,
                                    )
                                    .state =
                                null;
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 14),
                SafaehDebugStatusBanner(message: _statusMessage!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForCelebration(CelebrationKind kind) {
    return switch (kind) {
      CelebrationKind.firstExpense => Icons.park_outlined,
      CelebrationKind.newExpense => Icons.eco_outlined,
      CelebrationKind.settlement => Icons.water_drop_outlined,
      CelebrationKind.personJoined => Icons.spa_outlined,
      CelebrationKind.personLeft => Icons.cloud_outlined,
      CelebrationKind.newGroup => Icons.groups_outlined,
      CelebrationKind.newPersonalList => Icons.dark_mode_outlined,
    };
  }
}

class _DebugIdentityCard extends StatelessWidget {
  const _DebugIdentityCard({required this.info, required this.reducedMotion});

  final PackageInfo? info;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final package = info?.packageName ?? 'Loading package information…';
    final version = info == null
        ? 'Resolving build metadata'
        : '${info!.version} (${info!.buildNumber})';
    return SafaehDebugIdentityCard(
      package: package,
      version: version,
      title: 'Debug console',
      chips: [
        kDebugMode ? 'Debug' : 'Profile/release',
        reducedMotion ? 'Reduced motion' : 'Full motion',
      ],
    );
  }
}
