import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../../../domain/group.dart';

class ScannerGroupPicker extends StatelessWidget {
  final List<Group> groups;
  final String? selectedId;
  final ValueChanged<String> onSelected;
  final bool compact;

  const ScannerGroupPicker({
    super.key,
    required this.groups,
    required this.selectedId,
    required this.onSelected,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final usable = groups.where((g) => !g.isArchived).toList();
    if (usable.isEmpty) {
      return Text('scanner_no_groups'.tr());
    }
    if (compact) {
      final selectedValue = usable.any((g) => g.id == selectedId)
          ? selectedId
          : null;
      return DropdownButtonFormField<String>(
        initialValue: selectedValue,
        isExpanded: true,
        decoration: const InputDecoration(isDense: true),
        items: usable.map((g) {
          return DropdownMenuItem<String>(
            value: g.id,
            child: Row(
              children: [
                Icon(
                  g.isPersonal ? Icons.person_outline : Icons.groups_outlined,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(child: SafaehUserText(g.name)),
              ],
            ),
          );
        }).toList(),
        onChanged: (value) {
          if (value != null) onSelected(value);
        },
      );
    }
    return RadioGroup<String>(
      groupValue: selectedId,
      onChanged: (v) {
        if (v != null) onSelected(v);
      },
      child: Column(
        children: usable.map((g) {
          return RadioListTile<String>(
            value: g.id,
            title: SafaehUserText(g.name),
            subtitle: Text(
              g.isPersonal
                  ? 'scanner_dest_personal'.tr()
                  : 'scanner_dest_shared'.tr(),
            ),
          );
        }).toList(),
      ),
    );
  }
}
