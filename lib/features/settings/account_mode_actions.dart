import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_settings_framework/flutter_settings_framework.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/guest/guest_recovery_store.dart';
import '../../core/auth/last_used_auth.dart';
import '../../core/auth/sign_in_sheet.dart';

import 'package:hisab_backend/hisab_backend.dart';

import '../../core/database/database_providers.dart';
import '../../core/layout/responsive_sheet.dart';
import '../../core/services/migration_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/widgets/sheet_helpers.dart';
import '../../core/widgets/toast.dart';

import 'package:hisab/core/settings/settings_definitions.dart';

import 'widgets/migration_progress_sheet.dart';

/// Shared account / online-mode actions used by Profile and Settings.
class AccountModeActions {
  AccountModeActions._();

  static String initials(String? name, String? email) {
    if (name != null && name.isNotEmpty) {
      final parts = name.trim().split(' ');
      if (parts.length >= 2) {
        return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
      }
      return name[0].toUpperCase();
    }
    if (email != null && email.isNotEmpty) {
      return email[0].toUpperCase();
    }
    return '?';
  }

  static String providerLabel(CloudUser? user) {
    final provider = user?.provider;
    return switch (provider) {
      'google' => 'Google',
      'github' => 'GitHub',
      'apple' => 'Apple',
      'twitter' || 'x' => 'X',
      'email' => 'account_provider_email'.tr(),
      _ => provider ?? '',
    };
  }

  static Future<void> handleSignOut(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    final wasGuest = ref.read(authServiceProvider).isDeviceGuest;
    final confirmed = await showConfirmSheet(
      context,
      title: 'sign_out_confirm_title'.tr(),
      content:
          (wasGuest ? 'sign_out_guest_confirm_body' : 'sign_out_confirm_body')
              .tr(),
      confirmLabel: 'sign_out'.tr(),
      centerInFullViewport: false,
    );
    if (confirmed != true || !context.mounted) return;
    final currentUser = ref.read(currentUserProvider);
    await LastUsedAuthStore().rememberFromUserIfEmpty(currentUser);
    if (currentUser != null) {
      ref
          .read(settings.provider(localDataFromOnlineUserIdSettingDef).notifier)
          .set(currentUser.id);
      Log.info(
        'Setting changed: ${localDataFromOnlineUserIdSettingDef.key}=${currentUser.id}',
      );
    }
    ref.read(settings.provider(localOnlySettingDef).notifier).set(true);
    Log.info('Setting changed: ${localOnlySettingDef.key}=true');
    try {
      // Unregister FCM while session is still valid (RLS on device_tokens).
      await ref.read(notificationServiceProvider.notifier).unregisterToken();
      await ref.read(authServiceProvider).signOut();
    } catch (e, st) {
      Log.warning('Sign-out failed', error: e, stackTrace: st);
    }
    if (!context.mounted) return;
    context.showToast('signed_out_message'.tr());
  }

  static Future<void> handleLocalOnlyChanged(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
    bool v,
  ) async {
    if (v == true) {
      if (!context.mounted) return;
      final confirmed = await showConfirmSheet(
        context,
        title: 'local_only_confirm_title'.tr(),
        content: 'local_only_confirm_body'.tr(),
        confirmLabel: 'local_only'.tr(),
        centerInFullViewport: false,
      );
      if (confirmed != true || !context.mounted) return;
      ref.read(settings.provider(localOnlySettingDef).notifier).set(true);
      ref
          .read(settings.provider(settingsOnlinePendingSettingDef).notifier)
          .set(false);
      Log.info(
        'Setting changed: ${localOnlySettingDef.key}=true, '
        '${settingsOnlinePendingSettingDef.key}=false',
      );
      final currentUser = ref.read(currentUserProvider);
      if (currentUser != null) {
        ref
            .read(
              settings.provider(localDataFromOnlineUserIdSettingDef).notifier,
            )
            .set(currentUser.id);
        Log.info(
          'Setting changed: ${localDataFromOnlineUserIdSettingDef.key}=${currentUser.id}',
        );
      }
      return;
    }

    if (!cloudAvailable) return;

    final authService = ref.read(authServiceProvider);
    if (authService.isAuthenticated) {
      await _setOnlineAndSync(ref, settings);
      return;
    }

    if (!context.mounted) return;
    final guestContext = await _guestMigrationContext(ref);
    await settings.controller.set(settingsOnlinePendingSettingDef, true);
    Log.info(
      'Setting changed: ${settingsOnlinePendingSettingDef.key}=true '
      '(before sign-in)',
    );
    if (!context.mounted) return;
    final result = await showSignInSheet(context, ref);
    switch (result) {
      case SignInResult.success:
        if (!context.mounted) return;
        await _completeOnlineAfterAuth(
          context,
          ref,
          settings,
          guestContext: guestContext,
        );
      case SignInResult.pendingRedirect:
      case SignInResult.pendingEmailLink:
        break;
      case SignInResult.cancelled:
        settings.controller.set(settingsOnlinePendingSettingDef, false);
        break;
    }
  }

  /// Sign-up / sign-in from Profile. Lifts local-only first when a guest is
  /// already signed in so a pending-email close cannot hide the next attempt
  /// behind "Switch to online".
  static Future<SignInResult> openAuthSheet(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings, {
    SignInMode initialMode = SignInMode.signIn,
  }) async {
    if (!cloudAvailable) return SignInResult.cancelled;
    final guestContext = await _guestMigrationContext(ref);
    if (guestContext.wasGuest) {
      await _liftLocalOnlyIfSet(ref, settings);
    }
    if (!context.mounted) return SignInResult.cancelled;
    final result = await showSignInSheet(
      context,
      ref,
      initialMode: initialMode,
    );
    if (result == SignInResult.success && context.mounted) {
      await _completeOnlineAfterAuth(
        context,
        ref,
        settings,
        guestContext: guestContext,
        showSuccessToast: false,
      );
    }
    return result;
  }

  /// Opens sign-up when the caller is a device guest. Returns whether they
  /// are a registered user afterwards so the caller can continue.
  static Future<bool> ensureRegistered(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    if (!ref.read(authServiceProvider).isDeviceGuest) return true;
    if (!context.mounted) return false;
    await openAuthSheet(context, ref, settings, initialMode: SignInMode.signUp);
    return context.mounted && !ref.read(authServiceProvider).isDeviceGuest;
  }

  static Future<_GuestMigrationContext> _guestMigrationContext(
    WidgetRef ref,
  ) async {
    final wasGuest = ref.read(authServiceProvider).isDeviceGuest;
    final token = await createGuestRecoveryStore().read();
    return _GuestMigrationContext(
      wasGuest: wasGuest,
      hadGuestRecovery: isGuestRecoveryToken(token),
    );
  }

  static Future<void> _liftLocalOnlyIfSet(
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    if (!ref.read(settings.provider(localOnlySettingDef))) return;
    await _setOnlineAndSync(ref, settings);
    Log.info('Lifted local-only so the guest stays online');
  }

  static Future<void> _setOnlineAndSync(
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    ref.read(settings.provider(localOnlySettingDef).notifier).set(false);
    ref
        .read(settings.provider(localDataFromOnlineUserIdSettingDef).notifier)
        .set('');
    Log.info(
      'Setting changed: ${localOnlySettingDef.key}=false, '
      '${localDataFromOnlineUserIdSettingDef.key}=(cleared)',
    );
    await ref.read(dataSyncServiceProvider.notifier).syncNow();
  }

  static Future<void> _completeOnlineAfterAuth(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings, {
    required _GuestMigrationContext guestContext,
    bool showSuccessToast = true,
  }) async {
    if (!shouldMigrateLocalDataAfterSignIn(
      wasGuest: guestContext.wasGuest,
      hadGuestRecovery: guestContext.hadGuestRecovery,
    )) {
      await _setOnlineAndSync(ref, settings);
      Log.info('Switched to online after guest claim (skipping migration)');
      if (showSuccessToast && context.mounted) {
        context.showSuccess('switched_to_online_syncing'.tr());
      }
      return;
    }
    final fromOnlineUserId = ref.read(
      settings.provider(localDataFromOnlineUserIdSettingDef),
    );
    final currentUser = ref.read(currentUserProvider);
    if (fromOnlineUserId.isNotEmpty &&
        currentUser != null &&
        fromOnlineUserId == currentUser.id) {
      await _setOnlineAndSync(ref, settings);
      Log.info('Switched to online (data was from server, skipping migration)');
      if (showSuccessToast && context.mounted) {
        context.showSuccess('switched_to_online_syncing'.tr());
      }
      return;
    }
    await runMigration(context, ref, settings);
  }

  /// Guest claim already moved cloud rows; uploading local SQLite would
  /// duplicate them onto the existing account.
  ///
  /// [hadGuestRecovery] covers sign-out-then-register on the same device:
  /// [wasGuest] is already false after sign-out, but the recovery token is
  /// still on disk until [GuestAccountCoordinator.afterRegisteredAuth].
  static bool shouldMigrateLocalDataAfterSignIn({
    required bool wasGuest,
    bool hadGuestRecovery = false,
  }) => !wasGuest && !hadGuestRecovery;

  static Future<void> runMigration(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    final backend = cloudBackend;
    if (backend == null) return;
    final db = ref.read(powerSyncDatabaseProvider);
    final migrationService = MigrationService(db, backend);

    final hasData = await migrationService.hasLocalData();
    if (!hasData) {
      ref.read(settings.provider(localOnlySettingDef).notifier).set(false);
      ref
          .read(settings.provider(localDataFromOnlineUserIdSettingDef).notifier)
          .set('');
      Log.info(
        'Setting changed: ${localOnlySettingDef.key}=false, '
        '${localDataFromOnlineUserIdSettingDef.key}=(cleared)',
      );
      Log.info('Switched to online mode (no data to migrate)');
      await ref.read(dataSyncServiceProvider.notifier).syncNow();
      return;
    }

    if (!context.mounted) return;

    final migrationResult = await showResponsiveSheet<MigrationResult>(
      context: context,
      title: 'migration_title'.tr(),
      barrierDismissible: true,
      maxHeight: MediaQuery.of(context).size.height * 0.5,
      isScrollControlled: true,
      centerInFullViewport: false,
      child: MigrationProgressSheet(migrationService: migrationService),
    );

    if (!context.mounted) return;
    switch (migrationResult) {
      case MigrationResult.success:
      case MigrationResult.noData:
        ref.read(settings.provider(localOnlySettingDef).notifier).set(false);
        ref
            .read(
              settings.provider(localDataFromOnlineUserIdSettingDef).notifier,
            )
            .set('');
        Log.info(
          'Setting changed: ${localOnlySettingDef.key}=false, '
          '${localDataFromOnlineUserIdSettingDef.key}=(cleared)',
        );
        Log.info('Switched to online mode after migration');
        await ref.read(dataSyncServiceProvider.notifier).syncNow();
        if (!context.mounted) return;
        context.showSuccess('migration_success'.tr());
      case MigrationResult.failed:
      case null:
        if (context.mounted) context.showError('migration_failed'.tr());
    }
  }
}

class _GuestMigrationContext {
  const _GuestMigrationContext({
    required this.wasGuest,
    required this.hadGuestRecovery,
  });

  final bool wasGuest;
  final bool hadGuestRecovery;
}
