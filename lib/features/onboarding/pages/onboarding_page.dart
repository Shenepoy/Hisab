import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_settings_framework/flutter_settings_framework.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/sign_in_sheet.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/debug/integration_test_mode.dart';
import '../../../core/debug/debug_onboarding_design.dart';
import '../../../core/widgets/toast.dart';

import 'package:hisab_backend/hisab_backend.dart';

import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/navigation/decorative_route.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/platform/ui_perf.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/theme/theme_providers.dart';
import '../../../core/widgets/sheet_helpers.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

import '../widgets/onboarding_connect_page.dart';
import '../widgets/onboarding_permissions_page.dart';
import '../widgets/onboarding_preferences_page.dart';
import '../widgets/onboarding_shared.dart';
import '../widgets/onboarding_sky_backdrop.dart';
import '../widgets/onboarding_theme_ripple.dart';
import '../widgets/onboarding_welcome_page.dart';

/// Maps an onboarding location path to a step index, or null if unmatched.
@visibleForTesting
int? onboardingStepFromPath(String path) {
  if (path == RoutePaths.onboardingWelcome) return 0;
  if (path == RoutePaths.onboardingPreferences) return 1;
  if (path == RoutePaths.onboardingPermissions) return 2;
  if (path == RoutePaths.onboardingConnect) return 3;
  return null;
}

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({
    super.key,
    this.forceBusyForTest = false,
    this.initialPage = 0,
  });

  final bool forceBusyForTest;
  final int initialPage;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _languagePulseController;

  static const List<Locale> _supportedLocales = [Locale('en'), Locale('ar')];
  static const List<String> _hintLanguageKeys = [
    'onboarding_language_hint_en',
    'onboarding_language_hint_ar',
  ];
  static const List<String> _themeDemoOrder = ['light', 'dark'];

  bool? _cameraGranted;
  bool? _notificationGranted;
  Future<({bool camera, bool notification})>? _permissionStatusFuture;

  int _hintLocaleIndex = 0;
  int _themeDemoIndex = 0;
  bool _themeDemoRunning = true;
  bool _languagePulseStopped = false;
  late final AnimationController _languageTapController;
  AnimationController? _themeRippleController;
  final GlobalKey _themeButtonKey = GlobalKey();
  final GlobalKey _themeRippleHostKey = GlobalKey();
  final GlobalKey _themeUiCaptureKey = GlobalKey();
  Offset _themeRippleOrigin = Offset.zero;
  ui.Image? _themeRippleSnapshot;
  bool _themeRippleActive = false;
  int _themeRippleRequestId = 0;
  String? _themeRippleRequestedMode;
  Timer? _hintTimer;
  Timer? _themeDemoTimer;
  Timer? _languagePulseStopTimer;

  static const int _lastPageIndex = 3;
  int _currentPage = 0;
  bool _isCompleting = false;

  String _routeForPage(int page) {
    switch (page) {
      case 1:
        return RoutePaths.onboardingPreferences;
      case 2:
        return RoutePaths.onboardingPermissions;
      case 3:
        return RoutePaths.onboardingConnect;
      case 0:
      default:
        return RoutePaths.onboardingWelcome;
    }
  }

  /// Updates the address bar to match the wizard step without [context.go],
  /// so this [State] (PageView, timers, etc.) is not disposed mid-flow.
  void _syncDecorativeUrlToPage(int page) {
    syncDecorativeRoutePath(context, _routeForPage(page));
  }

  void _goToPage(int page) {
    final next = page.clamp(0, _lastPageIndex).toInt();
    if (next == _currentPage) return;
    setState(() {
      _currentPage = next;
      _ensurePermissionStatusLoaded();
    });
    _syncDecorativeUrlToPage(next);
  }

  void _ensurePermissionStatusLoaded() {
    if (_currentPage == 2 && _permissionStatusFuture == null) {
      _permissionStatusFuture = _loadPermissionStatus();
    }
  }

  void _stopChromeDemos() {
    _hintTimer?.cancel();
    _hintTimer = null;
    _themeDemoTimer?.cancel();
    _themeDemoTimer = null;
    _languagePulseStopTimer?.cancel();
    _languagePulseStopTimer = null;
    if (_languagePulseController.isAnimating) {
      _languagePulseController.stop();
    }
    _languagePulseStopped = true;
    _themeDemoRunning = false;
  }

  void _pauseChromeTimers() {
    _hintTimer?.cancel();
    _hintTimer = null;
    _themeDemoTimer?.cancel();
    _themeDemoTimer = null;
    if (_languagePulseController.isAnimating) {
      _languagePulseController.stop();
    }
  }

  void _resumeChromeTimersIfNeeded() {
    if (_isCompleting || UiPerf.preferReducedChromeMotion) return;
    if (!_languagePulseStopped && !_languagePulseController.isAnimating) {
      _languagePulseController.repeat();
    }
    _hintTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && !_isCompleting) {
        setState(() {
          _hintLocaleIndex = (_hintLocaleIndex + 1) % _hintLanguageKeys.length;
        });
      }
    });
    if (_themeDemoRunning) {
      _themeDemoTimer ??= Timer.periodic(const Duration(milliseconds: 2500), (
        _,
      ) {
        if (mounted && _themeDemoRunning && !_isCompleting) {
          setState(() {
            _themeDemoIndex = (_themeDemoIndex + 1) % _themeDemoOrder.length;
          });
        }
      });
    }
  }

  int _resolveInitialPage() {
    final browserPath = webVisibleAppRoutePath();
    if (browserPath != null) {
      final fromPath = onboardingStepFromPath(browserPath);
      if (fromPath != null) return fromPath.clamp(0, _lastPageIndex);
    }
    return widget.initialPage.clamp(0, _lastPageIndex);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isCompleting = widget.forceBusyForTest;
    _currentPage = _resolveInitialPage();
    // Deep-link / cold start on Permissions never fires [onPageChanged].
    _ensurePermissionStatusLoaded();
    _languagePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _languageTapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _ensureThemeRippleController();

    // Integration/widget tests use pumpAndSettle; skip looping chrome/timers.
    // Release web minifies binding type names — prefer [isIntegrationTestMode].
    final underTestBinding =
        isIntegrationTestMode ||
        WidgetsBinding.instance.runtimeType.toString().contains(
          'TestWidgetsFlutterBinding',
        );
    final reduceChrome = UiPerf.preferReducedChromeMotion || underTestBinding;
    if (reduceChrome) {
      _languagePulseStopped = true;
      _themeDemoRunning = false;
    } else {
      _languagePulseController.repeat();
      _languagePulseStopTimer = Timer(const Duration(milliseconds: 6000), () {
        if (mounted) {
          _languagePulseController.stop();
          setState(() => _languagePulseStopped = true);
        }
      });
      _hintTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (mounted && !_isCompleting) {
          setState(() {
            _hintLocaleIndex =
                (_hintLocaleIndex + 1) % _hintLanguageKeys.length;
          });
        }
      });
      _themeDemoTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
        if (mounted && _themeDemoRunning && !_isCompleting) {
          setState(() {
            _themeDemoIndex = (_themeDemoIndex + 1) % _themeDemoOrder.length;
          });
        }
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncDecorativeUrlToPage(_currentPage);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resumeChromeTimersIfNeeded();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pauseChromeTimers();
    }
  }

  @override
  void didUpdateWidget(covariant OnboardingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPage != widget.initialPage &&
        widget.initialPage != _currentPage) {
      setState(
        () => _currentPage = widget.initialPage.clamp(0, _lastPageIndex),
      );
      _ensurePermissionStatusLoaded();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _languagePulseStopTimer?.cancel();
    _languagePulseController.dispose();
    _languageTapController.dispose();
    _themeRippleController?.dispose();
    _disposeThemeRippleSnapshot();
    _hintTimer?.cancel();
    _themeDemoTimer?.cancel();
    super.dispose();
  }

  Future<({bool camera, bool notification})> _loadPermissionStatus() async {
    final camera = await PermissionService.isCameraPermissionGranted();
    final notification =
        await PermissionService.isNotificationPermissionGranted();
    return (camera: camera, notification: notification);
  }

  static String _localeDisplayName(Locale locale) {
    switch (locale.languageCode) {
      case 'ar':
        return 'language_name_ar'.tr();
      case 'en':
      default:
        return 'language_name_en'.tr();
    }
  }

  AnimationController _ensureThemeRippleController() {
    final existing = _themeRippleController;
    if (existing != null) return existing;
    return _themeRippleController = AnimationController(
      vsync: this,
      duration: kOnboardingThemeRippleDuration,
    );
  }

  void _disposeThemeRippleSnapshot() {
    _themeRippleSnapshot?.dispose();
    _themeRippleSnapshot = null;
  }

  void _setThemeLerpSuppressed(bool suppressed) {
    ref.read(suppressThemeLerpProvider.notifier).set(suppressed);
  }

  void _applyThemeMode(SettingsProviders settings, String next) {
    ref.read(settings.provider(themeModeSettingDef).notifier).set(next);
    Log.info('Setting changed: ${themeModeSettingDef.key}=$next');
  }

  Future<ui.Image?> _captureThemeRipple() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return null;
    final dpr = View.of(context).devicePixelRatio;
    return themeRippleCaptureBoundary(_themeUiCaptureKey, pixelRatio: dpr);
  }

  Future<void> _setThemeFromButton(
    SettingsProviders settings,
    String next,
  ) async {
    if (_isCompleting) return;

    // A new tap supersedes the previous ripple immediately. The request ID
    // keeps an older capture/animation from clearing the newer transition.
    final requestId = ++_themeRippleRequestId;
    _themeRippleController?.stop();
    _setThemeLerpSuppressed(false);
    _themeRippleRequestedMode = next;
    _themeRippleActive = false;
    _disposeThemeRippleSnapshot();
    if (_themeDemoRunning) {
      _themeDemoTimer?.cancel();
      _themeDemoTimer = null;
      _themeDemoRunning = false;
    }

    if (mounted) setState(() {});

    final current = ref.read(settings.provider(themeModeSettingDef));
    if (current == next) {
      _themeRippleRequestedMode = null;
      if (mounted) setState(() {});
      return;
    }

    final origin = themeRippleOriginForButton(
      button: _themeButtonKey.currentContext?.findRenderObject() as RenderBox?,
      host:
          _themeRippleHostKey.currentContext?.findRenderObject() as RenderBox?,
    );
    final cheap = UiPerf.preferReducedChromeMotion;
    final snapshot = await _captureThemeRipple();
    if (!mounted || requestId != _themeRippleRequestId) {
      snapshot?.dispose();
      return;
    }

    _setThemeLerpSuppressed(true);
    setState(() {
      _disposeThemeRippleSnapshot();
      _themeRippleSnapshot = snapshot;
      _themeRippleOrigin = origin;
      _themeRippleActive = true;
    });
    _applyThemeMode(settings, next);

    final controller = _ensureThemeRippleController();
    controller.duration = cheap
        ? kOnboardingThemeRippleCheapDuration
        : kOnboardingThemeRippleDuration;
    try {
      await controller.forward(from: 0);
    } on TickerCanceled {
      // A newer request intentionally stopped this animation.
    } finally {
      if (mounted && requestId == _themeRippleRequestId) {
        _setThemeLerpSuppressed(false);
        setState(() {
          _themeRippleActive = false;
          _themeRippleRequestedMode = null;
        });
        _disposeThemeRippleSnapshot();
      }
    }
  }

  Future<void> _cycleThemeFromButton(SettingsProviders settings) async {
    final current =
        _themeRippleRequestedMode ??
        ref.read(settings.provider(themeModeSettingDef));
    final next = switch (current) {
      'light' => 'dark',
      'dark' => 'light',
      _ => 'light',
    };
    await _setThemeFromButton(settings, next);
  }

  Future<void> _setSystemThemeFromLongPress(SettingsProviders settings) async {
    await _setThemeFromButton(settings, 'system');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(hisabSettingsProvidersProvider);
    final onlineAvailable = cloudAvailable;
    final onboardingDesign = ref.watch(debugOnboardingDesignProvider);

    if (settings == null) {
      return Scaffold(body: Center(child: Text('settings_unavailable'.tr())));
    }

    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentPage > 0) {
          _goToPage(_currentPage - 1);
        }
      },
      child: Scaffold(
        // Keep theme scaffold fill under transparent grass/nav so parent
        // routes can't flash white through the meadow.
        // expand: in widget tests the sky is a zero-size shrink, and every
        // other child is Positioned — without expand the stack collapses to 0.
        body: Stack(
          key: _themeRippleHostKey,
          fit: StackFit.expand,
          children: [
            const OnboardingSkyBackdrop(),
            // Safaeh owns the onboarding shell, page layout, tracker, and
            // actions. Hisab supplies the steps, settings, routing, and copy.
            Positioned.fill(
              child: RepaintBoundary(
                key: _themeUiCaptureKey,
                child: SafaehOnboarding(
                  design: onboardingDesign,
                  controlPlacement:
                      SafaehOnboardingControlPlacement.bottomCenter,
                  contentMaxWidth: kIsWeb
                      ? kOnboardingWebContentMaxWidth
                      : null,
                  trackerStyle: SafaehOnboardingTrackerStyle.legacyDots,
                  showSkip: true,
                  initialStep: _currentPage,
                  steps: _buildSafaehSteps(settings, onlineAvailable),
                  labels: SafaehOnboardingLabels(
                    back: 'onboarding_back'.tr(),
                    next: 'onboarding_next'.tr(),
                    complete: 'onboarding_complete'.tr(),
                    stepProgress: (current, total) => '$current / $total',
                  ),
                  actions: SafaehOnboardingHostActions(
                    languageControl: _buildLanguageButton(
                      context,
                      ref,
                      settings,
                    ),
                    themeControl: _buildThemeButton(context, ref, settings),
                    onComplete: () => _completeOnboarding(ref, settings),
                    onSkip: () {
                      unawaited(
                        _completeOnboarding(
                          ref,
                          settings,
                          skipOnlineSetup: true,
                        ),
                      );
                    },
                    busy: _isCompleting,
                    busyIndicator: const SizedBox.shrink(),
                    completionProgress: _isCompleting
                        ? const SizedBox.shrink()
                        : null,
                  ),
                  onStepChanged: (index) {
                    setState(() {
                      _currentPage = index;
                      _ensurePermissionStatusLoaded();
                    });
                    _syncDecorativeUrlToPage(index);
                  },
                  backgroundBuilder: (context, design) =>
                      const OnboardingSkyBackdrop(),
                ),
              ),
            ),
            if (_themeRippleActive)
              Positioned.fill(
                // The ripple is visual only; keep the theme control tappable so
                // a new request can supersede an in-flight animation.
                child: IgnorePointer(
                  child: OnboardingThemeRipple(
                    animation: _ensureThemeRippleController(),
                    origin: _themeRippleOrigin,
                    snapshot: _themeRippleSnapshot,
                  ),
                ),
              ),
            if (_isCompleting)
              Positioned.fill(
                child: ColoredBox(
                  color: colorScheme.scrim.withValues(alpha: 0.24),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: ThemeConfig.spacingL,
                        vertical: ThemeConfig.spacingM,
                      ),
                      decoration: SafaehAccentSurfaces.flatPanel(colorScheme),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: ThemeConfig.spacingM),
                          Text(
                            'services_status_loading'.tr(),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<SafaehOnboardingStep> _buildSafaehSteps(
    SettingsProviders settings,
    bool onlineAvailable,
  ) {
    return [
      SafaehOnboardingStep(
        id: 'welcome',
        titleBuilder: (_) => const SizedBox.shrink(),
        showTitle: false,
        wrapBodyInScrollView: false,
        bodyBuilder: (_) =>
            const RepaintBoundary(child: OnboardingWelcomePage()),
      ),
      SafaehOnboardingStep(
        id: 'preferences',
        titleBuilder: (_) => const SizedBox.shrink(),
        showTitle: false,
        wrapBodyInScrollView: false,
        bodyBuilder: (_) =>
            const RepaintBoundary(child: OnboardingPreferencesPage()),
      ),
      SafaehOnboardingStep(
        id: 'permissions',
        titleBuilder: (_) => const SizedBox.shrink(),
        showTitle: false,
        wrapBodyInScrollView: false,
        bodyBuilder: (context) => RepaintBoundary(
          child: OnboardingPermissionsPage(
            settings: settings,
            onlineAvailable: onlineAvailable,
            cameraGranted: _cameraGranted,
            notificationGranted: _notificationGranted,
            permissionStatusFuture: _permissionStatusFuture,
            onRequestCamera: () async {
              final result = await PermissionService.requestCameraPermission(
                context,
              );
              if (mounted) setState(() => _cameraGranted = result);
            },
            onRequestNotification: () async {
              final result =
                  await PermissionService.requestNotificationPermission(
                    context,
                  );
              if (mounted) setState(() => _notificationGranted = result);
              return result;
            },
          ),
        ),
      ),
      SafaehOnboardingStep(
        id: 'connect',
        titleBuilder: (_) => const SizedBox.shrink(),
        showTitle: false,
        wrapBodyInScrollView: false,
        bodyBuilder: (_) => RepaintBoundary(
          child: OnboardingConnectPage(
            settings: settings,
            onlineAvailable: onlineAvailable,
          ),
        ),
      ),
    ];
  }

  /// Legacy host footer kept as a compatibility helper for downstream tests.
  /// New onboarding surfaces use Safaeh's public tracker and action bar.
  /// readable.
  ///
  /// Layout (bottom → top):
  /// - chrome band + home-indicator inset (hit-testable)
  /// - soft fade extension above it ([kOnboardingFooterFadeExtension]),
  ///   non-hit-testable so the step list can scroll/show through
  ///
  /// The scrim is full-bleed to the screen bottom; chrome stays content-width.
  // ignore: unused_element
  Widget _buildFooter(
    BuildContext context,
    ColorScheme colorScheme,
    SettingsProviders settings,
  ) {
    final surface = colorScheme.surface;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: SizedBox(
            height: kOnboardingFooterFadeExtension,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    surface.withValues(alpha: 0),
                    surface.withValues(alpha: 0.40),
                  ],
                ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                surface.withValues(alpha: 0.40),
                surface.withValues(alpha: 0.88),
                surface.withValues(alpha: 0.97),
              ],
              stops: const [0.0, 0.42, 1.0],
            ),
          ),
          child: Padding(
            // Paint under the OS home indicator so no meadow triangle leaks.
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: LayoutBreakpoints.contentMaxWidth(context),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPageIndicator(context),
                    _buildNavigationBar(context, colorScheme, settings),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPageIndicator(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ThemeConfig.spacingS),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(4, (index) {
          final isActive = index == _currentPage;
          return AnimatedContainer(
            duration: UiPerf.preferInstantShellTabs
                ? Duration.zero
                : ThemeConfig.animationShort,
            curve: AppMotion.enterCurve,
            margin: const EdgeInsets.symmetric(
              horizontal: ThemeConfig.spacingXS,
            ),
            width: isActive ? 28 : 8,
            height: isActive ? 8 : 7,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ThemeConfig.radiusS),
              color: isActive
                  ? colorScheme.primary
                  : colorScheme.outline.withValues(alpha: 0.7),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildLanguageButton(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final currentLang = ref.watch(settings.provider(languageSettingDef));
    final colorScheme = Theme.of(context).colorScheme;
    final tooltip =
        '${'language'.tr()}: ${currentLang == 'ar' ? _localeDisplayName(const Locale('ar')) : _localeDisplayName(const Locale('en'))}';
    return Semantics(
      button: true,
      label: tooltip,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _languagePulseController,
          _languageTapController,
        ]),
        builder: (context, child) {
          double scale = 1.0;
          if (_languageTapController.isAnimating) {
            final t = _languageTapController.value;
            scale = 1.0 - 0.16 * (0.5 - 0.5 * (2 * t - 1).abs());
          } else if (!_languagePulseStopped) {
            final t = _languagePulseController.value;
            scale = 1.0 + 0.12 * (0.5 - 0.5 * (2 * t - 1).abs());
          }
          return Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            child: child,
          );
        },
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Material(
              color: colorScheme.surfaceContainerHighest,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: _isCompleting
                    ? null
                    : () async {
                        if (!_languagePulseStopped) {
                          _languagePulseStopped = true;
                          _languagePulseController.stop();
                        }
                        _languageTapController.forward(from: 0);
                        final chosen = await showOptionPickerSheet<Locale>(
                          context,
                          title: 'language'.tr(),
                          selected: context.locale,
                          options: [
                            for (final locale in _supportedLocales)
                              SheetPickerOption(
                                value: locale,
                                label: _localeDisplayName(locale),
                              ),
                          ],
                        );
                        if (chosen != null && context.mounted) {
                          await ref
                              .read(
                                settings.provider(languageSettingDef).notifier,
                              )
                              .set(chosen.languageCode);
                          Log.info(
                            'Setting changed: ${languageSettingDef.key}=${chosen.languageCode}',
                          );
                        }
                      },
                customBorder: const CircleBorder(),
                child: Padding(
                  padding: const EdgeInsets.all(ThemeConfig.spacingS),
                  child: Icon(
                    Icons.language,
                    color: colorScheme.onSurface,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static IconData _themeIcon(String theme) {
    switch (theme) {
      case 'system':
        return Icons.motion_photos_auto;
      case 'light':
        return Icons.light_mode;
      case 'dark':
        return Icons.dark_mode;
      default:
        return Icons.brightness_auto;
    }
  }

  Widget _buildThemeButton(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final currentTheme = ref.watch(settings.provider(themeModeSettingDef));
    final colorScheme = Theme.of(context).colorScheme;
    final requestedTheme = _themeRippleRequestedMode;
    final rawDisplayTheme = _themeDemoRunning
        ? _themeDemoOrder[_themeDemoIndex]
        : (requestedTheme ?? currentTheme);
    // AMOLED remains available in Settings, but this compact onboarding
    // control intentionally exposes only light/dark taps plus system hold.
    final displayTheme = rawDisplayTheme == 'amoled' ? 'dark' : rawDisplayTheme;
    final tooltip = '${'theme'.tr()}: ${currentTheme.tr()}';
    final systemHint = 'onboarding_theme_hold_system'.tr();
    final iconColor = displayTheme == 'light'
        ? kOnboardingThemeLightIcon
        : (displayTheme == 'system'
              ? colorScheme.onSurface
              : kOnboardingThemeDarkIcon);
    return Semantics(
      button: true,
      label: '$tooltip. $systemHint',
      child: Tooltip(
        message: '$tooltip · $systemHint',
        child: KeyedSubtree(
          key: const ValueKey('onboarding-theme-button'),
          child: SizedBox(
            key: _themeButtonKey,
            width: 48,
            height: 48,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _isCompleting
                    ? null
                    : () => _cycleThemeFromButton(settings),
                onLongPress: _isCompleting
                    ? null
                    : () => _setSystemThemeFromLongPress(settings),
                customBorder: const CircleBorder(),
                child: AnimatedContainer(
                  duration: UiPerf.preferReducedChromeMotion
                      ? Duration.zero
                      : ThemeConfig.animationLong,
                  curve: Curves.easeInOut,
                  padding: const EdgeInsets.all(ThemeConfig.spacingS),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: displayTheme == 'system'
                        ? colorScheme.surfaceContainerHighest
                        : (displayTheme == 'light'
                              ? kOnboardingThemeLightFill
                              : kOnboardingThemeDarkFill),
                  ),
                  child: AnimatedSwitcher(
                    duration: UiPerf.preferReducedChromeMotion
                        ? Duration.zero
                        : ThemeConfig.animationLong,
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder:
                        (Widget child, Animation<double> animation) {
                          if (UiPerf.preferFadeOnlyPageTransitions) {
                            return FadeTransition(
                              opacity: animation,
                              child: child,
                            );
                          }
                          return FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.6, end: 1.0)
                                  .animate(
                                    CurvedAnimation(
                                      parent: animation,
                                      curve: Curves.easeOutBack,
                                    ),
                                  ),
                              child: child,
                            ),
                          );
                        },
                    child: Icon(
                      _themeIcon(displayTheme),
                      key: ValueKey<String>(displayTheme),
                      color: iconColor,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavigationBar(
    BuildContext context,
    ColorScheme colorScheme,
    SettingsProviders settings,
  ) {
    // Transparent so the meadow parallax shows through under chrome.
    return Container(
      padding: const EdgeInsets.all(ThemeConfig.spacingM),
      color: Colors.transparent,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _currentPage > 0
                        ? Semantics(
                            button: true,
                            label: 'onboarding_back'.tr(),
                            child: TextButton.icon(
                              onPressed: _isCompleting
                                  ? null
                                  : () => _goToPage(_currentPage - 1),
                              icon: const Icon(Icons.arrow_back),
                              label: Text('onboarding_back'.tr()),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildLanguageButton(context, ref, settings),
                    const SizedBox(width: ThemeConfig.spacingS),
                    _buildThemeButton(context, ref, settings),
                  ],
                ),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _currentPage < _lastPageIndex
                        ? Semantics(
                            button: true,
                            label: 'onboarding_next'.tr(),
                            child: FilledButton.icon(
                              onPressed: _isCompleting
                                  ? null
                                  : () => _goToPage(_currentPage + 1),
                              icon: const Icon(Icons.arrow_forward),
                              label: Text('onboarding_next'.tr()),
                            ),
                          )
                        : Semantics(
                            button: true,
                            label: 'onboarding_complete'.tr(),
                            child: FilledButton.icon(
                              onPressed: _isCompleting
                                  ? null
                                  : () async => await _completeOnboarding(
                                      ref,
                                      settings,
                                    ),
                              icon: const Icon(Icons.check),
                              label: Text('onboarding_complete'.tr()),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ThemeConfig.spacingS),
            AnimatedSwitcher(
              duration: UiPerf.preferReducedChromeMotion
                  ? Duration.zero
                  : ThemeConfig.animationMedium,
              child: Text(
                _hintLanguageKeys[_hintLocaleIndex].tr(),
                key: ValueKey<int>(_hintLocaleIndex),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.9),
                  letterSpacing: 0.1,
                  height: 1.35,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<SafaehOnboardingResult> _completeOnboarding(
    WidgetRef ref,
    SettingsProviders settings, {
    bool skipOnlineSetup = false,
  }) async {
    if (_isCompleting) return SafaehOnboardingResult.cancelled;
    _stopChromeDemos();
    setState(() => _isCompleting = true);

    final onlineAvailable = cloudAvailable;
    var isLocalOnly = ref.read(settings.provider(localOnlySettingDef));
    // Skipping bypasses cloud setup and keeps the user in the safe local mode.
    // Online unavailable: never leave the user in an "online" local_only=false state.
    if ((skipOnlineSetup || !onlineAvailable) && !isLocalOnly) {
      await ref.read(settings.provider(localOnlySettingDef).notifier).set(true);
      isLocalOnly = true;
      Log.info(
        'Setting changed: ${localOnlySettingDef.key}=true'
        '${skipOnlineSetup ? ' (onboarding skipped)' : ''}',
      );
    }

    try {
      if (!skipOnlineSetup && !isLocalOnly && onlineAvailable) {
        final authService = ref.read(authServiceProvider);
        if (!authService.isAuthenticated) {
          if (!mounted) return SafaehOnboardingResult.cancelled;
          // Web OAuth unloads the page before showSignInSheet returns, so this
          // must be flushed before the provider redirect starts.
          await settings.controller.set(
            onboardingOnlinePendingSettingDef,
            true,
          );
          Log.info(
            'Setting changed: ${onboardingOnlinePendingSettingDef.key}=true '
            '(before sign-in)',
          );
          if (!mounted) return SafaehOnboardingResult.cancelled;
          final result = await showSignInSheet(context, ref);
          switch (result) {
            case SignInResult.success:
              await ref.read(dataSyncServiceProvider.notifier).syncNow();
              break;
            case SignInResult.pendingRedirect:
            case SignInResult.pendingEmailLink:
              return SafaehOnboardingResult.pending;
            case SignInResult.cancelled:
              await settings.controller.set(
                onboardingOnlinePendingSettingDef,
                false,
              );
              if (mounted) {
                context.showToast('onboarding_online_requires_sign_in'.tr());
              }
              return SafaehOnboardingResult.cancelled;
          }
        }
      }

      await ref
          .read(settings.provider(onboardingCompletedSettingDef).notifier)
          .set(true);
      Log.info('Setting changed: ${onboardingCompletedSettingDef.key}=true');
      if (!mounted) return SafaehOnboardingResult.cancelled;
      final pendingToken = ref.read(
        settings.provider(pendingInviteTokenSettingDef),
      );
      if (pendingToken.isNotEmpty) {
        await ref
            .read(settings.provider(pendingInviteTokenSettingDef).notifier)
            .set('');
        if (!mounted) return SafaehOnboardingResult.cancelled;
        // Keep pending_invite_auto_join so InviteAcceptPage joins then opens group.
        Log.info(
          'Setting changed: ${pendingInviteTokenSettingDef.key}=(cleared)',
        );
        context.go(RoutePaths.inviteAccept(pendingToken));
      } else {
        context.go(RoutePaths.home);
      }
      return SafaehOnboardingResult.completed;
    } finally {
      if (mounted) {
        setState(() => _isCompleting = false);
        _resumeChromeTimersIfNeeded();
      }
    }
  }
}

/// Keeps a visited onboarding step alive after first build (scroll/form state).
class _KeepAliveOnboardingStep extends StatefulWidget {
  const _KeepAliveOnboardingStep({required this.child});

  final Widget child;

  @override
  State<_KeepAliveOnboardingStep> createState() =>
      _KeepAliveOnboardingStepState();
}

class _KeepAliveOnboardingStepState extends State<_KeepAliveOnboardingStep>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
