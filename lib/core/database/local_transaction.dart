import 'dart:async';

import 'package:powersync/powersync.dart';
import 'package:sqlite_async/sqlite_async.dart';

final _transactionKey = Object();

class _LocalTransaction {
  _LocalTransaction(this.db, this.context);

  final PowerSyncDatabase db;
  final SqliteWriteContext context;
}

_LocalTransaction? _transactionFor(PowerSyncDatabase db) {
  final transaction = Zone.current[_transactionKey] as _LocalTransaction?;
  return identical(transaction?.db, db) ? transaction : null;
}

SqliteWriteContext localWriteContext(PowerSyncDatabase db) =>
    _transactionFor(db)?.context ?? db;

/// Repositories called in [action] share a single SQLite transaction.
Future<T> runLocalTransaction<T>(
  PowerSyncDatabase db,
  Future<T> Function(SqliteWriteContext) action,
) async {
  final current = _transactionFor(db);
  if (current != null) return action(current.context);

  late _LocalTransaction transaction;
  final result = await db.writeTransaction((context) {
    transaction = _LocalTransaction(db, context);
    return runZoned(
      () => action(context),
      zoneValues: {_transactionKey: transaction},
    );
  });
  return result;
}
