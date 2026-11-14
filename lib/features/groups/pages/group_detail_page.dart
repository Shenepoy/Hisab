import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:custom_sliding_segmented_control/custom_sliding_segmented_control.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/celebration/celebration_controller.dart';
import '../../../core/celebration/celebration_kind.dart';
import '../../../core/celebration/membership_celebration_binder.dart';
import '../../../core/platform/ui_perf.dart';
import '../providers/groups_provider.dart';
import '../providers/group_member_provider.dart';
import '../widgets/create_invite_sheet.dart';
import '../widgets/guest_join_identity_sheet.dart';
import '../widgets/expense_summary_card.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/repository/repository_providers.dart';
import '../../../core/navigation/decorative_route.dart';
import '../../../core/navigation/invite_auth_helpers.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/route_transition_ready.dart';
import '../../../core/widgets/missing_route_page.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/error_report_helper.dart';
import '../../../core/services/settle_up_service.dart';
import '../../../core/services/household_service.dart';
import '../../../core/utils/expense_totals.dart';
import '../../../core/utils/form_validators.dart';
import '../../../core/utils/user_text.dart';
import '../../../core/widgets/amount_with_secondary_display.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/participant_avatar.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/anchored_dropdown_chip.dart';
import '../../../core/widgets/toast.dart';
import '../../expenses/widgets/expense_date_range_sheet.dart';
import '../../expenses/widgets/expense_list_tile.dart';
import '../../expenses/category_icons.dart';
import '../providers/group_analytics_provider.dart';
import '../../balance/widgets/balance_list.dart';
import '../../profile/widgets/personal_budget_card.dart';
import '../../transaction_scanner/providers/scanner_providers.dart';
import '../../billing/providers/billing_gate_provider.dart';
import '../../billing/widgets/billing_plus_card.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

import '../../../domain/domain.dart';
import '../utils/group_icon_utils.dart';
import '../utils/people_row_membership.dart';

const double _kTabFabBottomClearance = 96.0;

const double _kTabListBottomSpacing = 16.0;

enum GroupDetailTab { expenses, balance, people }

/// Maps a location path to the group-detail tab index (0 expenses / 1 balance /
/// 2 people), or null when the path is not a tab URL for this group/preview.
@visibleForTesting
int? groupDetailTabIndexFromPath({
  required String path,
  required String groupId,
  bool readOnlyPreview = false,
  String? previewToken,
}) {
  if (readOnlyPreview) {
    final token = previewToken ?? '';
    if (token.isEmpty) return null;
    if (path == RoutePaths.invitePreviewBalance(token)) return 1;
    if (path == RoutePaths.invitePreviewPeople(token)) return 2;
    if (path == RoutePaths.invitePreviewExpenses(token)) return 0;
    return null;
  }
  if (path == RoutePaths.groupBalance(groupId)) return 1;
  if (path == RoutePaths.groupPeople(groupId)) return 2;
  if (path == RoutePaths.groupExpenses(groupId)) return 0;
  return null;
}

/// Keeps a [PageView.builder] child alive after first visit (scroll position).
class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({required this.child});

  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class GroupDetailPage extends ConsumerStatefulWidget {
  final String groupId;
  final bool readOnlyPreview;
  final String? previewToken;
  final InviteAccessMode? previewAccessMode;
  final GroupDetailTab initialTab;

  const GroupDetailPage({
    super.key,
    required this.groupId,
    this.readOnlyPreview = false,
    this.previewToken,
    this.previewAccessMode,
    this.initialTab = GroupDetailTab.expenses,
  });

  @override
  ConsumerState<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends ConsumerState<GroupDetailPage> {
  bool _nullRetryDone = false;

  @override
  Widget build(BuildContext context) {
    final groupAsync = ref.watch(futureGroupProvider(widget.groupId));
    return AsyncValueBuilder<Group?>(
      value: groupAsync,
      // Keep tab PageView / segment state across refresh/sync reloads.
      skipLoadingOnReload: true,
      data: (context, group) {
        if (group == null) {
          if (!_nullRetryDone) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _nullRetryDone) return;
              setState(() => _nullRetryDone = true);
              Future.delayed(const Duration(milliseconds: 300), () {
                if (!mounted) return;
                ref.invalidate(futureGroupProvider(widget.groupId));
              });
            });
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return const MissingRoutePage(
            titleKey: 'group_not_found',
            messageKey: 'group_not_found_message',
          );
        }
        return _GroupDetailContent(
          key: ValueKey<String>('group-detail-${group.id}-${group.isPersonal}'),
          group: group,
          readOnlyPreview: widget.readOnlyPreview,
          previewToken: widget.previewToken,
          previewAccessMode: widget.previewAccessMode,
          initialTab: widget.initialTab,
        );
      },
      loading: (context) =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}

class _GroupDetailContent extends ConsumerStatefulWidget {
  final Group group;
  final bool readOnlyPreview;
  final String? previewToken;
  final InviteAccessMode? previewAccessMode;
  final GroupDetailTab initialTab;

  const _GroupDetailContent({
    super.key,
    required this.group,
    required this.readOnlyPreview,
    required this.previewToken,
    required this.previewAccessMode,
    required this.initialTab,
  });

  @override
  ConsumerState<_GroupDetailContent> createState() =>
      _GroupDetailContentState();
}

class _GroupDetailContentState extends ConsumerState<_GroupDetailContent>
    with RouteTransitionReady {
  int _selectedTabIndex = 0;

  /// Stable seed for [CustomSlidingSegmentedControl.initialValue]. The package
  /// ignores [CustomSegmentedController]'s constructor value and defaults the
  /// thumb to the first segment unless [initialValue] is set; keep this fixed
  /// after init so later tab changes do not re-trigger [didUpdateWidget] resets.
  late final int _initialTabIndex;
  late ValueNotifier<int> _tabIndexNotifier;
  late PageController _pageController;
  late CustomSegmentedController<int> _segmentController;

  /// When non-null, we're animating to this page from a segment tap; ignore
  /// intermediate [onPageChanged] until we reach this index.
  int? _programmaticTargetPage;

  int _tabIndexFromInitialTab() {
    // Personal lists have no tabs. Keep the expenses URL so converting
    // list → group → list cannot reopen on Balance/People.
    if (widget.group.isPersonal) return 0;
    // Decorative hash updates can leave GoRouter on the originally matched
    // tab while the address bar shows another. Prefer the browser path on web
    // so remounts stay aligned with the location.
    final fromBrowser = _tabIndexFromBrowserPath();
    if (fromBrowser != null) return fromBrowser;
    switch (widget.initialTab) {
      case GroupDetailTab.expenses:
        return 0;
      case GroupDetailTab.balance:
        return 1;
      case GroupDetailTab.people:
        return 2;
    }
  }

  int? _tabIndexFromBrowserPath() {
    final path = webVisibleAppRoutePath();
    if (path == null) return null;
    return groupDetailTabIndexFromPath(
      path: path,
      groupId: widget.group.id,
      readOnlyPreview: widget.readOnlyPreview,
      previewToken: widget.previewToken,
    );
  }

  String _targetPathForTabIndex(int index) {
    if (widget.readOnlyPreview) {
      final token = widget.previewToken ?? '';
      if (token.isEmpty) return RoutePaths.home;
      switch (index) {
        case 1:
          return RoutePaths.invitePreviewBalance(token);
        case 2:
          return RoutePaths.invitePreviewPeople(token);
        case 0:
        default:
          return RoutePaths.invitePreviewExpenses(token);
      }
    }
    switch (index) {
      case 1:
        return RoutePaths.groupBalance(widget.group.id);
      case 2:
        return RoutePaths.groupPeople(widget.group.id);
      case 0:
      default:
        return RoutePaths.groupExpenses(widget.group.id);
    }
  }

  /// Update the browser URL bar to reflect the active tab without triggering
  /// a GoRouter navigation (which would destroy and recreate this widget,
  /// killing any in-progress PageView animation).
  void _syncUrlToTab(int index) {
    syncDecorativeRoutePath(context, _targetPathForTabIndex(index));
  }

  @override
  void initState() {
    super.initState();
    _initialTabIndex = _tabIndexFromInitialTab();
    _selectedTabIndex = _initialTabIndex;
    _tabIndexNotifier = ValueNotifier<int>(_selectedTabIndex);
    _pageController = PageController(initialPage: _selectedTabIndex);
    _segmentController = CustomSegmentedController<int>(
      value: _selectedTabIndex,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: RoutePaths.home,
        currentPath: _targetPathForTabIndex(_selectedTabIndex),
      );
      ensureRouteReady(context);
    });
  }

  void _navigateBack() {
    // Preview Join may have set pending invite; clear on dismiss so
    // home is not redirected straight back to /invite.
    if (widget.readOnlyPreview) {
      clearInviteFlowState(ref);
    }
    popOrGo(context, RoutePaths.home);
  }

  @override
  void dispose() {
    disposeRouteReady();
    _tabIndexNotifier.dispose();
    _pageController.dispose();
    _segmentController.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    if (widget.readOnlyPreview) return;
    final localOnly = ref.read(effectiveLocalOnlyProvider);
    if (localOnly) return;
    Log.info('Group detail refresh: syncing group ${widget.group.id}');
    await ref.read(dataSyncServiceProvider.notifier).syncNow();
    Log.info('Group detail refresh: sync complete');
  }

  Widget _buildAppBarTitle(BuildContext context) {
    final theme = Theme.of(context);
    final fullName = widget.group.name;
    final groupColor = widget.group.color != null
        ? Color(widget.group.color!)
        : theme.colorScheme.surfaceContainerHighest;
    final iconData = groupIconFromKey(widget.group.icon);
    final hasCustomColor = widget.group.color != null;

    final avatarFg = hasCustomColor
        ? ThemeConfig.foregroundOnBackground(groupColor)
        : theme.colorScheme.onSurface;
    final letter = fullName.trim().isNotEmpty
        ? fullName.trim().characters.first.toUpperCase()
        : '?';
    // Fill the start-aligned title slot so the name can use space up to the
    // actions before ellipsis (LTR start=left, RTL start=right).
    final titleRow = Row(
      children: [
        SafaehGlyphAvatar(
          radius: 18,
          icon: iconData,
          letter: letter,
          backgroundColor: groupColor,
          foregroundColor: avatarFg,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SafaehUserText(
            fullName,
            key: const Key('group_detail_title'),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: fullName,
          ),
        ),
      ],
    );
    return Semantics(
      label: fullName,
      child: Tooltip(message: fullName, child: titleRow),
    );
  }

  Widget _buildArchivedBanner(BuildContext context) {
    return SafaehInlineBanner(
      fullBleed: true,
      tone: SafaehBannerTone.info,
      icon: Icons.archive_outlined,
      message: (widget.group.isPersonal ? 'list_archived' : 'group_archived')
          .tr(),
    );
  }

  Widget? _buildFAB(
    BuildContext context,
    int index,
    GroupRole? myRole,
    bool localOnly,
  ) {
    if (widget.readOnlyPreview) return null;
    final isOwnerOrAdmin =
        localOnly || myRole == GroupRole.owner || myRole == GroupRole.admin;
    final canAddExpense = isOwnerOrAdmin || widget.group.allowMemberAddExpense;

    if (index == 0) {
      if (widget.group.isArchived ||
          widget.group.isSettlementFrozen ||
          !canAddExpense) {
        return null;
      }
      return AppFab(
        icon: Icons.add,
        label: 'add_expense'.tr(),
        tooltip: 'add_expense'.tr(),
        onPressed: () =>
            context.push(RoutePaths.groupExpenseAdd(widget.group.id)),
      );
    }
    if (index == 2) {
      if (widget.group.isPersonal || !isOwnerOrAdmin) return null;
      return AppFab(
        key: const Key('group_add_participant_fab'),
        icon: Icons.person_add,
        label: 'add_participant'.tr(),
        tooltip: 'add_participant'.tr(),
        onPressed: () => _showAddParticipant(
          context,
          ref,
          widget.group.id,
          ref
                  .read(participantsByGroupProvider(widget.group.id))
                  .value
                  ?.length ??
              0,
        ),
      );
    }
    return null;
  }

  Widget? _buildPreviewJoinBar(BuildContext context) {
    if (!widget.readOnlyPreview) return null;
    if (widget.previewAccessMode != InviteAccessMode.readonlyJoin) return null;
    final token = widget.previewToken;
    if (token == null || token.isEmpty) return null;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'invite_preview_readonly_join_message'.tr(),
                    style: theme.textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () {
                    final settings = ref.read(hisabSettingsProvidersProvider);
                    if (settings != null) {
                      ref
                          .read(
                            settings
                                .provider(pendingInviteTokenSettingDef)
                                .notifier,
                          )
                          .set(token);
                      ref
                          .read(
                            settings
                                .provider(pendingInviteAutoJoinSettingDef)
                                .notifier,
                          )
                          .set(true);
                    }
                    context.push(RoutePaths.inviteAccept(token));
                  },
                  child: Text('invite_preview_join_cta'.tr()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ensureRouteReady(context);
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    final myRoleAsync = localOnly
        ? const AsyncValue.data(null)
        : ref.watch(myRoleInGroupProvider(widget.group.id));
    final myRole = myRoleAsync.value;

    final canPop = routerCanPop(context);
    return MembershipCelebrationBinder(
      groupId: widget.group.id,
      child: PopScope(
        canPop: canPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _navigateBack();
        },
        child: LayoutBuilder(
          builder: (context, layoutConstraints) {
            if (!routeReady) {
              return Scaffold(
                appBar: SafaehContentAlignedAppBar.forContentArea(
                  context,
                  contentAreaWidth: layoutConstraints.maxWidth,
                  centerTitle: false,
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _navigateBack,
                  ),
                  title: _buildAppBarTitle(context),
                ),
                body: const SizedBox.shrink(),
              );
            }
            return Scaffold(
              floatingActionButtonAnimator:
                  const SafaehLayoutFollowingFabAnimator(),
              floatingActionButtonLocation: SafaehContentAlignedFabLocation.of(
                context,
                contentAreaWidth: layoutConstraints.maxWidth,
              ),
              appBar: SafaehContentAlignedAppBar.forContentArea(
                context,
                contentAreaWidth: layoutConstraints.maxWidth,
                centerTitle: false,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _navigateBack,
                ),
                title: _buildAppBarTitle(context),
                actions: [
                  if (!widget.readOnlyPreview)
                    IconButton(
                      icon: const Icon(Icons.analytics_outlined),
                      tooltip: 'analytics'.tr(),
                      onPressed: () => context.push(
                        RoutePaths.groupAnalytics(widget.group.id),
                      ),
                    ),
                  if (!widget.readOnlyPreview)
                    IconButton(
                      icon: const Icon(Icons.map_outlined),
                      tooltip: 'map'.tr(),
                      onPressed: () =>
                          context.push(RoutePaths.groupMap(widget.group.id)),
                    ),
                  if (!localOnly &&
                      !widget.readOnlyPreview &&
                      (myRole == GroupRole.owner ||
                          myRole == GroupRole.admin) &&
                      !widget.group.isPersonal)
                    IconButton(
                      icon: const Icon(Icons.person_add),
                      tooltip: 'invite_people'.tr(),
                      onPressed: () =>
                          showCreateInviteSheet(context, ref, widget.group.id),
                    ),
                  if (!widget.readOnlyPreview)
                    IconButton(
                      icon: const Icon(Icons.settings),
                      onPressed: () => context.push(
                        RoutePaths.groupSettings(widget.group.id),
                      ),
                    ),
                ],
              ),
              body: SafaehContentBand(
                railAware: true,
                child: Column(
                  children: [
                    if (widget.group.isArchived) _buildArchivedBanner(context),
                    if (widget.group.isPersonal) ...[
                      _PersonalBudgetHeader(group: widget.group),
                      if (!widget.readOnlyPreview)
                        _PersonalPendingTransactionsCard(
                          groupId: widget.group.id,
                        ),
                      Expanded(
                        child: _ExpensesTab(
                          groupId: widget.group.id,
                          group: widget.group,
                          onRefresh: _onRefresh,
                          readOnlyPreview: widget.readOnlyPreview,
                          previewToken: widget.previewToken,
                        ),
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            splashFactory: NoSplash.splashFactory,
                            highlightColor: Colors.transparent,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Builder(
                              builder: (context) {
                                final theme = Theme.of(context);
                                final colorScheme = theme.colorScheme;
                                return CustomSlidingSegmentedControl<int>(
                                  controller: _segmentController,
                                  initialValue: _initialTabIndex,
                                  children: {
                                    0: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        'expenses'.tr(),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: _selectedTabIndex == 0
                                                  ? colorScheme.primary
                                                  : colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    1: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        'balance'.tr(),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: _selectedTabIndex == 1
                                                  ? colorScheme.primary
                                                  : colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    2: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        'people'.tr(),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: _selectedTabIndex == 2
                                                  ? colorScheme.primary
                                                  : colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  },
                                  height: 52,
                                  padding: 16,
                                  innerPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  thumbDecoration: BoxDecoration(
                                    color: colorScheme.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: UiPerf.preferCheapShadows
                                        ? null
                                        : [
                                            BoxShadow(
                                              color: colorScheme.shadow
                                                  .withValues(alpha: 0.1),
                                              blurRadius: 3,
                                              offset: const Offset(0, 1),
                                            ),
                                          ],
                                  ),
                                  isStretch: true,
                                  duration: UiPerf.preferInstantShellTabs
                                      ? Duration.zero
                                      : const Duration(milliseconds: 200),
                                  curve: Curves.easeInOut,
                                  onValueChanged: (v) {
                                    _syncUrlToTab(v);
                                    setState(() {
                                      _selectedTabIndex = v;
                                      _programmaticTargetPage = v;
                                    });
                                    _tabIndexNotifier.value = v;
                                    final pageDuration =
                                        UiPerf.preferInstantShellTabs
                                        ? Duration.zero
                                        : const Duration(milliseconds: 300);
                                    if (pageDuration == Duration.zero) {
                                      _pageController.jumpToPage(v);
                                      if (mounted) {
                                        setState(
                                          () => _programmaticTargetPage = null,
                                        );
                                      }
                                    } else {
                                      _pageController
                                          .animateToPage(
                                            v,
                                            duration: pageDuration,
                                            curve: Curves.easeInOut,
                                          )
                                          .whenComplete(() {
                                            if (mounted) {
                                              setState(
                                                () => _programmaticTargetPage =
                                                    null,
                                              );
                                            }
                                          });
                                    }
                                  },
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: 3,
                          onPageChanged: (i) {
                            if (_programmaticTargetPage != null &&
                                i != _programmaticTargetPage) {
                              return;
                            }
                            if (_programmaticTargetPage != null) {
                              setState(() => _programmaticTargetPage = null);
                            }
                            setState(() => _selectedTabIndex = i);
                            _tabIndexNotifier.value = i;
                            _segmentController.value = i;
                            _syncUrlToTab(i);
                          },
                          itemBuilder: (context, i) {
                            // Lazy: only visited pages mount; keepAlive preserves scroll.
                            return _KeepAliveTab(
                              child: switch (i) {
                                0 => _ExpensesTab(
                                  groupId: widget.group.id,
                                  group: widget.group,
                                  onRefresh: _onRefresh,
                                  readOnlyPreview: widget.readOnlyPreview,
                                  previewToken: widget.previewToken,
                                ),
                                1 => _BalanceTab(
                                  groupId: widget.group.id,
                                  onRefresh: _onRefresh,
                                  readOnlyPreview: widget.readOnlyPreview,
                                ),
                                _ => _PeopleTab(
                                  groupId: widget.group.id,
                                  group: widget.group,
                                  onRefresh: _onRefresh,
                                  readOnlyPreview: widget.readOnlyPreview,
                                ),
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              floatingActionButton: ValueListenableBuilder<int>(
                valueListenable: _tabIndexNotifier,
                builder: (context, index, _) =>
                    _buildFAB(
                      context,
                      widget.group.isPersonal ? 0 : index,
                      myRole,
                      localOnly,
                    ) ??
                    const SizedBox.shrink(),
              ),
              bottomNavigationBar: _buildPreviewJoinBar(context),
            );
          },
        ),
      ),
    );
  }
}

/// Budget summary for personal groups: My budget + total spent; theme-aware color when near/over budget.
class _PersonalBudgetHeader extends ConsumerWidget {
  const _PersonalBudgetHeader({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(expensesByGroupProvider(group.id));

    return expensesAsync.when(
      data: (expenses) {
        final totalSpentCents = expenses.fold<int>(
          0,
          (s, e) => s + contributionToExpenseTotal(e),
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: PersonalBudgetCard(
            group: group,
            spentCents: totalSpentCents,
            budgetCents: group.budgetAmountCents,
            showTitle: false,
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: SizedBox(
          height: 56,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

/// Review entry point for notification drafts routed to a personal list.
///
/// This stays above the expense list so a pending notification is visible in
/// the same place where it will eventually be added. It is intentionally
/// hidden on unsupported platforms and when there is nothing to review.
class _PersonalPendingTransactionsCard extends ConsumerWidget {
  const _PersonalPendingTransactionsCard({required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!scannerAvailable) return const SizedBox.shrink();

    final draftsAsync = ref.watch(pendingDraftsForGroupProvider(groupId));
    return draftsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (drafts) {
        if (drafts.isEmpty) return const SizedBox.shrink();

        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final count = drafts.length;
        final countLabel = 'scanner_pending_count'.tr(args: [count.toString()]);

        void openReview() {
          context.push(RoutePaths.scannerPendingForGroup(groupId));
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Card(
            clipBehavior: Clip.antiAlias,
            margin: EdgeInsets.zero,
            child: InkWell(
              onTap: openReview,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.fact_check_outlined,
                          size: 20,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'scanner_pending_title'.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            countLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: openReview,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.checklist, size: 17),
                      label: Text('scanner_review'.tr()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ExpensesTab extends ConsumerStatefulWidget {
  final String groupId;
  final Group group;
  final Future<void> Function() onRefresh;
  final bool readOnlyPreview;
  final String? previewToken;

  const _ExpensesTab({
    required this.groupId,
    required this.group,
    required this.onRefresh,
    required this.readOnlyPreview,
    required this.previewToken,
  });

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static Widget _buildError(WidgetRef ref, String groupId, Object error) {
    sendErrorTelemetryIfOnline(
      ref,
      message: error.toString(),
      details: error.toString(),
    );
    return Center(
      child: ErrorContentWidget(
        message: error.toString(),
        details: error.toString(),
        onRetry: () {
          ref.invalidate(expensesByGroupProvider(groupId));
          ref.invalidate(participantsByGroupProvider(groupId));
        },
      ),
    );
  }

  @override
  ConsumerState<_ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends ConsumerState<_ExpensesTab> {
  String? _tagFilter;
  DateTimeRange? _dateRangeFilter;
  String _searchQuery = '';
  bool _searchExpanded = false;
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final next = _searchController.text;
    if (next == _searchQuery) return;
    setState(() => _searchQuery = next);
  }

  void _openSearch() {
    setState(() => _searchExpanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _searchExpanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final groupId = widget.groupId;
    final group = widget.group;
    final onRefresh = widget.onRefresh;
    final readOnlyPreview = widget.readOnlyPreview;
    final previewToken = widget.previewToken;

    final expensesAsync = ref.watch(expensesByGroupProvider(groupId));
    final participantsAsync = ref.watch(participantsByGroupProvider(groupId));
    final myMemberAsync = ref.watch(myMemberInGroupProvider(groupId));
    final tagsAsync = ref.watch(tagsByGroupProvider(groupId));
    final customTags = tagsAsync.value ?? [];

    return participantsAsync.when(
      data: (participants) {
        final nameOf = {for (final p in participants) p.id: p.name};
        final currentUserParticipantId =
            myMemberAsync is AsyncData<GroupMember?>
            ? myMemberAsync.value?.participantId
            : null;

        return expensesAsync.when(
          data: (expenses) {
            if (expenses.isEmpty) {
              final theme = Theme.of(context);
              return RefreshIndicator(
                onRefresh: onRefresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                    bottom:
                        _kTabFabBottomClearance +
                        _kTabListBottomSpacing +
                        MediaQuery.of(context).padding.bottom,
                  ),
                  children: [
                    SizedBox(height: MediaQuery.of(context).size.height * 0.18),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer
                                    .withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.receipt_long_rounded,
                                size: 34,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'add_expense'.tr(),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            final tagKeys = <String>{};
            for (final e in expenses) {
              final tag = e.hasBlankTag ? 'untagged' : e.tag!;
              tagKeys.add(tag);
            }
            final tagList = tagKeys.toList()
              ..sort((a, b) {
                if (a == 'untagged') return 1;
                if (b == 'untagged') return -1;
                return resolveTagLabel(a, customTags).toLowerCase().compareTo(
                  resolveTagLabel(b, customTags).toLowerCase(),
                );
              });

            final searchQ = _searchQuery.trim().toLowerCase();
            final filtered = expenses.where((e) {
              if (_tagFilter != null) {
                final tag = e.hasBlankTag ? 'untagged' : e.tag!;
                if (tag != _tagFilter) return false;
              }
              if (_dateRangeFilter != null) {
                final key = _ExpensesTab._dateOnly(
                  e.date.isUtc ? e.date.toLocal() : e.date,
                );
                final start = _ExpensesTab._dateOnly(_dateRangeFilter!.start);
                final end = _ExpensesTab._dateOnly(_dateRangeFilter!.end);
                if (key.isBefore(start) || key.isAfter(end)) return false;
              }
              if (searchQ.isNotEmpty) {
                final payer = nameOf[e.payerParticipantId] ?? '';
                final toName = e.toParticipantId == null
                    ? ''
                    : (nameOf[e.toParticipantId!] ?? '');
                final haystack = [
                  e.title,
                  e.description ?? '',
                  payer,
                  toName,
                  e.tag ?? '',
                ].join(' ').toLowerCase();
                if (!haystack.contains(searchQ)) return false;
              }
              return true;
            }).toList();

            final sorted = List<Expense>.from(filtered)
              ..sort((a, b) => b.date.compareTo(a.date));
            final byDate = <DateTime, List<Expense>>{};
            int myShareCents = 0;
            int youPaidCents = 0;
            int totalCents = 0;
            for (final e in sorted) {
              final key = _ExpensesTab._dateOnly(
                e.date.isUtc ? e.date.toLocal() : e.date,
              );
              byDate.putIfAbsent(key, () => []).add(e);
              totalCents += contributionToExpenseTotal(e);
              if (currentUserParticipantId != null) {
                myShareCents += participantShareContributionCents(
                  e,
                  currentUserParticipantId,
                );
                if (e.payerParticipantId == currentUserParticipantId) {
                  youPaidCents += contributionToExpenseTotal(e);
                }
              }
            }
            final dateKeys = byDate.keys.toList()
              ..sort((a, b) => b.compareTo(a));

            final allDateKeys = <DateTime>{
              for (final e in expenses)
                _ExpensesTab._dateOnly(
                  e.date.isUtc ? e.date.toLocal() : e.date,
                ),
            };
            final earliestDate = allDateKeys.reduce(
              (a, b) => a.isBefore(b) ? a : b,
            );
            final latestDate = allDateKeys.reduce(
              (a, b) => a.isAfter(b) ? a : b,
            );
            final today = _ExpensesTab._dateOnly(DateTime.now());
            final pickerLastDate = latestDate.isAfter(today)
                ? latestDate
                : today;

            final currencyCode = group.currencyCode;
            final dateFormat = DateFormat('MMMM d, yyyy');
            final theme = Theme.of(context);
            final hasActiveListFilters =
                _tagFilter != null ||
                _dateRangeFilter != null ||
                searchQ.isNotEmpty;

            String categoryChipLabel() {
              final filter = _tagFilter;
              if (filter == null) {
                return 'analytics_filter_all_categories'.tr();
              }
              if (filter == 'untagged') {
                return 'analytics_untagged'.tr();
              }
              final resolved = resolveTagLabel(filter, customTags);
              return resolved.startsWith('category_')
                  ? resolved.tr()
                  : resolved;
            }

            String dateChipLabel() {
              final filter = _dateRangeFilter;
              if (filter == null) return 'expenses_all_dates'.tr();
              return formatExpenseDateRangeLabel(filter);
            }

            // Flatten: [summary?] [tools] [empty?] + dates/expenses.
            // Tools are a fixed list slot so the search field is not rebuilt when
            // filters clear rows. The first date label is rendered inside tools
            // (same row as chips when space allows); later dates use headers.
            // Personal: skip summary in list (budget header above already shows total).
            final firstDateKey = dateKeys.isEmpty ? null : dateKeys.first;
            final flattenedItems = <_ExpenseListItem>[
              if (!group.isPersonal)
                _ExpenseListSummaryItem(
                  myShareCents: myShareCents,
                  youPaidCents: youPaidCents,
                  totalCents: totalCents,
                ),
              _ExpenseListToolsItem(firstDate: firstDateKey),
              if (dateKeys.isEmpty && hasActiveListFilters)
                const _ExpenseListEmptyFilterItem(),
            ];
            for (var i = 0; i < dateKeys.length; i++) {
              final dateKey = dateKeys[i];
              // First date is shown in the tools row.
              if (i > 0) {
                flattenedItems.add(_ExpenseListDateHeaderItem(dateKey));
              }
              for (final e in byDate[dateKey]!) {
                flattenedItems.add(_ExpenseListExpenseItem(e));
              }
            }

            Widget categoryFilterChip() {
              return AnchoredDropdownChip<String>(
                icon: _tagFilter == null
                    ? Icons.apps_rounded
                    : (_tagFilter == 'untagged'
                          ? Icons.label_off_outlined
                          : iconForExpenseTag(_tagFilter, customTags)),
                label: categoryChipLabel(),
                active: _tagFilter != null,
                selected: _tagFilter ?? '',
                options: [
                  AnchoredDropdownOption(
                    value: '',
                    label: 'analytics_filter_all_categories'.tr(),
                    icon: Icons.apps_rounded,
                  ),
                  for (final tag in tagList)
                    AnchoredDropdownOption(
                      value: tag,
                      label: tag == 'untagged'
                          ? 'analytics_untagged'.tr()
                          : () {
                              final resolved = resolveTagLabel(tag, customTags);
                              return resolved.startsWith('category_')
                                  ? resolved.tr()
                                  : resolved;
                            }(),
                      icon: tag == 'untagged'
                          ? Icons.label_off_outlined
                          : iconForExpenseTag(tag, customTags),
                    ),
                ],
                onSelected: (value) {
                  setState(() {
                    _tagFilter = value.isEmpty ? null : value;
                  });
                },
              );
            }

            Widget dateFilterChip() {
              final cs = theme.colorScheme;
              final active = _dateRangeFilter != null;
              final bg = active
                  ? cs.primaryContainer
                  : cs.surfaceContainerHighest.withValues(alpha: 0.65);
              final fg = active ? cs.onPrimaryContainer : cs.onSurface;
              final iconColor = active
                  ? cs.onPrimaryContainer
                  : cs.onSurfaceVariant;
              return Material(
                color: bg,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () async {
                    final result = await showExpenseDateRangeSheet(
                      context,
                      initial: _dateRangeFilter,
                      firstDate: earliestDate,
                      lastDate: pickerLastDate,
                    );
                    if (!mounted || result == null) return;
                    setState(() => _dateRangeFilter = result.range);
                  },
                  child: Container(
                    padding: const EdgeInsetsDirectional.only(
                      start: 14,
                      end: 14,
                      top: 10,
                      bottom: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: active
                            ? cs.primary.withValues(alpha: 0.35)
                            : cs.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 18,
                          color: iconColor,
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 112),
                          child: SafaehUserText(
                            dateChipLabel(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: fg,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            Widget searchIconButton() {
              final cs = theme.colorScheme;
              return Material(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: _openSearch,
                  child: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }

            Widget searchBar() {
              final cs = theme.colorScheme;
              return TextField(
                key: const ValueKey<String>('group_expenses_search_field'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'expenses_search_hint'.tr(),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'clear'.tr(),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _closeSearch,
                  ),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: cs.primary, width: 1.4),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  isDense: true,
                ),
              );
            }

            final motionDuration = UiPerf.preferReducedChromeMotion
                ? Duration.zero
                : const Duration(milliseconds: 220);

            Widget filterChipsRow({required bool includeCategory}) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_searchExpanded) ...[
                    searchIconButton(),
                    const SizedBox(width: 8),
                  ],
                  dateFilterChip(),
                  if (includeCategory) ...[
                    const SizedBox(width: 8),
                    categoryFilterChip(),
                  ],
                ],
              );
            }

            Widget expandSearchSlot() {
              return AnimatedSize(
                duration: motionDuration,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _searchExpanded
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: searchBar(),
                      )
                    : const SizedBox(width: double.infinity),
              );
            }

            return RefreshIndicator(
              onRefresh: onRefresh,
              child: ListView.builder(
                key: const PageStorageKey<String>('group_detail_expenses'),
                padding: EdgeInsets.only(
                  bottom:
                      _kTabFabBottomClearance +
                      _kTabListBottomSpacing +
                      MediaQuery.of(context).padding.bottom,
                ),
                itemCount: flattenedItems.length,
                itemBuilder: (context, index) {
                  final item = flattenedItems[index];
                  switch (item) {
                    case _ExpenseListToolsItem():
                      final chips = filterChipsRow(
                        includeCategory: tagList.isNotEmpty,
                      );
                      return Padding(
                        key: const ValueKey<String>(
                          'group_expenses_list_tools',
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            expandSearchSlot(),
                            if (item.firstDate != null)
                              _DateHeaderWithTools(
                                dateLabel: dateFormat.format(item.firstDate!),
                                tools: chips,
                              )
                            else
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: chips,
                              ),
                          ],
                        ),
                      );
                    case _ExpenseListEmptyFilterItem():
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                        child: Text(
                          'expenses_no_match'.tr(),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    case _ExpenseListSummaryItem():
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: group.isPersonal
                            ? ExpenseSummaryCard(
                                label: 'my_expenses'.tr(),
                                value:
                                    '${CurrencyFormatter.formatCompactCents(item.totalCents)} $currencyCode',
                                valueWidget: AmountWithSecondaryDisplay(
                                  amountCents: item.totalCents,
                                  groupCurrencyCode: currencyCode,
                                  softWrap: false,
                                  maxLines: 1,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ExpenseSummaryCard(
                                          label: 'your_share'.tr(),
                                          value:
                                              '${CurrencyFormatter.formatCompactCents(item.myShareCents)} $currencyCode',
                                          valueWidget:
                                              AmountWithSecondaryDisplay(
                                                amountCents: item.myShareCents,
                                                groupCurrencyCode: currencyCode,
                                                showSecondary: false,
                                                softWrap: false,
                                                maxLines: 1,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: ExpenseSummaryCard(
                                          label: 'you_paid'.tr(),
                                          value:
                                              '${CurrencyFormatter.formatCompactCents(item.youPaidCents)} $currencyCode',
                                          valueWidget:
                                              AmountWithSecondaryDisplay(
                                                amountCents: item.youPaidCents,
                                                groupCurrencyCode: currencyCode,
                                                showSecondary: false,
                                                softWrap: false,
                                                maxLines: 1,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ExpenseSummaryCard(
                                    label: 'total_expenses'.tr(),
                                    value:
                                        '${CurrencyFormatter.formatCompactCents(item.totalCents)} $currencyCode',
                                    valueWidget: AmountWithSecondaryDisplay(
                                      amountCents: item.totalCents,
                                      groupCurrencyCode: currencyCode,
                                      showSecondary: false,
                                      softWrap: false,
                                      maxLines: 1,
                                    ),
                                  ),
                                ],
                              ),
                      );
                    case _ExpenseListDateHeaderItem():
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                        child: SafaehSectionHeader(
                          label: dateFormat.format(item.date),
                        ),
                      );
                    case _ExpenseListExpenseItem():
                      final expense = item.expense;
                      return ExpenseListTile(
                        key: ValueKey(expense.id),
                        expense: expense,
                        payerName:
                            nameOf[expense.payerParticipantId] ??
                            expense.payerParticipantId,
                        toParticipantName: expense.toParticipantId == null
                            ? null
                            : nameOf[expense.toParticipantId!],
                        icon: iconForExpenseTag(expense.tag, customTags),
                        customTags: customTags,
                        showPaidBy: !group.isPersonal,
                        groupCurrencyCode: group.currencyCode,
                        showDisclosure: true,
                        onTap: () {
                          final token = previewToken;
                          if (readOnlyPreview && token != null) {
                            context.push(
                              RoutePaths.invitePreviewExpenseDetail(
                                token,
                                expense.id,
                              ),
                            );
                            return;
                          }
                          context.push(
                            RoutePaths.groupExpenseDetail(groupId, expense.id),
                          );
                        },
                      );
                  }
                },
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) => _ExpensesTab._buildError(ref, groupId, e),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) => _ExpensesTab._buildError(ref, groupId, e),
    );
  }
}

class _BalanceTab extends ConsumerWidget {
  final String groupId;
  final Future<void> Function() onRefresh;
  final bool readOnlyPreview;

  const _BalanceTab({
    required this.groupId,
    required this.onRefresh,
    required this.readOnlyPreview,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BalanceList(
      groupId: groupId,
      onRefresh: onRefresh,
      readOnlyMode: readOnlyPreview,
    );
  }
}

class _PeopleTab extends ConsumerStatefulWidget {
  final String groupId;
  final Group group;
  final Future<void> Function() onRefresh;
  final bool readOnlyPreview;

  const _PeopleTab({
    required this.groupId,
    required this.group,
    required this.onRefresh,
    required this.readOnlyPreview,
  });

  @override
  ConsumerState<_PeopleTab> createState() => _PeopleTabState();
}

enum _HouseholdAction { addDependent, editCount, move, participantActions }

class _PeopleTabState extends ConsumerState<_PeopleTab> {
  final Set<String> _collapsedHouseholds = <String>{};

  String get groupId => widget.groupId;

  String _roleLabel(String role) {
    switch (role) {
      case 'owner':
        return 'group_owner'.tr();
      case 'admin':
        return 'group_admin'.tr();
      default:
        return 'group_member'.tr();
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupId = widget.groupId;
    final group = widget.group;
    final onRefresh = widget.onRefresh;
    final readOnlyPreview = widget.readOnlyPreview;
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    final participantsAsync = ref.watch(participantsByGroupProvider(groupId));
    final membersAsync = localOnly
        ? const AsyncValue<List<GroupMember>>.data([])
        : ref.watch(membersByGroupProvider(groupId));
    final myRoleAsync = localOnly
        ? const AsyncValue.data(null)
        : ref.watch(myRoleInGroupProvider(groupId));
    final myMemberAsync = localOnly
        ? const AsyncValue<GroupMember?>.data(null)
        : ref.watch(myMemberInGroupProvider(groupId));
    return participantsAsync.when(
      data: (participants) {
        return membersAsync.when(
          data: (members) {
            final theme = Theme.of(context);
            final myRole = myRoleAsync.value;
            final myParticipantId = myMemberAsync.value?.participantId;
            final isOwnerOrAdmin =
                !readOnlyPreview &&
                (localOnly ||
                    myRole == GroupRole.owner ||
                    myRole == GroupRole.admin);

            // Build lookup: participantId -> GroupMember
            final memberByParticipantId = <String, GroupMember>{};
            for (final m in members) {
              if (m.participantId != null) {
                memberByParticipantId[m.participantId!] = m;
              }
            }

            final activeParticipants = participants
                .where((p) => p.leftAt == null)
                .toList();
            // Past members: only show participants who had a user account (left/kicked).
            // Manually added participants that were removed stay in expenses but are hidden from this tab.
            final pastParticipants = participants
                .where((p) => p.leftAt != null)
                .toList();

            if (activeParticipants.isEmpty && pastParticipants.isEmpty) {
              return RefreshIndicator(
                onRefresh: onRefresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                    bottom:
                        _kTabFabBottomClearance +
                        _kTabListBottomSpacing +
                        MediaQuery.of(context).padding.bottom,
                  ),
                  children: [
                    SizedBox(height: MediaQuery.of(context).size.height * 0.18),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer
                                    .withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.group_add_rounded,
                                size: 34,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'add_participants_first'.tr(),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: onRefresh,
              child: ListView(
                key: const PageStorageKey<String>('group_detail_members'),
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  8 +
                      _kTabFabBottomClearance +
                      _kTabListBottomSpacing +
                      MediaQuery.of(context).padding.bottom,
                ),
                children: [
                  if (group.householdCountingEnabled)
                    ..._buildHouseholdRows(
                      context,
                      ref,
                      groupId,
                      group,
                      activeParticipants,
                      memberByParticipantId,
                      isOwnerOrAdmin,
                      myRole,
                      localOnly,
                      members,
                      participants,
                      myParticipantId,
                      _collapsedHouseholds,
                    )
                  else
                    ...activeParticipants.map((p) {
                      final linkedMember = memberByParticipantId[p.id];
                      final membership = peopleRowMembership(
                        linkedMember: linkedMember,
                        participantUserId: p.userId,
                        leftAt: p.leftAt,
                        groupOwnerId: group.ownerId,
                      );
                      final isActive = linkedMember != null;
                      final isLeft = membership.isLeft;
                      final roleLabel = membership.roleKey?.tr();

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _PeoplePersonCard(
                          key: ValueKey(p.id),
                          name: p.name,
                          avatarId: p.avatarId,
                          subtitle: roleLabel,
                          muted: membership.muted,
                          trailing: _buildTrailing(
                            context,
                            ref,
                            groupId,
                            p,
                            linkedMember,
                            isActive,
                            isLeft,
                            isOwnerOrAdmin,
                            myRole,
                            localOnly,
                            members,
                            participants,
                          ),
                        ),
                      );
                    }),
                  if (pastParticipants.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SafaehSectionHeader(label: 'past_members'.tr()),
                    const SizedBox(height: 10),
                    ...pastParticipants.map((p) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _PeoplePersonCard(
                          key: ValueKey('past_${p.id}'),
                          name: p.name,
                          avatarId: p.avatarId,
                          subtitle: 'left'.tr(),
                          muted: true,
                        ),
                      );
                    }),
                  ],
                ],
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) {
            sendErrorTelemetryIfOnline(
              ref,
              message: e.toString(),
              details: e.toString(),
            );
            return Center(
              child: ErrorContentWidget(
                message: e.toString(),
                details: e.toString(),
                stackTrace: st,
                onRetry: () =>
                    ref.invalidate(participantsByGroupProvider(groupId)),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) {
        sendErrorTelemetryIfOnline(
          ref,
          message: e.toString(),
          details: e.toString(),
        );
        return Center(
          child: ErrorContentWidget(
            message: e.toString(),
            details: e.toString(),
            stackTrace: st,
            onRetry: () => ref.invalidate(participantsByGroupProvider(groupId)),
          ),
        );
      },
    );
  }

  List<Widget> _buildHouseholdRows(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Group group,
    List<Participant> activeParticipants,
    Map<String, GroupMember> memberByParticipantId,
    bool isOwnerOrAdmin,
    GroupRole? myRole,
    bool localOnly,
    List<GroupMember> members,
    List<Participant> allParticipants,
    String? currentUserParticipantId,
    Set<String> collapsedHouseholds,
  ) {
    final activeIds = activeParticipants.map((p) => p.id).toSet();
    final childrenByParent = <String, List<Participant>>{};
    for (final p in activeParticipants) {
      final parent = p.parentParticipantId;
      if (parent != null && activeIds.contains(parent)) {
        childrenByParent.putIfAbsent(parent, () => []).add(p);
      }
    }
    final rows = <Widget>[];
    final visited = <String>{};

    void addRow(Participant p, int depth) {
      if (!visited.add(p.id)) return;
      final linkedMember = memberByParticipantId[p.id];
      final membership = peopleRowMembership(
        linkedMember: linkedMember,
        participantUserId: p.userId,
        leftAt: p.leftAt,
        groupOwnerId: group.ownerId,
      );
      final isActive = linkedMember != null;
      final isLeft = membership.isLeft;
      final roleLabel = membership.roleKey?.tr();
      final canEditBranch =
          isOwnerOrAdmin ||
          (currentUserParticipantId != null &&
              _isInParticipantBranch(
                p.id,
                currentUserParticipantId,
                allParticipants,
              ));
      final householdLabel = p.directHouseholdSize > 1
          ? '${roleLabel == null ? '' : '$roleLabel · '}${'household_direct_people_count'.tr(namedArgs: {'count': '${p.directHouseholdSize}'})}'
          : roleLabel;
      final children = List<Participant>.from(
        childrenByParent[p.id] ?? const <Participant>[],
      )..sort((a, b) => a.order.compareTo(b.order));
      final me = ref.read(currentUserProvider);
      final isSelfGuest =
          linkedMember != null &&
          me?.id == linkedMember.userId &&
          (me?.isDeviceGuest ?? false);
      final participantActionsAvailable =
          (isActive && isOwnerOrAdmin) ||
          isSelfGuest ||
          (isLeft && isOwnerOrAdmin) ||
          (!isActive && !isLeft && isOwnerOrAdmin);
      Widget? trailing;
      if (canEditBranch && p.leftAt == null) {
        trailing = IconButton(
          icon: const Icon(Icons.more_vert),
          tooltip: 'household_more_actions'.tr(),
          onPressed: () => _showHouseholdActions(
            context,
            ref,
            groupId,
            p,
            activeParticipants,
            allParticipants,
            linkedMember,
            isActive,
            isLeft,
            isOwnerOrAdmin,
            myRole,
            localOnly,
            members,
            participantActionsAvailable: participantActionsAvailable,
          ),
        );
      } else {
        trailing = _buildTrailing(
          context,
          ref,
          groupId,
          p,
          linkedMember,
          isActive,
          isLeft,
          isOwnerOrAdmin,
          myRole,
          localOnly,
          members,
          allParticipants,
        );
      }
      if (children.isNotEmpty) {
        final existingTrailing = trailing;
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                collapsedHouseholds.contains(p.id)
                    ? Icons.chevron_right
                    : Icons.expand_more,
              ),
              tooltip: 'household_total'.tr(),
              onPressed: () => setState(() {
                if (!collapsedHouseholds.add(p.id)) {
                  collapsedHouseholds.remove(p.id);
                }
              }),
            ),
            ?existingTrailing,
          ],
        );
      }
      rows.add(
        Padding(
          padding: EdgeInsetsDirectional.only(start: depth * 20.0, bottom: 8),
          child: _PeoplePersonCard(
            key: ValueKey('household_${p.id}'),
            name: p.name,
            avatarId: p.avatarId,
            subtitle: householdLabel,
            muted: membership.muted,
            trailing: trailing,
          ),
        ),
      );
      if (!collapsedHouseholds.contains(p.id)) {
        for (final child in children) {
          addRow(child, depth + 1);
        }
      }
    }

    final roots =
        activeParticipants
            .where(
              (p) =>
                  p.parentParticipantId == null ||
                  !activeIds.contains(p.parentParticipantId),
            )
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    for (final root in roots) {
      addRow(root, 0);
    }
    for (final p in activeParticipants) {
      if (!visited.contains(p.id) &&
          (p.parentParticipantId == null ||
              !activeIds.contains(p.parentParticipantId))) {
        addRow(p, 0);
      }
    }
    return rows;
  }

  bool _isInParticipantBranch(
    String participantId,
    String rootParticipantId,
    List<Participant> participants,
  ) {
    final byId = {for (final p in participants) p.id: p};
    var current = byId[participantId];
    final seen = <String>{};
    while (current != null && seen.add(current.id)) {
      if (current.id == rootParticipantId) return true;
      final parentId = current.parentParticipantId;
      current = parentId == null ? null : byId[parentId];
    }
    return false;
  }

  Future<void> _showHouseholdActions(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
    List<Participant> activeParticipants,
    List<Participant> allParticipants,
    GroupMember? linkedMember,
    bool isActive,
    bool isLeft,
    bool isOwnerOrAdmin,
    GroupRole? myRole,
    bool localOnly,
    List<GroupMember> members, {
    required bool participantActionsAvailable,
  }) async {
    final action = await showActionSheet<_HouseholdAction>(
      context,
      title: participant.name,
      centerInFullViewport: true,
      actions: [
        SheetAction(
          value: _HouseholdAction.addDependent,
          label: 'add_dependent'.tr(),
          leading: const Icon(Icons.person_add_alt_1),
        ),
        SheetAction(
          value: _HouseholdAction.editCount,
          label: 'unnamed_dependents'.tr(),
          leading: const Icon(Icons.people_outline),
        ),
        SheetAction(
          value: _HouseholdAction.move,
          label: 'household_move'.tr(),
          leading: const Icon(Icons.drive_file_move_outlined),
        ),
        if (participantActionsAvailable)
          SheetAction(
            value: _HouseholdAction.participantActions,
            label: 'household_manage_participant'.tr(),
            leading: const Icon(Icons.manage_accounts_outlined),
          ),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _HouseholdAction.addDependent:
        await _showAddDependent(
          context,
          ref,
          groupId,
          participant,
          allParticipants,
        );
      case _HouseholdAction.editCount:
        await _showHouseholdCountEditor(context, ref, participant);
      case _HouseholdAction.move:
        await _showMoveDependent(
          context,
          ref,
          participant,
          activeParticipants,
          allParticipants,
        );
      case _HouseholdAction.participantActions:
        if (isActive && linkedMember != null) {
          final me = ref.read(currentUserProvider);
          final isSelfGuest =
              me?.id == linkedMember.userId && (me?.isDeviceGuest ?? false);
          final canManage = isOwnerOrAdmin && linkedMember.role != 'owner';
          final inspectOwner =
              isOwnerOrAdmin &&
              linkedMember.role == 'owner' &&
              me?.id != linkedMember.userId;
          if (canManage || isSelfGuest || inspectOwner) {
            await _showActiveParticipantActions(
              context,
              ref,
              groupId,
              participant,
              linkedMember,
              myRole,
              members,
              allParticipants,
              canManage: canManage,
              isSelfGuest: isSelfGuest,
              inspectOwner: inspectOwner,
            );
          }
        } else if (isLeft && isOwnerOrAdmin) {
          await _showLeftParticipantActions(context, ref, groupId, participant);
        } else if (!isActive && !isLeft && isOwnerOrAdmin) {
          await _showStandaloneParticipantActions(
            context,
            ref,
            groupId,
            participant,
            localOnly,
            members,
            allParticipants,
          );
        }
    }
  }

  Future<void> _showAddDependent(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant parent,
    List<Participant> participants,
  ) async {
    final name = await showTextInputSheet(
      context,
      title: 'add_dependent'.tr(),
      hint: 'participant_name'.tr(),
      maxLength: FormValidators.participantNameMax,
      centerInFullViewport: true,
    );
    if (name == null || FormValidators.participantName(name) != null) return;
    if (!context.mounted) return;
    if (!await confirmPlusGatedMutation(
      context,
      ref,
      action: PlusGateAction.addPerson,
      groupId: groupId,
    )) {
      return;
    }
    if (!context.mounted) return;
    try {
      await ref
          .read(participantRepositoryProvider)
          .create(
            groupId,
            name,
            participants.length,
            parentParticipantId: parent.id,
          );
    } catch (e, st) {
      Log.warning('Add dependent failed', error: e, stackTrace: st);
      if (context.mounted) context.showError('generic_error'.tr());
    }
  }

  Future<void> _showHouseholdCountEditor(
    BuildContext context,
    WidgetRef ref,
    Participant participant,
  ) async {
    final value = await showTextInputSheet(
      context,
      title: 'unnamed_dependents'.tr(),
      hint: 'unnamed_dependents_hint'.tr(),
      initialValue: '${participant.unnamedDependentCount}',
      centerInFullViewport: true,
    );
    if (value == null) return;
    final count = int.tryParse(value.trim());
    if (count == null || count < 0 || count > 999) {
      if (context.mounted) context.showToast('household_invalid_count'.tr());
      return;
    }
    try {
      await ref
          .read(participantRepositoryProvider)
          .update(participant.copyWith(unnamedDependentCount: count));
    } catch (e, st) {
      Log.warning('Update household count failed', error: e, stackTrace: st);
      if (context.mounted) context.showError('generic_error'.tr());
    }
  }

  Future<void> _showMoveDependent(
    BuildContext context,
    WidgetRef ref,
    Participant participant,
    List<Participant> activeParticipants,
    List<Participant> allParticipants,
  ) async {
    final options = <SheetPickerOption<String>>[
      SheetPickerOption(
        value: '',
        label: 'household_make_root'.tr(),
        leading: const Icon(Icons.account_tree_outlined),
      ),
      for (final candidate in activeParticipants)
        if (candidate.id != participant.id &&
            !_isInParticipantBranch(
              candidate.id,
              participant.id,
              allParticipants,
            ))
          SheetPickerOption(
            value: candidate.id,
            label: candidate.name,
            subtitle: candidate.parentParticipantId == null
                ? 'named_dependents'.tr()
                : null,
            leading: ParticipantAvatar(
              name: candidate.name,
              avatarId: candidate.avatarId,
              radius: 16,
            ),
          ),
    ];
    final choice = await showOptionPickerSheet<String>(
      context,
      title: 'household_move'.tr(),
      options: options,
      selected: participant.parentParticipantId ?? '',
    );
    if (choice == null || !context.mounted) return;
    try {
      await ref
          .read(participantRepositoryProvider)
          .update(
            choice.isEmpty
                ? participant.copyWith(clearParentParticipantId: true)
                : participant.copyWith(parentParticipantId: choice),
          );
    } catch (e, st) {
      Log.warning(
        'Move household participant failed',
        error: e,
        stackTrace: st,
      );
      if (context.mounted) context.showError('generic_error'.tr());
    }
  }

  Widget? _buildTrailing(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
    GroupMember? linkedMember,
    bool isActive,
    bool isLeft,
    bool isOwnerOrAdmin,
    GroupRole? myRole,
    bool localOnly,
    List<GroupMember> members,
    List<Participant> participants,
  ) {
    // Active member: owner/admin manage others; a guest can fix their own name.
    if (isActive && linkedMember != null) {
      final me = ref.read(currentUserProvider);
      final isSelfGuest =
          me?.id == linkedMember.userId && (me?.isDeviceGuest ?? false);
      final canManage = isOwnerOrAdmin && linkedMember.role != 'owner';
      final inspectOwner =
          isOwnerOrAdmin &&
          linkedMember.role == 'owner' &&
          me?.id != linkedMember.userId;
      if (canManage || isSelfGuest || inspectOwner) {
        return IconButton(
          icon: const Icon(Icons.more_vert),
          onPressed: () => _showActiveParticipantActions(
            context,
            ref,
            groupId,
            participant,
            linkedMember,
            myRole,
            members,
            participants,
            canManage: canManage,
            isSelfGuest: isSelfGuest,
            inspectOwner: inspectOwner,
          ),
        );
      }
    }

    // Left participant (had userId, no current member) — allow archive to remove from list
    if (isLeft && isOwnerOrAdmin) {
      return IconButton(
        icon: const Icon(Icons.more_vert),
        onPressed: () =>
            _showLeftParticipantActions(context, ref, groupId, participant),
      );
    }

    // Standalone participant (no userId) or local-only mode — allow edit/delete/merge
    if (!isActive && !isLeft && isOwnerOrAdmin) {
      return IconButton(
        icon: const Icon(Icons.more_vert),
        onPressed: () => _showStandaloneParticipantActions(
          context,
          ref,
          groupId,
          participant,
          localOnly,
          members,
          participants,
        ),
      );
    }

    return null;
  }

  Future<void> _showActiveParticipantActions(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
    GroupMember linkedMember,
    GroupRole? myRole,
    List<GroupMember> members,
    List<Participant> participants, {
    required bool canManage,
    required bool isSelfGuest,
    bool inspectOwner = false,
  }) async {
    var targetGuest = isSelfGuest;
    var guestKnown = isSelfGuest || ref.read(effectiveLocalOnlyProvider);
    if (!isSelfGuest &&
        (canManage || inspectOwner) &&
        !ref.read(effectiveLocalOnlyProvider)) {
      try {
        targetGuest = await ref
            .read(groupMemberRepositoryProvider)
            .isDeviceGuestUser(linkedMember.userId);
        guestKnown = true;
      } catch (error, stackTrace) {
        Log.debug(
          'isDeviceGuestUser failed',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    if (!context.mounted) return;
    if (!canManage && !isSelfGuest && !targetGuest) return;
    final canElevate =
        canManage && myRole == GroupRole.owner && guestKnown && !targetGuest;
    final action = await showActionSheet<String>(
      context,
      title: participant.name,
      centerInFullViewport: true,
      actions: [
        if (canManage || isSelfGuest)
          SheetAction(
            value: 'edit',
            label: 'edit_name'.tr(),
            leading: const Icon(Icons.edit_outlined),
          ),
        if (targetGuest)
          SheetAction(
            value: 'reassign',
            label:
                (isSelfGuest ? 'guest_not_this_person' : 'guest_change_person')
                    .tr(),
            leading: const Icon(Icons.switch_account_outlined),
          ),
        if (canElevate) ...[
          SheetAction(
            value: 'role',
            label: 'change_role'.tr(),
            leading: const Icon(Icons.manage_accounts_outlined),
          ),
          SheetAction(
            value: 'transfer',
            label: 'transfer_ownership'.tr(),
            leading: const Icon(Icons.swap_horiz),
          ),
        ],
        if (canManage)
          SheetAction(
            value: 'kick',
            label: targetGuest
                ? 'guest_remove_keep_person'.tr()
                : 'kick_member'.tr(),
            leading: const Icon(Icons.person_remove_outlined),
            destructive: true,
          ),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _showEditParticipant(context, ref, participant);
      return;
    }
    if (action == 'reassign') {
      await _reassignGuestIdentity(
        context,
        ref,
        groupId,
        linkedMember,
        participant,
        members,
        participants,
        isSelf: isSelfGuest,
      );
      return;
    }
    await _onMemberAction(context, ref, action, linkedMember);
  }

  Future<void> _reassignGuestIdentity(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    GroupMember member,
    Participant current,
    List<GroupMember> members,
    List<Participant> participants, {
    required bool isSelf,
  }) async {
    final taken = {
      for (final m in members)
        if (m.participantId != null && m.userId != member.userId)
          m.participantId!,
    };
    final people = [
      for (final person in participants)
        if (person.leftAt == null &&
            person.id != current.id &&
            (person.userId == null || person.userId == member.userId) &&
            !taken.contains(person.id))
          {'id': person.id, 'name': person.name, 'avatar_id': person.avatarId},
    ];
    final identity = await showGuestJoinIdentitySheet(
      context,
      people: people,
      titleKey: isSelf ? 'guest_not_this_person' : 'guest_change_person',
      confirmKey: 'guest_reassign_confirm',
    );
    if (identity == null || !context.mounted) return;
    try {
      await ref
          .read(groupMemberRepositoryProvider)
          .reassignGuestParticipant(
            groupId,
            userId: member.userId,
            participantId: identity.participantId,
            newParticipantName: identity.name,
          );
      final resolvedName = identity.displayName?.trim();
      if (isSelf && resolvedName != null && resolvedName.isNotEmpty) {
        await ref.read(authServiceProvider).updateProfile(name: resolvedName);
      }
      await ref.read(dataSyncServiceProvider.notifier).syncNow();
      if (context.mounted) {
        context.showSuccess('guest_reassign_done'.tr());
      }
    } catch (error, stackTrace) {
      Log.warning(
        'Guest reassign failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (context.mounted) context.showError('generic_error'.tr());
    }
  }

  Future<void> _showLeftParticipantActions(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
  ) async {
    final action = await showActionSheet<String>(
      context,
      title: participant.name,
      centerInFullViewport: true,
      actions: [
        SheetAction(
          value: 'archive',
          label: 'archive_participant'.tr(),
          leading: const Icon(Icons.archive_outlined),
        ),
      ],
    );
    if (action != 'archive' || !context.mounted) return;
    await _showArchiveParticipant(context, ref, groupId, participant);
  }

  Future<void> _showStandaloneParticipantActions(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
    bool localOnly,
    List<GroupMember> members,
    List<Participant> participants,
  ) async {
    final action = await showActionSheet<String>(
      context,
      title: participant.name,
      centerInFullViewport: true,
      actions: [
        SheetAction(
          value: 'edit',
          label: 'edit_name'.tr(),
          leading: const Icon(Icons.edit_outlined),
        ),
        if (!localOnly)
          SheetAction(
            value: 'merge',
            label: 'merge_with_user'.tr(),
            leading: const Icon(Icons.merge_type),
          ),
        SheetAction(
          value: 'delete',
          label: 'delete_participant'.tr(),
          leading: const Icon(Icons.delete_outline),
          destructive: true,
        ),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _showEditParticipant(context, ref, participant);
      return;
    }
    if (action == 'delete') {
      await _showDeleteParticipant(context, ref, groupId, participant);
      return;
    }
    if (action == 'merge') {
      await _showMergeWithUser(
        context,
        ref,
        groupId,
        participant,
        members,
        participants,
      );
    }
  }

  Future<void> _showArchiveParticipant(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'archive_participant'.tr(),
      content: 'archive_participant_confirm'.tr().replaceAll(
        '{name}',
        isolateBidi(participant.name),
      ),
      confirmLabel: 'archive_participant'.tr(),
      isDestructive: true,
      centerInFullViewport: true,
    );
    if (ok == true && context.mounted) {
      try {
        await _preserveHouseholdOnParticipantRemoval(ref, groupId, participant);
        await ref
            .read(participantRepositoryProvider)
            .archive(groupId, participant.id);
        if (!ref.read(effectiveLocalOnlyProvider)) {
          await ref.read(dataSyncServiceProvider.notifier).syncNow();
        }
        await fireCelebration(
          ref,
          CelebrationKind.personLeft,
          dedupeKey: CelebrationKeys.personLeft(groupId, participant.id),
        );
        if (context.mounted) {
          context.showSuccess('archive_participant'.tr());
        }
      } catch (e, st) {
        Log.warning('Archive participant failed', error: e, stackTrace: st);
        if (context.mounted) {
          context.showError('generic_error'.tr());
        }
      }
    }
  }

  Future<void> _showEditParticipant(
    BuildContext context,
    WidgetRef ref,
    Participant participant,
  ) async {
    final newName = await showTextInputSheet(
      context,
      title: 'participant_name'.tr(),
      hint: 'participant_name'.tr(),
      initialValue: participant.name,
      maxLength: FormValidators.participantNameMax,
      centerInFullViewport: true,
    );
    if (newName != null &&
        FormValidators.participantName(newName) == null &&
        context.mounted) {
      await ref
          .read(participantRepositoryProvider)
          .update(participant.copyWith(name: newName));
    }
  }

  static bool _participantUsedInExpenses(
    String participantId,
    List<Expense> expenses,
  ) {
    for (final e in expenses) {
      if (e.payerParticipantId == participantId) return true;
      if (e.splitShares.containsKey(participantId)) return true;
      if (e.toParticipantId == participantId) return true;
    }
    return false;
  }

  /// Promote a removed parent’s direct branches and carry its unresolved net
  /// balance to those branches before the participant is archived.  This is
  /// intentionally done before the membership/archive RPC so the local and
  /// online paths keep the same valid tree at every intermediate state.
  Future<void> _preserveHouseholdOnParticipantRemoval(
    WidgetRef ref,
    String groupId,
    Participant participant,
  ) async {
    final group = await ref.read(groupRepositoryProvider).getById(groupId);
    final allParticipants = await ref
        .read(participantRepositoryProvider)
        .getByGroupId(groupId);
    final children =
        allParticipants
            .where((p) => p.parentParticipantId == participant.id)
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    if (children.isEmpty) return;

    if (group?.householdCountingEnabled == true) {
      final existingReassignments = await ref
          .read(householdBalanceReassignmentRepositoryProvider)
          .getByGroupId(groupId);
      final expenses = await ref
          .read(expenseRepositoryProvider)
          .getByGroupId(groupId);
      final parentBalance =
          HouseholdService.applyReassignments(
            balances: computeBalances(
              allParticipants,
              expenses,
              group!.currencyCode,
            ),
            reassignments: existingReassignments,
          ).firstWhere(
            (balance) => balance.participantId == participant.id,
            orElse: () => ParticipantBalance(
              participantId: participant.id,
              balanceCents: 0,
              currencyCode: group.currencyCode,
            ),
          );
      final weights = <String, int>{
        for (final child in children)
          child.id: HouseholdService.subtreeSize(child.id, allParticipants),
      };
      final totalWeight = weights.values.fold<int>(0, (a, b) => a + b);
      var assigned = 0;
      for (var i = 0; i < children.length; i++) {
        final child = children[i];
        final amount = i == children.length - 1
            ? parentBalance.balanceCents - assigned
            : (parentBalance.balanceCents * weights[child.id]! / totalWeight)
                  .round();
        assigned += amount;
        await ref
            .read(householdBalanceReassignmentRepositoryProvider)
            .create(
              groupId: groupId,
              sourceParticipantId: participant.id,
              targetParticipantId: child.id,
              amountCents: amount,
            );
      }
    }

    for (final child in children) {
      await ref
          .read(participantRepositoryProvider)
          .update(child.copyWith(clearParentParticipantId: true));
    }
  }

  Future<void> _showDeleteParticipant(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'delete_participant'.tr(),
      content: 'delete_participant_confirm'.tr().replaceAll(
        '{name}',
        isolateBidi(participant.name),
      ),
      confirmLabel: 'delete'.tr(),
      isDestructive: true,
      centerInFullViewport: true,
    );
    if (ok == true && context.mounted) {
      try {
        // Load expenses from DB so we know if this participant is used (archive vs delete).
        List<Expense> expenses;
        try {
          expenses = await ref
              .read(expenseRepositoryProvider)
              .getByGroupId(groupId);
          Log.info(
            'Remove participant: expenses loaded count=${expenses.length}',
          );
        } catch (e, st) {
          Log.warning(
            'Remove participant: failed to load expenses',
            error: e,
            stackTrace: st,
          );
          expenses = <Expense>[];
        }
        if (!context.mounted) return;
        Log.info(
          'Remove participant: groupId=$groupId participantId=${participant.id} name="${participant.name}" userId=${participant.userId} '
          'expensesCount=${expenses.length}',
        );
        for (final e in expenses) {
          final asPayer = e.payerParticipantId == participant.id;
          final inSplit = e.splitShares.containsKey(participant.id);
          final asTo = e.toParticipantId == participant.id;
          if (asPayer || inSplit || asTo) {
            Log.info(
              '  expense ${e.id}: payer=${e.payerParticipantId} toParticipantId=${e.toParticipantId} '
              'splitKeys=${e.splitShares.keys.toList()} -> asPayer=$asPayer inSplit=$inSplit asTo=$asTo',
            );
          }
        }
        final usedInExpenses = _participantUsedInExpenses(
          participant.id,
          expenses,
        );
        final allParticipants = await ref
            .read(participantRepositoryProvider)
            .getByGroupId(groupId);
        final children = allParticipants
            .where((p) => p.parentParticipantId == participant.id)
            .toList();
        // Reassignment rows are immutable history.  A participant referenced
        // by one can no longer be hard-deleted because the foreign key must
        // remain resolvable for balance reconstruction.
        final existingReassignments = await ref
            .read(householdBalanceReassignmentRepositoryProvider)
            .getByGroupId(groupId);
        final referencedByReassignment = existingReassignments.any(
          (r) =>
              r.sourceParticipantId == participant.id ||
              r.targetParticipantId == participant.id,
        );
        if (children.isNotEmpty && participant.leftAt == null) {
          await _preserveHouseholdOnParticipantRemoval(
            ref,
            groupId,
            participant,
          );
        }
        Log.info(
          'Remove participant: usedInExpenses=$usedInExpenses -> ${usedInExpenses ? "archive" : "delete"}',
        );
        // Household roots are retained so historical expenses keep the
        // original name. Promote direct children before marking the parent as
        // left; this keeps the directory valid for future expenses.
        // The helper above already promoted direct branches.  Keep the
        // fallback for a participant that was already archived or when the
        // group is not in household mode.
        if (children.isNotEmpty && participant.leftAt != null) {
          for (final child in children) {
            await ref
                .read(participantRepositoryProvider)
                .update(child.copyWith(clearParentParticipantId: true));
          }
        }
        if (usedInExpenses ||
            children.isNotEmpty ||
            referencedByReassignment ||
            participant.leftAt != null ||
            participant.unnamedDependentCount > 0) {
          await ref
              .read(participantRepositoryProvider)
              .archive(groupId, participant.id);
          if (!ref.read(effectiveLocalOnlyProvider)) {
            await ref.read(dataSyncServiceProvider.notifier).syncNow();
          }
          await fireCelebration(
            ref,
            CelebrationKind.personLeft,
            dedupeKey: CelebrationKeys.personLeft(groupId, participant.id),
          );
          if (context.mounted) {
            context.showSuccess(
              'household_left_status'.tr(namedArgs: {'name': participant.name}),
            );
          }
        } else {
          await ref.read(participantRepositoryProvider).delete(participant.id);
          await fireCelebration(
            ref,
            CelebrationKind.personLeft,
            dedupeKey: CelebrationKeys.personLeft(groupId, participant.id),
          );
        }
      } catch (e, st) {
        Log.warning('Delete participant failed', error: e, stackTrace: st);
        if (context.mounted) {
          context.showError('generic_error'.tr());
        }
      }
    }
  }

  Future<void> _showMergeWithUser(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
    List<GroupMember> members,
    List<Participant> participants,
  ) async {
    final options = <SheetPickerOption<GroupMember>>[];
    for (final m in members) {
      Participant? linked;
      if (m.participantId != null) {
        try {
          linked = participants.firstWhere((p) => p.id == m.participantId);
        } catch (_) {
          linked = null;
        }
      }
      final label = linked?.name ?? 'group_member'.tr();
      options.add(
        SheetPickerOption(
          value: m,
          label: label,
          subtitle: _roleLabel(m.role),
          leading: ParticipantAvatar(
            name: label,
            avatarId: linked?.avatarId,
            radius: 16,
          ),
        ),
      );
    }
    final chosen = await showOptionPickerSheet<GroupMember>(
      context,
      title: 'merge_with_user'.tr(),
      options: options,
    );
    if (chosen == null || !context.mounted) return;
    final confirmed = await showConfirmSheet(
      context,
      title: 'merge_with_user'.tr(),
      content: 'merge_with_user_confirm'.tr().replaceAll(
        '{name}',
        isolateBidi(participant.name),
      ),
      confirmLabel: 'merge_with_user'.tr(),
      isDestructive: true,
      centerInFullViewport: true,
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(groupMemberRepositoryProvider)
          .mergeParticipantWithMember(groupId, participant.id, chosen.id);
      if (!ref.read(effectiveLocalOnlyProvider)) {
        await ref.read(dataSyncServiceProvider.notifier).syncNow();
      }
      if (context.mounted) {
        context.showSuccess('merge_with_user_success'.tr());
      }
    } catch (e, st) {
      Log.warning('Merge participant failed', error: e, stackTrace: st);
      if (context.mounted) context.showError('generic_error'.tr());
    }
  }

  Future<void> _onMemberAction(
    BuildContext context,
    WidgetRef ref,
    String action,
    GroupMember member,
  ) async {
    switch (action) {
      case 'role':
        await _showChangeRole(context, ref, member);
        break;
      case 'transfer':
        await _showTransferOwnership(context, ref, member.id);
        break;
      case 'kick':
        await _showKickMember(context, ref, member);
        break;
    }
  }

  Future<void> _showChangeRole(
    BuildContext context,
    WidgetRef ref,
    GroupMember member,
  ) async {
    final role = await showOptionPickerSheet<GroupRole>(
      context,
      title: 'change_role'.tr(),
      selected: member.role == 'admin' ? GroupRole.admin : GroupRole.member,
      options: [
        SheetPickerOption(value: GroupRole.admin, label: 'group_admin'.tr()),
        SheetPickerOption(value: GroupRole.member, label: 'group_member'.tr()),
      ],
    );
    if (role != null && context.mounted) {
      try {
        await ref
            .read(groupMemberRepositoryProvider)
            .updateRole(groupId, member.id, role);
        if (!ref.read(effectiveLocalOnlyProvider)) {
          await ref.read(dataSyncServiceProvider.notifier).syncNow();
        }
      } catch (e, st) {
        Log.warning('Change role failed', error: e, stackTrace: st);
        if (context.mounted) {
          context.showError('generic_error'.tr());
        }
      }
    }
  }

  Future<void> _showTransferOwnership(
    BuildContext context,
    WidgetRef ref,
    String memberId,
  ) async {
    try {
      await ref
          .read(groupMemberRepositoryProvider)
          .transferOwnership(groupId, memberId);
      if (!ref.read(effectiveLocalOnlyProvider)) {
        await ref.read(dataSyncServiceProvider.notifier).syncNow();
      }
      if (context.mounted) {
        context.showSuccess('ownership_transferred'.tr());
      }
    } catch (e, st) {
      Log.warning('Transfer failed', error: e, stackTrace: st);
      if (context.mounted) {
        context.showError('generic_error'.tr());
      }
    }
  }

  Future<void> _showKickMember(
    BuildContext context,
    WidgetRef ref,
    GroupMember member,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'kick_member'.tr(),
      content: 'kick_member_confirm'.tr(),
      confirmLabel: 'kick_member'.tr(),
      isDestructive: true,
      centerInFullViewport: true,
    );
    if (ok == true && context.mounted) {
      try {
        final participantId = member.participantId;
        if (participantId != null) {
          final participant = await ref
              .read(participantRepositoryProvider)
              .getById(participantId);
          if (participant != null) {
            // The kick RPC archives the linked participant.  Reparent and
            // carry any unresolved household balance first so the server
            // never exposes an archived parent with dangling active branches.
            await _preserveHouseholdOnParticipantRemoval(
              ref,
              groupId,
              participant,
            );
          }
        }
        await ref
            .read(groupMemberRepositoryProvider)
            .kickMember(groupId, member.id);
        // Sync so local DB gets updated (RPC only changes server); then invalidate so UI refreshes.
        if (!ref.read(effectiveLocalOnlyProvider)) {
          await ref.read(dataSyncServiceProvider.notifier).syncNow();
        }
        if (!context.mounted) return;
        if (participantId != null) {
          await fireCelebration(
            ref,
            CelebrationKind.personLeft,
            dedupeKey: CelebrationKeys.personLeft(groupId, participantId),
          );
        }
        if (!context.mounted) return;
        context.showSuccess('kick_member'.tr());
      } catch (e, st) {
        Log.warning('Kick failed', error: e, stackTrace: st);
        if (context.mounted) {
          context.showError('generic_error'.tr());
        }
      }
    }
  }
}

/// Date section header with trailing filter tools.
///
/// Keeps [tools] on the same row as the date when they fit; otherwise places
/// tools on a row above the date.
class _DateHeaderWithTools extends StatefulWidget {
  const _DateHeaderWithTools({required this.dateLabel, required this.tools});

  final String dateLabel;
  final Widget tools;

  @override
  State<_DateHeaderWithTools> createState() => _DateHeaderWithToolsState();
}

class _DateHeaderWithToolsState extends State<_DateHeaderWithTools> {
  final GlobalKey _toolsKey = GlobalKey();
  bool _stackToolsAbove = false;

  static const double _barAndGap = 11; // accent bar + spacing
  static const double _minDateWidth = 80;

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant _DateHeaderWithTools oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleMeasure();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measure();
    });
  }

  void _measure() {
    final toolsBox = _toolsKey.currentContext?.findRenderObject() as RenderBox?;
    final selfBox = context.findRenderObject() as RenderBox?;
    if (toolsBox == null || !toolsBox.hasSize) return;
    if (selfBox == null || !selfBox.hasSize) return;

    final maxWidth = selfBox.size.width;
    final toolsWidth = toolsBox.size.width;
    final availableForDate = maxWidth - _barAndGap - 8 - toolsWidth;
    final shouldStack = availableForDate < _minDateWidth;

    if (shouldStack != _stackToolsAbove) {
      setState(() => _stackToolsAbove = shouldStack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tools = KeyedSubtree(key: _toolsKey, child: widget.tools);

    if (_stackToolsAbove) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: AlignmentDirectional.centerEnd, child: tools),
          const SizedBox(height: 10),
          SafaehSectionHeader(label: widget.dateLabel),
        ],
      );
    }

    return SafaehSectionHeader(label: widget.dateLabel, trailing: tools);
  }
}

/// Sealed-like item types for virtualized expense list.
sealed class _ExpenseListItem {
  const _ExpenseListItem();
}

class _ExpenseListToolsItem extends _ExpenseListItem {
  const _ExpenseListToolsItem({this.firstDate});

  /// When set, shown on the tools row (same line as chips when space allows).
  final DateTime? firstDate;
}

class _ExpenseListEmptyFilterItem extends _ExpenseListItem {
  const _ExpenseListEmptyFilterItem();
}

/// Person row for the People tab — matches expense-detail person cards.
class _PeoplePersonCard extends StatelessWidget {
  final String name;
  final String? avatarId;
  final String? subtitle;
  final bool muted;
  final Widget? trailing;

  const _PeoplePersonCard({
    super.key,
    required this.name,
    this.avatarId,
    this.subtitle,
    this.muted = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final mutedColor = colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: muted
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.55)
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          ParticipantAvatar(
            name: name,
            avatarId: avatarId,
            backgroundColor: muted
                ? colorScheme.surfaceContainerHighest
                : colorScheme.secondaryContainer.withValues(alpha: 0.7),
            foregroundColor: muted
                ? mutedColor
                : colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SafaehUserText(
                  name,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: muted ? mutedColor : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.8,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      subtitle!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: mutedColor,
                        fontWeight: FontWeight.w600,
                        fontStyle: muted ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _ExpenseListSummaryItem extends _ExpenseListItem {
  final int myShareCents;
  final int youPaidCents;
  final int totalCents;
  _ExpenseListSummaryItem({
    required this.myShareCents,
    required this.youPaidCents,
    required this.totalCents,
  }) : super();
}

class _ExpenseListDateHeaderItem extends _ExpenseListItem {
  final DateTime date;
  _ExpenseListDateHeaderItem(this.date) : super();
}

class _ExpenseListExpenseItem extends _ExpenseListItem {
  final Expense expense;
  _ExpenseListExpenseItem(this.expense) : super();
}

Future<void> _showAddParticipant(
  BuildContext context,
  WidgetRef ref,
  String groupId,
  int currentCount,
) async {
  final name = await showTextInputSheet(
    context,
    title: 'add_participant'.tr(),
    hint: 'participant_name'.tr(),
    maxLength: FormValidators.participantNameMax,
    centerInFullViewport: true,
  );
  if (name != null &&
      FormValidators.participantName(name) == null &&
      context.mounted) {
    if (!await confirmPlusGatedMutation(
      context,
      ref,
      action: PlusGateAction.addPerson,
      groupId: groupId,
    )) {
      return;
    }
    if (!context.mounted) return;
    // Defer create to the next frame so the sheet overlay is fully disposed
    // before any provider/stream updates. Otherwise Flutter can hit
    // _dependents.isEmpty when the Directionality is deactivated while the
    // overlay still has dependents. Deferring keeps tests and production
    // consistent.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!context.mounted) return;
      try {
        await ref
            .read(participantRepositoryProvider)
            .create(groupId, name, currentCount);
      } catch (e, st) {
        Log.warning('Add participant failed', error: e, stackTrace: st);
        if (context.mounted) context.showError('generic_error'.tr());
      }
    });
  }
}
