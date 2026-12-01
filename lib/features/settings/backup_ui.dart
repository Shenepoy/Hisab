import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/repository/repository_providers.dart';
import '../../core/widgets/sheet_helpers.dart';
import '../../core/widgets/toast.dart';
import 'backup_service.dart';
import 'backup_types.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

Future<void> runBackupExportFlow(
  BuildContext context,
  WidgetRef ref, {
  BackupExportKind? requestedKind,
  String? groupId,
}) async {
  final kind =
      requestedKind ??
      await showOptionPickerSheet<BackupExportKind>(
        context,
        title: 'export_data'.tr(),
        centerInFullViewport: false,
        options: [
          SheetPickerOption(
            value: BackupExportKind.minimalJson,
            label: 'export_minimal_json'.tr(),
            subtitle: 'export_minimal_json_subtitle'.tr(),
          ),
          SheetPickerOption(
            value: BackupExportKind.minimalCsv,
            label: 'export_minimal_csv'.tr(),
            subtitle: 'export_minimal_csv_subtitle'.tr(),
          ),
          SheetPickerOption(
            value: BackupExportKind.fullZip,
            label: 'export_full_zip'.tr(),
            subtitle: 'export_full_zip_subtitle'.tr(),
          ),
        ],
      );
  if (kind == null || !context.mounted) return;

  final service = BackupService(
    db: ref.read(powerSyncDatabaseProvider),
    groupRepo: ref.read(groupRepositoryProvider),
    participantRepo: ref.read(participantRepositoryProvider),
    expenseRepo: ref.read(expenseRepositoryProvider),
    tagRepo: ref.read(tagRepositoryProvider),
    householdReassignmentRepo: ref.read(
      householdBalanceReassignmentRepositoryProvider,
    ),
  );

  try {
    final groupIds = groupId == null ? null : {groupId};
    late final BackupExportResult exported;
    switch (kind) {
      case BackupExportKind.minimalJson:
        exported = await service.exportMinimalJson(groupIds: groupIds);
        break;
      case BackupExportKind.minimalCsv:
        exported = await service.exportMinimalCsv(groupIds: groupIds);
        break;
      case BackupExportKind.fullZip:
        exported = await service.exportFullZip(
          groupIds: groupIds,
          locale: context.locale.languageCode,
        );
        break;
    }
    if (!context.mounted) return;
    final mimeType = switch (kind) {
      BackupExportKind.fullZip => 'application/zip',
      BackupExportKind.minimalCsv => 'text/csv',
      BackupExportKind.minimalJson => 'application/json',
    };
    final result = await FilePicker.saveFile(
      dialogTitle: 'export_data'.tr(),
      fileName: exported.fileName,
      mimeType: mimeType,
      bytes: exported.bytes,
    );
    if (!context.mounted) return;
    if (result != null) {
      Log.info('Backup exported to $result');
      if (exported.warnings.isEmpty) {
        context.showSuccess('export_success'.tr());
      } else {
        context.showToast(exported.warnings.map((key) => key.tr()).join('\n'));
      }
    } else {
      context.showToast('export_cancelled'.tr());
    }
  } on BackupTooLargeException {
    if (!context.mounted) return;
    context.showError('backup_export_too_large'.tr());
    final groups = groupId == null
        ? await service.groupRepo.getAll(includeArchived: true)
        : null;
    if (!context.mounted) return;
    final options =
        <SheetPickerOption<({BackupExportKind kind, String? groupId})>>[
          if (kind == BackupExportKind.fullZip)
            SheetPickerOption(
              value: (kind: BackupExportKind.minimalJson, groupId: groupId),
              label: 'export_minimal_json'.tr(),
              subtitle: 'export_minimal_json_subtitle'.tr(),
            ),
          if (groups != null && groups.length > 1)
            for (final group in groups)
              SheetPickerOption(
                value: (kind: kind, groupId: group.id),
                label: group.name,
              ),
        ];
    if (options.isEmpty) return;
    final selected = await showOptionPickerSheet(
      context,
      title: 'backup_export_options'.tr(),
      centerInFullViewport: false,
      options: options,
    );
    if (selected != null && context.mounted) {
      await runBackupExportFlow(
        context,
        ref,
        requestedKind: selected.kind,
        groupId: selected.groupId,
      );
    }
  } catch (e, st) {
    Log.warning('Backup export failed', error: e, stackTrace: st);
    if (context.mounted) context.showError('export_failed'.tr());
  }
}

Future<void> runBackupImportFlow(BuildContext context, WidgetRef ref) async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json', 'zip'],
    );
    if (file == null || !context.mounted) return;
    final bytes = await file.readAsBytes();

    final service = BackupService.forImport(
      db: ref.read(powerSyncDatabaseProvider),
    );
    final parsed = service.parsePackageBytes(
      Uint8List.fromList(bytes),
      fileName: file.name,
    );
    if (parsed.preview == null) {
      if (context.mounted) {
        context.showError(
          parsed.errorMessageKey?.tr() ?? 'import_invalid_file'.tr(),
        );
      }
      return;
    }
    final preview = parsed.preview!;
    final recordsOnly = kIsWeb && preview.zipReceipts.isNotEmpty;
    final existingGroups = await ref
        .read(groupRepositoryProvider)
        .getAll(includeArchived: true);
    final scopeComplete = preview.data.canReplaceWorkspace(
      hasArchivedLists: existingGroups.any((group) => group.isArchived),
    );
    final hasUnverifiedReceipts =
        !preview.receiptCompletenessKnown &&
        (await ref.read(expenseRepositoryProvider).getAll()).any(
          (expense) => expense.effectiveImageUrls.isNotEmpty,
        );
    final canReplace = scopeComplete && !hasUnverifiedReceipts;
    final hasPersonal = existingGroups.any((g) => g.isPersonal);
    final importingPersonal = preview.data.groups.any((g) => g.isPersonal);
    final warnings = [
      ...preview.warnings,
      if (recordsOnly) 'import_mode_replace_records_only_subtitle',
    ];
    if (!scopeComplete) warnings.add('backup_warning_workspace_incomplete');
    if (!preview.receiptCompletenessKnown)
      warnings.add('backup_warning_legacy_receipt_status');
    if (hasPersonal && importingPersonal) {
      warnings.add('backup_warning_multi_personal');
    }
    if (!context.mounted) return;
    final mode = await showOptionPickerSheet<BackupImportMode>(
      context,
      title: 'import_preview_title'.tr(),
      centerInFullViewport: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'import_preview_counts'.tr(
              namedArgs: {
                'groups': '${preview.data.groups.length}',
                'expenses': '${preview.data.expenses.length}',
                'participants': '${preview.data.participants.length}',
                'version': '${preview.schemaVersion}',
              },
            ),
          ),
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...warnings.map(
              (w) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• ${w.tr()}'),
              ),
            ),
          ],
        ],
      ),
      options: [
        SheetPickerOption(
          value: BackupImportMode.addCopies,
          label: 'import_mode_add'.tr(),
          subtitle: 'import_mode_add_subtitle'.tr(),
        ),
        SheetPickerOption(
          value: BackupImportMode.replaceLocal,
          label:
              (recordsOnly
                      ? 'import_mode_replace_records_only'
                      : 'import_mode_replace')
                  .tr(),
          subtitle:
              (recordsOnly
                      ? 'import_mode_replace_records_only_subtitle'
                      : 'import_mode_replace_subtitle')
                  .tr(),
          enabled: canReplace && preview.missingReceipts == 0,
        ),
      ],
    );
    if (mode == null || !context.mounted) return;
    if (mode == BackupImportMode.replaceLocal && preview.missingReceipts > 0) {
      context.showError('backup_warning_incomplete_receipts'.tr());
      return;
    }

    final confirmKey = mode == BackupImportMode.replaceLocal
        ? (recordsOnly
              ? 'import_confirm_replace_records_only'
              : preview.fromZip
              ? 'import_confirm_replace'
              : 'import_confirm_replace_json')
        : 'import_confirm_add';
    final confirmed = await showConfirmSheet(
      context,
      title: 'import_data'.tr(),
      content: confirmKey.tr(),
      confirmLabel: 'import_data'.tr(),
      isDestructive: mode == BackupImportMode.replaceLocal,
      centerInFullViewport: false,
    );
    if (confirmed != true || !context.mounted) return;

    final result = await service.importBackup(
      data: preview.data,
      mode: mode,
      zipReceipts: preview.zipReceipts,
      fromZip: preview.fromZip,
      omittedReceipts: preview.omittedReceipts,
      receiptCompletenessKnown: preview.receiptCompletenessKnown,
      restoreReceipts: !recordsOnly,
      restoreArchivedAt: true,
    );
    if (mode == BackupImportMode.replaceLocal &&
        !result.hasFailures &&
        context.mounted) {
      final settings = ref.read(hisabSettingsProvidersProvider);
      if (settings != null) {
        await ref
            .read(settings.provider(homeListCustomOrderSettingDef).notifier)
            .set('');
        await ref
            .read(settings.provider(homeListPinnedIdsSettingDef).notifier)
            .set('');
        final previousTarget =
            settings.controller.get(scannerDefaultGroupIdSettingDef) as String?;
        await settings.controller.set(
          scannerDefaultGroupIdSettingDef,
          result.restoredGroupIds[previousTarget] ?? '',
        );
      }
    }
    if (!context.mounted) return;
    if (result.hasFailures || result.failedReceipts > 0) {
      context.showToast(
        [
          if (result.hasFailures)
            'import_partial_failed'.tr(
              namedArgs: {
                'ok': result.succeededGroups.toString(),
                'fail': result.failedGroups.join(', '),
              },
            )
          else
            'import_success'.tr(),
          if (result.failedReceipts > 0)
            'import_receipts_skipped'.tr(
              namedArgs: {'count': result.failedReceipts.toString()},
            ),
        ].join('\n\n'),
      );
    } else {
      context.showSuccess('import_success'.tr());
    }
  } catch (e, st) {
    Log.warning('Backup import failed', error: e, stackTrace: st);
    if (context.mounted) context.showError('import_failed'.tr());
  }
}
