import 'dart:ui' as ui;
import 'dart:async';

import 'package:feedback/feedback.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:back_button_interceptor/back_button_interceptor.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:upgrader/upgrader.dart';
import 'package:safaeh/safaeh.dart';

import 'core/auth/auth_pending_finalize.dart';
import 'core/auth/auth_providers.dart';
import 'core/auth/guest/guest_account_coordinator.dart';
import 'core/auth/oauth_callback_state.dart';
import 'core/auth/sign_in_sheet.dart';
import 'features/settings/widgets/change_password_sheet.dart';
import 'core/database/database_providers.dart';
import 'core/services/notification_service.dart';
import 'core/debug/debug_l10n_edit_overlay.dart';
import 'core/debug/debug_l10n_overrides.dart';
import 'core/debug/debug_menu.dart';
import 'core/debug/integration_test_mode.dart';
import 'core/update/app_update_host.dart';
import 'core/update/app_update_registry.dart';
import 'core/update/hisab_upgrader.dart';
import 'core/update/store_update_source_stub.dart'
    if (dart.library.io) 'core/update/store_update_source.dart';
import 'core/update/upgrader_messages.dart';
import 'core/settings/providers/settings_framework_providers.dart';
import 'core/settings/settings_definitions.dart';
import 'core/theme/app_scroll_behavior.dart';
import 'core/theme/safaeh_theme.dart';
import 'core/theme/theme_providers.dart';
import 'core/layout/layout_breakpoints.dart';
import 'core/motion/app_motion.dart';
import 'core/navigation/app_router.dart';
import 'core/navigation/invite_link_handler.dart';
import 'core/navigation/last_route_restore.dart';
import 'core/navigation/nav_back.dart';
import 'core/navigation/shell_nav_layout.dart';
import 'core/services/connectivity_service.dart';
import 'core/celebration/celebration_host.dart';
import 'core/services/screenshot_report_prompt_host.dart';
import 'core/build_env.dart';
import 'core/telemetry/posthog_service.dart';
import 'core/widgets/back_button_keyboard_dismiss.dart';
import 'features/transaction_scanner/providers/scanner_providers.dart';
import 'core/widgets/toast.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  late final HisabUpgrader _upgrader;

  bool _debugMenuOpen = false;
  GlobalKey<NavigatorState>? _debugMenuNavigatorKey;
  bool _storeSourceRegistered = false;
  GoRouter? _backDispatcherRouter;
  HisabBackButtonDispatcher? _backButtonDispatcher;
  ProviderSubscription<bool>? _authSubscription;
  StreamSubscription<CloudAuthState>? _authEventSubscription;
  bool _passwordRecoverySheetOpen = false;
  bool _missingEmailSheetOpen = false;
  bool _missingEmailPromptShown = false;
  HisabBackButtonDispatcher _backDispatcherFor(GoRouter router) {
    if (!identical(_backDispatcherRouter, router)) {
      _backDispatcherRouter = router;
      _backButtonDispatcher = HisabBackButtonDispatcher();
    }
    return _backButtonDispatcher!;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleStartupKeyboardDismiss();
    _upgrader = HisabUpgrader(
      durationUntilAlertAgain: const Duration(days: 3),
      debugLogging:
          false, // use app-level aggregated log instead of package prints
      messages: HisabUpgraderMessages(context: context),
      willDisplayUpgrade:
          ({
            required bool display,
            String? installedVersion,
            UpgraderVersionInfo? versionInfo,
          }) {
            Log.debug(
              'Upgrader (auto): store=${versionInfo?.appStoreVersion}, installed=$installedVersion, showDialog=$display',
            );
          },
    );
    BackButtonInterceptor.add(
      _handleDebugMenuBack,
      zIndex: 100,
      name: 'hisab_debug_menu',
    );
    registeredStoreSourceFactory = () =>
        createPlayStoreUpdateSource(upgrader: _upgrader);
    _storeSourceRegistered = true;
    _registerAuthListener();
    _registerTelemetryOptOutListener();
    _registerPasswordRecoveryListener();
    // Keep long-lived services alive without rebuilding the whole App tree.
    ref.listenManual(dataSyncServiceProvider, (_, _) {});
    if (scannerAvailable) {
      ref.listenManual(scannerControllerProvider, (_, _) {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showPendingWebOAuthErrorIfAny();
    });
  }

  void _showPendingWebOAuthErrorIfAny([int attempt = 0]) {
    final key = pendingWebOAuthCallbackError;
    if (key == null || !mounted) return;
    // App's own context sits above SafaehFeedbackHost; use the navigator.
    final navContext = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (navContext == null || !navContext.mounted) {
      if (attempt < 10) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showPendingWebOAuthErrorIfAny(attempt + 1);
        });
      }
      return;
    }
    pendingWebOAuthCallbackError = null;
    navContext.showToast(key.tr());
  }

  void _scheduleStartupKeyboardDismiss() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dismissKeyboardIfVisible();
      // Some emulators/dev builds can restore IME visibility shortly after
      // first frame (especially after restart). Retry once after a short delay.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (!mounted) return;
        _dismissKeyboardIfVisible();
      });
    });
  }

  @override
  void dispose() {
    BackButtonInterceptor.remove(_handleDebugMenuBack);
    if (_storeSourceRegistered) {
      registeredStoreSourceFactory = null;
    }
    _authSubscription?.close();
    unawaited(_authEventSubscription?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _handleDebugMenuBack(bool stopDefaultButtonEvent, RouteInfo info) {
    return consumeDebugMenuBack(
      menuOpen: _debugMenuOpen,
      navigator: _debugMenuNavigatorKey?.currentState,
    );
  }

  Future<void> _openDebugMenuSheet(
    BuildContext context,
    GoRouter router,
  ) async {
    final navigatorKey = router.routerDelegate.navigatorKey;
    final navContext = navigatorKey.currentContext;
    if (!mounted ||
        navContext == null ||
        !navContext.mounted ||
        !context.mounted) {
      return;
    }
    setState(() {
      _debugMenuOpen = true;
      _debugMenuNavigatorKey = navigatorKey;
    });
    try {
      await openDebugMenuSheet(
        upgrader: _upgrader,
        navigatorKey: navigatorKey,
        localeContext: context,
      );
    } finally {
      if (mounted) {
        setState(() {
          _debugMenuOpen = false;
          _debugMenuNavigatorKey = null;
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.resumed) {
      _dismissKeyboardIfVisible();
    }
    // Also pin on inactive: Android often kills the process under the system
    // camera before paused/detached is delivered.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _saveCurrentRoute();
    } else if (state == AppLifecycleState.resumed) {
      // Skip while camera/gallery pick is in flight (inactive→resumed flicker).
      if (!hasPendingImagePick(ref)) {
        _clearSavedRoute();
      }
      // Notifications captured while the engine was paused may have missed
      // the live event; drain the native queue on every return to foreground.
      if (scannerAvailable) {
        unawaited(ref.read(scannerControllerProvider).flushNow());
      }
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    _dismissKeyboardIfVisible();
  }

  void _dismissKeyboardIfVisible() {
    final focus = FocusManager.instance.primaryFocus;
    final hadFocus = focus != null && focus.hasFocus;
    if (focus != null && focus.hasFocus) {
      focus.unfocus();
    }
    if (!hadFocus && !_hasVisibleImeInsets()) return;
    // Hot reload keeps state by design; explicitly ask the platform to hide
    // the IME so keyboards do not remain visible after reload/lifecycle hops.
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
  }

  bool _hasVisibleImeInsets() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    for (final view in views) {
      if (view.viewInsets.bottom > 0) return true;
    }
    return false;
  }

  void _saveCurrentRoute() {
    if (!mounted) return;
    final path = ref
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    persistLastRoutePath(ref, path);
  }

  void _clearSavedRoute() {
    if (!mounted) return;
    clearLastRoutePath(ref);
  }

  void _registerAuthListener() {
    _authSubscription?.close();
    _authSubscription = ref.listenManual<bool>(isAuthenticatedProvider, (
      prev,
      isAuth,
    ) {
      if (!mounted) return;
      if (isAuth) {
        final user = ref.read(currentUserProvider);
        if (user?.isDeviceGuest == true) {
          final settings = ref.read(hisabSettingsProvidersProvider);
          if (settings != null &&
              settings.controller.get(localOnlySettingDef)) {
            settings.controller.set(localOnlySettingDef, false);
            Log.info(
              'Setting changed: ${localOnlySettingDef.key}=false '
              '(guest stays online)',
            );
            unawaited(ref.read(dataSyncServiceProvider.notifier).syncNow());
          }
        }
        if (user != null && !user.isDeviceGuest) {
          if (user.needsEmail) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _maybePromptMissingEmail();
            });
          }
          unawaited(PosthogService.identify(user));
          final auth = cloudBackend?.auth;
          if (auth != null) {
            unawaited(
              GuestAccountCoordinator(auth: auth).afterRegisteredAuth(),
            );
          }
        }
        if (prev == false && user != null && !user.isDeviceGuest) {
          unawaited(
            PosthogService.capture('user_signed_in', {
              if (user.provider != null) 'login_type': user.provider,
            }),
          );
        }
      } else if (prev == true) {
        _missingEmailPromptShown = false;
        unawaited(PosthogService.capture('user_signed_out'));
        unawaited(PosthogService.reset());
      }
      if (isAuth && prev != true) {
        // Native warm resume after magic link / OAuth — main() does not re-run.
        final settings = ref.read(hisabSettingsProvidersProvider);
        if (settings != null) {
          finalizePendingOnlineAuth(
            controller: settings.controller,
            hasSession: true,
          );
        }
        if (ref.read(notificationsEnabledProvider)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(
              ref
                  .read(notificationServiceProvider.notifier)
                  .initialize(context),
            );
          });
        }
      } else if (!isAuth && prev == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            ref.read(notificationServiceProvider.notifier).unregisterToken(),
          );
        });
      }
    }, fireImmediately: true);
  }

  void _registerTelemetryOptOutListener() {
    ref.listenManual<bool>(telemetryEnabledProvider, (_, enabled) {
      unawaited(PosthogService.setEnabled(enabled));
    }, fireImmediately: true);
  }

  /// Opens the set-a-new-password sheet when the user arrives from a recovery
  /// link.
  ///
  /// Subscribing here rather than in `main()` is safe even on web, where the
  /// event fires during startup before this widget exists: the backend's auth
  /// stream replays past events to new listeners, so the recovery that happened
  /// during the page load still reaches us.
  void _registerPasswordRecoveryListener() {
    if (!cloudAvailable) return;
    _authEventSubscription = ref
        .read(authServiceProvider)
        .onAuthStateChange
        .listen((state) {
          if (state.event != CloudAuthEvent.passwordRecovery) return;
          Log.info('Password recovery link opened');
          _openPasswordRecoverySheet();
        });
  }

  void _maybePromptMissingEmail([int attempt = 0]) {
    if (_missingEmailPromptShown ||
        _missingEmailSheetOpen ||
        _passwordRecoverySheetOpen ||
        isSignInSheetOpen ||
        !mounted) {
      return;
    }
    final user = ref.read(currentUserProvider);
    if (user == null || !user.needsEmail) return;
    final navContext = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (navContext == null || !navContext.mounted) {
      if (attempt < 10) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _maybePromptMissingEmail(attempt + 1);
        });
      }
      return;
    }
    _missingEmailPromptShown = true;
    _missingEmailSheetOpen = true;
    unawaited(
      showSignInSheet(navContext, ref).whenComplete(() {
        _missingEmailSheetOpen = false;
      }),
    );
  }

  void _openPasswordRecoverySheet([int attempt = 0]) {
    if (_passwordRecoverySheetOpen || !mounted) return;
    // App's own context sits above the router; use the navigator's.
    final navContext = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (navContext == null || !navContext.mounted) {
      // On a cold start from the link there is no navigator yet.
      if (attempt < 10) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _openPasswordRecoverySheet(attempt + 1);
        });
      }
      return;
    }
    _passwordRecoverySheetOpen = true;
    unawaited(
      showChangePasswordSheet(
        navContext,
        ref,
        mode: ChangePasswordMode.recovery,
      ).whenComplete(() => _passwordRecoverySheetOpen = false),
    );
  }

  Widget _withPosthog(Widget app) {
    if (!PosthogService.isReady) return app;
    return PostHogWidget(child: app);
  }

  Widget _buildRootContent({
    required BuildContext context,
    required Widget contentWithSyncIndicator,
    required bool isDebug,
    required GoRouter router,
  }) {
    final rootChild = AppUpdateHost(child: contentWithSyncIndicator);
    final editMode = isDebug && ref.watch(debugL10nEditModeProvider);
    if (editMode) {
      unawaited(DebugL10nOverrides.instance.hydrateEditorStore());
    }
    final content = editMode
        ? SafaehL10nEditOverlay(
            backend: HisabL10nBackend(localeContext: context),
            store: DebugL10nOverrides.instance.store,
            navigatorKey: router.routerDelegate.navigatorKey,
            onExit: () {
              ref.read(debugL10nEditModeProvider.notifier).state = false;
              DebugL10nOverrides.instance.editMode = false;
              unawaited(DebugL10nOverrides.instance.save());
            },
            onShare: shareHisabL10nOverrides,
            child: rootChild,
          )
        : rootChild;
    return SafaehDebugMenuHost(
      visible: isDebug && !isIntegrationTestMode,
      tooltip: 'debug_menu_title'.tr(),
      onOpen: () => _openDebugMenuSheet(context, router),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final backButtonDispatcher = _backDispatcherFor(router);
    final themes = ref.watch(appThemesProvider);
    final themeMode = ref.watch(appThemeModeProvider);
    final suppressThemeLerp = ref.watch(suppressThemeLerpProvider);

    // Locale is read exclusively from EasyLocalization (context.locale) so that
    // locale: and localizationsDelegates always come from the same frame.
    // _LocaleSync (in main.dart) bridges languageProvider → context.setLocale.
    final feedbackTheme = FeedbackThemeData(
      background: themes.light.colorScheme.surfaceContainerHighest,
      feedbackSheetColor: themes.light.colorScheme.surface,
      drawColors: const [Colors.green, Colors.yellow, Colors.red],
    );
    return BetterFeedback(
      theme: feedbackTheme,
      localizationsDelegates: [
        ...context.localizationDelegates,
        GlobalFeedbackLocalizationsDelegate(),
      ],
      localeOverride: context.locale,
      child: InviteLinkHandler(
        ref: ref,
        child: ScreenshotReportPromptHost(
          child: CelebrationHost(
            child: SafaehFeedbackHost(
              itemWidthBuilder: (context) =>
                  LayoutBreakpoints.isTabletOrWider(context)
                  ? LayoutBreakpoints.sheetDialogMaxWidth
                  : (MediaQuery.sizeOf(context).width - 32).clamp(
                      0.0,
                      LayoutBreakpoints.sheetDialogMaxWidth,
                    ),
              bottomInsetBuilder: ShellNavLayout.feedbackBottomInset,
              child: SafaehTheme(
                data: const SafaehThemeData(
                  tabletBreakpoint: LayoutBreakpoints.breakpointTablet,
                  desktopBreakpoint: LayoutBreakpoints.breakpointDesktop,
                  dialogMaxWidth: LayoutBreakpoints.sheetDialogMaxWidth,
                  motion: AppMotion.modal,
                  enterCurve: AppMotion.enterCurve,
                  compactNavWidth: LayoutBreakpoints.shellNavWidthCompact,
                  expandedNavWidth: LayoutBreakpoints.shellNavWidth,
                  navMotion: AppMotion.shellNav,
                  sheetRoll: AppMotion.sheetRoll,
                  sheetRollEnter: AppMotion.sheetRollEnter,
                  exitCurve: AppMotion.exitCurve,
                  contentMaxWidth: LayoutBreakpoints.contentMaxWidthTablet,
                  contentMaxWidthDesktop:
                      LayoutBreakpoints.contentMaxWidthDesktop,
                  floatingAppearance: hisabSheetTunedGlassAppearance,
                ),
                child: _withPosthog(
                  MaterialApp.router(
                    title: appNameTranslationKey.tr(),
                    debugShowCheckedModeBanner: false,
                    scrollBehavior: const AppScrollBehavior(),
                    localizationsDelegates: [
                      ...GlobalMaterialLocalizations.delegates,
                      ...context.localizationDelegates,
                    ],
                    supportedLocales: context.supportedLocales,
                    locale: context.locale,
                    builder: (context, child) {
                      final isRtl = context.locale.languageCode == 'ar';
                      final isDebug = ref.watch(showDebugMenuProvider);
                      final innerContent = BackButtonKeyboardDismiss(
                        child: GestureDetector(
                          onTap: () =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          behavior: HitTestBehavior.deferToChild,
                          child: Directionality(
                            textDirection: isRtl
                                ? ui.TextDirection.rtl
                                : ui.TextDirection.ltr,
                            child: child ?? const SizedBox.shrink(),
                          ),
                        ),
                      );
                      final contentWithSyncIndicator = Stack(
                        children: [
                          Positioned.fill(child: innerContent),
                          const Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: _SyncProgressLine(),
                          ),
                        ],
                      );
                      // Bridge dependencies that still read the SDK Material theme.
                      // ignore: deprecated_member_use
                      return MaterialUiCompatibilityBridge(
                        child: _buildRootContent(
                          context: context,
                          contentWithSyncIndicator: contentWithSyncIndicator,
                          isDebug: isDebug,
                          router: router,
                        ),
                      );
                    },
                    theme: themes.light,
                    darkTheme: themes.dark,
                    themeMode: themeMode,
                    themeAnimationDuration: suppressThemeLerp
                        ? Duration.zero
                        : kThemeAnimationDuration,
                    routeInformationProvider: router.routeInformationProvider,
                    routeInformationParser: router.routeInformationParser,
                    routerDelegate: router.routerDelegate,
                    backButtonDispatcher: backButtonDispatcher,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sync progress line that watches [syncStatusForDisplayProvider] so only this
/// widget rebuilds when sync status changes, not the rest of the app (avoids
/// overlay/dialog rebuild and focus loss when sync completes).
class _SyncProgressLine extends ConsumerWidget {
  const _SyncProgressLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatus = ref.watch(syncStatusForDisplayProvider);
    if (syncStatus != SyncStatus.syncing) return const SizedBox.shrink();
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 3,
        child: LinearProgressIndicator(
          backgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
        ),
      ),
    );
  }
}
