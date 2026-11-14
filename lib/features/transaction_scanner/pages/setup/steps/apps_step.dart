import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/layout/layout_breakpoints.dart';
import '../../../../../core/layout/responsive_sheet.dart';
import '../../../../../core/widgets/sheet_helpers.dart';
import '../../../domain/installed_app.dart';
import '../../../utils/suggested_apps.dart';
import 'setup_step_widgets.dart';

class AppsStep extends StatelessWidget {
  final List<InstalledApp> installed;
  final Set<String> selected;
  final String query;
  final ValueChanged<String> onQuery;
  final void Function(String package, String label) onToggle;
  final void Function(String package, String label) onAddCustom;
  final VoidCallback? onNext;

  const AppsStep({
    super.key,
    required this.installed,
    required this.selected,
    required this.query,
    required this.onQuery,
    required this.onToggle,
    required this.onAddCustom,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = query.trim().toLowerCase();
    final suggestedInstalled = suggestedScannerApps.where((s) {
      return installed.any((a) => a.packageName == s.packageName) ||
          selected.contains(s.packageName);
    });
    final others = installed.where((a) {
      if (isSuggestedScannerPackage(a.packageName)) return false;
      if (q.isEmpty) return true;
      return a.label.toLowerCase().contains(q) ||
          a.packageName.toLowerCase().contains(q);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle('scanner_setup_apps_title'.tr()),
        const SizedBox(height: 8),
        Text('scanner_setup_apps_body'.tr(), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'scanner_search_apps'.tr(),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: onQuery,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              if (suggestedInstalled.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, top: 4),
                  child: Text(
                    'scanner_suggested_apps'.tr(),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ...suggestedInstalled.map((s) {
                final label =
                    installed
                        .where((a) => a.packageName == s.packageName)
                        .firstOrNull
                        ?.label ??
                    s.label;
                return CheckboxListTile(
                  value: selected.contains(s.packageName),
                  onChanged: (_) => onToggle(s.packageName, label),
                  title: Text(label),
                  subtitle: Text(s.packageName),
                  dense: true,
                );
              }),
              ...others.take(80).map((a) {
                return CheckboxListTile(
                  value: selected.contains(a.packageName),
                  onChanged: (_) => onToggle(a.packageName, a.label),
                  title: Text(a.label),
                  subtitle: Text(a.packageName),
                  dense: true,
                );
              }),
            ],
          ),
        ),
        TextButton.icon(
          onPressed: () => _addCustom(context),
          icon: const Icon(Icons.add),
          label: Text('scanner_add_sender'.tr()),
        ),
        SetupContinueButton(onPressed: onNext),
      ],
    );
  }

  Future<void> _addCustom(BuildContext context) async {
    final pkg = TextEditingController();
    final label = TextEditingController();
    final title = 'scanner_add_sender'.tr();
    final added = await showResponsiveSheet<bool>(
      context: context,
      title: title,
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      centerInFullViewport: false,
      child: Builder(
        builder: (sheetContext) => buildSheetShell(
          sheetContext,
          title: title,
          showTitleInBody: false,
          body: SheetContentPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pkg,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'scanner_package_name'.tr(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: label,
                  decoration: InputDecoration(
                    labelText: 'scanner_sender_label'.tr(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (!LayoutBreakpoints.isTabletOrWider(sheetContext))
              TextButton(
                onPressed: () => Navigator.pop(sheetContext, false),
                child: Text('cancel'.tr()),
              ),
            FilledButton(
              onPressed: () {
                if (pkg.text.trim().isEmpty) return;
                Navigator.pop(sheetContext, true);
              },
              child: Text('scanner_add'.tr()),
            ),
          ],
        ),
      ),
    );
    final packageName = pkg.text.trim();
    final senderLabel = label.text.trim();
    pkg.dispose();
    label.dispose();
    if (added == true && packageName.isNotEmpty) {
      onAddCustom(packageName, senderLabel);
    }
  }
}
