import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/layout/responsive_sheet.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../domain/scanner_filter_rule.dart';
import '../providers/scanner_providers.dart';

const _uuid = Uuid();

/// Opens the block/allow word editor. Returns the rule to save, or null.
///
/// When [fixedPackage] is given the package field is hidden and the rule is
/// bound to that sender.
Future<ScannerFilterRule?> showFilterRuleEditor(
  BuildContext context, {
  ScannerFilterRule? existing,
  String? fixedPackage,
  String? initialWord,
  ScannerFilterKind initialKind = ScannerFilterKind.block,
}) async {
  final packageController = TextEditingController(
    text: existing?.senderPackage ?? fixedPackage ?? '',
  );
  final wordController = TextEditingController(
    text: existing?.displayWord ?? initialWord ?? '',
  );
  var kind = existing?.kind ?? initialKind;
  var isRegex = existing?.isRegex ?? false;
  String? regexError;

  final title = kind == ScannerFilterKind.allow
      ? 'scanner_allow_dialog_title'.tr()
      : 'scanner_block_dialog_title'.tr();

  final saved = await showResponsiveSheet<bool>(
    context: context,
    title: title,
    maxHeight: MediaQuery.sizeOf(context).height * 0.75,
    centerInFullViewport: false,
    child: StatefulBuilder(
      builder: (sheetContext, setState) {
        void validate() {
          if (!isRegex || wordController.text.trim().isEmpty) {
            regexError = null;
            return;
          }
          try {
            RegExp(wordController.text.trim(), unicode: true);
            regexError = null;
          } on FormatException {
            regexError = 'scanner_filter_invalid_regex'.tr();
          }
        }

        return buildSheetShell(
          sheetContext,
          title: title,
          showTitleInBody: false,
          body: SheetContentPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<ScannerFilterKind>(
                  segments: [
                    ButtonSegment(
                      value: ScannerFilterKind.block,
                      icon: const Icon(Icons.block),
                      label: Text('scanner_filter_kind_block'.tr()),
                    ),
                    ButtonSegment(
                      value: ScannerFilterKind.allow,
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text('scanner_filter_kind_allow'.tr()),
                    ),
                  ],
                  selected: {kind},
                  onSelectionChanged: (values) =>
                      setState(() => kind = values.first),
                ),
                const SizedBox(height: 12),
                if (fixedPackage == null) ...[
                  TextField(
                    controller: packageController,
                    autofocus: existing == null,
                    decoration: InputDecoration(
                      labelText: 'scanner_block_sender_package'.tr(),
                      hintText: 'scanner_hint_package_example'.tr(),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: wordController,
                  autofocus: fixedPackage != null && existing == null,
                  onChanged: (_) => setState(validate),
                  decoration: InputDecoration(
                    labelText: kind == ScannerFilterKind.allow
                        ? 'scanner_allow_word_label'.tr()
                        : 'scanner_block_word_label'.tr(),
                    hintText: kind == ScannerFilterKind.allow
                        ? 'scanner_allow_word_hint'.tr()
                        : 'scanner_block_word_hint'.tr(),
                    helperText: isRegex
                        ? 'scanner_filter_regex_helper'.tr()
                        : null,
                    errorText: regexError,
                    border: const OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text('scanner_filter_use_regex'.tr()),
                  value: isRegex,
                  onChanged: (value) => setState(() {
                    isRegex = value;
                    validate();
                  }),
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
                validate();
                if (regexError != null) {
                  setState(() {});
                  return;
                }
                if (packageController.text.trim().isEmpty) return;
                if (kind == ScannerFilterKind.allow &&
                    wordController.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(sheetContext, true);
              },
              child: Text(existing == null ? 'scanner_add'.tr() : 'save'.tr()),
            ),
          ],
        );
      },
    ),
  );

  final packageName = packageController.text.trim();
  final word = wordController.text.trim();
  packageController.dispose();
  wordController.dispose();
  if (saved != true || packageName.isEmpty) return null;

  return ScannerFilterRule(
    id: existing?.id ?? _uuid.v4(),
    senderPackage: packageName,
    word: word.isEmpty ? null : word,
    kind: kind,
    isRegex: isRegex,
    enabled: existing?.enabled ?? true,
    matchCount: existing?.matchCount ?? 0,
    createdAt: existing?.createdAt ?? DateTime.now(),
  );
}

/// Persists a filter rule and refreshes every view that depends on it,
/// including the native block-word list.
Future<void> saveFilterRule(WidgetRef ref, ScannerFilterRule rule) async {
  await ref.read(scannerRepositoryProvider).upsertFilterRule(rule);
  _refreshFilters(ref);
}

Future<void> deleteFilterRule(WidgetRef ref, ScannerFilterRule rule) async {
  await ref.read(scannerRepositoryProvider).deleteFilterRule(rule.id);
  _refreshFilters(ref);
}

void _refreshFilters(WidgetRef ref) {
  ref.read(scannerControllerProvider).syncSendersToNative();
}
