import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../constants/firebase_config.dart';
import '../pwa/pwa_capabilities.dart';
import '../widgets/pwa_install_guide_sheet.dart';
import '../widgets/sheet_helpers.dart';
import '../widgets/toast.dart';
import 'request_notification_permission_stub.dart'
    if (dart.library.html) 'request_notification_permission_web.dart'
    as browser_notification;

/// Centralized permission handling.
///
/// All methods are static and take [BuildContext] so they can show a
/// non-blocking dialog when a permission is permanently denied.
/// On web, camera/photos are skipped; notification permission is requested via
/// the browser Notification API (and FCM when Firebase is initialized).
class PermissionService {
  PermissionService._();

  // ───────────────────── Public API ─────────────────────

  /// Request camera permission. Returns `true` when granted.
  ///
  /// Shows an explanatory dialog with "Open Settings" when permanently denied.
  static Future<bool> requestCameraPermission(BuildContext context) async {
    if (kIsWeb) return true;
    return _requestPermission(
      context,
      Permission.camera,
      'permission_camera_message'.tr(),
    );
  }

  /// Request photo-library permission. Returns `true` when granted.
  ///
  /// Shows an explanatory dialog with "Open Settings" when permanently denied.
  static Future<bool> requestPhotosPermission(BuildContext context) async {
    if (kIsWeb) return true;
    return _requestPermission(
      context,
      Permission.photos,
      'permission_photos_message'.tr(),
    );
  }

  /// Request notification permission. Returns `true` when granted.
  ///
  /// Shows an explanatory dialog with "Open Settings" when permanently denied.
  /// On web, triggers the browser's native notification permission prompt
  /// so the user always sees a dialog when tapping Allow. On iOS Safari /
  /// WebKit in the browser tab, guides the user to install the PWA first.
  static Future<bool> requestNotificationPermission(
    BuildContext context,
  ) async {
    if (kIsWeb) {
      return _requestWebNotificationPermission(context);
    }
    return _requestPermission(
      context,
      Permission.notification,
      'permission_notification_message'.tr(),
    );
  }

  /// Whether notification permission is currently granted (no request).
  static Future<bool> isNotificationPermissionGranted() async {
    if (kIsWeb) {
      if (pwaNotificationSupport == PwaNotificationSupport.needsInstall) {
        return false;
      }
      return browser_notification.isBrowserNotificationPermissionGranted();
    }
    final status = await Permission.notification.status;
    return status.isGranted || status.isLimited;
  }

  /// Whether camera permission is currently granted (no request).
  static Future<bool> isCameraPermissionGranted() async {
    if (kIsWeb) return true;
    final status = await Permission.camera.status;
    return status.isGranted || status.isLimited;
  }

  /// Whether background location access is currently available for the Android
  /// notification scanner. The scanner only uses a recent cached fix; it does
  /// not start a location stream.
  static Future<bool> isTransactionScannerLocationGranted() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    final status = await Permission.locationAlways.status;
    return status.isGranted;
  }

  /// Request foreground location for expense-form capture and map "my location".
  ///
  /// Distinct from the scanner's background request: this never asks for
  /// always-on access.
  static Future<bool> requestForegroundLocation(BuildContext context) async {
    if (kIsWeb) return true;
    return _requestPermission(
      context,
      Permission.locationWhenInUse,
      'permission_expense_location_message'.tr(),
    );
  }

  /// Request the location permissions needed for scanner captures while the
  /// app is not open. Foreground access is requested first because Android
  /// requires that ordering before background access can be requested.
  ///
  /// This is intentionally optional: a denied result means the scanner keeps
  /// working, but the expense will not receive a GPS address.
  static Future<bool> requestTransactionScannerLocationPermission(
    BuildContext context,
  ) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;

    final foreground = await _requestPermission(
      context,
      Permission.locationWhenInUse,
      'permission_scanner_location_message'.tr(),
    );
    if (!foreground) return false;

    var background = await Permission.locationAlways.status;
    if (background.isGranted) return true;
    if (background.isDenied || background.isRestricted) {
      background = await Permission.locationAlways.request();
    }
    if (background.isGranted) return true;

    if (context.mounted &&
        (background.isPermanentlyDenied || background.isRestricted)) {
      _showPermissionDeniedDialog(
        context,
        'permission_scanner_location_background_message'.tr(),
      );
    }
    return false;
  }

  /// Show the "notifications are disabled" dialog without requesting again.
  /// Useful when the Firebase permission check already ran and was denied.
  static void showNotificationDeniedInfo(BuildContext context) {
    if (!context.mounted) return;
    if (kIsWeb) {
      if (pwaNotificationSupport == PwaNotificationSupport.needsInstall) {
        _showWebNeedsInstallSheet(context);
        return;
      }
      _showPermissionDeniedDialog(
        context,
        'permission_notification_message_web'.tr(),
        showOpenSettings: false,
      );
      return;
    }
    _showPermissionDeniedDialog(
      context,
      'permission_notification_message'.tr(),
    );
  }

  // ───────────────────── Private helpers ─────────────────────

  static Future<bool> _requestWebNotificationPermission(
    BuildContext context,
  ) async {
    final support = pwaNotificationSupport;
    if (support == PwaNotificationSupport.unsupported ||
        !browser_notification.isBrowserNotificationApiSupported()) {
      if (context.mounted) {
        context.showToast('notifications_unsupported_browser'.tr());
      }
      return false;
    }
    if (support == PwaNotificationSupport.needsInstall) {
      if (context.mounted) {
        await _showWebNeedsInstallSheet(context);
      }
      return false;
    }

    final granted = await browser_notification
        .requestBrowserNotificationPermission();
    if (!granted) {
      if (context.mounted) {
        showNotificationDeniedInfo(context);
      }
      return false;
    }
    if (!firebaseInitialized) return true;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return true;
    }
  }

  static Future<void> _showWebNeedsInstallSheet(BuildContext context) async {
    if (!context.mounted) return;
    final title = 'permission_notification_needs_install_title'.tr();
    final install = await showInfoSheet(
      context,
      title: title,
      content: 'permission_notification_needs_install'.tr(),
      primaryLabel: 'install_app_how_to'.tr(),
      centerInFullViewport: true,
    );
    if (install == true && context.mounted) {
      showPwaInstallGuide(context);
    }
  }

  /// Core flow: check → request → show dialog if permanently denied.
  static Future<bool> _requestPermission(
    BuildContext context,
    Permission permission,
    String deniedMessage,
  ) async {
    var status = await permission.status;

    if (status.isGranted || status.isLimited) return true;

    // First time: ask the OS.
    if (status.isDenied) {
      status = await permission.request();
      if (status.isGranted || status.isLimited) return true;
    }

    // Permanently denied — show a dialog pointing to Settings.
    if (status.isPermanentlyDenied && context.mounted) {
      _showPermissionDeniedDialog(context, deniedMessage);
    }

    return false;
  }

  /// Non-blocking sheet explaining the denied permission.
  /// Never blocks app usage.
  static void _showPermissionDeniedDialog(
    BuildContext context,
    String message, {
    bool showOpenSettings = true,
  }) {
    if (!context.mounted) return;
    showInfoSheet(
      context,
      title: 'permission_denied_title'.tr(),
      content: message,
      primaryLabel: showOpenSettings ? 'permission_open_settings'.tr() : null,
      centerInFullViewport: true,
    ).then((open) {
      if (open == true && showOpenSettings) openAppSettings();
    });
  }
}
