import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/installed_app.dart';

/// Raw notification data returned by the native layer.
class CapturedNotification {
  final int nativeId;
  final String senderPackage;
  final String? senderTitle;
  final String body;
  final DateTime postedAt;
  final DateTime capturedAt;

  const CapturedNotification({
    required this.nativeId,
    required this.senderPackage,
    this.senderTitle,
    required this.body,
    required this.postedAt,
    required this.capturedAt,
  });

  factory CapturedNotification.fromMap(Map<dynamic, dynamic> map) {
    return CapturedNotification(
      nativeId: map['id'] as int,
      senderPackage: map['sender_package'] as String,
      senderTitle: map['sender_title'] as String?,
      body: map['body'] as String,
      postedAt: DateTime.fromMillisecondsSinceEpoch(map['posted_at'] as int),
      capturedAt: DateTime.fromMillisecondsSinceEpoch(
        map['captured_at'] as int,
      ),
    );
  }
}

/// Whether Android keeps the scanner running.
class ScannerHealth {
  const ScannerHealth({required this.running, required this.batteryLimited});

  final bool running;

  /// Android may stop the app to save battery.
  final bool batteryLimited;
}

/// Flutter bridge to the Android [TransactionNotificationListener] service.
///
/// On non-Android platforms, all methods are no-ops that return safe defaults.
class NotificationBridge {
  NotificationBridge._();

  static const _method = MethodChannel('com.shenepoy.hisab/scanner');
  static const _events = EventChannel('com.shenepoy.hisab/scanner_events');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Whether the user has granted notification listener access in system settings.
  static Future<bool> isListenerEnabled() async {
    if (!_isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('isListenerEnabled') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Whether the scanner is really running. Granted access is not enough:
  /// Android can stop it and wait before starting it again.
  static Future<ScannerHealth?> scannerHealth() async {
    if (!_isAndroid) return null;
    try {
      final map = await _method.invokeMapMethod<String, bool>('scannerHealth');
      if (map == null) return null;
      return ScannerHealth(
        running: map['running'] ?? false,
        batteryLimited: map['batteryLimited'] ?? false,
      );
    } on PlatformException {
      return null;
    }
  }

  /// Reconnects the scanner if Android stopped it, and keeps checking on it.
  static Future<void> ensureRunning() async {
    if (!_isAndroid) return;
    try {
      await _method.invokeMethod<void>('ensureRunning');
    } on PlatformException {
      // The background check tries again.
    }
  }

  /// Opens Android's battery settings for the app.
  static Future<void> openBatterySettings() async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('openBatterySettings');
  }

  /// Open the Android notification listener settings page.
  static Future<void> openListenerSettings() async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('openListenerSettings');
  }

  /// Enable or disable the scanner in the native service.
  static Future<void> setEnabled(bool enabled) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setEnabled', {'enabled': enabled});
  }

  /// Update the sender whitelist in the native service.
  static Future<void> setSenders(List<String> packageNames) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setSenders', {'senders': packageNames});
  }

  /// When true, an empty whitelist captures nothing (post-setup).
  static Future<void> setRequireSenders(bool require) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setRequireSenders', {'require': require});
  }

  /// Launchable apps for the setup picker.
  static Future<List<InstalledApp>> listInstalledApps() async {
    if (!_isAndroid) return const [];
    try {
      final result = await _method.invokeMethod<List<dynamic>>(
        'listInstalledApps',
      );
      if (result == null) return const [];
      return result
          .cast<Map<dynamic, dynamic>>()
          .map((m) {
            return InstalledApp(
              packageName: m['package'] as String? ?? '',
              label: m['label'] as String? ?? '',
            );
          })
          .where((a) => a.packageName.isNotEmpty)
          .toList();
    } on PlatformException {
      return const [];
    }
  }

  /// Fetch notifications captured while Flutter was not running.
  static Future<List<CapturedNotification>> getPendingNotifications() async {
    if (!_isAndroid) return [];
    try {
      final result = await _method.invokeMethod<List<dynamic>>(
        'getPendingNotifications',
      );
      if (result == null) return [];
      return result
          .cast<Map<dynamic, dynamic>>()
          .map(CapturedNotification.fromMap)
          .toList();
    } on PlatformException {
      return [];
    }
  }

  /// Mark native rows as flushed after processing.
  static Future<void> markFlushed(List<int> nativeIds) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('markFlushed', {'ids': nativeIds});
  }

  /// Delete all captured notifications from the native database.
  static Future<void> clearAll() async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('clearAll');
  }

  /// Stream that emits whenever a new notification is captured while the app is alive.
  static Stream<void> get onNewNotification {
    if (!_isAndroid) return const Stream.empty();
    return _events.receiveBroadcastStream().map((_) {});
  }
}
