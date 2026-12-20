import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:back_button_interceptor/back_button_interceptor.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:safaeh/safaeh.dart';
import 'package:flutter_settings_framework/safaeh.dart'
    show SafaehSettingsSearchButton;

import '../../domain/domain.dart';
import '../../features/home/pages/home_page.dart';
import '../../features/home/providers/home_list_provider.dart';
import '../../features/home/routes.dart';
import '../../features/settings/pages/settings_page.dart';
import '../build_env.dart';
import '../debug/debug_menu.dart';
import '../settings/providers/settings_framework_providers.dart';
import '../settings/settings_definitions.dart';
import '../layout/layout_breakpoints.dart';
import '../widgets/app_sidenav.dart';
import '../widgets/connection_banner.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/pwa_install_banner.dart';
import '../widgets/shell_menu_button.dart';
import '../update/app_update_app_bar_button.dart';
import '../widgets/sync_status_icon.dart';
import '../widgets/toast.dart';
import 'route_paths.dart';
import 'shell_drawer_scope.dart';
import 'shell_nav_layout.dart';

class MainScaffold extends ConsumerStatefulWidget {
  final int selectedIndex;
  final String location;
  final Widget child;

  const MainScaffold({
    super.key,
    required this.selectedIndex,
    required this.location,
    required this.child,
  });

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  int _currentIndex = 0;
  int? _mobileActionTarget;
  final _homePage = const HomePage(
    embedded: true,
    shellOwnsMobileActions: true,
  );

  /// Created lazily, then retained in the shared shell viewport.
  Widget? _settingsPage;
  final GlobalKey<SettingsPageState> _settingsPageKey =
      GlobalKey<SettingsPageState>(debugLabel: 'shell_settings');
  late final PageController _mainPageController;
  bool _settingsSearchOpen = false;
  DateTime? _lastBackPressAt;
  static const _doubleBackExitWindow = Duration(seconds: 2);
  final GlobalKey<ScaffoldState> _shellScaffoldKey = GlobalKey<ScaffoldState>();
  final FocusNode _menuButtonFocusNode = FocusNode(
    debugLabel: 'shell_menu_button',
  );
  bool _desktopNavCollapsed = false;

  void _ensureSettingsMounted() {
    _settingsPage ??= SettingsPage(
      key: _settingsPageKey,
      embedded: true,
      onSearchStateChanged: (open) {
        if (!mounted || _settingsSearchOpen == open) return;
        setState(() => _settingsSearchOpen = open);
      },
    );
  }

  bool _isHomePath(String path) {
    return path == RoutePaths.home ||
        path.startsWith('${RoutePaths.homeModeBase}/');
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.selectedIndex;
    _mainPageController = PageController(initialPage: _currentIndex);
    if (_currentIndex == 1 || widget.location == RoutePaths.settings) {
      _ensureSettingsMounted();
    }
    // Android's navigation channel can bypass a route-level PopScope when
    // the shell is hosted by GoRouter. Register an explicit shell interceptor
    // so Settings always returns to the Groups tab instead of closing the app.
    BackButtonInterceptor.add(
      _handleAndroidBack,
      // Let higher-level handlers (for example keyboard dismissal) consume
      // the back press before changing the route.
      ifNotYetIntercepted: true,
    );
    _restoreDesktopNavCollapsed();
    // Defer: settings providers may not be ready during the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncHomeListDisplayFromRoute(widget.location);
    });
  }

  Future<void> _restoreDesktopNavCollapsed() async {
    final collapsed = await ShellNavLayout.loadDesktopNavCollapsed();
    if (!mounted || collapsed == _desktopNavCollapsed) return;
    setState(() => _desktopNavCollapsed = collapsed);
  }

  @override
  void dispose() {
    _mainPageController.dispose();
    _menuButtonFocusNode.dispose();
    BackButtonInterceptor.remove(_handleAndroidBack);
    ShellNavLayout.mobileBottomNavVisible = false;
    // Clear reserved width if this shell goes away.
    if (ShellNavLayout.reservedWidth.value != 0) {
      ShellNavLayout.reservedWidth.value = 0;
    }
    super.dispose();
  }

  bool _handleAndroidBack(bool stopDefaultButtonEvent, RouteInfo info) {
    if (!mounted) return false;
    final path = GoRouter.maybeOf(context)
        ?.routerDelegate
        .currentConfiguration
        .uri
        .path;
    final onSettings =
        path == RoutePaths.settings ||
        path?.startsWith('${RoutePaths.settings}/') == true;
    if (!onSettings) return false;
    context.go(RoutePaths.home);
    return true;
  }

  void _toggleDesktopNavCollapsed() {
    final next = !_desktopNavCollapsed;
    setState(() => _desktopNavCollapsed = next);
    // Persist so collapse survives route changes, mid-band resize, and restarts.
    unawaited(ShellNavLayout.saveDesktopNavCollapsed(next));
  }

  void _openShellDrawer() {
    // Keep the temporary drawer under any root popup (Safaeh sheet/dialog).
    // Opening it while a modal is up shifts/scrims the dialog on web.
    final nav = Navigator.maybeOf(context, rootNavigator: true);
    if (nav != null) {
      var hasPopup = false;
      nav.popUntil((route) {
        hasPopup = route is PopupRoute;
        return true;
      });
      if (hasPopup) return;
    }
    _shellScaffoldKey.currentState?.openDrawer();
  }

  void _closeShellDrawer() => _shellScaffoldKey.currentState?.closeDrawer();

  /// Mid-band overlay. Desktop uses a clipping [AppSidenav] rail, not a [Drawer].
  Drawer _buildTemporaryDrawer() {
    return Drawer(
      key: const ValueKey('shell_nav_drawer'),
      width: LayoutBreakpoints.shellNavWidth,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      child: AppSidenav(
        asDrawer: true,
        selectedIndex: _chromeSelectedIndex,
        onDestinationSelected: _onDestinationSelected,
        onProfileSelected: _onProfileSelected,
      ),
    );
  }

  bool _isManagedBackPath(String currentPath) {
    final isAtSettings =
        currentPath == RoutePaths.settings ||
        currentPath.startsWith('${RoutePaths.settings}/');
    final isAtArchived = currentPath == RoutePaths.archivedGroups;
    final isAtHome = _isHomePath(currentPath);
    return isAtSettings || isAtArchived || isAtHome;
  }

  void _handleManagedBack(String currentPath) {
    final isAtSettings =
        currentPath == RoutePaths.settings ||
        currentPath.startsWith('${RoutePaths.settings}/');
    final isAtArchived = currentPath == RoutePaths.archivedGroups;
    final isAtHome = _isHomePath(currentPath);
    if (isAtSettings || isAtArchived) {
      context.go(RoutePaths.home);
      return;
    }
    if (isAtHome) {
      _onBackPressed();
    }
  }

  @override
  void didUpdateWidget(MainScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) _mobileActionTarget = null;
    if (oldWidget.selectedIndex != widget.selectedIndex &&
        !_isProfilePath(widget.location)) {
      _currentIndex = widget.selectedIndex;
      if (_currentIndex == 1) {
        _ensureSettingsMounted();
      }
      _syncMainPageToIndex(_currentIndex);
    }
    if (widget.location == RoutePaths.settings) {
      _ensureSettingsMounted();
    }
    if (oldWidget.location != widget.location) {
      _syncHomeListDisplayFromRoute(widget.location);
    }
  }

  /// Deep link / browser back: keep `home_list_display` aligned with `/home/:mode`.
  /// Home UI reads the setting; [HomePage] writes it before syncing the URL.
  void _syncHomeListDisplayFromRoute(String location) {
    final fromPath = homeListDisplayFromPath(location);
    if (fromPath == null) return;
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) return;
    final current = ref.read(settings.provider(homeListDisplaySettingDef));
    final normalized = switch (current) {
      'separate' => 'list_separate',
      'combined' => 'list_combined',
      _ => current,
    };
    if (normalized == fromPath) return;
    ref
        .read(settings.provider(homeListDisplaySettingDef).notifier)
        .set(fromPath);
    Log.info(
      'Setting changed: ${homeListDisplaySettingDef.key}=$fromPath (from route)',
    );
  }

  bool _isProfilePath(String path) {
    return path == RoutePaths.profile ||
        path.startsWith('${RoutePaths.profile}/');
  }

  /// Groups/Settings stay unselected on Account so the profile tile is the
  /// only highlighted destination.
  int get _chromeSelectedIndex =>
      _isProfilePath(widget.location) ? -1 : _currentIndex;

  /// Sidenav / bottom nav stay on Account so a web back from Settings→Profile
  /// cannot tear the shell down and leave chrome hidden.
  bool _shouldShowNavBar() {
    return _isHomePath(widget.location) ||
        widget.location == RoutePaths.settings ||
        _isProfilePath(widget.location);
  }

  bool _shouldShowShellAppBar() {
    return _isHomePath(widget.location) ||
        widget.location == RoutePaths.settings;
  }

  void _exitApp() {
    if (kIsWeb) {
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop();
        return;
      }
    }
    SystemNavigator.pop();
  }

  void _onBackPressed() {
    final now = DateTime.now();
    if (_lastBackPressAt != null &&
        now.difference(_lastBackPressAt!) < _doubleBackExitWindow) {
      _exitApp();
      return;
    }
    setState(() => _lastBackPressAt = now);
    context.showToast('press_back_again_to_exit'.tr());
  }

  Widget _wrapWithBackHandler(Widget child) {
    final currentPath = GoRouter.of(context)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    final shouldIntercept = _isManagedBackPath(currentPath);
    return PopScope(
      canPop: !shouldIntercept,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final latestPath = GoRouter.of(context)
            .routerDelegate
            .currentConfiguration
            .uri
            .path;
        if (_isManagedBackPath(latestPath)) {
          _handleManagedBack(latestPath);
        }
      },
      child: child,
    );
  }

  void _onDestinationSelected(int index) {
    HapticFeedback.lightImpact();
    final scaffold = _shellScaffoldKey.currentState;
    if (scaffold?.isDrawerOpen ?? false) {
      scaffold!.closeDrawer();
    }
    if (index != 0 && index != 1) return;

    if (index == 1) _ensureSettingsMounted();
    // Profile is a first-class route over the offstage Groups/Settings
    // PageView. Animating that hidden pager never changes the URL, and
    // `_commitMainPageRoute` ignores profile so offstage scroll-end cannot
    // hide chrome. User taps must go() and sync the pager so the destination
    // is visible after the route change.
    if (_isProfilePath(widget.location)) {
      if (_currentIndex != index) {
        setState(() => _currentIndex = index);
      }
      _syncMainPageToIndex(index);
      context.go(index == 1 ? RoutePaths.settings : RoutePaths.home);
      return;
    }
    _animateToMainPage(index);
  }

  void _animateToMainPage(int index) {
    if (!_mainPageController.hasClients) {
      context.go(index == 1 ? RoutePaths.settings : RoutePaths.home);
      return;
    }

    final page = _mainPageController.page ?? _currentIndex.toDouble();
    if ((page - index).abs() < 0.001) {
      if (_mobileActionTarget != null) {
        setState(() => _mobileActionTarget = null);
      }
      _onMainPageChanged(index);
      _commitMainPageRoute(index);
      return;
    }

    final tokens = SafaehTheme.of(context);
    final motion = safaehResolvedMotion(context, tokens.motion);
    if (motion == Duration.zero) {
      _mainPageController.jumpToPage(index);
      _onMainPageChanged(index);
      _commitMainPageRoute(index);
      return;
    }
    if (!LayoutBreakpoints.isTabletOrWider(context)) {
      setState(() => _mobileActionTarget = index);
    }
    _mainPageController.animateToPage(
      index,
      duration: motion,
      curve: tokens.enterCurve,
    );
  }

  void _syncMainPageToIndex(int index) {
    if (!_mainPageController.hasClients) return;
    final page = _mainPageController.page;
    if (page != null && (page - index).abs() < 0.001) return;
    _mainPageController.jumpToPage(index);
  }

  void _onMainPageChanged(int index) {
    if (!mounted) return;
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
    }
    if (index != 1 && _settingsSearchOpen) {
      _toggleSettingsSearch();
    }
  }

  void _trackMainPager(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.horizontal ||
        _mainPageController.positions.length != 1) {
      return;
    }
    final page = (_mainPageController.page ?? _currentIndex.toDouble()).round();
    final userDrag = switch (notification) {
      ScrollStartNotification(:final dragDetails) => dragDetails != null,
      ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
      _ => false,
    };
    if (_mobileActionTarget != null &&
        (userDrag || notification is ScrollEndNotification)) {
      setState(() => _mobileActionTarget = null);
      _onMainPageChanged(page);
    }
    if (notification is ScrollEndNotification) _commitMainPageRoute(page);
  }

  void _commitMainPageRoute(int index) {
    if (!mounted) return;
    final currentPath = GoRouter.of(context)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    // The offstage Groups/Settings PageView still emits scroll-end while
    // Account is showing. Do not rewrite the route or web chrome stays
    // hidden on `/profile` after Settings → Account → back.
    if (_isProfilePath(widget.location) ||
        (!_isHomePath(currentPath) && currentPath != RoutePaths.settings)) {
      return;
    }
    final alreadyOnDestination = index == 0
        ? _isHomePath(currentPath)
        : currentPath == RoutePaths.settings;
    if (alreadyOnDestination) return;
    context.go(index == 1 ? RoutePaths.settings : RoutePaths.home);
  }

  void _toggleSettingsSearch() {
    _settingsPageKey.currentState?.toggleSearch();
  }

  PreferredSizeWidget _buildMainAppBar() {
    final selectedIds = ref.watch(selectedGroupIdsProvider);
    final ordered = ref.watch(orderedGroupsForHomeProvider).value;
    final selectedGroups = ordered == null
        ? <Group>[]
        : ordered
              .where((group) => selectedIds.contains(group.id))
              .toList(growable: false);
    final sortCustom = ref.watch(homeListSortProvider) == 'custom';
    final selectionMode = selectedIds.isNotEmpty && !sortCustom;
    final showHomeSelection = selectionMode && _currentIndex == 0;
    final pinnedIdsRaw = ref.watch(homeListPinnedIdsProvider);
    final pinnedIds = pinnedIdsRaw
        .split(',')
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    final selectionAllPinned =
        selectedIds.isNotEmpty && selectedIds.every(pinnedIds.contains);
    final showExperimentThemes = ref.watch(showDebugMenuProvider);

    final homeTitle = selectionMode
        ? (selectedGroups.length == 1
              ? SafaehUserText(
                  selectedGroups.first.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : Text(
                  'selected_count'.tr(
                    namedArgs: {'count': selectedGroups.length.toString()},
                  ),
                  overflow: TextOverflow.ellipsis,
                ))
        : showExperimentThemes
        ? const ExperimentTitle()
        : Text(
            appNameTranslationKey.tr(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

    void clearSelection() {
      ref.read(selectedGroupIdsProvider.notifier).set({});
    }

    void updatePinnedSelection() {
      final settings = ref.read(hisabSettingsProvidersProvider);
      final ids = ref.read(selectedGroupIdsProvider);
      if (settings == null || ids.isEmpty) return;

      final list = ref
          .read(homeListPinnedIdsProvider)
          .split(',')
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toList();
      if (selectionAllPinned) {
        list.removeWhere(ids.contains);
      } else {
        for (final id in ids) {
          if (!list.contains(id)) list.add(id);
        }
      }
      ref
          .read(settings.provider(homeListPinnedIdsSettingDef).notifier)
          .set(list.join(','));
      Log.info(
        'Setting changed: ${homeListPinnedIdsSettingDef.key}=${list.length} items',
      );
      clearSelection();
    }

    Widget homeActions(BuildContext actionContext) {
      final actions = <Widget>[];
      if (selectionMode) {
        actions.add(
          IconButton(
            icon: const Icon(Icons.push_pin),
            onPressed: updatePinnedSelection,
            tooltip: selectionAllPinned ? 'unpin'.tr() : 'pin'.tr(),
          ),
        );
      } else {
        if (ShellAppBarLeading.syncInActions(actionContext)) {
          actions.add(const SyncStatusChip());
        }
        actions.add(
          Semantics(
            label: 'home_list_options'.tr(),
            button: true,
            child: IconButton(
              icon: const Icon(Icons.view_list),
              onPressed: () {
                clearSelection();
                HomePage.showListOptionsSheet(actionContext, ref);
              },
              tooltip: 'home_list_options'.tr(),
            ),
          ),
        );
        actions.add(
          Semantics(
            label: 'archived_groups'.tr(),
            button: true,
            child: IconButton(
              icon: const Icon(Icons.archive_outlined),
              onPressed: () {
                clearSelection();
                actionContext.push(RoutePaths.archivedGroups);
              },
              tooltip: 'archived_groups'.tr(),
            ),
          ),
        );
      }
      return Row(mainAxisSize: MainAxisSize.min, children: actions);
    }

    Widget settingsActions(BuildContext actionContext) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ShellAppBarLeading.syncInActions(actionContext))
            const SyncStatusChip(),
          SafaehSettingsSearchButton(
            isOpen: _settingsSearchOpen,
            onPressed: _toggleSettingsSearch,
            hintText: 'search'.tr(),
          ),
        ],
      );
    }

    // Match Janan: equal leading/trailing slots keep the title on the
    // physical center line while actions morph.
    final chromeSlotWidth = ShellAppBarLeading.syncInActions(context)
        ? kToolbarHeight * 3
        : kToolbarHeight * 2;
    final leadingChild = showHomeSelection
        ? IconButton(
            icon: const Icon(Icons.close),
            onPressed: clearSelection,
            tooltip: 'cancel'.tr(),
          )
        : const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShellAppBarLeading(fallback: SyncStatusChip()),
              AppUpdateAppBarButton(),
            ],
          );

    return _ShellMorphingAppBar(
      controller: _mainPageController,
      initialPage: _currentIndex,
      titles: [homeTitle, Text('settings'.tr())],
      leading: SizedBox(
        width: chromeSlotWidth,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: leadingChild,
        ),
      ),
      leadingWidth: chromeSlotWidth,
      actionSlotWidth: chromeSlotWidth,
      actionsBuilder: (actionContext, page) => Stack(
        fit: StackFit.expand,
        alignment: AlignmentDirectional.center,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SafaehMorphingAppBarAction(
              page: page,
              targetPage: 0,
              child: homeActions(actionContext),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SafaehMorphingAppBarAction(
              page: page,
              targetPage: 1,
              child: settingsActions(actionContext),
            ),
          ),
        ],
      ),
    );
  }

  void _onProfileSelected() {
    HapticFeedback.lightImpact();
    final scaffold = _shellScaffoldKey.currentState;
    if (scaffold?.isDrawerOpen ?? false) {
      scaffold!.closeDrawer();
    }
    // Account is a first-class shell route, not the Settings tab.
    context.go(RoutePaths.profile);
  }

  void _syncReservedWidth({required bool showNavBar, required bool isDesktop}) {
    final next = (showNavBar && isDesktop)
        ? (_desktopNavCollapsed
              ? LayoutBreakpoints.shellNavWidthCompact
              : LayoutBreakpoints.shellNavWidth)
        : 0.0;
    if (ShellNavLayout.reservedWidth.value != next) {
      // Defer notify so we don't setState during build of dependents.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ShellNavLayout.reservedWidth.value != next) {
          ShellNavLayout.reservedWidth.value = next;
        }
      });
    }
  }

  Widget _buildContentStack({required bool showNavBar}) {
    return Stack(
      children: [
        _buildMainContent(),
        const Positioned(top: 0, left: 0, right: 0, child: ConnectionBanner()),
        if (showNavBar && _currentIndex == 0)
          Positioned(
            left: 16,
            right: 16,
            bottom: LayoutBreakpoints.isTabletOrWider(context) ? 24 : 120,
            child: const PwaInstallBanner(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    context.locale;

    final showNavBar = _shouldShowNavBar();
    final showShellAppBar = _shouldShowShellAppBar();
    final isDesktop = LayoutBreakpoints.isDesktopOrWider(context);
    final isMid = LayoutBreakpoints.isMidBand(context);
    final useWideShell = showNavBar && (isDesktop || isMid);

    _syncReservedWidth(showNavBar: showNavBar, isDesktop: isDesktop);

    if (useWideShell) {
      ShellNavLayout.mobileBottomNavVisible = false;
      // - mid → temporary Scaffold.drawer (Material slide)
      // - desktop → clipping rail that stays up; collapse = icons-only
      final shellBody = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isDesktop)
            AppSidenav(
              selectedIndex: _chromeSelectedIndex,
              onDestinationSelected: _onDestinationSelected,
              onProfileSelected: _onProfileSelected,
              collapsed: _desktopNavCollapsed,
              onToggleCompact: _toggleDesktopNavCollapsed,
            ),
          Expanded(
            child: ShellDrawerScope(
              // Keep callback identity stable so opening the drawer does not
              // notify and rebuild every page that reads ShellDrawerScope.
              openDrawer: _openShellDrawer,
              closeDrawer: _closeShellDrawer,
              showMenuButton: isMid,
              menuButtonFocusNode: _menuButtonFocusNode,
              child: Scaffold(
                key: _shellScaffoldKey,
                onDrawerChanged: (opened) {
                  if (!opened &&
                      isMid &&
                      _menuButtonFocusNode.canRequestFocus) {
                    _menuButtonFocusNode.requestFocus();
                  }
                },
                drawer: isMid ? _buildTemporaryDrawer() : null,
                appBar: showShellAppBar ? _buildMainAppBar() : null,
                body: _buildContentStack(showNavBar: showNavBar),
              ),
            ),
          ),
        ],
      );
      return _wrapWithBackHandler(shellBody);
    }

    // Mobile (or shell routes without nav chrome).
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showMobileNavBar = showNavBar && !keyboardVisible;
    ShellNavLayout.mobileBottomNavVisible = showMobileNavBar;
    final scaffold = Scaffold(
      // The shell chrome must not ride up with the IME. The mobile nav is
      // hidden while the keyboard is visible; page-level scaffolds still
      // receive the insets and can resize their editing content normally.
      resizeToAvoidBottomInset: false,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButtonLocation: SafaehBottomNavAwareFabLocation(
        base: FloatingActionButtonLocation.endFloat,
        bottomInset: showMobileNavBar
            ? ShellNavLayout.mobileBottomNavOverlayClearance
            : 0,
      ),
      floatingActionButton: showShellAppBar
          ? HomeFloatingActions(
              visible: (_mobileActionTarget ?? _currentIndex) == 0,
            )
          : null,
      appBar: showShellAppBar ? _buildMainAppBar() : null,
      body: Stack(
        children: [
          // The nav is an overlay. Let page content continue underneath it;
          // the Home and Settings lists add their own trailing clearance so
          // the final row can still be scrolled above the transparent bar.
          _buildMainContent(),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ConnectionBanner(),
          ),
          if (showMobileNavBar && _currentIndex == 0)
            const Positioned(
              left: 16,
              right: 16,
              bottom: 120,
              child: PwaInstallBanner(),
            ),
          if (showMobileNavBar)
            Positioned(
              left: 0,
              right: 0,
              bottom: 85,
              child: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  final theme = Theme.of(context);
                  return Text(
                    'v${snapshot.data!.version}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.15,
                      ),
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                    ),
                  );
                },
              ),
            ),
          if (showMobileNavBar)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: FloatingNavBar(
                selectedIndex: _chromeSelectedIndex,
                onDestinationSelected: _onDestinationSelected,
                destinations: [
                  FloatingNavDestination(
                    icon: Icons.group_outlined,
                    selectedIcon: Icons.group,
                    label: 'groups'.tr(),
                  ),
                  FloatingNavDestination(
                    icon: Icons.settings_outlined,
                    selectedIcon: Icons.settings,
                    label: 'settings'.tr(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return _wrapWithBackHandler(
      SafaehBottomNavScope(
        visible: showNavBar,
        hideWhenKeyboardVisible: true,
        child: scaffold,
      ),
    );
  }

  Widget _buildMainContent() {
    final isMainPage =
        _isHomePath(widget.location) || widget.location == RoutePaths.settings;

    _ensureSettingsMounted();
    final localeTag = Localizations.localeOf(context).toString();
    final tabView = PageView(
      key: const ValueKey<String>('shell_main_page_view'),
      controller: _mainPageController,
      onPageChanged: _onMainPageChanged,
      children: [
        _KeepAliveShellPage(
          key: ValueKey<String>('shell-page-home-$localeTag'),
          child: _homePage,
        ),
        _KeepAliveShellPage(
          key: ValueKey<String>('shell-page-settings-$localeTag'),
          child: _settingsPage!,
        ),
      ],
    );
    final routedTabView = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _trackMainPager(notification);
        return false;
      },
      child: tabView,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(offstage: !isMainPage, child: routedTabView),
        if (!isMainPage) widget.child,
      ],
    );
  }
}

/// Keeps the Safaeh app bar mounted while shell tabs move.
/// [page] is listened to locally so a swipe or crossfade only rebuilds the
/// app bar, not the entire shell.
class _ShellMorphingAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _ShellMorphingAppBar({
    required this.controller,
    required this.initialPage,
    required this.titles,
    required this.leading,
    required this.leadingWidth,
    required this.actionSlotWidth,
    required this.actionsBuilder,
  });

  final PageController controller;
  final int initialPage;
  final List<Widget> titles;
  final Widget leading;
  final double leadingWidth;
  final double actionSlotWidth;
  final Widget Function(BuildContext context, double page) actionsBuilder;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final currentPage = controller.hasClients
            ? (controller.page ?? initialPage.toDouble())
            : initialPage.toDouble();
        return SafaehMorphingAppBar(
          page: currentPage,
          titles: titles,
          leading: leading,
          leadingWidth: leadingWidth,
          actionsBuilder: actionsBuilder,
          actionSlotWidth: actionSlotWidth,
        );
      },
    );
  }
}

class _KeepAliveShellPage extends StatefulWidget {
  const _KeepAliveShellPage({super.key, required this.child});

  final Widget child;

  @override
  State<_KeepAliveShellPage> createState() => _KeepAliveShellPageState();
}

class _KeepAliveShellPageState extends State<_KeepAliveShellPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
