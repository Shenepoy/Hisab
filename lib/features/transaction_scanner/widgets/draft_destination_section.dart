import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/group.dart';
import 'draft_field_editors.dart';
import 'scanner_group_picker.dart';

/// Destination group chooser for the review screen.
class DraftDestinationSection extends StatelessWidget {
  final List<Group> groups;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  const DraftDestinationSection({
    super.key,
    required this.groups,
    required this.selectedId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return DraftDetailSection(
      icon: Icons.folder_open_outlined,
      title: 'scanner_default_group'.tr(),
      child: ScannerGroupPicker(
        groups: groups,
        selectedId: selectedId,
        compact: true,
        onSelected: onSelected,
      ),
    );
  }
}
