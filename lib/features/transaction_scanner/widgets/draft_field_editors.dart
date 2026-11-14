import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../expenses/category_icons.dart';
import '../domain/transaction_intent.dart';
import 'transaction_intent_icon.dart';

/// Card with an icon header used for each group of editable fields.
class DraftDetailSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;

  const DraftDetailSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class DraftReadOnlyDetail extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const DraftReadOnlyDetail({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 2),
                Text(value, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DraftPendingReviewNotice extends StatelessWidget {
  const DraftPendingReviewNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.schedule_outlined, size: 19, color: colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'scanner_pending_review'.tr(),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Intent dropdown excluding the template-only `auto` value.
class DraftIntentDropdown extends StatelessWidget {
  final ScannerTransactionIntent value;
  final ValueChanged<ScannerTransactionIntent> onChanged;

  const DraftIntentDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final options = ScannerTransactionIntent.values
        .where((v) => v != ScannerTransactionIntent.auto)
        .toList();
    Widget row(ScannerTransactionIntent v, {bool flexible = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(transactionIntentIcon(v), size: 18),
        const SizedBox(width: 10),
        flexible
            ? Flexible(child: Text(v.labelKey.tr()))
            : Text(v.labelKey.tr()),
      ],
    );
    return DropdownButtonFormField<ScannerTransactionIntent>(
      initialValue: value,
      decoration: InputDecoration(
        hintText: 'scanner_transaction_intent'.tr(),
        filled: true,
        fillColor: colorScheme.surface,
        isDense: true,
      ),
      selectedItemBuilder: (_) => options
          .map(
            (v) => Align(
              alignment: AlignmentDirectional.centerStart,
              child: row(v),
            ),
          )
          .toList(),
      items: options
          .map((v) => DropdownMenuItem(value: v, child: row(v, flexible: true)))
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// Category dropdown with a "none" entry and support for a stored custom id.
class DraftCategoryDropdown extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;

  const DraftCategoryDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  static IconData iconFor(String? categoryId) {
    if (categoryId == null || categoryId.isEmpty) {
      return Icons.remove_circle_outline;
    }
    for (final tag in presetCategoryTags) {
      if (tag.id == categoryId) return tag.icon;
    }
    return Icons.label_outline;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final custom =
        value != null && !presetCategoryTags.any((tag) => tag.id == value);

    Widget row(IconData icon, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon, size: 18), const SizedBox(width: 10), Text(label)],
    );

    final entries = <({String id, IconData icon, String label})>[
      (
        id: '',
        icon: Icons.remove_circle_outline,
        label: 'scanner_no_category'.tr(),
      ),
      if (custom) (id: value!, icon: Icons.label_outline, label: value!),
      for (final tag in presetCategoryTags)
        (id: tag.id, icon: tag.icon, label: 'category_${tag.id}'.tr()),
    ];

    return DropdownButtonFormField<String>(
      initialValue: value ?? '',
      isExpanded: true,
      selectedItemBuilder: (_) => entries
          .map(
            (e) => Align(
              alignment: AlignmentDirectional.centerStart,
              child: row(e.icon, e.label),
            ),
          )
          .toList(),
      decoration: InputDecoration(
        hintText: 'scanner_detail_optional_category'.tr(),
        filled: true,
        fillColor: colorScheme.surface,
        isDense: true,
      ),
      items: entries
          .map(
            (e) => DropdownMenuItem<String>(
              value: e.id,
              child: row(e.icon, e.label),
            ),
          )
          .toList(),
      onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
    );
  }
}
