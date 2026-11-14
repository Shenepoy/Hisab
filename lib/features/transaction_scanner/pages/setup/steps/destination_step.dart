import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/async_value_builder.dart';
import '../../../../groups/providers/groups_provider.dart';
import '../../../widgets/scanner_group_picker.dart';
import 'setup_step_widgets.dart';

class DestinationStep extends ConsumerWidget {
  final String? selectedId;
  final ValueChanged<String> onSelected;
  final VoidCallback onCreatePersonal;
  final VoidCallback? onNext;

  const DestinationStep({
    super.key,
    required this.selectedId,
    required this.onSelected,
    required this.onCreatePersonal,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final groupsAsync = ref.watch(groupsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle('scanner_setup_dest_title'.tr()),
        const SizedBox(height: 8),
        Text('scanner_setup_dest_body'.tr(), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        Expanded(
          child: AsyncValueBuilder(
            value: groupsAsync,
            data: (context, groups) {
              final list = groups.where((g) => !g.isArchived).toList();
              if (selectedId == null && list.isNotEmpty) {
                final pick =
                    list.where((g) => g.isPersonal).firstOrNull ?? list.first;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  onSelected(pick.id);
                });
              }
              if (list.isEmpty) {
                return Center(
                  child: FilledButton.icon(
                    onPressed: onCreatePersonal,
                    icon: const Icon(Icons.add),
                    label: Text('scanner_create_personal'.tr()),
                  ),
                );
              }
              return ListView(
                children: [
                  ScannerGroupPicker(
                    groups: list,
                    selectedId: selectedId,
                    onSelected: onSelected,
                  ),
                  TextButton.icon(
                    onPressed: onCreatePersonal,
                    icon: const Icon(Icons.add),
                    label: Text('scanner_create_personal'.tr()),
                  ),
                ],
              );
            },
          ),
        ),
        SetupContinueButton(onPressed: onNext),
      ],
    );
  }
}
