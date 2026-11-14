import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import 'package:safaeh/safaeh.dart';

import 'setup_step_widgets.dart';

class PermissionStep extends StatelessWidget {
  final bool listenerEnabled;
  final bool locationEnabled;
  final bool locationGranted;
  final bool checkingLocation;
  final bool checking;
  final String? permissionError;
  final VoidCallback onRequestPermission;
  final VoidCallback onCheckAgain;
  final VoidCallback onRequestLocation;
  final ValueChanged<bool> onLocationChanged;
  final VoidCallback onNext;

  const PermissionStep({
    super.key,
    required this.listenerEnabled,
    required this.locationEnabled,
    required this.locationGranted,
    required this.checkingLocation,
    required this.checking,
    required this.permissionError,
    required this.onRequestPermission,
    required this.onCheckAgain,
    required this.onRequestLocation,
    required this.onLocationChanged,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle(
          'scanner_setup_permission_title'.tr(),
          icon: listenerEnabled
              ? Icons.check_circle
              : Icons.notifications_outlined,
          iconColor: listenerEnabled ? theme.colorScheme.success : null,
        ),
        const SizedBox(height: 12),
        Text(
          'scanner_setup_permission_body'.tr(),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        if (!listenerEnabled) ...[
          SetupNumberedInstruction(
            number: '1',
            text: 'scanner_permission_step_open'.tr(),
          ),
          SetupNumberedInstruction(
            number: '2',
            text: 'scanner_permission_step_enable'.tr(),
          ),
          SetupNumberedInstruction(
            number: '3',
            text: 'scanner_permission_step_return'.tr(),
          ),
          const SizedBox(height: 12),
        ],
        if (listenerEnabled)
          Card(
            color: theme.colorScheme.success.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: theme.colorScheme.success),
                  const SizedBox(width: 12),
                  Text(
                    'scanner_permission_granted'.tr(),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          OutlinedButton.icon(
            onPressed: onRequestPermission,
            icon: const Icon(Icons.settings),
            label: Text('scanner_open_settings'.tr()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        if (permissionError != null) ...[
          const SizedBox(height: 12),
          Text(
            permissionError!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        _LocationCard(
          enabled: locationEnabled,
          granted: locationGranted,
          checking: checkingLocation,
          onChanged: onLocationChanged,
          onRequest: onRequestLocation,
        ),
        const SizedBox(height: 12),
        if (!listenerEnabled)
          Center(
            child: checking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(
                    onPressed: onCheckAgain,
                    child: Text('scanner_check_again'.tr()),
                  ),
          ),
        const Spacer(),
        SetupContinueButton(onPressed: listenerEnabled ? onNext : null),
      ],
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.enabled,
    required this.granted,
    required this.checking,
    required this.onChanged,
    required this.onRequest,
  });

  final bool enabled;
  final bool granted;
  final bool checking;
  final ValueChanged<bool> onChanged;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'scanner_location_enabled'.tr(),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Switch(value: enabled, onChanged: onChanged),
              ],
            ),
            Text(
              'scanner_location_enabled_description'.tr(),
              style: theme.textTheme.bodySmall,
            ),
            if (enabled && granted) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 18,
                    color: theme.colorScheme.success,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'scanner_location_permission_granted'.tr(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ] else if (enabled) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: checking ? null : onRequest,
                icon: checking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_outlined),
                label: Text('scanner_location_allow'.tr()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
