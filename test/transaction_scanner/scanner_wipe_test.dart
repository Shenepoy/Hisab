import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/database/powersync_schema.dart' as ps;
import 'package:hisab/features/settings/backup_wipe.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';
import 'package:powersync/powersync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('removing local data keeps the apps the scanner watches', () async {
    final root = await Directory.systemTemp.createTemp('scanner-wipe');
    final db = PowerSyncDatabase(schema: ps.schema, path: '${root.path}/t.db');
    await db.initialize();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(paths, (_) async => root.path);
    const scanner = MethodChannel('com.shenepoy.hisab/scanner');
    final calls = <String>[];
    messenger.setMockMethodCallHandler(scanner, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(scanner, null);
      await db.close();
      await root.delete(recursive: true);
    });

    await db.execute(
      'INSERT INTO scanner_sender_rules '
      '(id, package_name, sender_label, sender_number, target_group_id, '
      'enabled, match_count, created_at) VALUES '
      "('on', 'bank.app', 'Bank', '966500000000', 'old-group', 1, 7, "
      "'2026-12-01T00:00:00.000Z'), "
      "('off', 'shop.app', 'Shop', NULL, NULL, 0, 0, "
      "'2026-12-01T00:00:00.000Z')",
    );
    await db.execute(
      'INSERT INTO draft_transactions (id, raw_notification_text) '
      "VALUES ('draft', 'private')",
    );
    await db.execute(
      'INSERT INTO scanner_notification_log (id, raw_text) '
      "VALUES ('log', 'private')",
    );

    await wipeLocalDataTables(db);

    final watched = await ScannerRepository(db).getEnabledSenderRules();
    expect(watched.map((rule) => rule.packageName), ['bank.app']);
    expect(watched.single.senderLabel, 'Bank');
    // The running listener keeps its list, and drops what it had captured.
    expect(calls, ['clearAll']);
    // Nothing that belongs to the removed data stays behind.
    expect(watched.single.targetGroupId, isNull);
    expect(watched.single.senderNumber, isNull);
    expect(watched.single.matchCount, 0);
    expect(await db.getAll('SELECT id FROM draft_transactions'), isEmpty);
    expect(await db.getAll('SELECT id FROM scanner_notification_log'), isEmpty);
  });
}
