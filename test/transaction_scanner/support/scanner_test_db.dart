import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:powersync/powersync.dart';

import 'package:hisab/core/database/powersync_schema.dart' as ps;

/// Opens a throwaway PowerSync database for scanner repository tests.
///
/// Returns null when the native SQLite/PowerSync extension is not available
/// on this machine so the suite can skip instead of fail.
class ScannerTestDb {
  ScannerTestDb._(this.db, this._path);

  final PowerSyncDatabase db;
  final String _path;

  static Future<ScannerTestDb?> open(String name) async {
    final dbPath = path.join(
      Directory.systemTemp.path,
      'hisab_scanner_${name}_${DateTime.now().microsecondsSinceEpoch}.db',
    );
    try {
      final db = PowerSyncDatabase(schema: ps.schema, path: dbPath);
      await db.initialize();
      return ScannerTestDb._(db, dbPath);
    } catch (_) {
      return null;
    }
  }

  Future<void> close() async {
    await db.close();
    for (final suffix in ['', '-wal', '-shm']) {
      try {
        File('$_path$suffix').deleteSync();
      } catch (_) {}
    }
  }
}
