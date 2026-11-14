import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_settings_framework/flutter_settings_framework.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/widgets/toast.dart';

import 'package:hisab/core/settings/settings_definitions.dart';

import 'onboarding_shared.dart';

class OnboardingPermissionsPage extends ConsumerWidget {
  const OnboardingPermissionsPage({
    super.key,
    required this.settings,
    required this.onlineAvailable,
    required this.cameraGranted,
    required this.notificationGranted,
    required this.permissionStatusFuture,
    required this.onRequestCamera,
    required this.onRequestNotification,
  });

  final SettingsProviders settings;
  final bool onlineAvailable;
  final bool? cameraGranted;
  final bool? notificationGranted;
  final Future<({bool camera, bool notification})>? permissionStatusFuture;
  final Future<void> Function() onRequestCamera;
  final Future<bool> Function() onRequestNotification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return onboardingPageBodyWithFixedTitle(
      context,
      contentAlignment: Alignment.topCenter,
      title: OnboardingStepEnter(
        slidePx: 12,
        child: OnboardingTitleBlock(
          title: 'onboarding_permissions_title'.tr(),
          subtitle: Text('onboarding_permissions_desc'.tr()),
        ),
      ),
      content: OnboardingStepEnter(
        child: FutureBuilder<({bool camera, bool notification})>(
          future: permissionStatusFuture,
          builder: (context, snapshot) {
            final cameraGrantedValue =
                cameraGranted ?? snapshot.data?.camera ?? false;
            final notificationGrantedValue =
                notificationGranted ?? snapshot.data?.notification ?? false;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!kIsWeb)
                  _buildPermissionRow(
                    context,
                    icon: Icons.camera_alt_outlined,
                    title: 'onboarding_permission_camera'.tr(),
                    subtitle: 'onboarding_permission_camera_desc'.tr(),
                    granted: cameraGrantedValue,
                    onAllow: onRequestCamera,
                  ),
                if (onlineAvailable)
                  _NotificationsAppToggle(
                    settings: settings,
                    notificationPermissionGranted: notificationGrantedValue,
                    onRequestPermission: onRequestNotification,
                  ),
                _TelemetryToggle(settings: settings),
              ],
            );
          },
        ),
      ),
    );
  }
}

Widget _buildPermissionRow(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
  required bool granted,
  required Future<void> Function() onAllow,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  return OnboardingListCard(
    leading: OnboardingListCardIcon(icon: icon),
    title: title,
    subtitle: Text(
      subtitle,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.3),
    ),
    trailing: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: granted
          ? Semantics(
              label: '$title ${'onboarding_permission_allowed'.tr()}',
              child: FilledButton.tonal(
                onPressed: null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text('onboarding_permission_allowed'.tr()),
                  ],
                ),
              ),
            )
          : Semantics(
              label: '$title ${'onboarding_permission_allow'.tr()}',
              child: FilledButton.tonal(
                onPressed: () async => await onAllow(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text('onboarding_permission_allow'.tr()),
              ),
            ),
    ),
    interactive: true,
  );
}

class _NotificationsAppToggle extends ConsumerStatefulWidget {
  const _NotificationsAppToggle({
    required this.settings,
    required this.notificationPermissionGranted,
    required this.onRequestPermission,
  });

  final SettingsProviders settings;
  final bool notificationPermissionGranted;
  final Future<bool> Function() onRequestPermission;

  @override
  ConsumerState<_NotificationsAppToggle> createState() =>
      _NotificationsAppToggleState();
}

class _NotificationsAppToggleState
    extends ConsumerState<_NotificationsAppToggle> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(
      widget.settings.provider(notificationsEnabledSettingDef),
    );
    return OnboardingListCard(
      leading: const OnboardingListCardIcon(
        icon: Icons.notifications_active_outlined,
        usePrimaryContainer: false,
      ),
      title: 'notifications_enabled'.tr(),
      subtitle: Text(
        'notifications_enabled_description'.tr(),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      trailing: Switch(
        value: widget.notificationPermissionGranted && enabled,
        onChanged: _busy ? null : _setEnabled,
      ),
      interactive: true,
    );
  }

  Future<void> _setEnabled(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final notifier = ref.read(
        widget.settings.provider(notificationsEnabledSettingDef).notifier,
      );
      if (value) {
        // The switch owns both halves of the flow: request OS/browser access
        // first, then register the push token if access was granted.
        final permissionGranted = widget.notificationPermissionGranted
            ? true
            : await widget.onRequestPermission();
        if (!permissionGranted) return;
        if (!mounted) return;

        final ok = await ref
            .read(notificationServiceProvider.notifier)
            .initialize(context);
        await notifier.set(ok);
        Log.info('Setting changed: ${notificationsEnabledSettingDef.key}=$ok');
        if (!ok) {
          if (!mounted) return;
          context.showToast('notifications_unavailable'.tr());
        }
      } else {
        await ref.read(notificationServiceProvider.notifier).unregisterToken();
        await notifier.set(false);
        Log.info(
          'Setting changed: ${notificationsEnabledSettingDef.key}=false',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _TelemetryToggle extends ConsumerWidget {
  const _TelemetryToggle({required this.settings});

  final SettingsProviders settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(settings.provider(telemetryEnabledSettingDef));
    return OnboardingListCard(
      leading: const OnboardingListCardIcon(
        icon: Icons.analytics_outlined,
        usePrimaryContainer: false,
      ),
      title: 'telemetry_enabled'.tr(),
      subtitle: Text(
        'telemetry_enabled_description'.tr(),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      trailing: Switch(
        value: enabled,
        onChanged: (v) {
          ref
              .read(settings.provider(telemetryEnabledSettingDef).notifier)
              .set(v);
          Log.info('Setting changed: ${telemetryEnabledSettingDef.key}=$v');
        },
      ),
      interactive: true,
    );
  }
}
