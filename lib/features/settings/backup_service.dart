import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:powersync/powersync.dart';

import '../../core/database/local_transaction.dart';
import '../../core/receipt/receipt_storage.dart';
import '../../core/receipt/receipt_utils.dart';
import '../../core/repository/expense_repository.dart';
import '../../core/repository/group_repository.dart';
import '../../core/repository/participant_repository.dart';
import '../../core/repository/powersync_repository.dart';
import '../../core/repository/tag_repository.dart';
import '../../core/repository/household_balance_reassignment_repository.dart';
import '../../domain/domain.dart';
import 'backup_csv.dart';
import 'backup_helper.dart';
import 'backup_limits.dart';
import 'backup_html_report.dart';
import 'backup_receipt_files.dart';
import 'backup_types.dart';
import 'backup_wipe.dart';
import 'backup_zip.dart';

typedef BackupProgress = void Function(String phase, double? progress);

class BackupExportResult {
  const BackupExportResult({
    required this.bytes,
    required this.fileName,
    required this.mimeHint,
    this.warnings = const [],
  });
  final Uint8List bytes;
  final String fileName;
  final String mimeHint;
  final List<String> warnings;
}

class BackupImportPreview {
  const BackupImportPreview({
    required this.data,
    required this.schemaVersion,
    required this.warnings,
    this.receiptCount = 0,
    this.fromZip = false,
    this.zipReceipts = const {},
    this.missingReceipts = 0,
    this.omittedReceipts = 0,
    this.receiptCompletenessKnown = true,
  });
  final BackupData data;
  final int schemaVersion;
  final List<String> warnings;
  final int receiptCount;
  final bool fromZip;
  final Map<String, Uint8List> zipReceipts;
  final int missingReceipts;
  final int omittedReceipts;
  final bool receiptCompletenessKnown;
}

class BackupImportResult {
  const BackupImportResult({
    required this.succeededGroups,
    required this.failedGroups,
    this.restoredGroupIds = const {},
    this.failedReceipts = 0,
  });
  final int succeededGroups;
  final List<String> failedGroups;
  final int failedReceipts;
  final Map<String, String> restoredGroupIds;
  bool get hasFailures => failedGroups.isNotEmpty;
}

Uint8List? _backupReceipt(Map<String, Uint8List> receipts, String reference) {
  final key = reference.startsWith('receipts/')
      ? reference
      : 'receipts/${reference.split('/').last}';
  final bytes = receipts[key] ?? receipts[reference];
  return bytes == null || bytes.isEmpty ? null : bytes;
}

int _missingReceiptCount(BackupData data, Map<String, Uint8List> receipts) {
  final references = {
    for (final expense in data.expenses)
      ...expense.effectiveImageUrls.where((path) => !isNetworkImagePath(path)),
  };
  return references
      .where((path) => _backupReceipt(receipts, path) == null)
      .length;
}

class BackupPackageParse {
  const BackupPackageParse({this.preview, this.errorMessageKey});
  final BackupImportPreview? preview;
  final String? errorMessageKey;
}

/// Export / import orchestration for Settings → Data & Backup.
class BackupService {
  BackupService({
    required this.db,
    required this.groupRepo,
    required this.participantRepo,
    required this.expenseRepo,
    required this.tagRepo,
    this.householdReassignmentRepo,
  });

  final PowerSyncDatabase db;
  final IGroupRepository groupRepo;
  final IParticipantRepository participantRepo;
  final IExpenseRepository expenseRepo;
  final ITagRepository tagRepo;
  final IHouseholdBalanceReassignmentRepository? householdReassignmentRepo;

  /// Repositories backed directly by the local SQLite database.
  static BackupService forImport({required PowerSyncDatabase db}) {
    return BackupService(
      db: db,
      groupRepo: PowerSyncGroupRepository(db),
      participantRepo: PowerSyncParticipantRepository(db),
      expenseRepo: PowerSyncExpenseRepository(db),
      tagRepo: PowerSyncTagRepository(db),
      householdReassignmentRepo:
          PowerSyncHouseholdBalanceReassignmentRepository(db),
    );
  }

  Future<Map<String, dynamic>> _readBackup(Set<String>? groupIds) =>
      runLocalTransaction(
        db,
        (_) => exportDataToJson(
          groupRepo: groupRepo,
          participantRepo: participantRepo,
          expenseRepo: expenseRepo,
          tagRepo: tagRepo,
          householdReassignmentRepo: householdReassignmentRepo,
          groupIdsFilter: groupIds,
        ),
      );

  Future<BackupExportResult> exportMinimalJson({
    Set<String>? groupIds,
    BackupProgress? onProgress,
  }) async {
    onProgress?.call('export_building', 0.2);
    final data = await _readBackup(groupIds);
    onProgress?.call('export_building', 0.8);
    final json = const JsonEncoder.withIndent('  ').convert(data);
    final bytes = Uint8List.fromList(utf8.encode(json));
    if (bytes.length > BackupLimits.maxFileBytes) {
      throw const BackupTooLargeException();
    }
    _parseExportData(json);
    return BackupExportResult(
      bytes: bytes,
      fileName: 'hisab_export_${_stamp()}.json',
      mimeHint: 'application/json',
    );
  }

  Future<BackupExportResult> exportMinimalCsv({
    Set<String>? groupIds,
    BackupProgress? onProgress,
  }) async {
    onProgress?.call('export_building', 0.2);
    final data = await _readBackup(groupIds);
    final backup = _parseExportData(jsonEncode(data));
    onProgress?.call('export_building', 0.7);
    final csv = buildExpensesCsv(
      groups: backup.groups,
      participants: backup.participants,
      expenses: backup.expenses,
      expenseTags: backup.expenseTags,
    );
    return BackupExportResult(
      bytes: Uint8List.fromList(utf8.encode(csv)),
      fileName: 'hisab_expenses_${_stamp()}.csv',
      mimeHint: 'text/csv',
    );
  }

  Future<BackupExportResult> exportFullZip({
    Set<String>? groupIds,
    String locale = 'en',
    BackupProgress? onProgress,
  }) async {
    onProgress?.call('export_building', 0.1);
    final data = await _readBackup(groupIds);
    final backup = _parseExportData(jsonEncode(data));
    onProgress?.call('export_receipts', 0.35);

    final localPaths = <String>[];
    for (final e in backup.expenses) {
      for (final path in e.effectiveImageUrls) {
        if (!isNetworkImagePath(path)) localPaths.add(path);
      }
    }
    final receiptMap = await collectLocalReceiptFiles(localPaths);
    final missingReceipts = localPaths
        .toSet()
        .difference(receiptMap.keys.toSet())
        .length;
    final rewrittenExpenses = backup.expenses.map((e) {
      final newPaths = <String>[];
      for (final path in e.effectiveImageUrls) {
        if (isNetworkImagePath(path)) continue;
        final rel = receiptMap[path]?.relativePath;
        if (rel != null) newPaths.add(rel);
      }
      return Expense(
        id: e.id,
        groupId: e.groupId,
        payerParticipantId: e.payerParticipantId,
        amountCents: e.amountCents,
        currencyCode: e.currencyCode,
        exchangeRate: e.exchangeRate,
        baseAmountCents: e.baseAmountCents,
        title: e.title,
        description: e.description,
        date: e.date,
        splitType: e.splitType,
        splitShares: e.splitShares,
        createdAt: e.createdAt,
        updatedAt: e.updatedAt,
        transactionType: e.transactionType,
        toParticipantId: e.toParticipantId,
        tag: e.tag,
        lineItems: e.lineItems,
        imagePath: newPaths.isNotEmpty ? newPaths.first : null,
        imagePaths: newPaths.isNotEmpty ? newPaths : null,
        householdSplitSnapshotJson: e.householdSplitSnapshotJson,
      );
    }).toList();

    final rewritten = {
      ...data,
      'expenses': rewrittenExpenses.map(_expenseToExportMap).toList(),
    };

    onProgress?.call('export_building', 0.55);
    final backupJson = jsonEncode(rewritten);
    if (backupJson.length > BackupLimits.maxFileBytes) {
      throw const BackupTooLargeException();
    }
    final csv = buildExpensesCsv(
      groups: backup.groups,
      participants: backup.participants,
      expenses: rewrittenExpenses,
      expenseTags: backup.expenseTags,
    );
    final info = await PackageInfo.fromPlatform();
    final exportedAt = DateTime.now();
    final manifest = jsonEncode({
      'version': kBackupSchemaVersion,
      'exportKind': 'full',
      'exportedAt': exportedAt.toIso8601String(),
      'appVersion': info.version,
      'counts': {
        'groups': backup.groups.length,
        'participants': backup.participants.length,
        'expenses': rewrittenExpenses.length,
        'tags': backup.expenseTags.length,
        'receipts': receiptMap.length,
        'missingReceipts': missingReceipts,
      },
    });
    final html = buildBackupHtmlReport(
      backupJson: rewritten,
      groups: backup.groups,
      expenses: rewrittenExpenses,
      exportedAt: exportedAt,
      locale: locale,
      expenseTags: backup.expenseTags,
    );
    onProgress?.call('export_building', 0.85);
    final bytes = encodeBackupZip(
      manifestJson: manifest,
      backupJson: backupJson,
      reportHtml: html,
      expensesCsv: csv,
      receipts: receiptMap.values.toList(),
    );
    return BackupExportResult(
      bytes: bytes,
      fileName: 'hisab_backup_${_stamp()}.zip',
      mimeHint: 'application/zip',
      warnings: missingReceipts > 0
          ? const ['backup_warning_missing_receipts']
          : const [],
    );
  }

  BackupData _parseExportData(String json) {
    final parsed = parseBackupJson(json);
    if (parsed.errorMessageKey == 'backup_parse_too_large') {
      throw const BackupTooLargeException();
    }
    return parsed.data ?? (throw const FormatException('Invalid backup data'));
  }

  BackupPackageParse parsePackageBytes(Uint8List bytes, {String? fileName}) {
    final lower = (fileName ?? '').toLowerCase();
    if (lower.endsWith('.csv')) {
      return const BackupPackageParse(
        errorMessageKey: 'backup_import_csv_not_supported',
      );
    }
    try {
      if (lower.endsWith('.zip') || _looksLikeZip(bytes)) {
        final decoded = decodeBackupZip(bytes);
        final parsed = parseBackupJson(decoded.backupJson);
        if (parsed.data == null) {
          return BackupPackageParse(errorMessageKey: parsed.errorMessageKey);
        }
        final warnings = [...parsed.warnings];
        final missingReceipts =
            _missingReceiptCount(parsed.data!, decoded.receipts) +
            (decoded.omittedReceipts ?? 0);
        if (missingReceipts > 0)
          warnings.add('backup_warning_incomplete_receipts');
        if (decoded.receipts.isEmpty) {
          warnings.add('backup_warning_no_receipts');
        }
        return BackupPackageParse(
          preview: BackupImportPreview(
            data: parsed.data!,
            schemaVersion: parsed.schemaVersion ?? 1,
            warnings: warnings,
            receiptCount: decoded.receipts.length,
            fromZip: true,
            zipReceipts: decoded.receipts,
            omittedReceipts: decoded.omittedReceipts ?? 0,
            receiptCompletenessKnown: decoded.omittedReceipts != null,
            missingReceipts: missingReceipts,
          ),
        );
      }
      final parsed = parseBackupJson(utf8.decode(bytes));
      if (parsed.data == null) {
        return BackupPackageParse(errorMessageKey: parsed.errorMessageKey);
      }
      final warnings = [
        ...parsed.warnings,
        'backup_warning_minimal_no_receipts',
      ];
      return BackupPackageParse(
        preview: BackupImportPreview(
          data: parsed.data!,
          schemaVersion: parsed.schemaVersion ?? 1,
          warnings: warnings,
          fromZip: false,
        ),
      );
    } on FormatException catch (_) {
      return const BackupPackageParse(
        errorMessageKey: 'backup_parse_invalid_format',
      );
    } catch (e, st) {
      Log.warning('parsePackageBytes failed', error: e, stackTrace: st);
      return const BackupPackageParse(errorMessageKey: 'backup_parse_failed');
    }
  }

  Future<BackupImportResult> importBackup({
    required BackupData data,
    required BackupImportMode mode,
    Map<String, Uint8List> zipReceipts = const {},
    bool fromZip = false,
    int omittedReceipts = 0,
    bool receiptCompletenessKnown = true,
    bool restoreReceipts = true,
    BackupProgress? onProgress,
    required bool restoreArchivedAt,
  }) async {
    data.validateExpenseIds();
    final replacing = mode == BackupImportMode.replaceLocal;
    final stagedReceipts = <String>[];
    final restoredGroupIds = <String, String>{};
    final restoredExpenseIds = <String, String>{};

    final failed = <String>[];
    var succeeded = 0;
    var failedReceipts = fromZip && restoreReceipts ? omittedReceipts : 0;
    final total = data.groups.length;

    Future<BackupImportResult> run() async {
      for (var i = 0; i < data.groups.length; i++) {
        final g = data.groups[i];
        onProgress?.call('import_group', total == 0 ? 1.0 : (i / total));
        final groupReceipts = replacing ? stagedReceipts : <String>[];
        try {
          final skipped = await runLocalTransaction(
            db,
            (_) => _importOneGroup(
              g,
              data,
              zipReceipts: restoreReceipts ? zipReceipts : const {},
              reportMissingReceipts: fromZip && restoreReceipts,
              restoreArchivedAt: restoreArchivedAt,
              stagedReceipts: groupReceipts,
              requireReceipts: replacing,
              restoredGroupIds: replacing ? restoredGroupIds : null,
              restoredExpenseIds: replacing ? restoredExpenseIds : null,
            ),
          );
          failedReceipts += skipped;
          succeeded++;
        } catch (e, st) {
          Log.warning(
            'Import group failed: ${g.name}',
            error: e,
            stackTrace: st,
          );
          failed.add(g.name);
          if (replacing) rethrow;
          await Future.wait(groupReceipts.map(deleteUncommittedReceipt));
        }
      }
      return BackupImportResult(
        succeededGroups: succeeded,
        failedGroups: failed,
        failedReceipts: failedReceipts,
      );
    }

    if (replacing) {
      if (data.groups.isEmpty) {
        throw const FormatException(
          'Cannot replace local data with an empty backup',
        );
      }
      if (omittedReceipts > 0 ||
          (fromZip && _missingReceiptCount(data, zipReceipts) > 0)) {
        throw const FormatException('Replacement ZIP is missing receipt files');
      }
      if (kIsWeb && restoreReceipts && zipReceipts.isNotEmpty) {
        throw UnsupportedError('Choose a records-only restore on web');
      }
      data.validateReplacementReferences();
      final oldReceipts = <String>{};
      final BackupImportResult result;
      try {
        result = await runLocalTransaction(db, (tx) async {
          final groups = await groupRepo.getAll(includeArchived: true);
          if (!data.canReplaceWorkspace(
            hasArchivedLists: groups.any((group) => group.isArchived),
          )) {
            throw const FormatException(
              'Backup cannot replace the full workspace',
            );
          }
          // Capture only paths owned by the old workspace. The imported files
          // get new names and remain intact when the old files are removed.
          final expenses = await expenseRepo.getAll();
          if (!receiptCompletenessKnown &&
              expenses.any(
                (expense) => expense.effectiveImageUrls.isNotEmpty,
              )) {
            throw const FormatException(
              'Legacy ZIP does not verify receipt completeness',
            );
          }
          for (final expense in expenses) {
            oldReceipts.addAll(
              expense.effectiveImageUrls.where(
                (path) => !isNetworkImagePath(path),
              ),
            );
          }
          onProgress?.call('import_wipe', 0.05);
          await wipeLocalDataRows(tx, preserveScanner: true);
          final result = await run();
          await remapScannerReferences(
            tx,
            restoredGroupIds,
            restoredExpenseIds,
          );
          return BackupImportResult(
            succeededGroups: result.succeededGroups,
            failedGroups: result.failedGroups,
            restoredGroupIds: Map.unmodifiable(restoredGroupIds),
          );
        });
      } catch (_) {
        await Future.wait(stagedReceipts.map(deleteUncommittedReceipt));
        if (failed.isEmpty) rethrow;
        return BackupImportResult(succeededGroups: 0, failedGroups: failed);
      }
      try {
        await Future.wait(oldReceipts.map(deleteUncommittedReceipt));
      } catch (error, stack) {
        Log.warning(
          'Backup committed; local cleanup failed',
          error: error,
          stackTrace: stack,
        );
      }
      return result;
    }
    return run();
  }

  Future<int> _importOneGroup(
    Group g,
    BackupData data, {
    required Map<String, Uint8List> zipReceipts,
    required bool reportMissingReceipts,
    required bool restoreArchivedAt,
    required List<String> stagedReceipts,
    required bool requireReceipts,
    Map<String, String>? restoredGroupIds,
    Map<String, String>? restoredExpenseIds,
  }) async {
    final newGroupId = await groupRepo.create(
      g.name,
      g.currencyCode,
      icon: g.icon,
      color: g.color,
      isPersonal: g.isPersonal,
      budgetAmountCents: g.budgetAmountCents,
      settlementMethod: g.settlementMethod,
      allowMemberAddExpense: g.allowMemberAddExpense,
      allowMemberChangeSettings: g.allowMemberChangeSettings,
      allowExpenseAsOtherParticipant: g.allowExpenseAsOtherParticipant,
      allowMemberSettleForOthers: g.allowMemberSettleForOthers,
      householdCountingEnabled: g.householdCountingEnabled,
    );

    final createdParticipants = await participantRepo.getByGroupId(newGroupId);
    createdParticipants.sort((a, b) => a.order.compareTo(b.order));
    final autoOwner = createdParticipants.isNotEmpty
        ? createdParticipants.first
        : null;

    final oldParticipants =
        data.participants.where((p) => p.groupId == g.id).toList()
          ..sort((a, b) => a.order.compareTo(b.order));

    final participantIds = <String, String>{};

    if (g.isPersonal) {
      final sole = oldParticipants.isNotEmpty ? oldParticipants.first : null;
      if (autoOwner != null && sole != null) {
        participantIds[sole.id] = autoOwner.id;
        await participantRepo.update(
          autoOwner.copyWith(
            name: sole.name,
            avatarId: sole.avatarId,
            leftAt: sole.leftAt,
            unnamedDependentCount: sole.unnamedDependentCount,
          ),
        );
      }
    } else {
      Participant? backupOwner;
      for (final p in oldParticipants) {
        if (p.order == 0) {
          backupOwner = p;
          break;
        }
      }
      backupOwner ??= oldParticipants.isNotEmpty ? oldParticipants.first : null;

      if (autoOwner != null && backupOwner != null) {
        participantIds[backupOwner.id] = autoOwner.id;
        await participantRepo.update(
          autoOwner.copyWith(
            name: backupOwner.name,
            avatarId: backupOwner.avatarId,
            leftAt: backupOwner.leftAt,
            unnamedDependentCount: backupOwner.unnamedDependentCount,
          ),
        );
      }

      for (final p in oldParticipants) {
        if (participantIds.containsKey(p.id)) continue;
        final newId = await participantRepo.create(newGroupId, p.name, p.order);
        participantIds[p.id] = newId;
        if (p.leftAt != null || p.avatarId != null) {
          final created = await participantRepo.getById(newId);
          if (created != null) {
            await participantRepo.update(
              created.copyWith(
                leftAt: p.leftAt,
                avatarId: p.avatarId,
                unnamedDependentCount: p.unnamedDependentCount,
              ),
            );
          }
        }
      }
      // Apply parent links after all new IDs are known. This also handles
      // recursive trees and keeps old backups (without links) unchanged.
      for (final p in oldParticipants) {
        final newId = participantIds[p.id];
        if (newId == null) continue;
        final created = await participantRepo.getById(newId);
        if (created == null) continue;
        final newParent = p.parentParticipantId == null
            ? null
            : participantIds[p.parentParticipantId!];
        await participantRepo.update(
          created.copyWith(
            parentParticipantId: newParent,
            clearParentParticipantId: newParent == null,
            unnamedDependentCount: p.unnamedDependentCount,
          ),
        );
      }
    }

    // Create tags before expenses so custom tag ids on expenses can be remapped.
    final tagIds = <String, String>{};
    for (final t in data.expenseTags.where((t) => t.groupId == g.id)) {
      final newTagId = await tagRepo.create(
        newGroupId,
        t.label,
        t.iconName,
        colorHex: t.colorHex,
      );
      tagIds[t.id] = newTagId;
    }

    var failedReceipts = 0;
    final expenseIds = <String, String>{};
    final oldExpenses = data.expenses.where((e) => e.groupId == g.id).toList();
    for (final e in oldExpenses) {
      validateBackupExpenseCurrency(e, g);
      final newPayer = participantIds[e.payerParticipantId];
      final toId = participantIds[e.toParticipantId];
      if (newPayer == null ||
          ((e.toParticipantId != null ||
                  e.transactionType == TransactionType.transfer) &&
              toId == null) ||
          !e.splitShares.keys.every(participantIds.containsKey)) {
        throw const FormatException(
          'Backup expense has invalid participant references',
        );
      }
      final paths = e.effectiveImageUrls
          .where((p) => !isNetworkImagePath(p))
          .toList();
      final storedPaths = <String>[];
      for (final rel in paths) {
        final bytes = _backupReceipt(zipReceipts, rel);
        if (bytes == null) {
          if (reportMissingReceipts) failedReceipts++;
          continue;
        }
        try {
          final ext = rel.contains('.') ? '.${rel.split('.').last}' : '.jpg';
          final stored = await writeReceiptBytesToAppStorage(
            bytes,
            extension: ext,
          );
          storedPaths.add(stored);
          stagedReceipts.add(stored);
        } catch (err) {
          if (requireReceipts) rethrow;
          failedReceipts++;
          Log.warning('Receipt restore skipped', error: err);
        }
      }

      final remappedTag = e.tag == null ? null : (tagIds[e.tag!] ?? e.tag);

      final expense = Expense(
        id: '',
        groupId: newGroupId,
        payerParticipantId: newPayer,
        amountCents: e.amountCents,
        currencyCode: e.currencyCode,
        exchangeRate: e.exchangeRate,
        baseAmountCents: e.baseAmountCents,
        title: e.title,
        description: e.description,
        date: e.date,
        splitType: e.splitType,
        splitShares: remapSplitShares(e.splitShares, participantIds),
        createdAt: e.createdAt,
        updatedAt: e.updatedAt,
        transactionType: e.transactionType,
        toParticipantId: toId,
        tag: remappedTag,
        lineItems: e.lineItems,
        imagePath: storedPaths.isNotEmpty ? storedPaths.first : null,
        imagePaths: storedPaths.isNotEmpty ? storedPaths : null,
        householdSplitSnapshotJson: remapHouseholdSplitSnapshotJson(
          e.householdSplitSnapshotJson,
          participantIds,
        ),
      );
      final newExpenseId = await expenseRepo.create(expense);
      expenseIds[e.id] = newExpenseId;
    }

    if (householdReassignmentRepo != null) {
      for (final reassignment in data.householdReassignments.where(
        (r) => r.groupId == g.id,
      )) {
        final source = participantIds[reassignment.sourceParticipantId];
        final target = participantIds[reassignment.targetParticipantId];
        if (source == null || target == null) {
          throw const FormatException(
            'Backup reassignment has invalid participants',
          );
        }
        await householdReassignmentRepo!.create(
          groupId: newGroupId,
          sourceParticipantId: source,
          targetParticipantId: target,
          amountCents: reassignment.amountCents,
        );
      }
    }

    final created = await groupRepo.getById(newGroupId);
    if (created != null) {
      final treasurer = g.treasurerParticipantId != null
          ? participantIds[g.treasurerParticipantId!]
          : null;
      final snapshot = remapSettlementSnapshotJson(
        g.settlementSnapshotJson,
        participantIds,
        expenseIds,
      );
      await groupRepo.update(
        created.copyWith(
          settlementMethod: g.settlementMethod,
          treasurerParticipantId: treasurer,
          settlementFreezeAt: g.settlementFreezeAt,
          settlementSnapshotJson: snapshot,
          allowMemberAddExpense: g.allowMemberAddExpense,
          allowMemberChangeSettings: g.allowMemberChangeSettings,
          allowExpenseAsOtherParticipant: g.allowExpenseAsOtherParticipant,
          allowMemberSettleForOthers: g.allowMemberSettleForOthers,
          householdCountingEnabled: g.householdCountingEnabled,
          icon: g.icon,
          color: g.color,
          archivedAt: restoreArchivedAt ? g.archivedAt : null,
          isPersonal: g.isPersonal,
          budgetAmountCents: g.budgetAmountCents,
        ),
      );
    }

    restoredGroupIds?[g.id] = newGroupId;
    restoredExpenseIds?.addAll(expenseIds);
    if (data.localArchivedGroupIds.contains(g.id)) {
      await groupRepo.setLocalArchived(newGroupId);
    }
    return failedReceipts;
  }

  static bool _looksLikeZip(Uint8List bytes) =>
      bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b;

  static String _stamp() =>
      DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;

  static Map<String, dynamic> _expenseToExportMap(Expense e) => {
    'id': e.id,
    'groupId': e.groupId,
    'payerParticipantId': e.payerParticipantId,
    'amountCents': e.amountCents,
    'currencyCode': e.currencyCode,
    'exchangeRate': e.exchangeRate,
    'baseAmountCents': e.baseAmountCents,
    'title': e.title,
    'description': e.description,
    'date': e.date.toIso8601String(),
    'splitType': e.splitType.name,
    'splitShares': e.splitShares,
    'createdAt': e.createdAt.toIso8601String(),
    'updatedAt': e.updatedAt.toIso8601String(),
    'transactionType': e.transactionType.name,
    'toParticipantId': e.toParticipantId,
    'tag': e.tag,
    'lineItems': e.lineItems?.map((l) => l.toJson()).toList(),
    'imagePath': e.imagePath,
    'imagePaths': e.imagePaths,
    'householdSplitSnapshotJson': e.householdSplitSnapshotJson,
  };
}
