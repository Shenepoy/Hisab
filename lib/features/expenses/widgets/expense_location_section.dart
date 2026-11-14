import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/theme/theme_config.dart';
import '../../../core/widgets/map/expense_map_preview.dart';
import '../../../domain/expense_location.dart';

/// Form body for picking, refreshing, or clearing an expense location.
class ExpenseLocationSection extends StatelessWidget {
  final ExpenseLocation? location;
  final bool locating;
  final VoidCallback onUseCurrent;
  final VoidCallback onPickOnMap;
  final VoidCallback onAdjust;
  final VoidCallback onRefresh;
  final VoidCallback onRemove;

  const ExpenseLocationSection({
    super.key,
    required this.location,
    required this.locating,
    required this.onUseCurrent,
    required this.onPickOnMap,
    required this.onAdjust,
    required this.onRefresh,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (location == null) {
      return _EmptyActions(
        locating: locating,
        onUseCurrent: onUseCurrent,
        onPickOnMap: onPickOnMap,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpenseMapPreview(location: location!, onTap: onAdjust),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.place_outlined,
              size: 20,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SafaehUserText(
                    location!.label,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 6),
                  _SourceChip(source: location!.source),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'expense_location'.tr(),
              onSelected: (value) {
                switch (value) {
                  case 'adjust':
                    onAdjust();
                  case 'refresh':
                    onRefresh();
                  case 'remove':
                    onRemove();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'adjust',
                  child: Text('expense_location_adjust'.tr()),
                ),
                PopupMenuItem(
                  value: 'refresh',
                  child: Text('expense_location_refresh'.tr()),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Text('expense_location_remove'.tr()),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _EmptyActions extends StatelessWidget {
  final bool locating;
  final VoidCallback onUseCurrent;
  final VoidCallback onPickOnMap;

  const _EmptyActions({
    required this.locating,
    required this.onUseCurrent,
    required this.onPickOnMap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: locating ? null : onUseCurrent,
            icon: locating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_outlined),
            label: Text('expense_location_use_current'.tr()),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onPickOnMap,
            icon: const Icon(Icons.map_outlined),
            label: Text('expense_location_pick_on_map'.tr()),
          ),
        ),
      ],
    );
  }
}

class _SourceChip extends StatelessWidget {
  final ExpenseLocationSource source;

  const _SourceChip({required this.source});

  @override
  Widget build(BuildContext context) {
    final key = switch (source) {
      ExpenseLocationSource.device => 'expense_location_source_device',
      ExpenseLocationSource.scanner => 'expense_location_source_scanner',
      ExpenseLocationSource.manual => 'expense_location_source_manual',
    };
    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      label: Text(key.tr()),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ThemeConfig.radiusM),
      ),
    );
  }
}
