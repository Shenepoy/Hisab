import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/route_transition_ready.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/map/expense_pin_marker.dart';
import '../../../core/widgets/map/hisab_tile_layer.dart';
import '../../../core/widgets/missing_route_page.dart';
import '../../../domain/domain.dart';
import '../../expenses/category_icons.dart';
import '../../expenses/widgets/expense_list_tile.dart';
import '../providers/groups_provider.dart';

enum _GroupMapRange { month, days30, all }

class GroupMapPage extends ConsumerStatefulWidget {
  final String groupId;

  const GroupMapPage({super.key, required this.groupId});

  @override
  ConsumerState<GroupMapPage> createState() => _GroupMapPageState();
}

class _GroupMapPageState extends ConsumerState<GroupMapPage>
    with RouteTransitionReady {
  final _mapController = MapController();
  _GroupMapRange _range = _GroupMapRange.month;
  String? _selectedExpenseId;
  bool _didFit = false;
  Object? _lastFitKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: RoutePaths.groupDetail(widget.groupId),
        currentPath: RoutePaths.groupMap(widget.groupId),
      );
      ensureRouteReady(context);
    });
  }

  DateTimeRange? _dateRange() {
    final now = DateTime.now();
    switch (_range) {
      case _GroupMapRange.month:
        return DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month + 1, 0, 23, 59, 59),
        );
      case _GroupMapRange.days30:
        return DateTimeRange(
          start: now.subtract(const Duration(days: 30)),
          end: now,
        );
      case _GroupMapRange.all:
        return null;
    }
  }

  List<Expense> _located(List<Expense> expenses) {
    final range = _dateRange();
    return expenses.where((e) {
      if (e.location == null) return false;
      if (range == null) return true;
      final local = e.date.toLocal();
      return !local.isBefore(range.start) && !local.isAfter(range.end);
    }).toList();
  }

  void _fitIfNeeded(List<Expense> located) {
    final key = Object.hash(_range, located.map((e) => e.id).join(','));
    if (_lastFitKey == key && _didFit) return;
    _lastFitKey = key;
    _didFit = true;
    if (located.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final points = located
          .map((e) => LatLng(e.location!.latitude, e.location!.longitude))
          .toList();
      if (points.length == 1) {
        _mapController.move(points.first, 14);
        return;
      }
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.fromLTRB(48, 96, 48, 160),
          maxZoom: 16,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final groupAsync = ref.watch(futureGroupProvider(widget.groupId));
    final expensesAsync = ref.watch(expensesByGroupProvider(widget.groupId));
    final participantsAsync = ref.watch(
      participantsByGroupProvider(widget.groupId),
    );
    final tagsAsync = ref.watch(tagsByGroupProvider(widget.groupId));

    final parentPath = RoutePaths.groupDetail(widget.groupId);
    return NavBackScope(
      parentPath: parentPath,
      currentPath: RoutePaths.groupMap(widget.groupId),
      child: groupAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(
            leading: NavBackButton(parentPath: parentPath),
            title: Text('map'.tr()),
          ),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => Scaffold(
          appBar: AppBar(
            leading: NavBackButton(parentPath: parentPath),
            title: Text('map'.tr()),
          ),
          body: ErrorContentWidget(message: error.toString()),
        ),
        data: (group) {
          if (group == null) {
            return const MissingRoutePage(
              titleKey: 'group_not_found',
              messageKey: 'group_not_found_message',
            );
          }
          return expensesAsync.when(
            loading: () => Scaffold(
              appBar: AppBar(
                leading: NavBackButton(parentPath: parentPath),
                title: Text('map'.tr()),
              ),
              body: const Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Scaffold(
              appBar: AppBar(
                leading: NavBackButton(parentPath: parentPath),
                title: Text('map'.tr()),
              ),
              body: ErrorContentWidget(message: error.toString()),
            ),
            data: (expenses) {
              final located = _located(expenses);
              _fitIfNeeded(located);
              final participants = participantsAsync.asData?.value ?? [];
              final nameOf = {for (final p in participants) p.id: p.name};
              final customTags =
                  tagsAsync.asData?.value ?? const <ExpenseTag>[];
              final selected = located
                  .where((e) => e.id == _selectedExpenseId)
                  .firstOrNull;
              return Scaffold(
                appBar: AppBar(
                  leading: NavBackButton(parentPath: parentPath),
                  title: Text('map'.tr()),
                ),
                body: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: const MapOptions(
                        initialCenter: LatLng(24.7136, 46.6753),
                        initialZoom: 11,
                      ),
                      children: [
                        const HisabTileLayer(),
                        MarkerLayer(
                          markers: [
                            for (final expense in located)
                              Marker(
                                point: LatLng(
                                  expense.location!.latitude,
                                  expense.location!.longitude,
                                ),
                                width: expense.id == _selectedExpenseId
                                    ? 44
                                    : 36,
                                height: expense.id == _selectedExpenseId
                                    ? 44
                                    : 36,
                                alignment: Alignment.center,
                                child: GestureDetector(
                                  onTap: () {
                                    setState(
                                      () => _selectedExpenseId = expense.id,
                                    );
                                  },
                                  child: ExpensePinMarker(
                                    selected: expense.id == _selectedExpenseId,
                                    icon: iconForExpenseTag(
                                      expense.tag,
                                      customTags,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const HisabMapAttribution(),
                      ],
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _RangeChip(
                            label: 'group_map_this_month'.tr(),
                            selected: _range == _GroupMapRange.month,
                            onTap: () => setState(() {
                              _range = _GroupMapRange.month;
                              _didFit = false;
                            }),
                          ),
                          _RangeChip(
                            label: 'group_map_last_30_days'.tr(),
                            selected: _range == _GroupMapRange.days30,
                            onTap: () => setState(() {
                              _range = _GroupMapRange.days30;
                              _didFit = false;
                            }),
                          ),
                          _RangeChip(
                            label: 'group_map_all'.tr(),
                            selected: _range == _GroupMapRange.all,
                            onTap: () => setState(() {
                              _range = _GroupMapRange.all;
                              _didFit = false;
                            }),
                          ),
                        ],
                      ),
                    ),
                    if (located.isEmpty)
                      Center(
                        child: DecoratedBox(
                          decoration:
                              SafaehAccentSurfaces.flatPanel(
                                Theme.of(context).colorScheme,
                              ).copyWith(
                                borderRadius: BorderRadius.circular(
                                  ThemeConfig.radiusXL,
                                ),
                              ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.location_off_outlined,
                                  size: 40,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'group_map_empty_title'.tr(),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'group_map_empty_hint'.tr(),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (selected != null)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16 + MediaQuery.paddingOf(context).bottom,
                        child: DecoratedBox(
                          decoration:
                              SafaehAccentSurfaces.flatPanel(
                                Theme.of(context).colorScheme,
                              ).copyWith(
                                borderRadius: BorderRadius.circular(
                                  ThemeConfig.radiusXL,
                                ),
                              ),
                          child: ExpenseListTile(
                            expense: selected,
                            payerName:
                                nameOf[selected.payerParticipantId] ??
                                selected.payerParticipantId,
                            toParticipantName: selected.toParticipantId == null
                                ? null
                                : nameOf[selected.toParticipantId!],
                            icon: iconForExpenseTag(selected.tag, customTags),
                            customTags: customTags,
                            showPaidBy: !group.isPersonal,
                            groupCurrencyCode: group.currencyCode,
                            showDisclosure: true,
                            onTap: () => context.push(
                              RoutePaths.groupExpenseDetail(
                                widget.groupId,
                                selected.id,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RangeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
    );
  }
}
