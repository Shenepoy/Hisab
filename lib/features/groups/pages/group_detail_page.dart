import 'package:hisab/core/widgets/hisab_logo_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:custom_sliding_segmented_control/custom_sliding_segmented_control.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/database/local_transaction.dart';
import '../../../core/celebration/celebration_controller.dart';
import '../../../core/celebration/celebration_kind.dart';
import '../../../core/layout/content_aligned_app_bar.dart';
import '../../../core/layout/content_aligned_fab_location.dart';
import '../../../core/layout/constrained_content.dart';
import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/layout/responsive_sheet.dart';
import '../../../core/platform/ui_perf.dart';
import '../providers/groups_provider.dart';
import '../providers/group_member_provider.dart';
import '../widgets/expense_summary_card.dart';
import '../widgets/personal_budget_summary.dart';
import '../widgets/group_section_header.dart';
import '../../../core/repository/repository_providers.dart';
import '../../../core/repository/expense_batch_repository.dart';
import '../../../core/navigation/decorative_route.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/route_transition_ready.dart';
import '../../../core/widgets/missing_route_page.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/services/settle_up_service.dart';
import '../../../core/services/household_service.dart';
import '../../../core/utils/expense_totals.dart';
import '../../../core/utils/form_validators.dart';
import '../../../core/utils/numeric_input.dart';
import '../../../core/utils/user_text.dart';
import '../../../core/widgets/amount_with_secondary_display.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/participant_avatar.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/sheet_option_tile.dart';
import '../../../core/widgets/anchored_dropdown_chip.dart';
import '../../../core/widgets/toast.dart';
import '../../../core/widgets/user_text.dart';
import '../../expenses/widgets/expense_date_range_sheet.dart';
import '../../expenses/widgets/expense_list_tile.dart';
import '../../expenses/widgets/expense_batch_sheet.dart';
import '../../expenses/category_icons.dart';
import '../providers/group_analytics_provider.dart';
import '../../balance/widgets/balance_list.dart';
import '../../../domain/domain.dart';
import '../../../domain/local_self.dart';
import '../utils/group_icon_utils.dart';

const double _kTabFabBottomClearance = 96.0;

const double _kTabListBottomSpacing = 16.0;

enum GroupDetailTab { expenses, balance, people }

/// Maps a location path to the group-detail tab index (0 expenses / 1 balance /
/// 2 people), or null when the path is not a tab URL for this group/preview.
@visibleForTesting
int? groupDetailTabIndexFromPath({
  required String path,
  required String groupId,
}) {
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
  final GroupDetailTab initialTab;

  const GroupDetailPage({
    super.key,
    required this.groupId,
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
            return const Scaffold(body: Center(child: HisabLogoLoader()));
          }
          return const MissingRoutePage(
            titleKey: 'group_not_found',
            messageKey: 'group_not_found_message',
          );
        }
        return _GroupDetailContent(group: group, initialTab: widget.initialTab);
      },
      loading: (context) =>
          const Scaffold(body: Center(child: HisabLogoLoader())),
    );
  }
}

class _GroupDetailContent extends ConsumerStatefulWidget {
  final Group group;
  final GroupDetailTab initialTab;

  const _GroupDetailContent({required this.group, required this.initialTab});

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
    return groupDetailTabIndexFromPath(path: path, groupId: widget.group.id);
  }

  String _targetPathForTabIndex(int index) {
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
    ref.invalidate(futureGroupProvider(widget.group.id));
    ref.invalidate(expensesByGroupProvider(widget.group.id));
    ref.invalidate(participantsByGroupProvider(widget.group.id));
    ref.invalidate(tagsByGroupProvider(widget.group.id));
    ref.invalidate(membersByGroupProvider(widget.group.id));
    ref.invalidate(myRoleInGroupProvider(widget.group.id));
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
        CircleAvatar(
          radius: 18,
          backgroundColor: groupColor,
          child: iconData != null
              ? Icon(iconData, size: 20, color: avatarFg)
              : Text(
                  letter,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: avatarFg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: UserText(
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
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.archive_outlined,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                (widget.group.isPersonal ? 'list_archived' : 'group_archived')
                    .tr(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _buildFAB(
    BuildContext context,
    int index,
    GroupRole? myRole,
    bool localOnly,
  ) {
    final isOwnerOrAdmin = true;
    final canAddExpense = isOwnerOrAdmin || widget.group.allowMemberAddExpense;

    if (index == 0) {
      if (widget.group.isArchived ||
          widget.group.isSettlementFrozen ||
          !canAddExpense) {
        return null;
      }
      return FloatingActionButton.extended(
        key: const Key('group_add_expense_fab'),
        icon: const Icon(Icons.add),
        label: Text('add_expense'.tr()),
        shape: const StadiumBorder(),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        elevation: 2,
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

  @override
  Widget build(BuildContext context) {
    ensureRouteReady(context);
    const localOnly = true;
    final myRoleAsync = ref.watch(myRoleInGroupProvider(widget.group.id));
    final myRole = myRoleAsync.value;

    final canPop = routerCanPop(context);
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _navigateBack();
      },
      child: LayoutBuilder(
        builder: (context, layoutConstraints) {
          if (!routeReady) {
            return Scaffold(
              appBar: ContentAlignedAppBar(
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
            floatingActionButtonLocation: ContentAlignedFabLocation.of(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
            ),
            appBar: ContentAlignedAppBar(
              contentAreaWidth: layoutConstraints.maxWidth,
              centerTitle: false,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _navigateBack,
              ),
              title: _buildAppBarTitle(context),
              actions: [
                PopupMenuButton<String>(
                  key: const Key('group_detail_menu'),
                  icon: const Icon(Icons.more_vert),
                  onSelected: context.push,
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: RoutePaths.groupAnalytics(widget.group.id),
                      child: Text('analytics'.tr()),
                    ),
                    PopupMenuItem(
                      value: RoutePaths.groupSettings(widget.group.id),
                      child: Text('settings'.tr()),
                    ),
                  ],
                ),
              ],
            ),
            body: ConstrainedContent(
              child: Column(
                children: [
                  if (widget.group.isArchived) _buildArchivedBanner(context),
                  if (widget.group.isPersonal) ...[
                    PersonalBudgetSummary(group: widget.group),
                    Expanded(
                      child: _ExpensesTab(
                        groupId: widget.group.id,
                        group: widget.group,
                        onRefresh: _onRefresh,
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
                                                : colorScheme.onSurfaceVariant,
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
                                                : colorScheme.onSurfaceVariant,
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
                                                : colorScheme.onSurfaceVariant,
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
                              ),
                              1 => _BalanceTab(
                                groupId: widget.group.id,
                                onRefresh: _onRefresh,
                              ),
                              _ => _PeopleTab(
                                groupId: widget.group.id,
                                group: widget.group,
                                onRefresh: _onRefresh,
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
          );
        },
      ),
    );
  }
}

class _ExpensesTab extends ConsumerStatefulWidget {
  final String groupId;
  final Group group;
  final Future<void> Function() onRefresh;

  const _ExpensesTab({
    required this.groupId,
    required this.group,
    required this.onRefresh,
  });

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static Widget _buildError(WidgetRef ref, String groupId, Object error) {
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
  bool _selectingExpenses = false;
  final _selectedExpenses = <String>{};
  String? _selectionAnchor;

  void _stopSelectingExpenses() => setState(() {
    _selectingExpenses = false;
    _selectedExpenses.clear();
    _selectionAnchor = null;
  });

  void _toggleExpense(Expense expense, List<Expense> choices) => setState(() {
    _selectingExpenses = true;
    final anchor = choices.indexWhere((item) => item.id == _selectionAnchor);
    final target = choices.indexWhere((item) => item.id == expense.id);
    if (HardwareKeyboard.instance.isShiftPressed &&
        anchor >= 0 &&
        target >= 0) {
      final start = anchor < target ? anchor : target;
      final end = anchor > target ? anchor : target;
      _selectedExpenses.addAll(
        choices.getRange(start, end + 1).map((item) => item.id),
      );
    } else if (!_selectedExpenses.remove(expense.id)) {
      _selectedExpenses.add(expense.id);
    }
    _selectionAnchor = expense.id;
  });

  Future<void> _reviewSelectedExpenses({
    required bool deleting,
    required List<Expense> selected,
    required List<ExpenseTag> categories,
    required List<Participant> people,
    required Map<String, String> names,
  }) async {
    final group = widget.group;
    Future<void> commit(List<ExpenseBatchChange> changes) async {
      if (!mounted || widget.groupId != group.id) {
        throw const ExpenseBatchAccessDenied();
      }
      final repository = ref.read(expenseBatchRepositoryProvider);
      if (repository == null) throw const ExpenseBatchAccessDenied();
      await repository.commitBatch(changes);
    }

    final saved = deleting
        ? await showExpenseBatchReview(
            context,
            changes: [
              for (final expense in selected) (before: expense, after: null),
            ],
            names: names,
            categories: categories,
            listCurrency: group.currencyCode,
            commit: commit,
          )
        : await showExpenseBatchEditor(
            context,
            expenses: selected,
            names: names,
            categories: categories,
            listCurrency: group.currencyCode,
            commit: commit,
            payers: [
              if (!group.isPersonal)
                for (final person in people)
                  if (person.leftAt == null) person,
            ],
          );
    if (!mounted || saved == null) return;
    setState(() {
      _selectedExpenses.removeAll(saved);
      if (_selectedExpenses.isEmpty) {
        _selectingExpenses = false;
        _selectionAnchor = null;
      }
    });
    context.showSuccess(
      (deleting ? 'bulk_expense_deleted' : 'bulk_expense_saved').tr(
        args: [saved.length.toString()],
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _ExpensesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.groupId != oldWidget.groupId) {
      _selectingExpenses = false;
      _selectedExpenses.clear();
      _selectionAnchor = null;
    }
  }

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

    final expensesAsync = ref.watch(expensesByGroupProvider(groupId));
    final participantsAsync = ref.watch(participantsByGroupProvider(groupId));
    final myMemberAsync = ref.watch(myMemberInGroupProvider(groupId));
    final tagsAsync = ref.watch(tagsByGroupProvider(groupId));
    final customTags = tagsAsync.value ?? [];
    final canSelect = canBatchChangeExpenses(group, GroupRole.owner);
    final selecting = canSelect && _selectingExpenses;

    return participantsAsync.when(
      data: (participants) {
        final nameOf = {for (final p in participants) p.id: p.name};
        final currentUserParticipantId =
            myMemberAsync.asData?.value?.participantId ??
            localSelfParticipantId(group, participants);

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
            final choices = sorted
                .where(
                  (expense) =>
                      expense.transactionType == TransactionType.expense,
                )
                .toList();
            final selected = selecting
                ? expenses
                      .where(
                        (expense) =>
                            _selectedExpenses.contains(expense.id) &&
                            expense.transactionType == TransactionType.expense,
                      )
                      .toList()
                : const <Expense>[];
            final hasSelectable =
                canSelect &&
                expenses.any(
                  (expense) =>
                      expense.transactionType == TransactionType.expense,
                );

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
            final dateFormat = DateFormat.yMMMMd(context.locale.toString());
            String dateLabel(DateTime date) =>
                toWesternDigits(dateFormat.format(date));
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

            String categoryLabel(String? tag) {
              if (tag == null || tag.trim().isEmpty) return 'no_category'.tr();
              final resolved = resolveTagLabel(tag, customTags);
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
                  knowsSelf: currentUserParticipantId != null,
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
                compact: _tagFilter == null,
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
              Future<void> pickRange() async {
                final result = await showExpenseDateRangeSheet(
                  context,
                  initial: _dateRangeFilter,
                  firstDate: earliestDate,
                  lastDate: pickerLastDate,
                );
                if (!mounted || result == null) return;
                setState(() => _dateRangeFilter = result.range);
              }

              // The label only matters once a range is chosen.
              if (!active) {
                return IconButton(
                  tooltip: dateChipLabel(),
                  icon: const Icon(Icons.calendar_today_rounded),
                  color: cs.onSurface,
                  onPressed: pickRange,
                );
              }
              return Material(
                color: bg,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: pickRange,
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
                          child: UserText(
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
              return Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_searchExpanded) searchIconButton(),
                  dateFilterChip(),
                  if (includeCategory) categoryFilterChip(),
                  if (hasSelectable && !selecting)
                    IconButton(
                      key: const ValueKey('bulk_expense_start'),
                      tooltip: 'bulk_expense_select'.tr(),
                      icon: const Icon(Icons.checklist_rounded),
                      onPressed: () =>
                          setState(() => _selectingExpenses = true),
                    ),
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

            final content = RefreshIndicator(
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
                                dateLabel: dateLabel(item.firstDate!),
                                tools: chips,
                                compact:
                                    _tagFilter == null &&
                                    _dateRangeFilter == null,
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
                                  if (item.knowsSelf) ...[
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ExpenseSummaryCard(
                                            label: 'your_share'.tr(),
                                            value:
                                                '${CurrencyFormatter.formatCompactCents(item.myShareCents)} $currencyCode',
                                            valueWidget:
                                                AmountWithSecondaryDisplay(
                                                  amountCents:
                                                      item.myShareCents,
                                                  groupCurrencyCode:
                                                      currencyCode,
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
                                                  amountCents:
                                                      item.youPaidCents,
                                                  groupCurrencyCode:
                                                      currencyCode,
                                                  showSecondary: false,
                                                  softWrap: false,
                                                  maxLines: 1,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                  ],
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
                        child: GroupSectionHeader(label: dateLabel(item.date)),
                      );
                    case _ExpenseListExpenseItem():
                      final expense = item.expense;
                      final selectable =
                          canSelect &&
                          expense.transactionType == TransactionType.expense;
                      final checked = selecting && selectable
                          ? _selectedExpenses.contains(expense.id)
                          : null;
                      return Semantics(
                        checked: checked,
                        child: GestureDetector(
                          onLongPress: selectable
                              ? () => _toggleExpense(expense, choices)
                              : null,
                          child: ExpenseListTile(
                            key: ValueKey(expense.id),
                            expense: expense,
                            payerName:
                                nameOf[expense.payerParticipantId] ??
                                expense.payerParticipantId,
                            toParticipantName: expense.toParticipantId == null
                                ? null
                                : nameOf[expense.toParticipantId!],
                            icon: checked == null
                                ? iconForExpenseTag(expense.tag, customTags)
                                : (checked
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank),
                            customTags: customTags,
                            showPaidBy: !group.isPersonal,
                            // Nobody else pays in a personal list, so the
                            // category is the useful second line.
                            detailLine: group.isPersonal
                                ? categoryLabel(expense.tag)
                                : null,
                            groupCurrencyCode: group.currencyCode,
                            onTap: () {
                              if (selecting) {
                                if (selectable) {
                                  _toggleExpense(expense, choices);
                                }
                                return;
                              }
                              context.push(
                                RoutePaths.groupExpenseDetail(
                                  groupId,
                                  expense.id,
                                ),
                              );
                            },
                          ),
                        ),
                      );
                  }
                },
              ),
            );
            if (!selecting) return content;
            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _stopSelectingExpenses();
              },
              child: Column(
                children: [
                  ExpenseBatchToolbar(
                    selected: selected.length,
                    matching: choices.length,
                    filtered: hasActiveListFilters,
                    allMatchingSelected: choices.every(
                      (expense) => _selectedExpenses.contains(expense.id),
                    ),
                    onSelectMatching: () => setState(
                      () => _selectedExpenses.addAll(
                        choices.map((expense) => expense.id),
                      ),
                    ),
                    onClose: _stopSelectingExpenses,
                    onEdit: () => _reviewSelectedExpenses(
                      deleting: false,
                      selected: selected,
                      categories: customTags,
                      people: participants,
                      names: nameOf,
                    ),
                    onDelete: () => _reviewSelectedExpenses(
                      deleting: true,
                      selected: selected,
                      categories: customTags,
                      people: participants,
                      names: nameOf,
                    ),
                  ),
                  Expanded(child: content),
                ],
              ),
            );
          },
          loading: () => const Center(child: HisabLogoLoader()),
          error: (e, st) => _ExpensesTab._buildError(ref, groupId, e),
        );
      },
      loading: () => const Center(child: HisabLogoLoader()),
      error: (e, st) => _ExpensesTab._buildError(ref, groupId, e),
    );
  }
}

class _BalanceTab extends ConsumerWidget {
  final String groupId;
  final Future<void> Function() onRefresh;

  const _BalanceTab({required this.groupId, required this.onRefresh});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BalanceList(
      groupId: groupId,
      onRefresh: onRefresh,
      readOnlyMode: false,
    );
  }
}

class _PeopleTab extends ConsumerStatefulWidget {
  final String groupId;
  final Group group;
  final Future<void> Function() onRefresh;

  const _PeopleTab({
    required this.groupId,
    required this.group,
    required this.onRefresh,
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
    const localOnly = true;
    final participantsAsync = ref.watch(participantsByGroupProvider(groupId));
    const membersAsync = AsyncValue<List<GroupMember>>.data([]);
    final myRoleAsync = ref.watch(myRoleInGroupProvider(groupId));
    const myMemberAsync = AsyncValue<GroupMember?>.data(null);
    return participantsAsync.when(
      data: (participants) {
        return membersAsync.when(
          data: (members) {
            final theme = Theme.of(context);
            final myRole = myRoleAsync.value;
            final myParticipantId = myMemberAsync.value?.participantId;
            final isOwnerOrAdmin = true;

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
                      final hasUserId = p.userId != null;
                      final isActive = linkedMember != null;
                      final isLeft = hasUserId && !isActive;
                      final roleLabel = isActive
                          ? _roleLabel(linkedMember.role)
                          : isLeft
                          ? 'left'.tr()
                          : null;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _PeoplePersonCard(
                          key: ValueKey(p.id),
                          name: p.name,
                          avatarId: p.avatarId,
                          subtitle: roleLabel,
                          muted: isLeft,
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
                    GroupSectionHeader(label: 'past_members'.tr()),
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
          loading: () => const Center(child: HisabLogoLoader()),
          error: (e, st) {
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
      loading: () => const Center(child: HisabLogoLoader()),
      error: (e, st) {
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
      final hasUserId = p.userId != null;
      final isActive = linkedMember != null;
      final isLeft = hasUserId && !isActive;
      final roleLabel = isActive
          ? _roleLabel(linkedMember.role)
          : isLeft
          ? 'left'.tr()
          : null;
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
      final participantActionsAvailable =
          (isActive && isOwnerOrAdmin && linkedMember.role != 'owner') ||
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
            muted: isLeft,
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
    final action = await showResponsiveSheet<_HouseholdAction>(
      context: context,
      title: participant.name,
      isScrollControlled: true,
      centerInFullViewport: true,
      child: Builder(
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).padding.bottom + 16,
            ),
            child: SheetOptionList(
              children: [
                SheetOptionTile(
                  title: 'add_dependent'.tr(),
                  leading: const Icon(Icons.person_add_alt_1),
                  onTap: () =>
                      Navigator.pop(ctx, _HouseholdAction.addDependent),
                ),
                SheetOptionTile(
                  title: 'unnamed_dependents'.tr(),
                  leading: const Icon(Icons.people_outline),
                  onTap: () => Navigator.pop(ctx, _HouseholdAction.editCount),
                ),
                SheetOptionTile(
                  title: 'household_move'.tr(),
                  leading: const Icon(Icons.drive_file_move_outlined),
                  onTap: () => Navigator.pop(ctx, _HouseholdAction.move),
                ),
                if (participantActionsAvailable)
                  SheetOptionTile(
                    title: 'household_manage_participant'.tr(),
                    leading: const Icon(Icons.manage_accounts_outlined),
                    onTap: () =>
                        Navigator.pop(ctx, _HouseholdAction.participantActions),
                  ),
              ],
            ),
          ),
        ),
      ),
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
        if (isActive &&
            isOwnerOrAdmin &&
            linkedMember != null &&
            linkedMember.role != 'owner') {
          await _showActiveParticipantActions(
            context,
            ref,
            participant,
            linkedMember,
            myRole,
          );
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
    try {
      await ref
          .read(participantRepositoryProvider)
          .create(
            groupId,
            name,
            participants.length,
            parentParticipantId: parent.id,
          );
      ref.invalidate(participantsByGroupProvider(groupId));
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
      ref.invalidate(participantsByGroupProvider(participant.groupId));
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
      ref.invalidate(participantsByGroupProvider(participant.groupId));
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
    // Active member with member-management actions
    if (isActive && isOwnerOrAdmin && linkedMember!.role != 'owner') {
      return IconButton(
        icon: const Icon(Icons.more_vert),
        onPressed: () => _showActiveParticipantActions(
          context,
          ref,
          participant,
          linkedMember,
          myRole,
        ),
      );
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
    Participant participant,
    GroupMember linkedMember,
    GroupRole? myRole,
  ) async {
    final action = await showResponsiveSheet<String>(
      context: context,
      title: participant.name,
      isScrollControlled: true,
      centerInFullViewport: true,
      child: Builder(
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).padding.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!LayoutBreakpoints.isTabletOrWider(context))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: UserText(
                      participant.name,
                      style: Theme.of(ctx).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                SheetOptionList(
                  children: [
                    SheetOptionTile(
                      title: 'edit_name'.tr(),
                      leading: const Icon(Icons.edit_outlined),
                      onTap: () => Navigator.pop(ctx, 'edit'),
                    ),
                    if (myRole == GroupRole.owner) ...[
                      SheetOptionTile(
                        title: 'change_role'.tr(),
                        leading: const Icon(Icons.manage_accounts_outlined),
                        onTap: () => Navigator.pop(ctx, 'role'),
                      ),
                      SheetOptionTile(
                        title: 'transfer_ownership'.tr(),
                        leading: const Icon(Icons.swap_horiz),
                        onTap: () => Navigator.pop(ctx, 'transfer'),
                      ),
                    ],
                    SheetOptionTile(
                      title: 'kick_member'.tr(),
                      leading: Icon(
                        Icons.person_remove_outlined,
                        color: Theme.of(ctx).colorScheme.error,
                      ),
                      destructive: true,
                      onTap: () => Navigator.pop(ctx, 'kick'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _showEditParticipant(context, ref, participant);
      return;
    }
    await _onMemberAction(context, ref, action, linkedMember);
  }

  Future<void> _showLeftParticipantActions(
    BuildContext context,
    WidgetRef ref,
    String groupId,
    Participant participant,
  ) async {
    final action = await showResponsiveSheet<String>(
      context: context,
      title: participant.name,
      isScrollControlled: true,
      centerInFullViewport: true,
      child: Builder(
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).padding.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!LayoutBreakpoints.isTabletOrWider(context))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: UserText(
                      participant.name,
                      style: Theme.of(ctx).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                SheetOptionList(
                  children: [
                    SheetOptionTile(
                      title: 'archive_participant'.tr(),
                      leading: const Icon(Icons.archive_outlined),
                      onTap: () => Navigator.pop(ctx, 'archive'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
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
    final action = await showResponsiveSheet<String>(
      context: context,
      title: participant.name,
      isScrollControlled: true,
      centerInFullViewport: true,
      child: Builder(
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).padding.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!LayoutBreakpoints.isTabletOrWider(context))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: UserText(
                      participant.name,
                      style: Theme.of(ctx).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                SheetOptionList(
                  children: [
                    SheetOptionTile(
                      title: 'edit_name'.tr(),
                      leading: const Icon(Icons.edit_outlined),
                      onTap: () => Navigator.pop(ctx, 'edit'),
                    ),
                    if (!localOnly)
                      SheetOptionTile(
                        title: 'merge_with_user'.tr(),
                        leading: const Icon(Icons.merge_type),
                        onTap: () => Navigator.pop(ctx, 'merge'),
                      ),
                    SheetOptionTile(
                      title: 'delete_participant'.tr(),
                      leading: Icon(
                        Icons.delete_outline,
                        color: Theme.of(ctx).colorScheme.error,
                      ),
                      destructive: true,
                      onTap: () => Navigator.pop(ctx, 'delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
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
        await _archiveParticipantWithHousehold(ref, groupId, participant.id);
        ref.invalidate(participantsByGroupProvider(groupId));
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
      ref.invalidate(participantsByGroupProvider(groupId));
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

  Future<void> _archiveParticipantWithHousehold(
    WidgetRef ref,
    String groupId,
    String participantId,
  ) => runLocalTransaction(ref.read(powerSyncDatabaseProvider), (_) async {
    final repo = ref.read(participantRepositoryProvider);
    final participant = await repo.getById(participantId);
    if (participant == null || participant.leftAt != null) return;
    await _preserveHouseholdOnParticipantRemoval(ref, groupId, participant);
    await repo.archive(groupId, participantId);
  });

  /// Promote a removed parent’s direct branches and carry its unresolved net
  /// balance to those branches before the participant is archived.  This is
  /// intentionally done before the membership/archive RPC so the local and
  /// Keep the participant tree valid at every intermediate state.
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
      final amounts = HouseholdService.allocateBalance(
        parentBalance.balanceCents,
        weights,
      );
      for (final child in children) {
        final amount = amounts[child.id]!;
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
        final expenses = await ref
            .read(expenseRepositoryProvider)
            .getByGroupId(groupId);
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
        if (usedInExpenses ||
            children.isNotEmpty ||
            referencedByReassignment ||
            participant.leftAt != null ||
            participant.unnamedDependentCount > 0) {
          await _archiveParticipantWithHousehold(ref, groupId, participant.id);
          ref.invalidate(participantsByGroupProvider(groupId));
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
          ref.invalidate(participantsByGroupProvider(groupId));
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
      ref.invalidate(participantsByGroupProvider(groupId));
      ref.invalidate(membersByGroupProvider(groupId));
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
        ref.invalidate(membersByGroupProvider(groupId));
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
      ref.invalidate(futureGroupProvider(groupId));
      ref.invalidate(membersByGroupProvider(groupId));
      ref.invalidate(myRoleInGroupProvider(groupId));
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
        await ref
            .read(groupMemberRepositoryProvider)
            .kickMember(groupId, member.id);
        // Reload the local database after the mutation so the UI refreshes.
        if (!context.mounted) return;
        ref.invalidate(membersByGroupProvider(groupId));
        ref.invalidate(participantsByGroupProvider(groupId));
        ref.invalidate(activeParticipantsByGroupProvider(groupId));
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
class _DateHeaderWithTools extends StatelessWidget {
  const _DateHeaderWithTools({
    required this.dateLabel,
    required this.tools,
    this.compact = false,
  });

  final String dateLabel;
  final Widget tools;

  /// True when [tools] are icons only, which fit beside the date on a phone.
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final needed = compact ? 340 * scale : 520;
      if (constraints.maxWidth < needed) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: AlignmentDirectional.centerEnd, child: tools),
            const SizedBox(height: 10),
            GroupSectionHeader(label: dateLabel),
          ],
        );
      }
      return GroupSectionHeader(
        label: dateLabel,
        trailing: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth - 110),
          child: tools,
        ),
      );
    },
  );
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
                UserText(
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

  /// False when nobody in the group is known to be the user, so the two "you"
  /// amounts have no meaning.
  final bool knowsSelf;
  _ExpenseListSummaryItem({
    required this.myShareCents,
    required this.youPaidCents,
    required this.totalCents,
    required this.knowsSelf,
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
