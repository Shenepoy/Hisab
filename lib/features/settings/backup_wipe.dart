import 'package:powersync/powersync.dart';
import 'package:sqlite_async/sqlite_async.dart';

import '../../core/receipt/receipt_storage.dart';
import '../transaction_scanner/services/notification_bridge.dart';

/// Wipe local data tables used by Replace import / delete-local.
Future<void> wipeLocalDataTables(PowerSyncDatabase db) async {
  await db.writeTransaction((tx) => wipeLocalDataRows(tx));
  await clearReceiptAppStorage();
  await clearLocalScannerCapture();
}

Future<void> wipeLocalDataRows(
  SqliteWriteContext tx, {
  bool preserveScanner = false,
}) async {
  await tx.execute('DELETE FROM expenses');
  await tx.execute('DELETE FROM expense_tags');
  await tx.execute('DELETE FROM participants');
  await tx.execute('DELETE FROM group_members');
  await tx.execute('DELETE FROM group_invites');
  await tx.execute('DELETE FROM groups');
  await tx.execute('DELETE FROM pending_writes');
  await tx.execute('DELETE FROM local_archived_groups');
  await tx.execute('DELETE FROM invite_usages');
  await tx.execute('DELETE FROM user_notifications');
  if (!preserveScanner) {
    await tx.execute('DELETE FROM local_backup_restore_aliases');
    await tx.execute('DELETE FROM draft_transactions');
    await tx.execute('DELETE FROM scanner_patterns');
    await tx.execute('DELETE FROM scanner_category_rules');
    await tx.execute('DELETE FROM scanner_notification_log');
    await _resetScannerApps(tx);
  }
  await tx.execute('DELETE FROM household_balance_reassignments');
}

/// Which apps the scanner watches is a device choice, like the scanner's own
/// on/off setting, which a wipe keeps too. Without the apps the scanner would
/// stay on and ignore everything. Anything tied to the removed data goes.
Future<void> _resetScannerApps(SqliteWriteContext tx) => tx.execute(
  'UPDATE scanner_sender_rules '
  'SET target_group_id = NULL, sender_number = NULL, match_count = 0',
);

Future<void> clearLocalScannerCapture() async {
  await NotificationBridge.clearAll();
}

/// Replace imports assign new IDs. Keep local scanner history and reconnect
/// references present in the backup. Missing destinations become unassigned.
Future<void> remapScannerReferences(
  SqliteWriteContext tx,
  Map<String, String> groupIds,
  Map<String, String> expenseIds,
) async {
  Future<void> remap(
    String table,
    String column,
    Map<String, String> replacements,
  ) async {
    final rows = await tx.getAll(
      'SELECT id, $column FROM $table WHERE $column IS NOT NULL',
    );
    for (final row in rows) {
      final oldId = row[column] as String;
      final newId = replacements[oldId];
      if (newId != oldId) {
        await tx.execute('UPDATE $table SET $column = ? WHERE id = ?', [
          newId,
          row['id'],
        ]);
      }
    }
  }

  await _extendRestoreAliases(tx, 'group', groupIds);
  await _extendRestoreAliases(tx, 'expense', expenseIds);

  await remap('draft_transactions', 'personal_group_id', groupIds);
  await remap('draft_transactions', 'created_expense_id', expenseIds);
  await remap('scanner_sender_rules', 'target_group_id', groupIds);
  await remap('scanner_notification_log', 'target_group_id', groupIds);
  await remap('scanner_notification_log', 'created_expense_id', expenseIds);
}

/// Repeated restores assign new SQLite IDs even when importing the same ZIP.
/// Compose the prior mapping so those scanner references still resolve.
Future<void> _extendRestoreAliases(
  SqliteWriteContext tx,
  String kind,
  Map<String, String> currentImport,
) async {
  final rows = await tx.getAll(
    'SELECT id, current_id FROM local_backup_restore_aliases WHERE kind = ?',
    [kind],
  );
  final prefix = '$kind:';
  final previous = {
    for (final row in rows)
      (row['id'] as String).substring(prefix.length):
          row['current_id'] as String,
  };
  final previousTargets = <String, String?>{};
  for (final entry in currentImport.entries) {
    final target = previous[entry.key];
    if (target == null || currentImport.containsKey(target)) continue;
    previousTargets[target] = previousTargets.containsKey(target)
        ? null
        : entry.value;
  }
  currentImport.addEntries(
    previousTargets.entries
        .where((entry) => entry.value != null)
        .map((entry) => MapEntry(entry.key, entry.value!)),
  );

  final aliases = {
    for (final entry in previous.entries)
      if (currentImport.containsKey(entry.value))
        entry.key: currentImport[entry.value]!,
    ...currentImport,
  };
  await tx.execute('DELETE FROM local_backup_restore_aliases WHERE kind = ?', [
    kind,
  ]);
  if (aliases.isNotEmpty) {
    await tx.executeBatch(
      'INSERT INTO local_backup_restore_aliases (id, kind, current_id) VALUES (?, ?, ?)',
      [
        for (final entry in aliases.entries)
          [prefix + entry.key, kind, entry.value],
      ],
    );
  }
}
