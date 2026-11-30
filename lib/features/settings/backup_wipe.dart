import 'package:powersync/powersync.dart';
import 'package:sqlite_async/sqlite_async.dart';

import '../../core/receipt/receipt_storage.dart';
import '../transaction_scanner/services/notification_bridge.dart';

/// Wipe local data tables used by Replace import / delete-local.
Future<void> wipeLocalDataTables(PowerSyncDatabase db) async {
  await db.writeTransaction(wipeLocalDataRows);
  await clearReceiptAppStorage();
  await clearLocalScannerCapture();
}

Future<void> wipeLocalDataRows(SqliteWriteContext tx) async {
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
  await tx.execute('DELETE FROM draft_transactions');
  await tx.execute('DELETE FROM scanner_sender_rules');
  await tx.execute('DELETE FROM scanner_patterns');
  await tx.execute('DELETE FROM scanner_category_rules');
  await tx.execute('DELETE FROM scanner_notification_log');
  await tx.execute('DELETE FROM household_balance_reassignments');
}

Future<void> clearLocalScannerCapture() async {
  await NotificationBridge.clearAll();
  await NotificationBridge.setSenders([]);
  await NotificationBridge.setRequireSenders(true);
}
