import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:hisab/core/widgets/hisab_logo_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/constrained_content.dart';
import '../../../core/layout/content_aligned_app_bar.dart';
import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/route_transition_ready.dart';
import '../../../core/platform/ui_perf.dart';
import '../../../core/theme/accent_style.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/utils/app_dates.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/user_text.dart';
import '../../../core/widgets/anchored_dropdown_chip.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/missing_route_page.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/user_text.dart';
import '../../../domain/domain.dart';
import '../../expenses/category_icons.dart';
import '../../expenses/widgets/breakdown_pie_chart.dart';
import '../../expenses/widgets/filtered_expenses_sheet.dart';
import '../providers/group_analytics_provider.dart';
import '../widgets/group_section_header.dart';

const _kBreakdownPreviewCount = 6;

extension on AnalyticsTrendChartMode {
  String get labelKey {
    switch (this) {
      case AnalyticsTrendChartMode.totalBar:
        return 'analytics_chart_mode_total_bar';
      case AnalyticsTrendChartMode.totalLine:
        return 'analytics_chart_mode_total_line';
      case AnalyticsTrendChartMode.userComparison:
        return 'analytics_chart_mode_users_line';
      case AnalyticsTrendChartMode.categoryComparison:
        return 'analytics_chart_mode_categories_combined';
    }
  }
}

extension on AnalyticsCategoryChartMode {
  String get labelKey {
    switch (this) {
      case AnalyticsCategoryChartMode.bars:
        return 'analytics_chart_mode_bar';
      case AnalyticsCategoryChartMode.pie:
        return 'analytics_chart_mode_pie';
    }
  }
}

class GroupAnalyticsPage extends ConsumerStatefulWidget {
  const GroupAnalyticsPage({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupAnalyticsPage> createState() => _GroupAnalyticsPageState();
}

class _GroupAnalyticsPageState extends ConsumerState<GroupAnalyticsPage>
    with RouteTransitionReady {
  AnalyticsRangePreset _range = AnalyticsRangePreset.days90;
  String? _participantId;
  String? _tagId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: RoutePaths.groupDetail(widget.groupId),
        currentPath: RoutePaths.groupAnalytics(widget.groupId),
      );
      ensureRouteReady(context);
    });
  }

  @override
  void dispose() {
    disposeRouteReady();
    super.dispose();
  }

  Widget _analyticsShell(BuildContext context, {Widget? body}) {
    final groupPath = RoutePaths.groupDetail(widget.groupId);
    return LayoutBuilder(
      builder: (context, layoutConstraints) {
        final canPop = routerCanPop(context);
        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) popOrGo(context, groupPath);
          },
          child: Scaffold(
            appBar: ContentAlignedAppBar(
              contentAreaWidth: layoutConstraints.maxWidth,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => popOrGo(context, groupPath),
              ),
              title: Text('analytics'.tr()),
            ),
            body: body ?? const SizedBox.shrink(),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ensureRouteReady(context);
    // Defer heavy analytics watches until the push transition finishes.
    if (!routeReady) {
      return _analyticsShell(context);
    }

    final uiState = ref.watch(
      groupAnalyticsUiStateByGroupProvider(widget.groupId),
    );
    final query = GroupAnalyticsQuery(
      groupId: widget.groupId,
      range: _range,
      participantId: _participantId,
      tagId: _tagId,
    );
    final analyticsAsync = ref.watch(groupAnalyticsDataProvider(query));

    return analyticsAsync.when(
      loading: () => _analyticsShell(
        context,
        body: const Center(child: HisabLogoLoader()),
      ),
      error: (e, st) => _analyticsShell(
        context,
        body: Center(
          child: ErrorContentWidget(
            message: e.toString(),
            stackTrace: st,
            onGoHome: () => context.go(RoutePaths.home),
          ),
        ),
      ),
      data: (data) {
        if (data == null) {
          return const MissingRoutePage(
            titleKey: 'group_not_found',
            messageKey: 'group_not_found_message',
          );
        }
        return _analyticsShell(
          context,
          body: ConstrainedContent(
            child: _buildContent(context, data, uiState),
          ),
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    GroupAnalyticsData data,
    GroupAnalyticsUiState uiState,
  ) {
    final theme = Theme.of(context);
    final currency = data.group.currencyCode;
    final hasData = data.filteredExpenses.isNotEmpty;
    final uiNotifier = ref.read(groupAnalyticsUiStateProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        ThemeConfig.spacingM,
        ThemeConfig.spacingS + ThemeConfig.spacingXS,
        ThemeConfig.spacingM,
        ThemeConfig.spacingL,
      ),
      children: [
        _buildFilters(context, data),
        const SizedBox(height: ThemeConfig.spacingS + ThemeConfig.spacingXS),
        if (!hasData)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(ThemeConfig.spacingM),
            decoration: AccentSurfaces.flatPanel(theme.colorScheme),
            child: Row(
              children: [
                Icon(
                  Icons.insights_outlined,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(
                  width: ThemeConfig.spacingS + ThemeConfig.spacingXS,
                ),
                Expanded(
                  child: Text(
                    'analytics_empty'.tr(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          _TrendChartCard(
            title: 'analytics_trend_title'.tr(),
            subtitle: _trendSubtitle(_range, data.trendGranularity),
            mode: uiState.trendChartMode,
            onModeChanged: (mode) =>
                uiNotifier.setTrendChartMode(widget.groupId, mode),
            isPersonal: data.group.isPersonal,
            points: data.trendPoints,
            participantSeries: data.participantTrendSeries,
            categorySeries: data.categoryTrendSeries,
            currencyCode: currency,
          ),
          const SizedBox(height: ThemeConfig.spacingS + ThemeConfig.spacingXS),
          _KpiGrid(
            total: CurrencyFormatter.formatCents(
              data.totalAmountCents,
              currency,
            ),
            mine: switch (data.myAmountCents) {
              final cents? => CurrencyFormatter.formatCents(cents, currency),
              null => null,
            },
            avgPerDay: CurrencyFormatter.formatCents(
              data.averagePerDayCents,
              currency,
            ),
            txCount: data.transactionCount.toString(),
            isPersonal: data.group.isPersonal,
          ),
          const SizedBox(height: ThemeConfig.spacingS + ThemeConfig.spacingXS),
          ..._buildBreakdownCards(
            data: data,
            currency: currency,
            uiState: uiState,
            uiNotifier: uiNotifier,
          ),
        ],
      ],
    );
  }

  List<Widget> _buildBreakdownCards({
    required GroupAnalyticsData data,
    required String currency,
    required GroupAnalyticsUiState uiState,
    required GroupAnalyticsUiStateNotifier uiNotifier,
  }) {
    final showPerson = !data.group.isPersonal;
    final bothPie =
        showPerson &&
        uiState.categoryChartMode == AnalyticsCategoryChartMode.pie &&
        uiState.personChartMode == AnalyticsCategoryChartMode.pie;

    Widget categoryCard({required bool compact}) => _BreakdownBarsCard(
      title: 'analytics_category_title'.tr(),
      emptyLabel: 'analytics_empty_chart'.tr(),
      rows: data.byTag,
      currencyCode: currency,
      translateUntagged: true,
      allowPieMode: true,
      compact: compact,
      mode: uiState.categoryChartMode,
      chartModeMenuTitle: 'analytics_category_chart_mode_menu'.tr(),
      onModeChanged: (mode) =>
          uiNotifier.setCategoryChartMode(widget.groupId, mode),
      excludedIds: uiState.excludedCategoryIds,
      onToggleExcluded: (categoryId) =>
          uiNotifier.toggleExcludedCategory(widget.groupId, categoryId),
      onClearExcluded: () => uiNotifier.clearExcludedCategories(widget.groupId),
      onOpenRowExpenses: (categoryId, categoryLabel) =>
          _showCategoryExpensesSheet(
            context,
            data,
            categoryId: categoryId,
            categoryLabel: categoryLabel,
          ),
      customTags: data.tags,
    );

    if (!showPerson) {
      return [categoryCard(compact: false)];
    }

    Widget personCard({required bool compact}) => _BreakdownBarsCard(
      title: 'analytics_by_person_title'.tr(),
      emptyLabel: 'analytics_empty_chart'.tr(),
      rows: data.byParticipant,
      currencyCode: currency,
      allowPieMode: true,
      compact: compact,
      mode: uiState.personChartMode,
      chartModeMenuTitle: 'analytics_person_chart_mode_menu'.tr(),
      onModeChanged: (mode) =>
          uiNotifier.setPersonChartMode(widget.groupId, mode),
      excludedIds: uiState.excludedPersonIds,
      onToggleExcluded: (personId) =>
          uiNotifier.toggleExcludedPerson(widget.groupId, personId),
      onClearExcluded: () => uiNotifier.clearExcludedPersons(widget.groupId),
      onOpenRowExpenses: (payerId, payerLabel) => _showPayerExpensesSheet(
        context,
        data,
        payerId: payerId,
        payerLabel: payerLabel,
      ),
    );

    // Side-by-side only when the content band is wide enough; phones stay stacked.
    final sideBySide = bothPie && LayoutBreakpoints.isTabletOrWider(context);

    if (sideBySide) {
      return [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: categoryCard(compact: true)),
            const SizedBox(width: ThemeConfig.spacingS),
            Expanded(child: personCard(compact: true)),
          ],
        ),
      ];
    }

    return [
      categoryCard(compact: false),
      const SizedBox(height: ThemeConfig.spacingS + ThemeConfig.spacingXS),
      personCard(compact: false),
    ];
  }

  String _trendSubtitle(
    AnalyticsRangePreset range,
    TrendGranularity granularity,
  ) {
    switch (range) {
      case AnalyticsRangePreset.days30:
        return 'analytics_range_30d'.tr();
      case AnalyticsRangePreset.days90:
        return 'analytics_range_90d'.tr();
      case AnalyticsRangePreset.all:
        return '${'analytics_range_all'.tr()} • ${_granularityLabel(granularity)}';
    }
  }

  String _granularityLabel(TrendGranularity granularity) {
    switch (granularity) {
      case TrendGranularity.daily:
        return 'analytics_granularity_daily'.tr();
      case TrendGranularity.weekly:
        return 'analytics_granularity_weekly'.tr();
      case TrendGranularity.monthly:
        return 'analytics_granularity_monthly'.tr();
    }
  }

  Widget _buildFilters(BuildContext context, GroupAnalyticsData data) {
    final participants =
        data.participants.where((p) => p.leftAt == null).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );

    final categoryIds = <String>{
      ...data.tags.map((tag) => tag.id),
      ...data.availableCategoryIds,
    };
    final allTagOptions =
        categoryIds.map((tagId) {
          final label = tagId == 'untagged'
              ? 'untagged'
              : resolveTagLabel(tagId, data.tags);
          return _DropdownOption(id: tagId, label: label);
        }).toList()..sort(
          (a, b) =>
              _translateCategoryLike(a.label)
                  .toLowerCase()
                  .compareTo(_translateCategoryLike(b.label).toLowerCase()),
        );

    final selectedCategoryLabel = _tagId == null
        ? 'analytics_filter_all_categories'.tr()
        : _translateCategoryLike(
            allTagOptions
                    .where((o) => o.id == _tagId)
                    .map((o) => o.label)
                    .firstOrNull ??
                _tagId!,
          );
    final categoryDropdown = AnchoredDropdownChip<String>(
      icon: _tagId == null
          ? Icons.apps_rounded
          : (_tagId == 'untagged'
                ? Icons.label_off_outlined
                : iconForExpenseTag(_tagId, data.tags)),
      label: selectedCategoryLabel,
      active: _tagId != null,
      expand: true,
      selected: _tagId ?? '',
      options: [
        AnchoredDropdownOption(
          value: '',
          label: 'analytics_filter_all_categories'.tr(),
          icon: Icons.apps_rounded,
        ),
        ...allTagOptions.map(
          (o) => AnchoredDropdownOption(
            value: o.id,
            label: _translateCategoryLike(o.label),
            icon: o.id == 'untagged'
                ? Icons.label_off_outlined
                : iconForExpenseTag(o.id, data.tags),
          ),
        ),
      ],
      onSelected: (v) => setState(() => _tagId = v.isEmpty ? null : v),
    );

    final rangePeriod = switch (_range) {
      AnalyticsRangePreset.days30 => (
        Icons.calendar_view_week_rounded,
        'analytics_range_30d'.tr(),
      ),
      AnalyticsRangePreset.days90 => (
        Icons.calendar_view_month_rounded,
        'analytics_range_90d'.tr(),
      ),
      AnalyticsRangePreset.all => (
        Icons.all_inclusive_rounded,
        'analytics_range_all'.tr(),
      ),
    };
    final rangeDropdown = AnchoredDropdownChip<AnalyticsRangePreset>(
      icon: rangePeriod.$1,
      label: rangePeriod.$2,
      active: _range != AnalyticsRangePreset.all,
      expand: true,
      selected: _range,
      options: [
        AnchoredDropdownOption(
          value: AnalyticsRangePreset.days30,
          label: 'analytics_range_30d'.tr(),
          icon: Icons.calendar_view_week_rounded,
        ),
        AnchoredDropdownOption(
          value: AnalyticsRangePreset.days90,
          label: 'analytics_range_90d'.tr(),
          icon: Icons.calendar_view_month_rounded,
        ),
        AnchoredDropdownOption(
          value: AnalyticsRangePreset.all,
          label: 'analytics_range_all'.tr(),
          icon: Icons.all_inclusive_rounded,
        ),
      ],
      onSelected: (value) => setState(() => _range = value),
    );

    final selectedPayerLabel = _participantId == null
        ? 'analytics_filter_all_payers'.tr()
        : (participants
                  .where((p) => p.id == _participantId)
                  .map((p) => p.name)
                  .firstOrNull ??
              'analytics_filter_all_payers'.tr());
    final payerDropdown = AnchoredDropdownChip<String>(
      icon: _participantId == null
          ? Icons.groups_outlined
          : Icons.person_rounded,
      label: selectedPayerLabel,
      active: _participantId != null,
      expand: true,
      selected: _participantId ?? '',
      options: [
        AnchoredDropdownOption(
          value: '',
          label: 'analytics_filter_all_payers'.tr(),
          icon: Icons.groups_outlined,
        ),
        ...participants.map(
          (p) => AnchoredDropdownOption(
            value: p.id,
            label: p.name,
            icon: Icons.person_rounded,
          ),
        ),
      ],
      onSelected: (v) => setState(() => _participantId = v.isEmpty ? null : v),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        ThemeConfig.spacingS + ThemeConfig.spacingXS,
        ThemeConfig.spacingS + ThemeConfig.spacingXS,
        ThemeConfig.spacingS + ThemeConfig.spacingXS,
        ThemeConfig.spacingS,
      ),
      decoration: AccentSurfaces.flatPanel(Theme.of(context).colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GroupSectionHeader(label: 'analytics_filters'.tr()),
          const SizedBox(height: ThemeConfig.spacingS + 2),
          Row(
            children: [
              Flexible(flex: 2, child: rangeDropdown),
              if (!data.group.isPersonal) ...[
                const SizedBox(width: ThemeConfig.spacingS),
                Flexible(flex: 3, child: payerDropdown),
              ],
              const SizedBox(width: ThemeConfig.spacingS),
              Flexible(flex: 3, child: categoryDropdown),
            ],
          ),
        ],
      ),
    );
  }

  String _translateCategoryLike(String rawLabel) {
    if (rawLabel == 'untagged') return 'analytics_untagged'.tr();
    if (rawLabel.startsWith('category_')) return rawLabel.tr();
    return rawLabel;
  }

  Future<void> _showCategoryExpensesSheet(
    BuildContext context,
    GroupAnalyticsData data, {
    required String categoryId,
    required String categoryLabel,
  }) {
    final expenses = data.filteredExpenses.where((expense) {
      final normalizedTag = expense.hasBlankTag ? 'untagged' : expense.tag!;
      return normalizedTag == categoryId;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    return _showExpensesSheet(
      context,
      data,
      title: 'analytics_category_expenses_title'.tr(
        namedArgs: {
          'category': isolateBidi(_translateCategoryLike(categoryLabel)),
        },
      ),
      emptyLabel: 'analytics_category_expenses_empty'.tr(),
      expenses: expenses,
      subtitleFor: (expense, names) {
        final payerName =
            names[expense.payerParticipantId] ?? expense.payerParticipantId;
        return '${isolateBidi(payerName)} • ${context.formatDate(expense.date, DateFormat.yMMMd)}';
      },
    );
  }

  Future<void> _showPayerExpensesSheet(
    BuildContext context,
    GroupAnalyticsData data, {
    required String payerId,
    required String payerLabel,
  }) {
    final expenses =
        data.filteredExpenses
            .where((expense) => expense.payerParticipantId == payerId)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    return _showExpensesSheet(
      context,
      data,
      title: 'analytics_payer_expenses_title'.tr(
        namedArgs: {'payer': isolateBidi(payerLabel)},
      ),
      emptyLabel: 'analytics_payer_expenses_empty'.tr(),
      expenses: expenses,
      subtitleFor: (expense, _) {
        final tag = expense.hasBlankTag
            ? 'analytics_untagged'.tr()
            : _translateCategoryLike(resolveTagLabel(expense.tag!, data.tags));
        return '${isolateBidi(tag)} • ${context.formatDate(expense.date, DateFormat.yMMMd)}';
      },
    );
  }

  Future<void> _showExpensesSheet(
    BuildContext context,
    GroupAnalyticsData data, {
    required String title,
    required String emptyLabel,
    required List<Expense> expenses,
    required String Function(
      Expense expense,
      Map<String, String> participantNames,
    )
    subtitleFor,
  }) async {
    final participantNames = {
      for (final participant in data.participants)
        participant.id: participant.name,
    };
    final isPersonal = data.group.isPersonal;
    final rows = expenses
        .map((expense) {
          final payerName =
              participantNames[expense.payerParticipantId] ??
              expense.payerParticipantId;
          return FilteredExpenseRow(
            expense: expense,
            payerName: payerName,
            toParticipantName: expense.toParticipantId == null
                ? null
                : participantNames[expense.toParticipantId!],
            groupId: data.group.id,
            groupCurrencyCode: data.group.currencyCode,
            detailLine: subtitleFor(expense, participantNames),
            customTags: data.tags,
            showPaidBy: !isPersonal,
            showManageMenu: true,
          );
        })
        .toList(growable: false);

    await showFilteredExpensesSheet(
      context: context,
      title: title,
      emptyLabel: emptyLabel,
      rows: rows,
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({
    required this.total,
    required this.mine,
    required this.avgPerDay,
    required this.txCount,
    required this.isPersonal,
  });

  final String total;
  final String? mine;
  final String avgPerDay;
  final String txCount;
  final bool isPersonal;

  @override
  Widget build(BuildContext context) {
    final mine = this.mine;
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: ThemeConfig.spacingS,
      crossAxisSpacing: ThemeConfig.spacingS,
      // Slightly taller than content (label + value + padding) to avoid
      // sub-pixel bottom overflow on some text scales / densities.
      childAspectRatio: 2.6,
      children: [
        _KpiCard(label: 'analytics_kpi_total'.tr(), value: total),
        if (mine != null)
          _KpiCard(
            label: isPersonal
                ? 'analytics_kpi_my_spend_personal'.tr()
                : 'analytics_kpi_my_spend'.tr(),
            value: mine,
          ),
        _KpiCard(label: 'analytics_kpi_avg_day'.tr(), value: avgPerDay),
        _KpiCard(label: 'analytics_kpi_transactions'.tr(), value: txCount),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: ThemeConfig.spacingS + 2,
        vertical: ThemeConfig.spacingXS + 2,
      ),
      decoration: AccentSurfaces.panel(
        theme.colorScheme,
        subtle: context.subtleAccents,
        radius: 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendChartCard extends StatelessWidget {
  const _TrendChartCard({
    required this.title,
    required this.subtitle,
    required this.mode,
    required this.onModeChanged,
    required this.isPersonal,
    required this.points,
    required this.participantSeries,
    required this.categorySeries,
    required this.currencyCode,
  });

  final String title;
  final String subtitle;
  final AnalyticsTrendChartMode mode;
  final ValueChanged<AnalyticsTrendChartMode> onModeChanged;
  final bool isPersonal;
  final List<TrendPoint> points;
  final List<TrendSeries> participantSeries;
  final List<TrendSeries> categorySeries;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeMode = _resolveMode(mode);
    final availableModes = _availableModes;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(
        ThemeConfig.spacingS + ThemeConfig.spacingXS,
      ),
      decoration: AccentSurfaces.flatPanel(theme.colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: GroupSectionHeader(label: title)),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () async {
                  final selected =
                      await showOptionPickerSheet<AnalyticsTrendChartMode>(
                        context,
                        title: 'analytics_chart_mode_menu'.tr(),
                        selected: activeMode,
                        options: availableModes
                            .map(
                              (mode) =>
                                  SheetPickerOption<AnalyticsTrendChartMode>(
                                    value: mode,
                                    label: mode.labelKey.tr(),
                                    subtitle: _modeHint(mode).tr(),
                                  ),
                            )
                            .toList(),
                      );
                  if (selected != null) onModeChanged(selected);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        activeMode.labelKey.tr(),
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: ThemeConfig.spacingXS),
                    const Icon(Icons.keyboard_arrow_down, size: 18),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ThemeConfig.spacingXS),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: ThemeConfig.spacingS + ThemeConfig.spacingXS),
          _buildChartContent(context, theme, activeMode),
        ],
      ),
    );
  }

  static const _seriesPalette = <Color>[
    Color(0xFF2563EB),
    Color(0xFF059669),
    Color(0xFFEA580C),
    Color(0xFF7C3AED),
  ];

  AxisTitles _yAxisTitles(ThemeData theme) {
    return AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 40,
        getTitlesWidget: (value, meta) {
          // fl_chart already picks intervals; show only edge and mid-ish labels.
          final isEdge = value == meta.min || value == meta.max;
          final mid = (meta.min + meta.max) / 2;
          final isMid = (value - mid).abs() <= (meta.max - meta.min) * 0.02;
          if (!isEdge && !isMid && value != 0) {
            return const SizedBox.shrink();
          }
          return SideTitleWidget(
            meta: meta,
            child: Text(
              _formatAxisCents(value.round()),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 10,
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatAxisCents(int amountCents) {
    final absCents = amountCents.abs();
    final units = absCents / 100.0;
    final sign = amountCents < 0 ? '-' : '';
    if (units >= 1000000) {
      return '$sign${(units / 1000000).toStringAsFixed(1)}M';
    }
    if (units >= 1000) {
      return '$sign${(units / 1000).toStringAsFixed(units >= 10000 ? 0 : 1)}k';
    }
    if (units == units.roundToDouble()) {
      return '$sign${units.toStringAsFixed(0)}';
    }
    return '$sign${CurrencyFormatter.formatCompactCents(amountCents)}';
  }

  List<AnalyticsTrendChartMode> get _availableModes => isPersonal
      ? const [
          AnalyticsTrendChartMode.totalBar,
          AnalyticsTrendChartMode.totalLine,
          AnalyticsTrendChartMode.categoryComparison,
        ]
      : AnalyticsTrendChartMode.values;

  AnalyticsTrendChartMode _resolveMode(AnalyticsTrendChartMode candidate) {
    if (_availableModes.contains(candidate)) return candidate;
    return _availableModes.first;
  }

  Widget _buildChartContent(
    BuildContext context,
    ThemeData theme,
    AnalyticsTrendChartMode activeMode,
  ) {
    switch (activeMode) {
      case AnalyticsTrendChartMode.totalBar:
        return _buildBarTrend(theme);
      case AnalyticsTrendChartMode.totalLine:
        return _buildLineChart(
          context: context,
          series: [
            _LineSeries(
              label: 'analytics_chart_mode_total_line'.tr(),
              points: points,
              color: theme.colorScheme.primary,
            ),
          ],
          showLegend: false,
        );
      case AnalyticsTrendChartMode.userComparison:
        final visibleSeries = participantSeries
            .where(
              (series) => series.points.any((point) => point.amountCents != 0),
            )
            .toList();
        if (visibleSeries.isEmpty) {
          return _emptyChart(context);
        }
        return _buildLineChart(
          context: context,
          series: visibleSeries.asMap().entries.map((entry) {
            final series = entry.value;
            return _LineSeries(
              label: series.label,
              points: series.points,
              color: _seriesColorForId(series.id, theme.colorScheme),
            );
          }).toList(),
        );
      case AnalyticsTrendChartMode.categoryComparison:
        final visibleSeries = categorySeries
            .where(
              (series) => series.points.any((point) => point.amountCents != 0),
            )
            .toList();
        if (visibleSeries.isEmpty) {
          return _emptyChart(context);
        }
        return _buildCombinedCategoryChart(context, visibleSeries);
    }
  }

  Widget _buildBarTrend(ThemeData theme) {
    final visiblePoints = points;
    if (visiblePoints.isEmpty) return const SizedBox(height: 164);
    final yBounds = _boundsForAmounts(
      visiblePoints.map((point) => point.amountCents.toDouble()).toList(),
    );
    final step = _xLabelStep(visiblePoints.length);

    return SizedBox(
      height: 164,
      child: BarChart(
        BarChartData(
          minY: yBounds.min,
          maxY: yBounds.max,
          baselineY: 0,
          alignment: BarChartAlignment.spaceAround,
          groupsSpace: 4,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (value) =>
                FlLine(color: theme.colorScheme.outlineVariant),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: _yAxisTitles(theme),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                interval: step.toDouble(),
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (!_shouldShowXAxisLabel(
                    index: index,
                    total: visiblePoints.length,
                    step: step,
                  )) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    meta: meta,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(
                      meta,
                      distanceFromEdge: 8,
                    ),
                    child: Builder(
                      builder: (context) => Text(
                        _bucketLabel(context, visiblePoints[index].start),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(enabled: !UiPerf.preferCheapCharts),
          barGroups: visiblePoints.asMap().entries.map((entry) {
            final index = entry.key;
            final point = entry.value;
            return BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: point.amountCents.toDouble(),
                  width: 8,
                  borderRadius: BorderRadius.circular(3),
                  color: point.amountCents < 0
                      ? theme.colorScheme.tertiary
                      : theme.colorScheme.primary,
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildLineChart({
    required BuildContext context,
    required List<_LineSeries> series,
    bool showLegend = true,
  }) {
    if (points.isEmpty || series.isEmpty) return _emptyChart(context);
    final yBounds = _boundsForSeries(series);
    final referencePoints = series.first.points;
    final step = _xLabelStep(referencePoints.length);

    return Column(
      children: [
        if (showLegend) ...[
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: series
                .map(
                  (line) => _LegendChip(
                    color: line.color,
                    label: _displayLabel(line.label),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: 180,
          child: LineChart(
            LineChartData(
              minY: yBounds.min,
              maxY: yBounds.max,
              clipData: const FlClipData.all(),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                enabled: !UiPerf.preferCheapCharts,
                getTouchedSpotIndicator: (barData, spotIndexes) => spotIndexes
                    .map(
                      (_) => const TouchedSpotIndicatorData(
                        FlLine(color: Colors.transparent, strokeWidth: 0),
                        FlDotData(show: false),
                      ),
                    )
                    .toList(),
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (touchedSpot) =>
                      Theme.of(context).colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.88),
                  tooltipBorderRadius: BorderRadius.circular(10),
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  tooltipBorder: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  tooltipMargin: 16,
                  showOnTopOfTheChartBoxArea: false,
                  tooltipHorizontalAlignment: FLHorizontalAlignment.center,
                  tooltipHorizontalOffset: 0,
                  maxContentWidth: 170,
                  fitInsideHorizontally: false,
                  fitInsideVertically: false,
                  getTooltipItems: (touchedSpots) {
                    return touchedSpots.asMap().entries.map((entry) {
                      final itemIndex = entry.key;
                      final spot = entry.value;
                      final pointIndex = spot.x.toInt();
                      if (pointIndex < 0 ||
                          pointIndex >= referencePoints.length) {
                        return null;
                      }
                      final seriesLabel = _displayLabel(
                        series[spot.barIndex].label,
                      );
                      final value = CurrencyFormatter.formatCents(
                        spot.y.round(),
                        currencyCode,
                      );
                      final datePrefix = itemIndex == 0
                          ? '${context.formatDate(referencePoints[pointIndex].start, DateFormat.yMMMd)}\n'
                          : '';
                      return LineTooltipItem(
                        '$datePrefix${isolateBidi(seriesLabel)}: $value',
                        Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: _yAxisTitles(Theme.of(context)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: step.toDouble(),
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (!_shouldShowXAxisLabel(
                        index: index,
                        total: referencePoints.length,
                        step: step,
                      )) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        fitInside: SideTitleFitInsideData.fromTitleMeta(
                          meta,
                          distanceFromEdge: 8,
                        ),
                        child: Text(
                          _bucketLabel(context, referencePoints[index].start),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: series
                  .map(
                    (line) => LineChartBarData(
                      spots: line.points
                          .asMap()
                          .entries
                          .map(
                            (entry) => FlSpot(
                              entry.key.toDouble(),
                              entry.value.amountCents.toDouble(),
                            ),
                          )
                          .toList(),
                      color: line.color,
                      isCurved: true,
                      preventCurveOverShooting: true,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: false),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCombinedCategoryChart(
    BuildContext context,
    List<TrendSeries> series,
  ) {
    if (series.isEmpty || series.first.points.isEmpty)
      return _emptyChart(context);
    final pointCount = series.first.points.length;
    final step = _xLabelStep(pointCount);
    final maxY = _maxStackedAmount(series);
    final colorBySeriesId = {
      for (final item in series)
        item.id: _seriesColorForId(item.id, Theme.of(context).colorScheme),
    };

    final groups = <BarChartGroupData>[];
    for (int i = 0; i < pointCount; i++) {
      final stackItems = <BarChartRodStackItem>[];
      double cursor = 0;
      for (int seriesIndex = 0; seriesIndex < series.length; seriesIndex++) {
        final amount = series[seriesIndex].points[i].amountCents.toDouble();
        if (amount <= 0) continue;
        final next = cursor + amount;
        stackItems.add(
          BarChartRodStackItem(
            cursor,
            next,
            colorBySeriesId[series[seriesIndex].id] ??
                _seriesPalette[seriesIndex % _seriesPalette.length],
          ),
        );
        cursor = next;
      }
      groups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: cursor <= 0 ? 0.1 : cursor,
              rodStackItems: stackItems,
              width: 13,
              borderRadius: BorderRadius.circular(4),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: series
              .asMap()
              .entries
              .map(
                (entry) => _LegendChip(
                  color:
                      colorBySeriesId[entry.value.id] ??
                      _seriesPalette[entry.key % _seriesPalette.length],
                  label: _displayLabel(entry.value.label),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 180,
          child: BarChart(
            BarChartData(
              minY: 0,
              maxY: maxY * 1.2,
              alignment: BarChartAlignment.spaceAround,
              groupsSpace: 6,
              barTouchData: BarTouchData(enabled: !UiPerf.preferCheapCharts),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: _yAxisTitles(Theme.of(context)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: step.toDouble(),
                    reservedSize: 26,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (!_shouldShowXAxisLabel(
                        index: index,
                        total: pointCount,
                        step: step,
                      )) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        fitInside: SideTitleFitInsideData.fromTitleMeta(
                          meta,
                          distanceFromEdge: 8,
                        ),
                        child: Text(
                          _bucketLabel(
                            context,
                            series.first.points[index].start,
                          ),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: groups,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyChart(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: ThemeConfig.spacingM),
        child: Text(
          'analytics_empty_chart'.tr(),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }

  String _modeHint(AnalyticsTrendChartMode mode) {
    switch (mode) {
      case AnalyticsTrendChartMode.totalBar:
        return 'analytics_chart_mode_total_bar_hint';
      case AnalyticsTrendChartMode.totalLine:
        return 'analytics_chart_mode_total_line_hint';
      case AnalyticsTrendChartMode.userComparison:
        return 'analytics_chart_mode_users_line_hint';
      case AnalyticsTrendChartMode.categoryComparison:
        return 'analytics_chart_mode_categories_combined_hint';
    }
  }

  String _bucketLabel(BuildContext context, DateTime start) {
    return context.formatDate(start, DateFormat.MMMd);
  }

  String _displayLabel(String rawLabel) {
    if (rawLabel == 'untagged') return 'analytics_untagged'.tr();
    if (rawLabel.startsWith('category_')) return rawLabel.tr();
    return rawLabel;
  }

  int _xLabelStep(int count) {
    if (count <= 1) return 1;
    return math.max(1, (count / 4).ceil());
  }

  Color _seriesColorForId(String id, [ColorScheme? scheme]) {
    if (scheme != null) {
      final themed = [
        scheme.primary,
        ..._seriesPalette.skip(1),
        scheme.tertiary,
      ];
      int hash = 17;
      for (final unit in id.codeUnits) {
        hash = 37 * hash + unit;
      }
      return themed[hash.abs() % themed.length];
    }
    int hash = 17;
    for (final unit in id.codeUnits) {
      hash = 37 * hash + unit;
    }
    final index = hash.abs() % _seriesPalette.length;
    return _seriesPalette[index];
  }

  bool _shouldShowXAxisLabel({
    required int index,
    required int total,
    required int step,
  }) {
    if (index < 0 || index >= total) return false;
    final last = total - 1;
    final isLast = index == last;
    final followsStep = index % step == 0;
    if (!isLast && !followsStep) return false;

    // Avoid edge overlap: if a step label is too close to the final label,
    // keep only the final one.
    if (!isLast && (last - index) < step) return false;
    return true;
  }

  _ChartBounds _boundsForSeries(List<_LineSeries> series) {
    final values = <double>[];
    for (final line in series) {
      for (final point in line.points) {
        values.add(point.amountCents.toDouble());
      }
    }
    return _boundsForAmounts(values);
  }

  _ChartBounds _boundsForAmounts(List<double> values) {
    if (values.isEmpty) return const _ChartBounds(min: -1, max: 1);
    double minValue = values.first;
    double maxValue = values.first;
    for (final value in values) {
      if (value < minValue) minValue = value;
      if (value > maxValue) maxValue = value;
    }
    minValue = math.min(minValue, 0);
    maxValue = math.max(maxValue, 0);
    final span = (maxValue - minValue).abs();
    final padding = math.max(1, span * 0.12);
    return _ChartBounds(min: minValue - padding, max: maxValue + padding);
  }

  double _maxStackedAmount(List<TrendSeries> series) {
    final pointCount = series.first.points.length;
    int maxValue = 0;
    for (int i = 0; i < pointCount; i++) {
      int sum = 0;
      for (final line in series) {
        sum += line.points[i].amountCents;
      }
      maxValue = math.max(maxValue, sum);
    }
    return maxValue <= 0 ? 1 : maxValue.toDouble();
  }
}

class _LineSeries {
  const _LineSeries({
    required this.label,
    required this.points,
    required this.color,
  });

  final String label;
  final List<TrendPoint> points;
  final Color color;
}

class _ChartBounds {
  const _ChartBounds({required this.min, required this.max});

  final double min;
  final double max;
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        UserText(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

class _BreakdownBarsCard extends StatefulWidget {
  const _BreakdownBarsCard({
    required this.title,
    required this.emptyLabel,
    required this.rows,
    required this.currencyCode,
    this.translateUntagged = false,
    this.allowPieMode = false,
    this.compact = false,
    this.mode = AnalyticsCategoryChartMode.pie,
    this.chartModeMenuTitle,
    this.onModeChanged,
    this.excludedIds = const <String>{},
    this.onToggleExcluded,
    this.onClearExcluded,
    this.onOpenRowExpenses,
    this.customTags = const <ExpenseTag>[],
  });

  final String title;
  final String emptyLabel;
  final List<AmountBreakdownItem> rows;
  final String currencyCode;
  final bool translateUntagged;
  final bool allowPieMode;

  /// Smaller pie when two breakdown cards sit side by side.
  final bool compact;
  final AnalyticsCategoryChartMode mode;
  final String? chartModeMenuTitle;
  final ValueChanged<AnalyticsCategoryChartMode>? onModeChanged;
  final Set<String> excludedIds;
  final ValueChanged<String>? onToggleExcluded;
  final VoidCallback? onClearExcluded;
  final void Function(String rowId, String rowLabel)? onOpenRowExpenses;
  final List<ExpenseTag> customTags;

  @override
  State<_BreakdownBarsCard> createState() => _BreakdownBarsCardState();
}

class _BreakdownBarsCardState extends State<_BreakdownBarsCard> {
  static const _otherSliceId = '__other__';
  static const _minStandalonePct = 4.0;

  bool _expanded = false;
  String? _selectedRowId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = widget.rows;
    final previewRows = rows.take(_kBreakdownPreviewCount).toList();
    final showToggle = rows.length > _kBreakdownPreviewCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(
        ThemeConfig.spacingS + ThemeConfig.spacingXS,
      ),
      decoration: AccentSurfaces.flatPanel(theme.colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: GroupSectionHeader(label: widget.title)),
              if (widget.allowPieMode && widget.onModeChanged != null)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () async {
                    final selected =
                        await showOptionPickerSheet<AnalyticsCategoryChartMode>(
                          context,
                          title:
                              widget.chartModeMenuTitle ??
                              'analytics_breakdown_chart_mode_menu'.tr(),
                          selected: widget.mode,
                          options: [
                            SheetPickerOption<AnalyticsCategoryChartMode>(
                              value: AnalyticsCategoryChartMode.bars,
                              label: AnalyticsCategoryChartMode.bars.labelKey
                                  .tr(),
                            ),
                            SheetPickerOption<AnalyticsCategoryChartMode>(
                              value: AnalyticsCategoryChartMode.pie,
                              label: AnalyticsCategoryChartMode.pie.labelKey
                                  .tr(),
                            ),
                          ],
                        );
                    if (selected != null) widget.onModeChanged!(selected);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 100),
                        child: Text(
                          widget.mode.labelKey.tr(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: ThemeConfig.spacingXS),
                      const Icon(Icons.keyboard_arrow_down, size: 18),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: ThemeConfig.spacingS + 2),
          if (rows.isEmpty)
            Text(
              widget.emptyLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else if (widget.allowPieMode &&
              widget.mode == AnalyticsCategoryChartMode.pie)
            _buildPieChart(context, previewRows, allRows: rows)
          else
            _buildBarsChart(context, previewRows, allRows: rows),
          if (showToggle &&
              !(widget.allowPieMode &&
                  widget.mode == AnalyticsCategoryChartMode.pie))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(
                  (_expanded ? 'analytics_show_less' : 'analytics_show_more')
                      .tr(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBarsChart(
    BuildContext context,
    List<AmountBreakdownItem> previewRows, {
    required List<AmountBreakdownItem> allRows,
  }) {
    final theme = Theme.of(context);
    final palette = _paletteFor(context);
    final colorById = <String, Color>{
      for (final entry in allRows.asMap().entries)
        entry.value.id: palette[entry.key % palette.length],
    };
    final activeRows = allRows
        .where((row) => !widget.excludedIds.contains(row.id))
        .toList();
    final total = activeRows.fold<int>(
      0,
      (sum, row) => sum + row.amountCents.abs(),
    );
    final maxAmount = activeRows.isEmpty
        ? 1
        : activeRows
              .map((r) => r.amountCents.abs())
              .reduce(math.max)
              .clamp(1, 1 << 30);
    final legendRows = _expanded || allRows.length <= _kBreakdownPreviewCount
        ? allRows
        : previewRows;
    final hasExcluded = widget.excludedIds.isNotEmpty;

    if (total <= 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.emptyLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (hasExcluded && widget.onClearExcluded != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: widget.onClearExcluded,
                icon: const Icon(Icons.refresh),
                label: Text('analytics_show_all_categories'.tr()),
              ),
            ),
        ],
      );
    }

    return Column(
      children: [
        ...legendRows.map((row) {
          final isExcluded = widget.excludedIds.contains(row.id);
          final label = _resolvedRowLabel(row);
          final pct = total <= 0
              ? 0
              : ((row.amountCents.abs() / total) * 100).round();
          final progress = isExcluded ? 0.0 : row.amountCents.abs() / maxAmount;
          final isLastVisible = !isExcluded && activeRows.length <= 1;
          final canToggle =
              widget.onToggleExcluded != null && (isExcluded || !isLastVisible);
          final color = colorById[row.id] ?? palette.first;

          // Prefer color alpha over Opacity (Opacity forces a saveLayer).
          final dim = isExcluded ? 0.45 : 1.0;
          final swatch = color.withValues(alpha: color.a * dim);
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: isExcluded || widget.onOpenRowExpenses == null
                  ? null
                  : () => _openSelectedOrRow(row),
              onLongPress: canToggle
                  ? () => widget.onToggleExcluded!.call(row.id)
                  : null,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 6, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: swatch,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              UserText(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: dim,
                                  ),
                                  decoration: isExcluded
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              Text(
                                isExcluded
                                    ? _expenseCountLabel(row.count)
                                    : '${_expenseCountLabel(row.count)} · $pct%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: dim),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.formatCents(
                            row.amountCents,
                            widget.currencyCode,
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: dim,
                            ),
                          ),
                        ),
                        if (canToggle)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip:
                                (isExcluded
                                        ? 'analytics_pie_show'
                                        : 'analytics_pie_hide')
                                    .tr(),
                            icon: Icon(
                              isExcluded
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: dim),
                            ),
                            onPressed: () =>
                                widget.onToggleExcluded!.call(row.id),
                          )
                        else if (isLastVisible)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: dim),
                            ),
                          ),
                        if (widget.onOpenRowExpenses != null && !isExcluded)
                          Icon(
                            Icons.chevron_right_rounded,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: progress.toDouble()),
                        duration: UiPerf.preferCheapCharts
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) {
                          return LinearProgressIndicator(
                            value: value,
                            minHeight: 9,
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                            color: swatch,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        if (hasExcluded && widget.onClearExcluded != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: widget.onClearExcluded,
              icon: const Icon(Icons.refresh),
              label: Text('analytics_show_all_categories'.tr()),
            ),
          ),
      ],
    );
  }

  String _expenseCountLabel(int count) {
    final key = count == 1
        ? 'analytics_expense_count_one'
        : 'analytics_expense_count';
    return key.tr(namedArgs: {'count': '$count'});
  }

  String _resolvedRowLabel(AmountBreakdownItem row) {
    if (row.id == _otherSliceId) return 'analytics_pie_other'.tr();
    if (widget.translateUntagged && row.id == 'untagged') {
      return 'analytics_untagged'.tr();
    }
    if (row.label.startsWith('category_')) return row.label.tr();
    return row.label;
  }

  List<Color> _paletteFor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return [
      scheme.primary,
      const Color(0xFF059669),
      const Color(0xFFEA580C),
      const Color(0xFF7C3AED),
      const Color(0xFF0EA5E9),
      scheme.error,
      const Color(0xFFD97706),
      const Color(0xFFDB2777),
      const Color(0xFF0891B2),
      const Color(0xFF65A30D),
    ];
  }

  List<AmountBreakdownItem> _chartSlices(
    List<AmountBreakdownItem> visibleRows,
  ) {
    if (visibleRows.isEmpty) return const [];
    final total = visibleRows.fold<int>(
      0,
      (sum, row) => sum + row.amountCents.abs(),
    );
    if (total <= 0) return const [];

    final major = <AmountBreakdownItem>[];
    final minor = <AmountBreakdownItem>[];
    for (final row in visibleRows) {
      final pct = row.amountCents.abs() * 100 / total;
      if (pct >= _minStandalonePct) {
        major.add(row);
      } else {
        minor.add(row);
      }
    }

    // Keep the chart readable: at least one major slice when possible.
    if (major.isEmpty) {
      return visibleRows.take(math.min(5, visibleRows.length)).toList();
    }
    if (minor.isEmpty) return major;

    final otherAmount = minor.fold<int>(
      0,
      (sum, row) => sum + row.amountCents.abs(),
    );
    final otherCount = minor.fold<int>(0, (sum, row) => sum + row.count);
    return [
      ...major,
      AmountBreakdownItem(
        id: _otherSliceId,
        label: 'analytics_pie_other',
        amountCents: otherAmount,
        count: otherCount,
      ),
    ];
  }

  /// 1st tap selects (highlights pie); 2nd tap on same openable row opens expenses.
  /// "Other" / non-openable: 2nd tap deselects.
  void _onSliceOrLegendTap(AmountBreakdownItem row) {
    if (_selectedRowId == row.id) {
      if (row.id == _otherSliceId || widget.onOpenRowExpenses == null) {
        setState(() => _selectedRowId = null);
        return;
      }
      _openSelectedOrRow(row);
      return;
    }
    setState(() => _selectedRowId = row.id);
  }

  void _openSelectedOrRow(AmountBreakdownItem row) {
    if (row.id == _otherSliceId) return;
    widget.onOpenRowExpenses?.call(row.id, _resolvedRowLabel(row));
  }

  Widget _buildPieChart(
    BuildContext context,
    List<AmountBreakdownItem> previewRows, {
    required List<AmountBreakdownItem> allRows,
  }) {
    final theme = Theme.of(context);
    final palette = _paletteFor(context);
    final otherColor = theme.colorScheme.outline;
    final visibleRows = allRows
        .where((row) => !widget.excludedIds.contains(row.id))
        .toList();
    final hasExcluded = widget.excludedIds.isNotEmpty;
    final colorByCategoryId = <String, Color>{};
    for (final entry in allRows.asMap().entries) {
      colorByCategoryId.putIfAbsent(entry.value.id, () {
        if (widget.translateUntagged) {
          final id = entry.value.id == 'untagged' ? null : entry.value.id;
          return chromeForExpenseTag(
            id,
            brightness: theme.brightness,
            surface: theme.colorScheme.surface,
            customTags: widget.customTags,
          ).container;
        }
        return palette[entry.key % palette.length];
      });
    }
    final total = visibleRows.fold<int>(
      0,
      (sum, row) => sum + row.amountCents.abs(),
    );
    final showToggle = allRows.length > _kBreakdownPreviewCount;
    final legendRows = _expanded || allRows.length <= _kBreakdownPreviewCount
        ? allRows
        : previewRows;
    final slices = _chartSlices(visibleRows);
    final pieSliceIds = {for (final s in slices) s.id};

    // Drop selection only when the row itself is gone (excluded/filtered out).
    // Keep selections for small rows rolled into the pie "Other" slice so
    // legend taps after "Show more" still select → open expenses.
    final selectedStillValid =
        _selectedRowId != null &&
        (_selectedRowId == _otherSliceId
            ? pieSliceIds.contains(_otherSliceId)
            : visibleRows.any((r) => r.id == _selectedRowId));
    if (_selectedRowId != null && !selectedStillValid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedRowId = null);
      });
    }

    if (total <= 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.emptyLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (hasExcluded && widget.onClearExcluded != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: widget.onClearExcluded,
                icon: const Icon(Icons.refresh),
                label: Text('analytics_show_all_categories'.tr()),
              ),
            ),
        ],
      );
    }

    AmountBreakdownItem? selectedItem;
    if (_selectedRowId != null) {
      for (final row in slices) {
        if (row.id == _selectedRowId) {
          selectedItem = row;
          break;
        }
      }
      selectedItem ??= () {
        for (final row in visibleRows) {
          if (row.id == _selectedRowId) return row;
        }
        return null;
      }();
    }

    final pieSlices = [
      for (final entry in slices.asMap().entries)
        BreakdownPieSlice(
          id: entry.value.id,
          label: _resolvedRowLabel(entry.value),
          amountCents: entry.value.amountCents.abs(),
          count: entry.value.count,
          color: entry.value.id == _otherSliceId
              ? otherColor
              : (colorByCategoryId[entry.value.id] ??
                    palette[entry.key % palette.length]),
          icon: entry.value.id == _otherSliceId
              ? Icons.more_horiz_rounded
              : iconForExpenseTag(
                  entry.value.id == 'untagged' ? null : entry.value.id,
                  widget.customTags,
                ),
          canOpen:
              entry.value.id != _otherSliceId &&
              widget.onOpenRowExpenses != null,
        ),
    ];

    // Highlight own slice, or Other when the legend row is rolled up.
    final pieHighlightId = _selectedRowId == null
        ? null
        : (pieSliceIds.contains(_selectedRowId!)
              ? _selectedRowId
              : (pieSliceIds.contains(_otherSliceId) ? _otherSliceId : null));

    BreakdownPieSlice? centerOverride;
    if (selectedItem != null &&
        _selectedRowId != null &&
        !pieSliceIds.contains(_selectedRowId)) {
      final color = colorByCategoryId[selectedItem.id] ?? palette.first;
      centerOverride = BreakdownPieSlice(
        id: selectedItem.id,
        label: _resolvedRowLabel(selectedItem),
        amountCents: selectedItem.amountCents.abs(),
        count: selectedItem.count,
        color: color,
        icon: iconForExpenseTag(
          selectedItem.id == 'untagged' ? null : selectedItem.id,
          widget.customTags,
        ),
        canOpen: widget.onOpenRowExpenses != null,
      );
    }

    return Column(
      children: [
        BreakdownPieChart(
          slices: pieSlices,
          currencyCode: widget.currencyCode,
          height: widget.compact ? 168 : 220,
          showLegend: false,
          selectedId: pieHighlightId,
          centerOverride: centerOverride,
          onSelectionChanged: (id) => setState(() => _selectedRowId = id),
          onOpenSlice: (slice) {
            if (slice.id == _otherSliceId) return;
            // [slice.label] is already resolved/translated for display.
            widget.onOpenRowExpenses?.call(slice.id, slice.label);
          },
        ),
        const SizedBox(height: ThemeConfig.spacingL),
        ...legendRows.map((row) {
          final isExcluded = widget.excludedIds.contains(row.id);
          final isSelected = _selectedRowId == row.id;
          final label = _resolvedRowLabel(row);
          final pct = total <= 0
              ? 0
              : ((row.amountCents.abs() / total) * 100).round();
          final isLastVisible = !isExcluded && visibleRows.length <= 1;
          final canToggle =
              widget.onToggleExcluded != null && (isExcluded || !isLastVisible);
          final color = colorByCategoryId[row.id] ?? palette.first;
          final dim = isExcluded ? 0.45 : 1.0;
          final swatch = color.withValues(alpha: color.a * dim);

          return AnimatedContainer(
            duration: UiPerf.preferCheapCharts
                ? Duration.zero
                : const Duration(milliseconds: 180),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: isSelected
                  ? color.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isSelected
                  ? Border.all(color: color.withValues(alpha: 0.55))
                  : null,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: isExcluded ? null : () => _onSliceOrLegendTap(row),
              onLongPress: canToggle
                  ? () => widget.onToggleExcluded!.call(row.id)
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: swatch,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          UserText(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: dim,
                              ),
                              decoration: isExcluded
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Text(
                            isExcluded
                                ? _expenseCountLabel(row.count)
                                : '${_expenseCountLabel(row.count)} · $pct%',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: dim),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CurrencyFormatter.formatCents(
                        row.amountCents,
                        widget.currencyCode,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: dim,
                        ),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (canToggle) ...[
                      const SizedBox(width: 2),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip:
                            (isExcluded
                                    ? 'analytics_pie_show'
                                    : 'analytics_pie_hide')
                                .tr(),
                        icon: Icon(
                          isExcluded
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: dim,
                          ),
                        ),
                        onPressed: () => widget.onToggleExcluded!.call(row.id),
                      ),
                    ] else if (isLastVisible) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: dim,
                        ),
                      ),
                    ],
                    if (widget.onOpenRowExpenses != null && !isExcluded)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
            ),
          );
        }),
        if (showToggle)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                (_expanded ? 'analytics_show_less' : 'analytics_show_more')
                    .tr(),
              ),
            ),
          ),
        if (hasExcluded && widget.onClearExcluded != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: widget.onClearExcluded,
              icon: const Icon(Icons.refresh),
              label: Text('analytics_show_all_categories'.tr()),
            ),
          ),
      ],
    );
  }
}

class _DropdownOption {
  const _DropdownOption({required this.id, required this.label});

  final String id;
  final String label;
}
