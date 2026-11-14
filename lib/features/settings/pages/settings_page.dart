import 'dart:async';

import 'package:currency_picker/currency_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_settings_framework/flutter_settings_framework.dart';
import 'package:flutter_settings_framework/safaeh.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:feedback/feedback.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/build_env.dart';
import '../../../core/log_web.dart';
import '../../../core/constants/app_config.dart';
import '../../../core/layout/responsive_sheet.dart';

import 'package:hisab_backend/hisab_backend.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/shell_nav_layout.dart';
import '../../../core/platform/network_image_decode.dart';
import '../../../core/receipt/receipt_scan_capability.dart';
import '../../../core/update/app_update_models.dart';
import '../../../core/update/app_update_providers.dart';
import '../../../core/update/app_update_sheet.dart';
import '../../../core/services/delete_my_data_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/utils/currency_helpers.dart';

import 'package:hisab/core/settings/initial_language.dart';
import 'package:hisab/core/settings/settings_definitions.dart';
import 'package:hisab/core/settings/providers/settings_framework_providers.dart';

import '../backup_ui.dart';
import '../backup_wipe.dart';
import '../feedback_handler.dart';
import '../widgets/logs_viewer_dialog.dart';
import '../widgets/theme_color_picker_sheet.dart';
import '../../../core/theme/flex_theme_builder.dart'
    show flexSchemeOptionIds, primaryColorForSchemeId;
import '../account_mode_actions.dart';
import '../widgets/apply_setting.dart';
import '../widgets/setting_tile_helper.dart';
import '../../transaction_scanner/providers/scanner_providers.dart';
import '../../transaction_scanner/services/notification_bridge.dart';
import '../../billing/widgets/billing_plus_card.dart';
import '../sections/settings_functional_section.dart';
import '../sections/settings_privacy_section.dart';
import '../sections/settings_advanced_section.dart';
import '../sections/settings_data_backup_section.dart';
import '../sections/settings_receipt_ai_section.dart';
import '../../../core/widgets/page_section_index.dart';
import '../../../core/widgets/participant_avatar.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/currency_picker_list.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/shell_menu_button.dart';
import '../../../core/widgets/sync_status_icon.dart';
import '../../../core/widgets/toast.dart';
import '../../../domain/domain.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({
    super.key,
    this.embedded = false,
    this.onSearchStateChanged,
  });

  final bool embedded;
  final ValueChanged<bool>? onSearchStateChanged;

  @override
  ConsumerState<SettingsPage> createState() => SettingsPageState();
}

class SettingsPageState extends ConsumerState<SettingsPage> {
  final Map<String, bool> _sectionExpanded = {};
  final _scrollController = ScrollController();
  final _anchors = SettingAnchorRegistry();
  final Map<String, GlobalKey> _sectionKeys = {
    'account': GlobalKey(),
    'appearance': GlobalKey(),
    'functional': GlobalKey(),
    'data_backup': GlobalKey(),
    'automations': GlobalKey(),
    'privacy': GlobalKey(),
    'advanced': GlobalKey(),
    'about': GlobalKey(),
  };
  final Map<String, double> _sectionOffsets = {};
  final ValueNotifier<String?> _activeSectionId = ValueNotifier(null);
  bool _programmaticScroll = false;
  int _scrollGeneration = 0;
  bool _searchExpanded = false;

  static const List<Locale> _supportedLocales = [Locale('en'), Locale('ar')];

  static String _localeDisplayName(Locale locale) {
    switch (locale.languageCode) {
      case 'ar':
        return 'language_name_ar'.tr();
      case 'en':
      default:
        return 'language_name_en'.tr();
    }
  }

  String? _consumedFocusKey;
  RouterDelegate<Object>? _routerDelegate;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final delegate = GoRouter.maybeOf(context)?.routerDelegate;
    if (delegate != _routerDelegate) {
      _routerDelegate?.removeListener(_consumeSettingsFocusQuery);
      _routerDelegate = delegate;
      _routerDelegate?.addListener(_consumeSettingsFocusQuery);
    }
    _consumeSettingsFocusQuery();
  }

  @override
  void dispose() {
    _routerDelegate?.removeListener(_consumeSettingsFocusQuery);
    _scrollController.dispose();
    _activeSectionId.dispose();
    _anchors.dispose();
    super.dispose();
  }

  bool _isSettingsPath(String path) {
    return path == RoutePaths.settings ||
        path.startsWith('${RoutePaths.settings}/');
  }

  void _openSearch() {
    if (_searchExpanded) return;
    setState(() => _searchExpanded = true);
    widget.onSearchStateChanged?.call(true);
  }

  void _closeSearch() {
    if (!_searchExpanded) return;
    setState(() => _searchExpanded = false);
    widget.onSearchStateChanged?.call(false);
  }

  /// Toggles the shell-owned settings search trigger.
  void toggleSearch() {
    if (_searchExpanded) {
      _closeSearch();
    } else {
      _openSearch();
    }
  }

  bool _isExpanded(SettingSection section) {
    return _sectionExpanded[section.key] ?? section.initiallyExpanded;
  }

  void _onExpansionChanged(String key, bool expanded) {
    setState(() => _sectionExpanded[key] = expanded);
  }

  List<PageSectionIndexEntry> _indexEntries({
    required bool showReceiptAi,
    required bool showScanner,
  }) {
    final sections = <SettingSection>[
      accountSection,
      appearanceSection,
      functionalSection,
      dataBackupSection,
      if (showReceiptAi || showScanner) automationsSection,
      privacySection,
      advancedSection,
      aboutSection,
    ];
    return [
      for (final section in sections)
        PageSectionIndexEntry(
          id: section.key,
          labelKey: section.titleKey,
          key: _sectionKeys[section.key]!,
          icon: section.icon,
        ),
    ];
  }

  void _rememberSectionOffset(String id, GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null || !_scrollController.hasClients) return;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final scrollable = Scrollable.maybeOf(ctx);
    if (scrollable == null) return;
    final scrollBox = scrollable.context.findRenderObject();
    if (scrollBox is! RenderBox) return;
    final local = box.localToGlobal(Offset.zero, ancestor: scrollBox);
    _sectionOffsets[id] = (local.dy + scrollable.position.pixels).clamp(
      0.0,
      double.infinity,
    );
  }

  void _captureVisibleOffsets(List<PageSectionIndexEntry> entries) {
    for (final entry in entries) {
      _rememberSectionOffset(entry.id, entry.key);
    }
  }

  String? _activeSectionForScroll(
    List<PageSectionIndexEntry> entries,
    ScrollMetrics metrics,
  ) {
    if (entries.isEmpty) return null;
    if (metrics.extentBefore <= 1) return entries.first.id;
    if (metrics.extentAfter <= 1) return entries.last.id;

    final scrollProgress = metrics.maxScrollExtent <= 0
        ? 0.0
        : (metrics.pixels / metrics.maxScrollExtent).clamp(0.0, 1.0).toDouble();
    final activationTravel = (metrics.viewportDimension - 128)
        .clamp(0.0, double.infinity)
        .toDouble();
    final readingPosition =
        metrics.pixels + 96 + activationTravel * scrollProgress;
    String? active;
    var closestDistance = double.infinity;
    for (final entry in entries) {
      final offset = _sectionOffsets[entry.id];
      if (offset == null) continue;
      final distance = (offset - readingPosition).abs();
      if (distance < closestDistance) {
        closestDistance = distance;
        active = entry.id;
      }
    }
    return active;
  }

  Future<void> _jumpToSection(PageSectionIndexEntry entry) async {
    final token = ++_scrollGeneration;
    final section = _sectionByKey(entry.id);
    final wasCollapsed =
        section != null &&
        !(_sectionExpanded[entry.id] ?? section.initiallyExpanded);

    _activeSectionId.value = entry.id;
    setState(() {
      _programmaticScroll = true;
      _sectionExpanded[entry.id] = true;
    });

    // Let CardSettingsSection AnimatedSize (~200ms) finish before measuring.
    if (wasCollapsed) {
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || token != _scrollGeneration) return;

    _rememberSectionOffset(entry.id, entry.key);
    final known = entry.id == 'account' ? 0.0 : _sectionOffsets[entry.id];
    await scrollToPageSection(
      entry.key,
      controller: _scrollController,
      knownOffset: known,
    );
    if (!mounted || token != _scrollGeneration) return;

    _captureVisibleOffsets(
      _indexEntries(
        showReceiptAi: ReceiptScanCapability.showReceiptAiSettings,
        showScanner: scannerAvailable,
      ),
    );
    // Hold scroll-spy until ensureVisible settles so the index doesn't flash.
    await Future<void>.delayed(const Duration(milliseconds: 320));
    if (mounted && token == _scrollGeneration) {
      _activeSectionId.value = entry.id;
      _programmaticScroll = false;
    }
  }

  SettingSection? _sectionByKey(String key) {
    for (final s in allSections) {
      if (s.key == key) return s;
    }
    return null;
  }

  bool _onScroll(
    ScrollNotification notification,
    List<PageSectionIndexEntry> entries,
  ) {
    if (notification.depth != 0) return false;
    if (notification is ScrollUpdateNotification ||
        notification is ScrollEndNotification) {
      _captureVisibleOffsets(entries);
    }
    if (_programmaticScroll) return false;
    if (notification is! ScrollUpdateNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }
    final next = _activeSectionForScroll(entries, notification.metrics);
    if (next != null && next != _activeSectionId.value) {
      _activeSectionId.value = next;
    }
    return false;
  }

  /// Settings that are searchable but live inside sheets/hubs: jump to the
  /// nearest on-page tile instead of a missing anchor.
  static const _searchJumpAliases = <String, String>{
    'theme_color': 'theme_scheme',
    'scanner_location_enabled': 'scanner_enabled',
    'scanner_notify_on_capture': 'action_scanner_hub',
    'scanner_categorize_enabled': 'action_scanner_hub',
    'scanner_default_group_id': 'action_scanner_hub',
    'scanner_setup_completed': 'action_scanner_hub',
    'gemini_api_key': 'ai_external_enabled',
    'openai_api_key': 'ai_external_enabled',
    'receipt_ai_api_key': 'ai_external_enabled',
    'receipt_ai_provider': 'ai_external_enabled',
    'receipt_ai_endpoint': 'ai_external_enabled',
    'receipt_ai_model': 'ai_external_enabled',
  };

  bool _includeSearchResult(SearchResult result) {
    final section = result.setting.section;
    if (section == null || !settingsPageSectionKeys.contains(section)) {
      return false;
    }
    if (section == 'home_list') return false;
    if (section == 'automations' &&
        !ReceiptScanCapability.showReceiptAiSettings &&
        !scannerAvailable) {
      return false;
    }
    if (result.setting.key == scannerAiModeSettingDef.key &&
        !scannerAvailable) {
      return false;
    }
    return true;
  }

  void _consumeSettingsFocusQuery() {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final uri = router.routerDelegate.currentConfiguration.uri;
    if (!_isSettingsPath(uri.path)) {
      if (_searchExpanded) _closeSearch();
      return;
    }
    final focus = uri.queryParameters[RoutePaths.settingsFocusParam];
    if (focus == null || focus.isEmpty) {
      _consumedFocusKey = null;
      return;
    }
    if (focus == _consumedFocusKey) return;
    _consumedFocusKey = focus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = GoRouter.maybeOf(context)
          ?.routerDelegate
          .currentConfiguration
          .uri;
      if (current?.queryParameters[RoutePaths.settingsFocusParam] == focus) {
        context.go(RoutePaths.settings);
      }
      unawaited(_jumpToSetting(focus));
    });
  }

  Future<void> _onSearchResultSelected(SearchResult result) {
    return _jumpToSetting(result.setting.key);
  }

  Future<void> _jumpToSetting(String settingKey) async {
    final registry = ref.read(hisabSettingsProvidersProvider)?.registry;
    SettingDefinition? setting;
    if (registry != null) {
      for (final candidate in registry.settings) {
        if (candidate.key == settingKey) {
          setting = candidate;
          break;
        }
      }
    }
    final sectionKey = setting?.section;
    final jumpKey = _searchJumpAliases[settingKey] ?? settingKey;
    final token = ++_scrollGeneration;
    if (sectionKey != null) {
      _activeSectionId.value = sectionKey;
    }
    setState(() {
      _searchExpanded = false;
      _programmaticScroll = true;
      if (sectionKey != null) {
        _sectionExpanded[sectionKey] = true;
      }
    });

    await Future<void>.delayed(const Duration(milliseconds: 220));
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || token != _scrollGeneration) return;

    if (sectionKey != null) {
      final sectionGlobalKey = _sectionKeys[sectionKey];
      if (sectionGlobalKey != null) {
        _rememberSectionOffset(sectionKey, sectionGlobalKey);
      }
    }
    final sectionOffset = sectionKey != null
        ? _sectionOffsets[sectionKey]
        : null;

    // Prefer section scroll first so the tile is built, then highlight.
    if (sectionKey != null) {
      final sectionGlobalKey = _sectionKeys[sectionKey];
      if (sectionGlobalKey != null) {
        await scrollToPageSection(
          sectionGlobalKey,
          controller: _scrollController,
          knownOffset: sectionOffset,
        );
      }
    }
    if (!mounted || token != _scrollGeneration) return;

    await _anchors.scrollTo(
      jumpKey,
      controller: _scrollController,
      knownOffset: sectionOffset,
    );
    if (_anchors.keyFor(jumpKey).currentContext == null) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted || token != _scrollGeneration) return;
      await _anchors.scrollTo(
        jumpKey,
        controller: _scrollController,
        knownOffset: sectionOffset,
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 320));
    if (mounted && token == _scrollGeneration) {
      _programmaticScroll = false;
    }
  }

  bool _canShowSideIndex(BuildContext context, double contentAreaWidth) {
    return safaehCanShowAside(context, contentAreaWidth);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when language changes so section titles (and search copy) refresh.
    // Index labels depend on locale inside [PageSectionIndex] itself.
    context.locale;
    final settings = ref.watch(hisabSettingsProvidersProvider);

    if (settings == null) {
      return LayoutBuilder(
        builder: (context, layoutConstraints) {
          return Scaffold(
            primary: !widget.embedded,
            appBar: widget.embedded
                ? null
                : SafaehContentAlignedAppBar.forContentArea(
                    context,
                    contentAreaWidth: layoutConstraints.maxWidth,
                    leadingWidth: ShellAppBarLeading.widthFor(context),
                    leading: const ShellAppBarLeading(
                      fallback: SyncStatusChip(),
                    ),
                    title: Text('settings'.tr()),
                    actions: [
                      if (ShellAppBarLeading.syncInActions(context))
                        const SyncStatusChip(),
                    ],
                  ),
            body: Center(child: Text('settings_unavailable'.tr())),
          );
        },
      );
    }

    final showReceiptAi = ReceiptScanCapability.showReceiptAiSettings;
    final showScanner = scannerAvailable;
    final entries = _indexEntries(
      showReceiptAi: showReceiptAi,
      showScanner: showScanner,
    );
    return LayoutBuilder(
      builder: (context, layoutConstraints) {
        final showSideIndex =
            !_searchExpanded &&
            _canShowSideIndex(context, layoutConstraints.maxWidth);
        return Scaffold(
          primary: !widget.embedded,
          appBar: widget.embedded
              ? null
              : SafaehContentAlignedAppBar.forContentArea(
                  context,
                  contentAreaWidth: layoutConstraints.maxWidth,
                  leadingWidth: ShellAppBarLeading.widthFor(context),
                  leading: const ShellAppBarLeading(fallback: SyncStatusChip()),
                  title: Text('settings'.tr()),
                  actions: [
                    if (ShellAppBarLeading.syncInActions(context))
                      const SyncStatusChip(),
                    SafaehSettingsSearchButton(
                      isOpen: _searchExpanded,
                      onPressed: _searchExpanded ? _closeSearch : _openSearch,
                      hintText: 'search'.tr(),
                    ),
                  ],
                ),
          body: SafaehContentBand(
            railAware: true,
            aside: showSideIndex
                ? ValueListenableBuilder<String?>(
                    valueListenable: _activeSectionId,
                    builder: (context, activeId, _) => PageSectionIndex(
                      entries: entries,
                      activeId: entries.any((entry) => entry.id == activeId)
                          ? activeId
                          : entries.firstOrNull?.id,
                      onSelect: _jumpToSection,
                    ),
                  )
                : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          NotificationListener<ScrollNotification>(
                            onNotification: (n) => _onScroll(n, entries),
                            child: ListView(
                              key: const PageStorageKey<String>(
                                'settings_list',
                              ),
                              controller: _scrollController,
                              // Keep section cards mounted so index jumps don't
                              // need multi-step probes.
                              cacheExtent: 2400,
                              padding: EdgeInsets.only(
                                bottom:
                                    (showSideIndex ? 32 : 88) +
                                    ShellNavLayout.bottomNavListInset(context),
                              ),
                              children: _buildBrowseChildren(
                                context,
                                ref,
                                settings,
                                showReceiptAi: showReceiptAi,
                                showScanner: showScanner,
                              ),
                            ),
                          ),
                          if (!_searchExpanded && !showSideIndex)
                            ValueListenableBuilder<String?>(
                              valueListenable: _activeSectionId,
                              builder: (context, activeId, _) =>
                                  PageSectionIndexOverlay(
                                    entries: entries,
                                    activeId:
                                        entries.any(
                                          (entry) => entry.id == activeId,
                                        )
                                        ? activeId
                                        : entries.firstOrNull?.id,
                                    onSelect: _jumpToSection,
                                  ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                SafaehSettingsSearchOverlay(
                  isOpen: _searchExpanded,
                  onClose: _closeSearch,
                  searchIndex: settings.searchIndex,
                  onQueryChanged: (_) {},
                  resultFilter: _includeSearchResult,
                  sectionTitleBuilder: (sectionKey) =>
                      settings.registry.getSection(sectionKey)?.titleKey.tr() ??
                      sectionKey,
                  settingTitleBuilder: (setting) => setting.titleKey.tr(),
                  settingSubtitleBuilder: (setting) =>
                      setting.subtitleKey?.tr(),
                  emptyMessageBuilder: (query) =>
                      'settings_search_empty'.tr(namedArgs: {'query': query}),
                  onResultSelected: _onSearchResultSelected,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildBrowseChildren(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings, {
    required bool showReceiptAi,
    required bool showScanner,
  }) {
    return [
      _buildAccountSection(context, ref, settings),
      _buildSection(context, ref, settings, appearanceSection, [
        _anchors.wrap(
          languageSettingDef.key,
          _languageTile(context, ref, settings),
        ),
        _anchors.wrap(
          themeModeSettingDef.key,
          _themeModeTile(context, ref, settings),
        ),
        _anchors.wrap(
          themeSchemeSettingDef.key,
          _themeSchemeTile(context, ref, settings),
        ),
        buildBoolSettingTile(
          ref,
          settings,
          subtleAccentsSettingDef,
          anchors: _anchors,
        ),
        buildBoolSettingTile(
          ref,
          settings,
          extraAnimationsEnabledSettingDef,
          anchors: _anchors,
        ),
        _anchors.wrap(
          fontSizeScaleSettingDef.key,
          _fontSizeTile(context, ref, settings),
        ),
        _anchors.wrap(
          favoriteCurrenciesSettingDef.key,
          _favoriteCurrenciesTile(context, ref, settings),
        ),
        _anchors.wrap(
          displayCurrencySettingDef.key,
          _displayCurrencyTile(context, ref, settings),
        ),
        buildBoolSettingTile(
          ref,
          settings,
          use24HourFormatSettingDef,
          anchors: _anchors,
        ),
      ]),
      _buildSection(
        context,
        ref,
        settings,
        functionalSection,
        buildFunctionalSectionTiles(context, ref, settings, anchors: _anchors),
      ),
      _buildSection(
        context,
        ref,
        settings,
        dataBackupSection,
        buildDataBackupSectionTiles(
          context,
          ref,
          settings,
          localOnlyTile: _anchors.wrap(
            localOnlySettingDef.key,
            _buildLocalOnlyTile(context, ref, settings),
          ),
          onExport: () => runBackupExportFlow(context, ref),
          onImport: () => runBackupImportFlow(context, ref),
          anchors: _anchors,
        ),
      ),
      if (showReceiptAi || showScanner)
        _buildSection(context, ref, settings, automationsSection, [
          if (showReceiptAi) ...[
            _automationSubsectionHeader(context, 'automations_receipts'),
            ...buildReceiptAutomationSectionTiles(
              context,
              ref,
              settings,
              anchors: _anchors,
            ),
          ],
          if (showScanner) ...[
            _automationSubsectionHeader(context, 'automations_transactions'),
            ..._buildScannerSectionTiles(context, ref, settings),
          ],
          _automationSubsectionHeader(context, 'automations_ai'),
          ...buildAiSectionTiles(
            context,
            ref,
            settings,
            showScannerAi: showScanner,
            anchors: _anchors,
          ),
        ]),
      _buildSection(
        context,
        ref,
        settings,
        privacySection,
        buildPrivacySectionTiles(context, ref, settings, anchors: _anchors),
      ),
      _buildSection(
        context,
        ref,
        settings,
        advancedSection,
        buildAdvancedSectionTiles(
          context,
          ref,
          settings,
          onReturnToOnboarding: () =>
              _resetToOnboarding(context, ref, settings),
          onViewLogs: () => _showLogsDialog(context),
          onResetAllSettings: () => _resetAllSettings(context, ref, settings),
          onDeleteLocalData: () => _showDeleteLocalData(context, ref),
          onDeleteCloudData: () => _showDeleteCloudData(context, ref),
          supabaseAvailable: cloudAvailable,
          isSignedIn: ref.watch(currentUserProvider) != null,
          anchors: _anchors,
        ),
      ),
      _buildAboutSection(context, ref, settings),
    ];
  }

  Widget _automationSubsectionHeader(BuildContext context, String labelKey) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
      child: SafaehSectionHeader(label: labelKey.tr()),
    );
  }

  Widget _buildAccountSection(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final profile = ref.watch(authUserProfileProvider).asData?.value;
    final colorScheme = Theme.of(context).colorScheme;
    final displayName = profile?.name ?? profile?.email ?? 'profile'.tr();

    final user = ref.watch(currentUserProvider);
    final isGuest = user?.isDeviceGuest ?? false;
    return _buildSection(context, ref, settings, accountSection, [
      if (cloudAvailable && user != null && !isGuest) const BillingPlusCard(),
      _anchors.wrap(
        actionOpenProfileSettingDef.key,
        ListTile(
          leading: profile != null
              ? ParticipantAvatar(
                  name: displayName,
                  avatarId: profile.avatarId,
                  initials: AccountModeActions.initials(
                    profile.name,
                    profile.email,
                  ),
                  backgroundColor: colorScheme.primaryContainer,
                  foregroundColor: colorScheme.onPrimaryContainer,
                )
              : SafaehGlyphAvatar(
                  icon: Icons.person_outline,
                  backgroundColor: colorScheme.primaryContainer,
                  foregroundColor: colorScheme.onPrimaryContainer,
                ),
          title: Text('profile'.tr()),
          subtitle: Text(
            isGuest
                ? 'account_on_this_device'.tr()
                : 'profile_settings_link_subtitle'.tr(),
          ),
          trailing: settingsChevronEnd(context),
          onTap: () => context.push(RoutePaths.profile),
        ),
      ),
    ]);
  }

  Widget _buildSection(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
    SettingSection section,
    List<Widget> children,
  ) {
    final isExpanded = _isExpanded(section);
    final title = section.titleKey.tr();
    final icon = section.icon ?? Icons.settings;
    final sectionKey = _sectionKeys[section.key];
    final card = CardSettingsSection(
      title: title,
      icon: icon,
      sectionId: section.key,
      isExpanded: isExpanded,
      onExpansionChanged: (expanded) =>
          _onExpansionChanged(section.key, expanded),
      isLandscape: false,
      children: children,
    );
    if (sectionKey == null) return card;
    return KeyedSubtree(key: sectionKey, child: card);
  }

  static Future<void> _resetToOnboarding(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    final confirmed = await showConfirmSheet(
      context,
      title: 'return_to_onboarding'.tr(),
      content: 'return_to_onboarding_confirm'.tr(),
      confirmLabel: 'return_to_onboarding'.tr(),
      centerInFullViewport: false,
    );
    if (confirmed == true && context.mounted) {
      ref
          .read(settings.provider(onboardingCompletedSettingDef).notifier)
          .set(false);
      Log.info('Setting changed: ${onboardingCompletedSettingDef.key}=false');
      if (context.mounted) {
        context.go(RoutePaths.onboarding);
      }
    }
  }

  static Future<void> _resetAllSettings(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) async {
    final confirmed = await showConfirmSheet(
      context,
      title: 'reset_all_settings'.tr(),
      content: 'reset_all_settings_confirm'.tr(),
      confirmLabel: 'reset_all_settings'.tr(),
      isDestructive: true,
      centerInFullViewport: false,
    );
    if (confirmed != true || !context.mounted) return;
    await settings.controller.resetAll();
    // Language has no stored value after reset — follow the device again.
    await seedLanguageFromPlatformIfUnset(settings.controller);
    Log.info('Setting changed: reset_all');
    if (!context.mounted) return;
    // _LocaleSync handles locale sync automatically via languageProvider
    context.showSuccess('reset_all_settings_done'.tr());
  }

  static Future<void> _showDeleteLocalData(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final counts = await _getLocalDataCounts(ref);
    if (!context.mounted) return;
    final summary = 'delete_local_data_summary'.tr(
      namedArgs: {
        'groups': '${counts.groups}',
        'participants': '${counts.participants}',
        'expenses': '${counts.expenses}',
      },
    );
    final confirmed = await showTimedConfirmSheet(
      context,
      title: 'delete_local_data'.tr(),
      content: summary,
      confirmLabel: 'delete_local_data_confirm_label'.tr(),
      isDestructive: true,
      centerInFullViewport: false,
    );
    if (confirmed == true && context.mounted) {
      try {
        final db = ref.read(powerSyncDatabaseProvider);
        await wipeLocalDataTables(db);
        final settings = ref.read(hisabSettingsProvidersProvider);
        if (settings != null) {
          await ref
              .read(settings.provider(homeListCustomOrderSettingDef).notifier)
              .set('');
          await ref
              .read(settings.provider(homeListPinnedIdsSettingDef).notifier)
              .set('');
        }
        Log.info('Local data deleted');
        if (context.mounted) {
          if (settings != null) {
            ref
                .read(settings.provider(onboardingCompletedSettingDef).notifier)
                .set(false);
            Log.info(
              'Setting changed: ${onboardingCompletedSettingDef.key}=false',
            );
          }
          context.showSuccess('delete_local_data_done'.tr());
          context.go(RoutePaths.onboarding);
        }
      } catch (e, st) {
        Log.warning('Delete local data failed', error: e, stackTrace: st);
        if (context.mounted) {
          context.showError('delete_local_data_failed'.tr());
        }
      }
    }
  }

  static Future<
    ({
      int groups,
      int participants,
      int expenses,
      int expenseTags,
      int groupInvites,
    })
  >
  _getLocalDataCounts(WidgetRef ref) async {
    final db = ref.read(powerSyncDatabaseProvider);
    final groupRows = await db.getAll('SELECT COUNT(*) as cnt FROM groups');
    final participantRows = await db.getAll(
      'SELECT COUNT(*) as cnt FROM participants',
    );
    final expenseRows = await db.getAll('SELECT COUNT(*) as cnt FROM expenses');
    final tagRows = await db.getAll('SELECT COUNT(*) as cnt FROM expense_tags');
    final inviteRows = await db.getAll(
      'SELECT COUNT(*) as cnt FROM group_invites',
    );
    int fromFirst(List<dynamic> rows) {
      if (rows.isEmpty) return 0;
      final r = rows.first;
      if (r is Map) {
        final v = r['cnt'];
        if (v == null) return 0;
        if (v is int) return v;
        if (v is num) return v.toInt();
        return int.tryParse(v.toString()) ?? 0;
      }
      return 0;
    }

    return (
      groups: fromFirst(groupRows),
      participants: fromFirst(participantRows),
      expenses: fromFirst(expenseRows),
      expenseTags: fromFirst(tagRows),
      groupInvites: fromFirst(inviteRows),
    );
  }

  static Future<void> _showDeleteCloudData(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      final preview = await ref
          .read(deleteMyDataServiceProvider)
          .getDeleteMyDataPreview();
      if (!context.mounted) return;
      final result = await showResponsiveSheet<bool?>(
        context: context,
        title: 'delete_cloud_data'.tr(),
        maxHeight: MediaQuery.of(context).size.height * 0.75,
        isScrollControlled: true,
        centerInFullViewport: false,
        child: _DeleteCloudDataDialogContent(preview: preview),
      );
      // result: null = cancel, true = alsoDeleteLocal, false = cloud only
      if (result == null || !context.mounted) return;
      final alsoDeleteLocal = result;
      await ref.read(deleteMyDataServiceProvider).deleteMyData();
      if (!context.mounted) return;
      await ref.read(notificationServiceProvider.notifier).unregisterToken();
      await ref.read(authServiceProvider).signOut();
      if (!context.mounted) return;
      if (alsoDeleteLocal) {
        final db = ref.read(powerSyncDatabaseProvider);
        await wipeLocalDataTables(db);
        final settings = ref.read(hisabSettingsProvidersProvider);
        if (settings != null) {
          await ref
              .read(settings.provider(homeListCustomOrderSettingDef).notifier)
              .set('');
          await ref
              .read(settings.provider(homeListPinnedIdsSettingDef).notifier)
              .set('');
          ref
              .read(settings.provider(onboardingCompletedSettingDef).notifier)
              .set(false);
          Log.info(
            'Setting changed: ${onboardingCompletedSettingDef.key}=false',
          );
        }
        if (context.mounted) {
          context.showSuccess('delete_local_data_done'.tr());
          context.go(RoutePaths.onboarding);
        }
      } else if (context.mounted) {
        context.showSuccess('delete_cloud_data_done'.tr());
      }
    } catch (e, st) {
      Log.warning('Delete cloud data failed', error: e, stackTrace: st);
      if (context.mounted) {
        context.showError('delete_cloud_data_failed'.tr());
      }
    }
  }

  Widget _buildLocalOnlyTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final onlineAvailable = cloudAvailable;
    final isGuest = ref.watch(currentUserProvider)?.isDeviceGuest ?? false;
    final value = ref.watch(settings.provider(localOnlySettingDef));
    String subtitle = isGuest
        ? 'local_only_guest_description'.tr()
        : 'local_only_description'.tr();
    if (!onlineAvailable) {
      subtitle = '$subtitle\n${'onboarding_online_unavailable'.tr()}';
    }
    return SwitchSettingsTile.fromSetting(
      setting: localOnlySettingDef,
      title: 'local_only'.tr(),
      subtitle: subtitle,
      value: isGuest ? false : value,
      onChanged: (v) =>
          AccountModeActions.handleLocalOnlyChanged(context, ref, settings, v),
      enabled: onlineAvailable && !isGuest,
    );
  }

  Widget _languageTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final currentLang = ref.watch(settings.provider(languageSettingDef));
    return ListTile(
      leading: Icon(languageSettingDef.icon),
      title: Text('language'.tr()),
      subtitle: Text(
        currentLang == 'ar'
            ? _localeDisplayName(const Locale('ar'))
            : _localeDisplayName(const Locale('en')),
      ),
      onTap: () async {
        final chosen = await showOptionPickerSheet<Locale>(
          context,
          title: 'language'.tr(),
          centerInFullViewport: false,
          selected: currentLang == 'ar'
              ? const Locale('ar')
              : const Locale('en'),
          options: [
            for (final locale in _supportedLocales)
              SheetPickerOption(
                value: locale,
                label: _localeDisplayName(locale),
              ),
          ],
        );
        if (chosen != null && context.mounted) {
          final langCode = chosen.languageCode;
          await applySetting(ref, settings, languageSettingDef, langCode);
          // _LocaleSync will call setLocale when it sees provider != context.locale
        }
      },
    );
  }

  static const _themeModeOptions = ['system', 'light', 'dark', 'amoled'];

  Widget _themeModeTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final value = ref.watch(settings.provider(themeModeSettingDef));
    return ListTile(
      leading: Icon(themeModeSettingDef.icon),
      title: Text('theme'.tr()),
      subtitle: Text(value.tr()),
      onTap: () async {
        final chosen = await showOptionPickerSheet<String>(
          context,
          title: 'theme'.tr(),
          centerInFullViewport: false,
          selected: value,
          options: [
            for (final option in _themeModeOptions)
              SheetPickerOption(value: option, label: option.tr()),
          ],
        );
        if (chosen != null && context.mounted) {
          await applySetting(ref, settings, themeModeSettingDef, chosen);
        }
      },
    );
  }

  /// Preset theme colors for "Custom" scheme: (value as int, label key for .tr()).
  static const _themeColorPresets = [
    (0xFF2E7D32, 'green'),
    (0xFF1565C0, 'blue'),
    (0xFF00897B, 'teal'),
    (0xFF6A1B9A, 'purple'),
    (0xFFC62828, 'red'),
    (0xFFE65100, 'orange'),
  ];

  /// Color swatch sized like a default [Icon] (24) so ListTile alignment matches.
  static Widget _schemeColorSwatch(
    BuildContext context,
    Color color, {
    double size = 24,
  }) {
    final cs = Theme.of(context).colorScheme;
    final fill = color == Colors.transparent
        ? cs.surfaceContainerHighest
        : color;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(color: cs.outline),
        ),
      ),
    );
  }

  Widget _themeSchemeTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final schemeValue = ref.watch(settings.provider(themeSchemeSettingDef));
    final themeColorValue = ref.watch(settings.provider(themeColorSettingDef));
    final currentLabel = 'theme_scheme_$schemeValue'.tr();
    final displayColor = schemeValue == 'custom'
        ? Color(themeColorValue)
        : primaryColorForSchemeId(schemeValue);
    // Match default Icon size (24) so the swatch aligns with sibling leadings.
    const swatchSize = 24.0;
    return ListTile(
      leading: _schemeColorSwatch(context, displayColor, size: swatchSize),
      title: Text('color_scheme'.tr()),
      subtitle: Text(currentLabel),
      onTap: () async {
        final chosenScheme = await showOptionPickerSheet<String>(
          context,
          title: 'color_scheme'.tr(),
          centerInFullViewport: false,
          selected: schemeValue,
          options: [
            for (final schemeId in flexSchemeOptionIds)
              SheetPickerOption(
                value: schemeId,
                label: 'theme_scheme_$schemeId'.tr(),
                leading: Builder(
                  builder: (ctx) {
                    final chipColor = schemeId == 'custom'
                        ? Color(themeColorValue)
                        : primaryColorForSchemeId(schemeId);
                    return _schemeColorSwatch(ctx, chipColor, size: swatchSize);
                  },
                ),
              ),
          ],
        );
        if (chosenScheme != null && context.mounted) {
          await applySetting(
            ref,
            settings,
            themeSchemeSettingDef,
            chosenScheme,
          );
          if (chosenScheme == 'custom' && context.mounted) {
            const customColorAction = -1;
            final chosenColor = await showActionSheet<int>(
              context,
              title: 'select_theme_color'.tr(),
              centerInFullViewport: false,
              actions: [
                for (final preset in _themeColorPresets)
                  SheetAction(
                    value: preset.$1,
                    label: preset.$2.tr(),
                    selected: themeColorValue == preset.$1,
                    leading: Builder(
                      builder: (ctx) => Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Color(preset.$1),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(ctx).colorScheme.outline,
                          ),
                        ),
                      ),
                    ),
                  ),
                SheetAction(
                  value: customColorAction,
                  label: 'pick_custom_theme_color'.tr(),
                  leading: const Icon(Icons.palette_outlined),
                ),
              ],
            );
            if (chosenColor == customColorAction && context.mounted) {
              final picked = await showThemeColorPickerSheet(
                context,
                initial: Color(themeColorValue),
              );
              if (picked != null &&
                  context.mounted &&
                  picked.toARGB32() != themeColorValue) {
                await applySetting(
                  ref,
                  settings,
                  themeColorSettingDef,
                  picked.toARGB32(),
                );
              }
            } else if (chosenColor != null && context.mounted) {
              await applySetting(
                ref,
                settings,
                themeColorSettingDef,
                chosenColor,
              );
            }
          }
        }
      },
    );
  }

  static const _fontSizeOptions = ['small', 'normal', 'large', 'extra_large'];

  Widget _fontSizeTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final value = ref.watch(settings.provider(fontSizeScaleSettingDef));
    return ListTile(
      leading: Icon(fontSizeScaleSettingDef.icon),
      title: Text('font_size'.tr()),
      subtitle: Text(value.tr()),
      onTap: () async {
        final chosen = await showOptionPickerSheet<String>(
          context,
          title: 'font_size'.tr(),
          centerInFullViewport: false,
          selected: value,
          options: [
            for (final option in _fontSizeOptions)
              SheetPickerOption(value: option, label: option.tr()),
          ],
        );
        if (chosen != null && context.mounted) {
          await applySetting(ref, settings, fontSizeScaleSettingDef, chosen);
        }
      },
    );
  }

  Widget _favoriteCurrenciesTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final stored = ref.watch(settings.provider(favoriteCurrenciesSettingDef));
    final effective = CurrencyHelpers.getEffectiveFavorites(stored);
    final isCustom = stored.trim().isNotEmpty;

    // Build short labels: "🇸🇦 SAR, 🇯🇵 JPY, ..."
    final labels = effective
        .map((code) {
          final c = CurrencyHelpers.fromCode(code);
          return c != null ? CurrencyHelpers.shortLabel(c) : code;
        })
        .join(', ');

    return ListTile(
      leading: const Icon(Icons.star_outline),
      title: Text('favorite_currencies'.tr()),
      subtitle: Text(
        isCustom ? labels : '${'default'.tr()}: $labels',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: isCustom
          ? IconButton(
              icon: const Icon(Icons.restore),
              tooltip: 'reset_to_default'.tr(),
              onPressed: () {
                applySetting(ref, settings, favoriteCurrenciesSettingDef, '');
              },
            )
          : null,
      onTap: () => _showFavoriteCurrenciesEditor(context, ref, settings),
    );
  }

  Widget _displayCurrencyTile(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final stored = ref
        .watch(settings.provider(displayCurrencySettingDef))
        .trim();
    final label = stored.isEmpty
        ? 'display_currency_none'.tr()
        : (CurrencyHelpers.fromCode(stored) != null
              ? CurrencyHelpers.shortLabel(CurrencyHelpers.fromCode(stored)!)
              : stored);

    return ListTile(
      leading: const Icon(Icons.visibility_outlined),
      title: Text('display_currency'.tr()),
      subtitle: Text(
        'display_currency_hint'.tr(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: stored.isEmpty
          ? null
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'display_currency_none'.tr(),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      applySetting(
                        ref,
                        settings,
                        displayCurrencySettingDef,
                        '',
                      );
                    },
                  ),
                ],
              ),
            ),
      onTap: () => _showDisplayCurrencyPicker(context, ref, settings),
    );
  }

  void _showDisplayCurrencyPicker(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final favorites = CurrencyHelpers.getEffectiveFavorites(
      ref.read(favoriteCurrenciesProvider),
    );
    CurrencyHelpers.showPicker(
      context: context,
      title: 'display_currency'.tr(),
      centerInFullViewport: false,
      favorite: favorites,
      onSelect: (currency) {
        applySetting(ref, settings, displayCurrencySettingDef, currency.code);
      },
    );
  }

  void _showFavoriteCurrenciesEditor(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final stored = ref.read(settings.provider(favoriteCurrenciesSettingDef));
    final current = List<String>.from(
      CurrencyHelpers.getEffectiveFavorites(stored),
    );
    final sheetKey = GlobalKey<_FavoriteCurrenciesSheetState>();

    showResponsiveSheet<void>(
      context: context,
      title: 'favorite_currencies'.tr(),
      titleBuilder: (ctx, style) => Row(
        children: [
          Expanded(
            child: Text(
              'favorite_currencies'.tr(),
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            key: const ValueKey('favorite_currencies_add'),
            tooltip: 'add_currency'.tr(),
            visualDensity: VisualDensity.compact,
            onPressed: () => sheetKey.currentState?._addCurrency(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      maxHeight: MediaQuery.of(context).size.height * 0.75,
      isScrollControlled: true,
      centerInFullViewport: false,
      child: _FavoriteCurrenciesSheet(
        key: sheetKey,
        initial: current,
        onSave: (updated) {
          final encoded = CurrencyHelpers.encodeFavorites(updated);
          applySetting(ref, settings, favoriteCurrenciesSettingDef, encoded);
        },
      ),
    );
  }

  Widget _buildAboutSection(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final sectionKey = _sectionKeys[aboutSection.key]!;
    return KeyedSubtree(
      key: sectionKey,
      child: CardSettingsSection(
        title: 'about'.tr(),
        icon: aboutSection.icon ?? Icons.info,
        sectionId: aboutSection.key,
        isExpanded: _isExpanded(aboutSection),
        onExpansionChanged: (expanded) =>
            _onExpansionChanged(aboutSection.key, expanded),
        isLandscape: false,
        children: [
          _anchors.wrap(
            actionVersionSettingDef.key,
            FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) {
                final version = snapshot.hasData
                    ? '${snapshot.data!.appName} ${snapshot.data!.version}+${snapshot.data!.buildNumber}'
                    : '—';
                final isWeb = kIsWeb;
                return NavigationSettingsTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text('version'.tr()),
                  subtitle: Text(version),
                  onTap: isWeb
                      ? null
                      : () {
                          unawaited(_checkForUpdates(context, ref));
                        },
                );
              },
            ),
          ),
          _anchors.wrap(
            actionSendFeedbackSettingDef.key,
            NavigationSettingsTile(
              leading: const Icon(Icons.feedback_outlined),
              title: Text('send_feedback'.tr()),
              onTap: () {
                if (!context.mounted) return;
                // Reset controller so sheet can open again after being dismissed.
                BetterFeedback.of(context).hide();
                BetterFeedback.of(context).show(
                  (UserFeedback feedback) =>
                      handleFeedback(context, feedback: feedback),
                );
              },
            ),
          ),
          _anchors.wrap(
            actionLicensesSettingDef.key,
            NavigationSettingsTile(
              leading: const Icon(Icons.info_outline),
              title: Text('licenses'.tr()),
              onTap: () => _showLicenses(context),
            ),
          ),
          _anchors.wrap(
            actionAboutMeSettingDef.key,
            NavigationSettingsTile(
              leading: const _DeveloperAvatar(size: 32),
              title: Text('about_me'.tr()),
              subtitle: Text('about_me_description'.tr()),
              onTap: () => _showAboutMe(context),
            ),
          ),
          _anchors.wrap(
            actionDonateSettingDef.key,
            NavigationSettingsTile(
              leading: const Icon(Icons.favorite_outline),
              title: Text('donate'.tr()),
              subtitle: Text('donate_description'.tr()),
              onTap: () => _openDonateLink(context),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildScannerSectionTiles(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
  ) {
    final isEnabled = ref.watch(scannerEnabledProvider);
    final pendingCount =
        ref.watch(pendingDraftCountProvider).asData?.value ?? 0;
    final autoConfirmThreshold = ref.watch(
      settings.provider(scannerAutoConfirmThresholdSettingDef),
    );
    final defaultIntent = ref.watch(
      settings.provider(scannerDefaultIntentSettingDef),
    );
    final categorize =
        ref.watch(settings.provider(scannerCategorizeEnabledSettingDef)) ==
        true;
    return [
      _anchors.wrap(
        scannerEnabledSettingDef.key,
        SwitchSettingsTile.fromSetting(
          setting: scannerEnabledSettingDef,
          title: 'scanner_enabled'.tr(),
          subtitle: 'scanner_enabled_description'.tr(),
          value: isEnabled,
          onChanged: (v) {
            if (v) {
              context.push(RoutePaths.scannerSetup);
              return;
            }
            applySetting(ref, settings, scannerEnabledSettingDef, false);
            unawaited(NotificationBridge.setEnabled(false));
          },
        ),
      ),
      if (isEnabled)
        _anchors.wrap(
          scannerLocationEnabledSettingDef.key,
          SwitchSettingsTile.fromSetting(
            setting: scannerLocationEnabledSettingDef,
            title: 'scanner_location_enabled'.tr(),
            subtitle: 'scanner_location_enabled_description'.tr(),
            value: ref.watch(scannerLocationEnabledProvider),
            onChanged: (v) => unawaited(
              _setScannerLocationEnabled(context, ref, settings, v),
            ),
          ),
        ),
      if (isEnabled)
        _anchors.wrap(
          scannerAutoConfirmThresholdSettingDef.key,
          ListTile(
            leading: Icon(scannerAutoConfirmThresholdSettingDef.icon),
            title: Text(scannerAutoConfirmThresholdSettingDef.titleKey.tr()),
            subtitle: Text(
              [
                scannerAutoConfirmThresholdSettingDef.subtitleKey!.tr(),
                _scannerAutoConfirmOptionLabel(autoConfirmThreshold),
              ].join(' · '),
            ),
            onTap: () async {
              final chosen = await showOptionPickerSheet<String>(
                context,
                title: scannerAutoConfirmThresholdSettingDef.titleKey.tr(),
                centerInFullViewport: false,
                selected: autoConfirmThreshold,
                options: [
                  for (final option
                      in scannerAutoConfirmThresholdSettingDef.options ??
                          const <String>[])
                    SheetPickerOption(
                      value: option,
                      label: _scannerAutoConfirmOptionLabel(option),
                    ),
                ],
              );
              if (chosen != null && context.mounted) {
                await applySetting(
                  ref,
                  settings,
                  scannerAutoConfirmThresholdSettingDef,
                  chosen,
                );
              }
            },
          ),
        ),
      if (isEnabled)
        _anchors.wrap(
          scannerDefaultIntentSettingDef.key,
          ListTile(
            leading: Icon(scannerDefaultIntentSettingDef.icon),
            title: Text(scannerDefaultIntentSettingDef.titleKey.tr()),
            subtitle: Text(_scannerIntentOptionLabel(defaultIntent)),
            onTap: () async {
              final chosen = await showOptionPickerSheet<String>(
                context,
                title: scannerDefaultIntentSettingDef.titleKey.tr(),
                centerInFullViewport: false,
                selected: defaultIntent,
                options: [
                  for (final option
                      in scannerDefaultIntentSettingDef.options ??
                          const <String>[])
                    SheetPickerOption(
                      value: option,
                      label: _scannerIntentOptionLabel(option),
                    ),
                ],
              );
              if (chosen != null && context.mounted) {
                await applySetting(
                  ref,
                  settings,
                  scannerDefaultIntentSettingDef,
                  chosen,
                );
              }
            },
          ),
        ),
      if (isEnabled)
        _anchors.wrap(
          scannerCategorizeEnabledSettingDef.key,
          SwitchSettingsTile.fromSetting(
            setting: scannerCategorizeEnabledSettingDef,
            title: scannerCategorizeEnabledSettingDef.titleKey.tr(),
            subtitle: scannerCategorizeEnabledSettingDef.subtitleKey!.tr(),
            value: categorize,
            onChanged: (v) => unawaited(
              applySetting(
                ref,
                settings,
                scannerCategorizeEnabledSettingDef,
                v,
              ),
            ),
          ),
        ),
      _anchors.wrap(
        actionScannerHubSettingDef.key,
        NavigationSettingsTile(
          leading: const Icon(Icons.checklist),
          title: Text('scanner_pending_title'.tr()),
          subtitle: pendingCount > 0
              ? Text(
                  'scanner_pending_count'.tr(args: [pendingCount.toString()]),
                )
              : Text('scanner_no_pending'.tr()),
          onTap: () => context.push(RoutePaths.scanner),
        ),
      ),
    ];
  }

  static String _scannerAutoConfirmOptionLabel(String value) =>
      'scanner_auto_confirm_${value == 'off' ? 'off' : value}'.tr();

  static String _scannerIntentOptionLabel(String value) =>
      (scannerDefaultIntentSettingDef.getLabel(value) ??
              'scanner_intent_expense')
          .tr();

  Future<void> _setScannerLocationEnabled(
    BuildContext context,
    WidgetRef ref,
    SettingsProviders settings,
    bool enabled,
  ) async {
    var granted = enabled;
    if (enabled) {
      granted =
          await PermissionService.requestTransactionScannerLocationPermission(
            context,
          );
    }
    if (!context.mounted) return;
    await applySetting(
      ref,
      settings,
      scannerLocationEnabledSettingDef,
      granted,
    );
    await NotificationBridge.setLocationEnabled(granted);
  }

  Future<void> _checkForUpdates(BuildContext context, WidgetRef ref) async {
    if (context.mounted) {
      context.showToast('checking_for_updates'.tr());
    }
    final controller = ref.read(appUpdateControllerProvider.notifier);
    await controller.check(manual: true);
    if (!context.mounted) return;
    final state = ref.read(appUpdateControllerProvider);
    if (state.showAppBarAction) {
      await showAppUpdateSheet(context, ref);
      return;
    }
    if (state.phase == AppUpdatePhase.error) {
      context.showToast(
        (state.errorMessage ?? 'could_not_check_for_updates').tr(),
      );
      return;
    }
    context.showToast('no_update_available'.tr());
  }

  static Future<void> _showLogsDialog(BuildContext context) async {
    Log.debug('Opening logs dialog');
    String content;
    if (kIsWeb) {
      content = getWebLogContent();
      if (content.isEmpty) {
        content = 'logs_web_empty'.tr();
      }
    } else {
      try {
        content = await LoggingService.getLogContent(maxLines: 500);
      } catch (e) {
        content = 'logs_not_available'.tr();
      }
    }
    if (!context.mounted) return;
    final scaffoldContext = context;
    await showResponsiveSheet<void>(
      context: context,
      title: 'view_logs'.tr(),
      titleBuilder: (ctx, style) => Row(
        children: [
          Icon(Icons.terminal, color: Theme.of(ctx).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'view_logs'.tr(),
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      maxWidth: 600,
      maxHeight: 700,
      centerInFullViewport: false,
      barrierDismissible: false,
      child: Builder(
        builder: (ctx) => LogsViewerDialog(
          content: content,
          showTitleInBody: false,
          onCopy: () async {
            await Clipboard.setData(ClipboardData(text: content));
            if (scaffoldContext.mounted) {
              scaffoldContext.showSuccess('logs_copied'.tr());
            }
          },
          onClear: () async {
            final confirmed = await showConfirmSheet(
              ctx,
              title: 'clear_logs'.tr(),
              content: 'clear_logs_confirm'.tr(),
              confirmLabel: 'clear_logs'.tr(),
              isDestructive: true,
              centerInFullViewport: false,
            );
            if (confirmed == true) {
              if (kIsWeb) {
                clearWebLogContent();
                if (ctx.mounted) Navigator.pop(ctx);
                if (scaffoldContext.mounted) {
                  scaffoldContext.showSuccess('logs_cleared'.tr());
                }
              } else {
                try {
                  await LoggingService.clearLogs();
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (scaffoldContext.mounted) {
                    scaffoldContext.showSuccess('logs_cleared'.tr());
                  }
                } catch (e, st) {
                  Log.warning('Clear logs failed', error: e, stackTrace: st);
                  if (scaffoldContext.mounted) {
                    scaffoldContext.showToast('logs_not_available'.tr());
                  }
                }
              }
            }
          },
          onReportIssue: () =>
              _handleReportIssue(ctx, scaffoldContext, content),
        ),
      ),
    );
  }

  static Future<void> _handleReportIssue(
    BuildContext dialogContext,
    BuildContext scaffoldContext,
    String logsContent,
  ) async {
    String description = '';
    if (reportIssueUrl.isNotEmpty) {
      final result = await showTextInputSheet(
        dialogContext,
        title: 'report_issue'.tr(),
        hint: 'report_issue_description_hint'.tr(),
        maxLines: 3,
        centerInFullViewport: false,
      );
      if (result == null) return;
      description = result;
    }
    try {
      final String formatted = kIsWeb
          ? '**Description**\n$description\n\n**Logs**\n$logsContent'
          : await LoggingService.formatLogsForGitHub(
              description,
              labels: const GitHubLogLabels(),
            );
      await Clipboard.setData(ClipboardData(text: formatted));
      if (reportIssueUrl.isNotEmpty) {
        await launchUrl(Uri.parse(reportIssueUrl));
      }
      if (scaffoldContext.mounted) {
        scaffoldContext.showSuccess(
          reportIssueUrl.isEmpty
              ? 'logs_copied_paste'.tr()
              : 'logs_copied'.tr(),
        );
      }
    } catch (e, st) {
      Log.warning('Report issue / copy logs failed', error: e, stackTrace: st);
      if (scaffoldContext.mounted) {
        scaffoldContext.showToast('logs_not_available'.tr());
      }
    }
  }

  static void _showLicenses(BuildContext context) {
    showLicensePage(
      context: context,
      applicationName: appNameTranslationKey.tr(),
    );
  }

  static Future<void> _openDonateLink(BuildContext context) async {
    final uri = Uri.parse(githubDonateUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e, st) {
      Log.warning('Open donate link failed', error: e, stackTrace: st);
      if (context.mounted) {
        context.showToast('donate'.tr());
      }
    }
  }

  static void _showAboutMe(BuildContext context) {
    showResponsiveSheet<void>(
      context: context,
      title: 'about_me'.tr(),
      maxHeight: MediaQuery.of(context).size.height * 0.75,
      isScrollControlled: true,
      centerInFullViewport: false,
      child: Builder(
        builder: (ctx) => buildSheetShell(
          ctx,
          title: 'about_me'.tr(),
          showTitleInBody: false,
          body: const _AboutMeDialogContent(),
          actions: const [],
        ),
      ),
    );
  }
}

// =============================================================================
// About me dialog content
// =============================================================================

class _AboutMeDialogContent extends StatelessWidget {
  const _AboutMeDialogContent();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const _DeveloperAvatar(size: 80),
        const SizedBox(height: 16),
        Text(
          githubDeveloperUsername,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        _AboutMeLink(
          icon: const BrandLogo.github(size: 20),
          label: 'about_me_github'.tr(args: [githubDeveloperUsername]),
          url: githubDeveloperProfileUrl,
        ),
        _AboutMeLink(
          icon: const Icon(Icons.alternate_email, size: 20),
          label: 'about_me_twitter'.tr(args: [twitterDeveloperUsername]),
          url: twitterDeveloperProfileUrl,
        ),
      ],
    );
  }
}

class _DeveloperAvatar extends StatelessWidget {
  const _DeveloperAvatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final decode = NetworkImageDecode.cacheSize(
      context,
      logicalWidth: size,
      logicalHeight: size,
    );
    return Semantics(
      label: '$githubDeveloperUsername avatar',
      image: true,
      child: ClipOval(
        child: Image.network(
          githubDeveloperAvatarUrl,
          fit: BoxFit.cover,
          width: size,
          height: size,
          cacheWidth: decode.width,
          cacheHeight: decode.height,
          excludeFromSemantics: true,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return _placeholder(colorScheme, showProgress: true);
          },
          errorBuilder: (_, _, _) => _placeholder(colorScheme),
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme colorScheme, {bool showProgress = false}) {
    return Container(
      width: size,
      height: size,
      color: colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: showProgress
          ? CircularProgressIndicator(
              strokeWidth: size < 48 ? 1.5 : 2,
              color: colorScheme.onSurfaceVariant,
            )
          : Icon(
              Icons.person,
              size: size * 0.5,
              color: colorScheme.onSurfaceVariant,
            ),
    );
  }
}

class _AboutMeLink extends StatelessWidget {
  const _AboutMeLink({
    required this.icon,
    required this.label,
    required this.url,
  });

  final Widget icon;
  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: () async {
          try {
            await launchUrl(
              Uri.parse(url),
              mode: LaunchMode.externalApplication,
            );
          } catch (e, st) {
            Log.warning('Open About Me link failed', error: e, stackTrace: st);
          }
        },
        icon: icon,
        label: Text(label),
      ),
    );
  }
}

// =============================================================================
// Migration Progress Dialog
// =============================================================================

// =============================================================================
// Favorite Currencies Editor Sheet
// =============================================================================

class _FavoriteCurrenciesSheet extends StatefulWidget {
  final List<String> initial;
  final ValueChanged<List<String>> onSave;

  const _FavoriteCurrenciesSheet({
    super.key,
    required this.initial,
    required this.onSave,
  });

  @override
  State<_FavoriteCurrenciesSheet> createState() =>
      _FavoriteCurrenciesSheetState();
}

class _FavoriteCurrenciesSheetState extends State<_FavoriteCurrenciesSheet> {
  late List<String> _codes;

  @override
  void initState() {
    super.initState();
    _codes = List<String>.from(widget.initial);
  }

  void _addCurrency() {
    CurrencyHelpers.showPicker(
      context: context,
      onSelect: (currency) {
        if (!_codes.contains(currency.code)) {
          setState(() => _codes.add(currency.code));
          _saveChanges();
        }
      },
      centerInFullViewport: false,
    );
  }

  void _saveChanges() => widget.onSave(List<String>.from(_codes));

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'favorite_currencies_hint'.tr(),
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          // List
          if (_codes.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'favorite_currencies_empty'.tr(),
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.5,
              ),
              child: ReorderableListView.builder(
                itemCount: _codes.length,
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex--;
                    final item = _codes.removeAt(oldIndex);
                    _codes.insert(newIndex, item);
                  });
                  _saveChanges();
                },
                itemBuilder: (context, index) {
                  final code = _codes[index];
                  final currency = CurrencyHelpers.fromCode(code);
                  final flag = currency != null
                      ? CurrencyUtils.currencyToEmoji(currency)
                      : '';
                  final name = currency?.name ?? code;
                  final actions = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'remove'.tr(),
                        icon: Icon(
                          Icons.remove_circle_outline,
                          color: colorScheme.error,
                        ),
                        onPressed: () {
                          setState(() => _codes.removeAt(index));
                          _saveChanges();
                        },
                      ),
                      ReorderableDragStartListener(
                        index: index,
                        child: Tooltip(
                          message: 'reorder'.tr(),
                          child: const SizedBox(
                            width: 40,
                            height: 48,
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ),
                    ],
                  );

                  if (currency == null) {
                    return ListTile(
                      key: ValueKey(code),
                      leading: Text(flag, style: const TextStyle(fontSize: 24)),
                      title: Text('$code - $name'),
                      trailing: actions,
                    );
                  }

                  return AppCurrencyListRow(
                    key: ValueKey(code),
                    currency: currency,
                    trailing: actions,
                  );
                },
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _DeleteCloudDataDialogContent extends StatefulWidget {
  const _DeleteCloudDataDialogContent({required this.preview});

  final DeleteMyDataPreview preview;

  @override
  State<_DeleteCloudDataDialogContent> createState() =>
      _DeleteCloudDataDialogContentState();
}

class _DeleteCloudDataDialogContentState
    extends State<_DeleteCloudDataDialogContent> {
  bool _alsoDeleteLocal = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    final summary = 'delete_cloud_data_summary'.tr(
      namedArgs: {
        'ownerGroups': '${p.groupsWhereOwner}',
        'memberships': '${p.groupMemberships}',
        'tokens': '${p.deviceTokensCount}',
        'invites': '${p.inviteUsagesCount}',
        'notifications': '${p.userNotificationsCount}',
        'destinations': '${p.paymentDestinationsCount}',
        'shares': '${p.paymentDestinationSharesCount}',
      },
    );
    return TimedConfirmSheetContent(
      title: 'delete_cloud_data'.tr(),
      content: summary,
      confirmLabel: 'delete_cloud_data_confirm_label'.tr(),
      isDestructive: true,
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p.soleMemberGroupCount > 0) ...[
            Text(
              'delete_cloud_data_sole_member_warning'.tr(
                namedArgs: {'count': '${p.soleMemberGroupCount}'},
              ),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 8),
          ],
          CheckboxListTile(
            value: _alsoDeleteLocal,
            onChanged: (v) => setState(() => _alsoDeleteLocal = v ?? false),
            title: Text('also_delete_local_data_option'.tr()),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ),
      onCancel: () => Navigator.pop(context, null),
      onConfirm: () => Navigator.pop(context, _alsoDeleteLocal),
    );
  }
}
