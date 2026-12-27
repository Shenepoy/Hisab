import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:material_ui/material_ui.dart';

import '../services/notification_bridge.dart';

/// Shows [active] while the scanner really runs, and what to do when Android
/// has stopped it or may stop it to save battery.
class ScannerHealthView extends StatefulWidget {
  const ScannerHealthView({
    super.key,
    required this.active,
    required this.onReviewAccess,
  });

  final Widget active;
  final Future<void> Function() onReviewAccess;

  @override
  State<ScannerHealthView> createState() => _ScannerHealthViewState();
}

class _ScannerHealthViewState extends State<ScannerHealthView>
    with WidgetsBindingObserver {
  /// Android needs a few seconds to reconnect the scanner.
  static const _attempts = 6;
  static const _wait = Duration(seconds: 1);

  bool _hasAccess = true;
  ScannerHealth? _health;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    var health = await NotificationBridge.scannerHealth();
    final access =
        health == null || await NotificationBridge.isListenerEnabled();
    if (health != null && access && !health.running) {
      await NotificationBridge.ensureRunning();
      for (var i = 0; i < _attempts && mounted; i++) {
        await Future<void>.delayed(_wait);
        health = await NotificationBridge.scannerHealth() ?? health;
        if (health!.running) break;
      }
    }
    if (health != null) {
      Log.info('Scanner check access=$access running=${health.running}');
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _hasAccess = access;
      _health = health;
    });
  }

  @override
  Widget build(BuildContext context) {
    final health = _health;
    if (!_hasAccess) {
      return _ActionCard(
        icon: Icons.notifications_off_outlined,
        title: 'scanner_permission_missing_title'.tr(),
        body: 'scanner_permission_missing_body'.tr(),
        actionIcon: Icons.settings,
        action: 'scanner_setup_title'.tr(),
        onPressed: () async {
          await widget.onReviewAccess();
          await _check();
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (health == null || health.running)
          widget.active
        else
          _ActionCard(
            icon: Icons.pause_circle_outline,
            title: 'scanner_stopped_title'.tr(),
            body: 'scanner_stopped_body'.tr(),
            actionIcon: Icons.restart_alt,
            action: 'scanner_restart'.tr(),
            onPressed: _checking ? null : _check,
          ),
        if (health?.batteryLimited == true) ...[
          const SizedBox(height: 16),
          _ActionCard(
            icon: Icons.battery_saver_outlined,
            title: 'scanner_battery_title'.tr(),
            body: 'scanner_battery_body'.tr(),
            actionIcon: Icons.open_in_new,
            action: 'scanner_battery_open'.tr(),
            onPressed: NotificationBridge.openBatterySettings,
          ),
        ],
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.actionIcon,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String body;
  final IconData actionIcon;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 28, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(actionIcon),
              label: Text(action),
            ),
          ],
        ),
      ),
    );
  }
}
