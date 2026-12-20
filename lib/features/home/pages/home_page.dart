import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/build_env.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/layout/responsive_sheet.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/shell_nav_layout.dart';
import '../../../core/debug/debug_menu.dart';
import '../../../core/theme/theme_providers.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/sheet_option_tile.dart';
import '../../../core/widgets/shell_menu_button.dart';
import '../../../core/widgets/sync_status_icon.dart';
import '../../../core/widgets/toast.dart';
import '../../groups/pages/show_invite_scanner.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

import '../../settings/account_mode_actions.dart';
import '../../settings/widgets/apply_setting.dart';
import '../../groups/widgets/group_card.dart';
import '../../transaction_scanner/providers/scanner_providers.dart';
import '../providers/home_list_provider.dart';
import '../routes.dart';
import '../utils/home_list_reorder.dart';
import '../widgets/home_reorderable_groups_sliver.dart';
import '../../../domain/domain.dart';

class HomePage extends ConsumerWidget {
  const HomePage({
    super.key,
    this.routeDisplayMode,
    this.embedded = false,
    this.shellOwnsMobileActions = false,
  });

  final String? routeDisplayMode;
  final bool embedded;
  final bool shellOwnsMobileActions;

  static String _modePathForDisplay(String display) {
    return switch (display) {
      'list_combined' => 'combined',
      _ => 'separate',
    };
  }

  Future<void> _onRefresh(WidgetRef ref) async {
    await ref.read(dataSyncServiceProvider.notifier).syncNow();
  }

  static Future<void> _showCreateModal(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) {
      if (ref.read(authServiceProvider).isDeviceGuest) {
        context.showToast('guest_cannot_create_group'.tr());
        return;
      }
    } else if (!await AccountModeActions.ensureRegistered(
      context,
      ref,
      settings,
    )) {
      if (context.mounted) {
        context.showToast('guest_cannot_create_group'.tr());
      }
      return;
    }
    if (!context.mounted) return;
    ref.read(selectedGroupIdsProvider.notifier).set({});
    final action = await showActionSheet<String>(
      context,
      title: 'create'.tr(),
      centerInFullViewport: false,
      actions: [
        SheetAction(
          value: 'group',
          label: 'create_group'.tr(),
          subtitle: 'create_group_desc'.tr(),
          leading: const Icon(Icons.group_outlined),
        ),
        SheetAction(
          value: 'personal',
          label: 'create_personal'.tr(),
          subtitle: 'create_personal_desc'.tr(),
          leading: const Icon(Icons.person_outline),
        ),
      ],
    );
    if (!context.mounted) return;
    ref.read(selectedGroupIdsProvider.notifier).set({});
    switch (action) {
      case 'group':
        unawaited(context.push<void>(RoutePaths.groupCreate));
      case 'personal':
        unawaited(context.push<void>(RoutePaths.groupCreatePersonal));
      case null:
        return;
    }
  }

  static void showListOptionsSheet(BuildContext context, WidgetRef ref) {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) return;

    final router = GoRouter.of(context);
    showResponsiveSheet<void>(
      context: context,
      title: 'home_list_options'.tr(),
      maxHeight: MediaQuery.of(context).size.height * 0.75,
      isScrollControlled: true,
      centerInFullViewport: true,
      child: Consumer(
        builder: (context, ref, _) {
          final theme = Theme.of(context);
          final cs = theme.colorScheme;
          final rawDisplay = ref.watch(homeListDisplayProvider);
          const validDisplays = {'list_separate', 'list_combined'};
          final display = validDisplays.contains(rawDisplay)
              ? rawDisplay
              : 'list_separate';
          final sort = ref.watch(homeListSortProvider);
          final showCreatedAt = ref.watch(homeListShowCreatedAtProvider);

          // Persist only — keep the sheet open for every option change.
          void setDisplay(String value) {
            ref
                .read(settings.provider(homeListDisplaySettingDef).notifier)
                .set(value);
            Log.info(
              'Setting changed: ${homeListDisplaySettingDef.key}=$value',
            );
          }

          void setSort(String value) {
            if (value != 'custom') {
              ref.read(homeListPendingOrderIdsProvider.notifier).set(null);
            } else {
              // Pinning is disabled in custom order — drop any selection.
              ref.read(selectedGroupIdsProvider.notifier).set({});
            }
            ref
                .read(settings.provider(homeListSortSettingDef).notifier)
                .set(value);
            Log.info('Setting changed: ${homeListSortSettingDef.key}=$value');
          }

          void setShowCreatedAt(bool value) {
            ref
                .read(
                  settings.provider(homeListShowCreatedAtSettingDef).notifier,
                )
                .set(value);
            Log.info(
              'Setting changed: ${homeListShowCreatedAtSettingDef.key}=$value',
            );
          }

          Widget sectionLabel(String text) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                text,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            );
          }

          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SheetOptionList(
                    children: [
                      SheetOptionTile(
                        title: 'home_list_display_list_separate'.tr(),
                        leading: Icon(
                          Icons.view_agenda_outlined,
                          color: cs.onSurfaceVariant,
                        ),
                        selected: display == 'list_separate',
                        onTap: () => setDisplay('list_separate'),
                      ),
                      SheetOptionTile(
                        title: 'home_list_display_list_combined'.tr(),
                        leading: Icon(
                          Icons.view_list_outlined,
                          color: cs.onSurfaceVariant,
                        ),
                        selected: display == 'list_combined',
                        onTap: () => setDisplay('list_combined'),
                      ),
                    ],
                  ),
                  sectionLabel('home_list_sort'.tr()),
                  SheetOptionList(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    children: [
                      SheetOptionTile(
                        title: 'home_list_sort_created'.tr(),
                        leading: Icon(
                          Icons.event_outlined,
                          color: cs.onSurfaceVariant,
                        ),
                        selected: sort == 'created_at',
                        onTap: () => setSort('created_at'),
                      ),
                      SheetOptionTile(
                        title: 'home_list_sort_updated'.tr(),
                        leading: Icon(
                          Icons.update_outlined,
                          color: cs.onSurfaceVariant,
                        ),
                        selected: sort == 'updated_at',
                        onTap: () => setSort('updated_at'),
                      ),
                      SheetOptionTile(
                        title: 'home_list_sort_custom'.tr(),
                        subtitle: 'home_list_hold_to_reorder'.tr(),
                        leading: Icon(
                          Icons.swap_vert_rounded,
                          color: cs.onSurfaceVariant,
                        ),
                        selected: sort == 'custom',
                        onTap: () => setSort('custom'),
                      ),
                    ],
                  ),
                  sectionLabel('home_list_show_created_at'.tr()),
                  SheetOptionList(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    children: [
                      SheetOptionTile(
                        title: 'home_list_show_created_at'.tr(),
                        leading: Icon(
                          Icons.calendar_today_outlined,
                          color: cs.onSurfaceVariant,
                        ),
                        selected: showCreatedAt,
                        trailing: Switch.adaptive(
                          value: showCreatedAt,
                          onChanged: setShowCreatedAt,
                        ),
                        onTap: () => setShowCreatedAt(!showCreatedAt),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      // Sync `/home/:mode` after dismiss so option taps never navigate away.
      if (!context.mounted) return;
      const validDisplays = {'list_separate', 'list_combined'};
      final raw = ref.read(homeListDisplayProvider);
      final display = validDisplays.contains(raw) ? raw : 'list_separate';
      final current = router.routerDelegate.currentConfiguration.uri.path;
      final isHome =
          current == RoutePaths.home ||
          current.startsWith('${RoutePaths.homeModeBase}/');
      if (!isHome) return;
      final pathMode = homeListDisplayFromPath(current);
      if (pathMode == display) return;
      // Keep bare `/` when display is separate; only push a mode path when needed.
      if (pathMode == null && display == 'list_separate') return;
      router.go(RoutePaths.homeMode(_modePathForDisplay(display)));
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderedAsync = ref.watch(orderedGroupsForHomeProvider);
    final selectedIds = ref.watch(selectedGroupIdsProvider);
    final ordered = orderedAsync.value;
    final inSelectionMode = selectedIds.isNotEmpty;
    final selectedGroups = ordered != null
        ? ordered.where((g) => selectedIds.contains(g.id)).toList()
        : <Group>[];
    final rawDisplay = ref.watch(homeListDisplayProvider);
    const validDisplays = {'list_separate', 'list_combined'};
    // Setting is the UI source of truth so list-option taps apply immediately.
    // `/home/:mode` stays in sync via setDisplay + router redirect.
    final display = validDisplays.contains(rawDisplay)
        ? rawDisplay
        : (validDisplays.contains(routeDisplayMode)
              ? routeDisplayMode!
              : 'list_separate');
    final displaySeparate = display == 'list_separate';
    final sortCustom = ref.watch(homeListSortProvider) == 'custom';
    final showCreatedAt = ref.watch(homeListShowCreatedAtProvider);
    final pinnedIdsRaw = ref.watch(homeListPinnedIdsProvider);
    final pinnedSet = pinnedIdsRaw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    final selectionAllPinned =
        selectedIds.isNotEmpty &&
        selectedIds.every((id) => pinnedSet.contains(id));
    final showExperimentThemes = ref.watch(showDebugMenuProvider);
    final experimentStyleIndex = showExperimentThemes
        ? ref.watch(experimentStyleIndexProvider)
        : 0;
    final settings = ref.read(hisabSettingsProvidersProvider);
    String? formatCreatedDateLabel(DateTime date) {
      if (!showCreatedAt) return null;
      final day = DateFormat.d().format(date);
      final month = DateFormat.MMM().format(date);
      return '$day\n$month';
    }

    void clearSelection() {
      ref.read(selectedGroupIdsProvider.notifier).set({});
    }

    void toggleSelection(String groupId) {
      final current = ref.read(selectedGroupIdsProvider);
      final next = Set<String>.from(current);
      if (next.contains(groupId)) {
        next.remove(groupId);
      } else {
        next.add(groupId);
      }
      ref.read(selectedGroupIdsProvider.notifier).set(next);
    }

    void pinSelected() {
      if (settings == null || selectedIds.isEmpty) return;
      final list = pinnedIdsRaw
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      for (final id in selectedIds) {
        if (!list.contains(id)) list.add(id);
      }
      ref
          .read(settings.provider(homeListPinnedIdsSettingDef).notifier)
          .set(list.join(','));
      Log.info(
        'Setting changed: ${homeListPinnedIdsSettingDef.key}=${list.length} items',
      );
      clearSelection();
    }

    void unpinSelected() {
      if (settings == null || selectedIds.isEmpty) return;
      final list = pinnedIdsRaw
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      list.removeWhere(selectedIds.contains);
      ref
          .read(settings.provider(homeListPinnedIdsSettingDef).notifier)
          .set(list.join(','));
      Log.info(
        'Setting changed: ${homeListPinnedIdsSettingDef.key}=${list.length} items',
      );
      clearSelection();
    }

    // Selection/pin only for date sorts; custom order uses hold-to-drag only.
    final pinningEnabled = !sortCustom;
    final effectiveSelectionMode = pinningEnabled && inSelectionMode;

    return PopScope(
      canPop: !effectiveSelectionMode,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && effectiveSelectionMode) clearSelection();
      },
      child: LayoutBuilder(
        builder: (context, layoutConstraints) {
          final contentAreaWidth = layoutConstraints.maxWidth;

          return Scaffold(
            primary: !embedded,
            // The shell width already animates. Let the FAB follow its resolved
            // layout offset without Scaffold replaying scale/rotation motion.
            floatingActionButtonAnimator:
                const SafaehLayoutFollowingFabAnimator(),
            floatingActionButtonLocation:
                SafaehBottomNavAwareFabLocation.resolve(
                  context,
                  base: SafaehContentAlignedFabLocation.of(
                    context,
                    contentAreaWidth: contentAreaWidth,
                  ),
                ),
            appBar: embedded
                ? null
                : SafaehContentAlignedAppBar.forContentArea(
                    context,
                    contentAreaWidth: contentAreaWidth,
                    leadingWidth: ShellAppBarLeading.widthFor(context),
                    leading: effectiveSelectionMode
                        ? IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: clearSelection,
                            tooltip: 'cancel'.tr(),
                          )
                        : const ShellAppBarLeading(fallback: SyncStatusChip()),
                    title: effectiveSelectionMode
                        ? (selectedGroups.length == 1
                              ? SafaehUserText(
                                  selectedGroups.first.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : Text(
                                  'selected_count'.tr(
                                    namedArgs: {
                                      'count': selectedGroups.length.toString(),
                                    },
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ))
                        : showExperimentThemes
                        ? const ExperimentTitle()
                        : Text(
                            appNameTranslationKey.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                    actions: effectiveSelectionMode
                        ? [
                            IconButton(
                              icon: const Icon(Icons.push_pin),
                              onPressed: selectionAllPinned
                                  ? unpinSelected
                                  : pinSelected,
                              tooltip: selectionAllPinned
                                  ? 'unpin'.tr()
                                  : 'pin'.tr(),
                            ),
                          ]
                        : [
                            if (ShellAppBarLeading.syncInActions(context))
                              const SyncStatusChip(),
                            Semantics(
                              label: 'home_list_options'.tr(),
                              button: true,
                              child: IconButton(
                                icon: const Icon(Icons.view_list),
                                onPressed: () {
                                  clearSelection();
                                  showListOptionsSheet(context, ref);
                                },
                                tooltip: 'home_list_options'.tr(),
                              ),
                            ),
                            Semantics(
                              label: 'archived_groups'.tr(),
                              button: true,
                              child: IconButton(
                                icon: const Icon(Icons.archive_outlined),
                                onPressed: () {
                                  clearSelection();
                                  context.push(RoutePaths.archivedGroups);
                                },
                                tooltip: 'archived_groups'.tr(),
                              ),
                            ),
                          ],
                  ),
            body: SafaehContentBand(
              railAware: true,
              child: AsyncValueBuilder<List<Group>>(
                value: orderedAsync,
                data: (context, ordered) {
                  final isEmpty = ordered.isEmpty;

                  Widget wrapRefresh(Widget child) {
                    if (effectiveSelectionMode) return child;
                    return RefreshIndicator(
                      onRefresh: () => _onRefresh(ref),
                      child: child,
                    );
                  }

                  if (isEmpty) {
                    return LayoutBuilder(
                      builder: (context, constraints) => SizedBox(
                        key: const PageStorageKey<String>('home_list_empty'),
                        height: constraints.maxHeight,
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: ShellNavLayout.bottomNavOverlayInset(
                              context,
                            ),
                          ),
                          child: SafaehEmptyState(
                            icon: Icons.group_outlined,
                            title: 'no_groups'.tr(),
                            subtitle: 'add_first_group'.tr(),
                          ),
                        ),
                      ),
                    );
                  }

                  final personal = ordered.where((g) => g.isPersonal).toList();
                  final shared = ordered.where((g) => !g.isPersonal).toList();

                  final scannerBadges = scannerAvailable
                      ? ref
                                .watch(pendingDraftCountByGroupProvider)
                                .asData
                                ?.value ??
                            const <String, int>{}
                      : const <String, int>{};

                  Widget buildCard(Group group, {bool keyed = true}) {
                    // Custom sort: hold-to-drag only (pinning disabled).
                    // Other sorts: hold to select, then pin from the app bar.
                    return RepaintBoundary(
                      key: keyed ? ValueKey(group.id) : null,
                      child: GroupCard(
                        group: group,
                        experimentStyleIndex: experimentStyleIndex,
                        isSelected:
                            effectiveSelectionMode &&
                            selectedIds.contains(group.id),
                        badgeCount: scannerBadges[group.id] ?? 0,
                        onTap: () {
                          if (pinningEnabled) {
                            final cur = ref.read(selectedGroupIdsProvider);
                            if (cur.isNotEmpty) {
                              toggleSelection(group.id);
                              return;
                            }
                          }
                          context.push(RoutePaths.groupDetail(group.id));
                        },
                        createdDateLabel: formatCreatedDateLabel(
                          group.createdAt,
                        ),
                        isPinned:
                            pinningEnabled && pinnedSet.contains(group.id),
                        onPinToggle: null,
                        onLongPress: pinningEnabled
                            ? () {
                                final cur = ref.read(selectedGroupIdsProvider);
                                if (cur.isEmpty) {
                                  ref
                                      .read(selectedGroupIdsProvider.notifier)
                                      .set({group.id});
                                } else {
                                  toggleSelection(group.id);
                                }
                              }
                            : null,
                      ),
                    );
                  }

                  Future<void> persistOrder(List<Group> newOrder) async {
                    if (settings == null) return;
                    final newOrderIds = newOrder.map((g) => g.id).toList();
                    ref
                        .read(homeListPendingOrderIdsProvider.notifier)
                        .set(newOrderIds);
                    final orderOk = await applySetting(
                      ref,
                      settings,
                      homeListCustomOrderSettingDef,
                      newOrderIds.join(','),
                    );
                    final sortOk = await applySetting(
                      ref,
                      settings,
                      homeListSortSettingDef,
                      'custom',
                    );
                    final pending = ref.read(homeListPendingOrderIdsProvider);
                    if (orderOk &&
                        sortOk &&
                        pending != null &&
                        pending.join(',') == newOrderIds.join(',')) {
                      ref
                          .read(homeListPendingOrderIdsProvider.notifier)
                          .set(null);
                    }
                  }

                  Widget buildGroupSliver(List<Group> list) {
                    return SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => buildCard(list[index]),
                        childCount: list.length,
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: false,
                      ),
                    );
                  }

                  // Custom sort: hold a card to drag; list stays put until drop.
                  final canReorder = sortCustom;

                  Widget buildReorderSliver(
                    List<Group> list, {
                    required void Function(List<Group> sectionOrder)
                    onSectionReorder,
                  }) {
                    return HomeReorderableGroupsSliver(
                      groups: list,
                      // Pinning is off in custom order — free reorder anywhere.
                      pinnedIds: const <String>{},
                      itemBuilder: (context, group) =>
                          buildCard(group, keyed: false),
                      onReorderComplete: onSectionReorder,
                    );
                  }

                  if (displaySeparate) {
                    return wrapRefresh(
                      CustomScrollView(
                        key: const PageStorageKey<String>('home_list_separate'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          const SliverPadding(padding: EdgeInsets.only(top: 8)),
                          if (personal.isNotEmpty) ...[
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  8,
                                ),
                                child: SafaehSectionHeader(
                                  label: 'personal'.tr(),
                                ),
                              ),
                            ),
                            if (canReorder)
                              buildReorderSliver(
                                personal,
                                onSectionReorder: (newPersonal) {
                                  persistOrder(
                                    replaceSectionOrder(
                                      fullOrder: ordered,
                                      sectionNewOrder: newPersonal,
                                      inSection: (g) => g.isPersonal,
                                    ),
                                  );
                                },
                              )
                            else
                              buildGroupSliver(personal),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 16),
                            ),
                          ],
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: SafaehSectionHeader(label: 'groups'.tr()),
                            ),
                          ),
                          if (shared.isEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 12,
                                ),
                                child: SafaehEmptyState(
                                  icon: Icons.group_outlined,
                                  title: 'no_groups'.tr(),
                                  iconSize: 40,
                                ),
                              ),
                            )
                          else if (canReorder)
                            buildReorderSliver(
                              shared,
                              onSectionReorder: (newShared) {
                                persistOrder(
                                  replaceSectionOrder(
                                    fullOrder: ordered,
                                    sectionNewOrder: newShared,
                                    inSection: (g) => !g.isPersonal,
                                  ),
                                );
                              },
                            )
                          else
                            buildGroupSliver(shared),
                          const SliverPadding(
                            padding: EdgeInsets.only(bottom: 8),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.only(
                              bottom: ShellNavLayout.bottomNavListInset(
                                context,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return wrapRefresh(
                    CustomScrollView(
                      key: const PageStorageKey<String>('home_list_combined'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        const SliverPadding(padding: EdgeInsets.only(top: 8)),
                        if (canReorder)
                          buildReorderSliver(
                            ordered,
                            onSectionReorder: persistOrder,
                          )
                        else
                          buildGroupSliver(ordered),
                        SliverPadding(
                          padding: EdgeInsets.only(
                            bottom:
                                8 + ShellNavLayout.bottomNavListInset(context),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            floatingActionButton:
                shellOwnsMobileActions &&
                    !LayoutBreakpoints.isTabletOrWider(context)
                ? null
                : const HomeFloatingActions(),
          );
        },
      ),
    );
  }
}

/// Home actions can be mounted by the shell so they stay outside its pager.
class HomeFloatingActions extends ConsumerWidget {
  const HomeFloatingActions({super.key, this.visible = true});

  final bool visible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!visible) return const SizedBox.shrink();
    return _HomeFabCluster(
      key: const ValueKey<String>('home_fab_cluster'),
      localOnly: ref.watch(effectiveLocalOnlyProvider),
      onCreate: () => HomePage._showCreateModal(context, ref),
      onScan: (origin) {
        ref.read(selectedGroupIdsProvider.notifier).set({});
        showInviteScanner(context, origin: origin);
      },
    );
  }
}

class _HomeFabCluster extends StatefulWidget {
  const _HomeFabCluster({
    super.key,
    required this.localOnly,
    required this.onCreate,
    required this.onScan,
  });

  final bool localOnly;
  final VoidCallback onCreate;
  final void Function(Rect? fabOrigin) onScan;

  @override
  State<_HomeFabCluster> createState() => _HomeFabClusterState();
}

class _HomeFabClusterState extends State<_HomeFabCluster> {
  final GlobalKey _scanFabKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    // With two FABs, only the top scan FAB idles; create keeps press motion.
    // In local-only mode create is alone, so it keeps idle motion.
    final createFab = AppFab(
      icon: Icons.add,
      heroTag: 'create_group',
      semanticsLabel: 'create_group'.tr(),
      tooltip: 'create_group'.tr(),
      onPressed: widget.onCreate,
      onLongPress: widget.onCreate,
      playIdleMotion: widget.localOnly,
    );

    if (widget.localOnly) return createFab;

    return LayoutBuilder(
      builder: (context, constraints) {
        const fabHeight = AppFab.size;
        const twoFabHeight = fabHeight * 2;
        final spacing = (constraints.maxHeight >= twoFabHeight + 12)
            ? 12.0
            : (constraints.maxHeight - twoFabHeight).clamp(0.0, 12.0);
        final column = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            KeyedSubtree(
              key: _scanFabKey,
              child: AppFab(
                icon: Icons.qr_code_scanner,
                heroTag: 'scan_invite',
                semanticsLabel: 'scan_invite'.tr(),
                tooltip: 'scan_invite'.tr(),
                onPressed: () {
                  final box =
                      _scanFabKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  final origin = box == null
                      ? null
                      : box.localToGlobal(Offset.zero) & box.size;
                  widget.onScan(origin);
                },
              ),
            ),
            SizedBox(height: spacing),
            createFab,
          ],
        );
        if (constraints.maxHeight.isFinite &&
            constraints.maxHeight < twoFabHeight &&
            constraints.maxHeight > 0) {
          return FittedBox(alignment: Alignment.bottomCenter, child: column);
        }
        return column;
      },
    );
  }
}

/// Tappable app title with current experiment style name below (smaller font). Cycles through 6 styles on tap.
class ExperimentTitle extends ConsumerWidget {
  const ExperimentTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(experimentStyleIndexProvider);
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: () {
        final nextIndex = (index + 1) % 6;
        ref.read(experimentStyleIndexProvider.notifier).set(nextIndex);
      },
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              appNameTranslationKey.tr(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              experimentStyleNameAt(index),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
