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
  final double? latitude;
  final double? longitude;
  final String? locationAddress;

  const CapturedNotification({
    required this.nativeId,
    required this.senderPackage,
    this.senderTitle,
    required this.body,
    required this.postedAt,
    required this.capturedAt,
    this.latitude,
    this.longitude,
    this.locationAddress,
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
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      locationAddress: map['location_address'] as String?,
    );
  }
}

/// Where the flush pipeline pulls captured notifications from. The native
/// bridge is the production source; tests substitute an in-memory one.
abstract class ScannerNotificationSource {
  Future<List<CapturedNotification>> getPending();
  Future<void> markFlushed(List<int> nativeIds);
}

class NativeNotificationSource implements ScannerNotificationSource {
  const NativeNotificationSource();

  @override
  Future<List<CapturedNotification>> getPending() =>
      NotificationBridge.getPendingNotifications();

  @override
  Future<void> markFlushed(List<int> nativeIds) =>
      NotificationBridge.markFlushed(nativeIds);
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

  /// Plain block words per package. The native listener drops matching
  /// notifications before they reach the queue. Regex and allow rules are
  /// evaluated in Dart only.
  static Future<void> setBlockWords(Map<String, List<String>> byPackage) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setBlockWords', {
      'blockWords': byPackage,
    });
  }

  /// Plain bank-name allow words for messaging packages. The native listener
  /// keeps a notification only when the sender title matches one of them.
  static Future<void> setAllowWords(Map<String, List<String>> byPackage) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setAllowWords', {
      'allowWords': byPackage,
    });
  }

  /// When true, an empty whitelist captures nothing (post-setup).
  static Future<void> setRequireSenders(bool require) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setRequireSenders', {'require': require});
  }

  /// Enable or disable the optional recent-location lookup in the native
  /// notification listener. This never starts continuous location tracking.
  static Future<void> setLocationEnabled(bool enabled) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('setLocationEnabled', {
      'enabled': enabled,
    });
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

  /// Delete flushed rows older than the native retention window.
  static Future<void> pruneFlushed() async {
    if (!_isAndroid) return;
    try {
      await _method.invokeMethod<void>('pruneFlushed');
    } on PlatformException {
      // Pruning is best-effort housekeeping.
    }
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
