import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../constants/firebase_config.dart';

import 'package:hisab_backend/hisab_backend.dart';

import '../navigation/app_router.dart';
import '../navigation/route_paths.dart';
import '../pwa/pwa_capabilities.dart';
import '../settings/providers/settings_framework_providers.dart';
import 'permission_service.dart';
import 'notification_service_web_stub.dart'
    if (dart.library.html) 'notification_service_web_impl.dart'
    as web_notifications;

part 'notification_service.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Top-level background message handler (required by firebase_messaging).
// Must be a top-level function — not a class method or closure.
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) {
    final options = firebaseOptionsForWeb;
    if (options != null) {
      await Firebase.initializeApp(options: options);
    }
  } else {
    await Firebase.initializeApp();
  }
  Log.debug('FCM background message: ${message.messageId}');

  // If we receive a data-only message (no notification payload), show a local
  // notification so the user still sees something. Current Edge Function always
  // sends notification + data; this supports future data-only sends.
  if (!kIsWeb &&
      message.notification == null &&
      message.data.isNotEmpty &&
      message.data['group_id'] != null) {
    await _showDataOnlyNotificationInBackground(message);
  }
}

/// Shows a local notification from a data-only FCM message. Runs in background isolate.
@pragma('vm:entry-point')
Future<void> _showDataOnlyNotificationInBackground(
  RemoteMessage message,
) async {
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await plugin.initialize(
      settings: const InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      ),
    );
    final androidPlugin = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    // Background isolate: EasyLocalization may be unavailable — English fallbacks
    // match en.json for notification_group_activity / notification_tap_to_open.
    final channel = _androidChannelFallback;
    await androidPlugin?.createNotificationChannel(channel);

    final title = message.data['title'] as String? ?? 'Group activity';
    final body = message.data['body'] as String? ?? 'Tap to open';
    final groupId = message.data['group_id'] as String? ?? '';
    final id = (message.messageId ?? groupId).hashCode.abs() % 0x7FFFFFFF;

    await plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: groupId.isNotEmpty ? groupId : null,
    );
  } catch (e) {
    Log.warning(
      'NotificationService: data-only background notification failed',
      error: e,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Android notification channel for foreground notifications
// ─────────────────────────────────────────────────────────────────────────────
const _androidChannelId = 'group_activity';

/// English fallbacks for the background isolate (no EasyLocalization).
const _androidChannelFallback = AndroidNotificationChannel(
  _androidChannelId,
  'Group Activity',
  description: 'Notifications for group expense and membership changes',
  importance: Importance.high,
);

AndroidNotificationChannel _localizedAndroidChannel() =>
    AndroidNotificationChannel(
      _androidChannelId,
      'notification_channel_group_activity'.tr(),
      description: 'notification_channel_group_activity_desc'.tr(),
      importance: Importance.high,
    );

// ─────────────────────────────────────────────────────────────────────────────
// NotificationService — Riverpod provider
//
// Responsibilities:
//   1. Initialize FCM and request permissions
//   2. Obtain FCM token and store in Supabase `device_tokens`
//   3. Listen for token refresh and update the table
//   4. Show foreground notifications (native on mobile, browser on web)
//   5. Handle notification taps → navigate to the relevant group
// ─────────────────────────────────────────────────────────────────────────────

@Riverpod(keepAlive: true)
class NotificationService extends _$NotificationService {
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  String? _currentToken;
  bool _initialized = false;
  bool _initializing = false;

  @override
  Future<void> build() async {
    // Needs both a backend to register the token with and Firebase to
    // deliver through.
    if (!cloudAvailable || !firebaseInitialized) return;

    ref.onDispose(() {
      _foregroundSub?.cancel();
      _tokenRefreshSub?.cancel();
      _openedAppSub?.cancel();
      _initialized = false;
      _initializing = false;
    });

    // When user changes language and notifications are already on, re-send token so device_tokens.locale stays in sync
    ref.listen(languageProvider, (prev, next) {
      if (prev != null && prev != next && _initialized) {
        _registerToken();
      }
    });
  }

  // ───────────────────── Public API ─────────────────────

  /// Call after Firebase.initializeApp() and after the user is authenticated.
  /// Idempotent — safe to call multiple times.
  ///
  /// Returns `true` when notifications were successfully initialized (or were
  /// already initialized). Returns `false` when initialization could not
  /// proceed (Firebase unavailable, permission denied, etc.).
  ///
  /// [context] is optional — when provided, a non-blocking dialog is shown
  /// if the user denies notification permission, explaining how to re-enable
  /// it from system settings.
  Future<bool> initialize([BuildContext? context]) async {
    if (_initialized) return true;
    if (!cloudAvailable || !firebaseInitialized || _initializing) {
      if (!firebaseInitialized) {
        Log.warning(
          'NotificationService: Firebase not initialized, cannot enable notifications',
        );
      }
      return false;
    }
    _initializing = true;

    try {
      if (cloudBackend?.auth.currentUser == null) {
        Log.warning(
          'NotificationService: initialize called without authenticated user',
        );
        return false;
      }

      final messaging = FirebaseMessaging.instance;

      // iOS WebKit: web push only works for Home Screen PWAs.
      if (kIsWeb &&
          pwaNotificationSupport == PwaNotificationSupport.needsInstall) {
        Log.warning(
          'NotificationService: web push requires installed PWA on iOS',
        );
        if (context != null && context.mounted) {
          PermissionService.showNotificationDeniedInfo(context);
        }
        return false;
      }
      if (kIsWeb &&
          pwaNotificationSupport == PwaNotificationSupport.unsupported) {
        Log.warning(
          'NotificationService: notifications unsupported in browser',
        );
        return false;
      }

      // Request permission (shows system dialog on iOS / Android 13+ / web)
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        Log.warning('NotificationService: permission denied');
        if (context != null && context.mounted) {
          PermissionService.showNotificationDeniedInfo(context);
        }
        return false;
      }

      Log.info(
        'NotificationService: permission ${settings.authorizationStatus}',
      );

      // Set up foreground notification display (mobile only)
      if (!kIsWeb) {
        await _setupLocalNotifications();
      }

      // Get initial FCM token
      await _registerToken();

      // Listen for token refresh
      _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((_) async {
        await _registerToken();
      });

      // Handle foreground messages
      _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen(
        _handleForegroundMessage,
      );

      // Handle notification taps when app is in background / terminated
      _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleNotificationTap,
      );

      // Check if app was opened from a terminated-state notification
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleNotificationTap(initialMessage);
      }

      _initialized = true;
      return true;
    } finally {
      _initializing = false;
    }
  }

  /// Remove the device token from the backend.
  /// Prefer calling this **before** [AuthService.signOut] while the session
  /// is still valid — the backend authorizes the delete against the caller.
  Future<void> unregisterToken() async {
    _initialized = false;
    _initializing = false;
    _foregroundSub?.cancel();
    _foregroundSub = null;
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    _openedAppSub?.cancel();
    _openedAppSub = null;

    final token = _currentToken;
    if (token == null) return;

    final backend = cloudBackend;
    if (backend == null || !backend.auth.isAuthenticated) {
      Log.warning(
        'NotificationService: skip unregister, no authenticated session',
      );
      _currentToken = null;
      return;
    }
    try {
      await backend.notifications.removeDeviceToken(token);
      Log.info('NotificationService: token unregistered');
      _currentToken = null;
    } catch (e) {
      Log.warning('NotificationService: failed to unregister token', error: e);
    }
  }

  // ───────────────────── Private helpers ─────────────────────

  Future<void> _setupLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      ),
      onDidReceiveNotificationResponse: _onLocalNotificationTap,
    );

    // Create the Android notification channel (localized when UI locale is ready)
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(_localizedAndroidChannel());
  }

  Future<void> _registerToken() async {
    try {
      final messaging = FirebaseMessaging.instance;

      // On web, VAPID key is required; iOS also requires standalone PWA.
      final String? token;
      if (kIsWeb) {
        if (pwaNotificationSupport != PwaNotificationSupport.supported) {
          Log.warning(
            'NotificationService: skip web token (support=${pwaNotificationSupport.name})',
          );
          return;
        }
        if (fcmVapidKey.isEmpty) {
          Log.warning(
            'NotificationService: FCM_VAPID_KEY not set, skipping web token',
          );
          return;
        }
        token = await messaging.getToken(vapidKey: fcmVapidKey);
      } else {
        token = await messaging.getToken();
      }

      if (token == null) {
        Log.warning('NotificationService: FCM token is null');
        return;
      }

      _currentToken = token;

      // Determine platform
      final platform = kIsWeb
          ? 'web'
          : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');

      final backend = cloudBackend;
      if (backend == null || backend.auth.currentUser == null) {
        Log.warning(
          'NotificationService: skip token upsert, no backend or no authenticated user',
        );
        return;
      }

      final locale = ref.read(languageProvider);

      // Claim exclusive ownership of this token so a shared device stops
      // delivering to whoever signed in first.
      await backend.notifications.claimDeviceToken(
        token: token,
        platform: platform,
        locale: locale,
      );

      Log.info('NotificationService: token registered ($platform)');
    } catch (e, st) {
      Log.warning(
        'NotificationService: failed to register token',
        error: e,
        stackTrace: st,
      );
    }
  }

  void _handleForegroundMessage(RemoteMessage message) {
    Log.debug('FCM foreground: ${message.notification?.title}');

    final actorId = message.data['actor_user_id'] as String?;
    final currentId = cloudBackend?.auth.currentUser?.id;
    if (actorId != null &&
        currentId != null &&
        actorId.trim().toLowerCase() == currentId.trim().toLowerCase()) {
      Log.debug('FCM foreground: ignoring notification for self-action');
      return;
    }

    final notification = message.notification;
    if (notification == null) return;

    if (kIsWeb) {
      web_notifications.showWebForegroundNotification(
        notification.title ?? '',
        notification.body ?? '',
        message.data['group_id'] as String?,
      );
      return;
    }

    // Show a local notification on mobile
    final channel = _localizedAndroidChannel();
    final notificationId = _notificationIdForMessage(message);
    _localNotifications.show(
      id: notificationId,
      title: notification.title ?? 'notification_group_activity'.tr(),
      body: notification.body ?? 'notification_tap_to_open'.tr(),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: message.data['group_id'],
    );
  }

  int _notificationIdForMessage(RemoteMessage message) {
    final messageId = message.messageId;
    if (messageId != null && messageId.isNotEmpty) return messageId.hashCode;

    final sent = message.sentTime?.millisecondsSinceEpoch ?? 0;
    final groupId = message.data['group_id']?.toString() ?? '';
    final title = message.notification?.title ?? '';
    final body = message.notification?.body ?? '';
    return '$sent|$groupId|$title|$body'.hashCode;
  }

  void _handleNotificationTap(RemoteMessage message) {
    final groupId = message.data['group_id'] as String?;
    if (groupId == null || groupId.isEmpty) return;

    Log.info('NotificationService: tapped notification for group $groupId');
    _navigateToGroup(groupId);
  }

  void _onLocalNotificationTap(NotificationResponse response) {
    final groupId = response.payload;
    if (groupId == null || groupId.isEmpty) return;

    Log.info(
      'NotificationService: tapped local notification for group $groupId',
    );
    _navigateToGroup(groupId);
  }

  void _navigateToGroup(String groupId) {
    try {
      final router = ref.read(routerProvider);
      router.push(RoutePaths.groupDetail(groupId));
    } catch (e) {
      Log.warning('NotificationService: navigation failed', error: e);
    }
  }
}
