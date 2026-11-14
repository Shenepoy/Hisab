part of 'powersync_repository.dart';

typedef _PaymentPendingMutation = ({
  String pendingId,
  String table,
  String operation,
  String rowId,
  Map<String, dynamic>? data,
});

class PowerSyncPaymentDestinationRepository
    implements IPaymentDestinationRepository {
  PowerSyncPaymentDestinationRepository(
    this._db, {
    required CloudBackend? cloud,
    required bool isOnline,
    required bool isLocalOnly,
  }) : _cloud = cloud,
       _isOnline = isOnline,
       _isLocalOnly = isLocalOnly;

  final PowerSyncDatabase _db;
  final CloudBackend? _cloud;
  final bool _isOnline;
  final bool _isLocalOnly;

  String? get _currentUserId =>
      _cloud?.sync.currentUserId ?? _cloud?.auth.currentUser?.id;

  @override
  String? get currentUserId => _currentUserId;

  Future<void> _requireCloudAccount() async {
    if (_isLocalOnly || _cloud == null || _currentUserId == null) {
      throw UnsupportedError(
        'Payment destinations require an authenticated cloud account',
      );
    }
  }

  @override
  Future<List<PaymentDestination>> getMine() async {
    final userId = _currentUserId;
    if (userId == null) return const [];
    final rows = await _db.getAll(
      'SELECT * FROM payment_destinations WHERE owner_user_id = ? '
      'ORDER BY is_active DESC, is_default DESC, label COLLATE NOCASE ASC',
      [userId],
    );
    return rows.map(PaymentDestination.fromRow).toList();
  }

  @override
  Stream<List<PaymentDestination>> watchMine() {
    if (kIsWeb) {
      return _pollStream(
        getMine,
        fingerprint: (items) => Object.hashAll(
          items.map(
            (item) => Object.hash(
              item.id,
              item.updatedAt.millisecondsSinceEpoch,
              item.isActive,
              item.isDefault,
            ),
          ),
        ),
      );
    }
    final userId = _currentUserId;
    if (userId == null) return Stream.value(const []);
    return _db
        .watch(
          'SELECT * FROM payment_destinations WHERE owner_user_id = ? '
          'ORDER BY is_active DESC, is_default DESC, label COLLATE NOCASE ASC',
          parameters: [userId],
        )
        .map((rows) => rows.map(PaymentDestination.fromRow).toList());
  }

  @override
  Future<List<PaymentDestination>> getForGroupRecipient(
    String groupId,
    String ownerUserId,
  ) async {
    final rows = await _db.getAll(
      '''SELECT d.*
         FROM payment_destinations d
         INNER JOIN payment_destination_group_shares s
           ON s.destination_id = d.id
         WHERE s.group_id = ?
           AND d.owner_user_id = ?
           AND d.is_active = 1
         ORDER BY d.is_default DESC, d.label COLLATE NOCASE ASC''',
      [groupId, ownerUserId],
    );
    return rows.map(PaymentDestination.fromRow).toList();
  }

  @override
  Stream<List<PaymentDestination>> watchForGroupRecipient(
    String groupId,
    String ownerUserId,
  ) {
    if (kIsWeb) {
      return _pollStream(
        () => getForGroupRecipient(groupId, ownerUserId),
        fingerprint: (items) => Object.hashAll(
          items.map(
            (item) => Object.hash(item.id, item.updatedAt, item.isActive),
          ),
        ),
      );
    }
    return _db
        .watch(
          '''SELECT d.*
             FROM payment_destinations d
             INNER JOIN payment_destination_group_shares s
               ON s.destination_id = d.id
             WHERE s.group_id = ?
               AND d.owner_user_id = ?
               AND d.is_active = 1
             ORDER BY d.is_default DESC, d.label COLLATE NOCASE ASC''',
          parameters: [groupId, ownerUserId],
        )
        .map((rows) => rows.map(PaymentDestination.fromRow).toList());
  }

  @override
  Future<Set<String>> getSharedGroupIds(String destinationId) async {
    final rows = await _db.getAll(
      'SELECT group_id FROM payment_destination_group_shares '
      'WHERE destination_id = ?',
      [destinationId],
    );
    return rows.map((row) => row['group_id'] as String).toSet();
  }

  @override
  Future<String> create(
    PaymentDestination destination, {
    Set<String> sharedGroupIds = const <String>{},
  }) async {
    await _requireCloudAccount();
    final ownerId = _currentUserId!;
    final normalized = destination.copyWith(ownerUserId: ownerId);
    _validate(normalized);
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final data = normalized.toRow(id: id, now: now);
    final mutations = <_PaymentPendingMutation>[];

    await _db.writeTransaction((tx) async {
      await _demoteOtherDefaults(tx, data, mutations);
      await _insertLocalDestination(tx, data);
      await _stageMutation(
        tx,
        mutations,
        table: 'payment_destinations',
        operation: 'insert',
        rowId: id,
        data: data,
      );
      await _replaceSharedGroups(tx, id, sharedGroupIds, mutations);
    });

    await _flushMutations(mutations);
    return id;
  }

  @override
  Future<void> update(
    PaymentDestination destination, {
    Set<String>? sharedGroupIds,
  }) async {
    await _requireCloudAccount();
    final ownerId = _currentUserId!;
    if (destination.ownerUserId != ownerId) {
      throw StateError('Cannot edit another user\'s payment destination');
    }
    _validate(destination);
    final now = DateTime.now().toUtc();
    final data = destination.toRow(id: destination.id, now: now);
    final mutations = <_PaymentPendingMutation>[];

    await _db.writeTransaction((tx) async {
      await _demoteOtherDefaults(tx, data, mutations);
      await _updateLocalDestination(tx, data);
      await _stageMutation(
        tx,
        mutations,
        table: 'payment_destinations',
        operation: 'update',
        rowId: destination.id,
        data: data,
      );
      if (sharedGroupIds != null) {
        await _replaceSharedGroups(
          tx,
          destination.id,
          sharedGroupIds,
          mutations,
        );
      }
    });

    await _flushMutations(mutations);
  }

  @override
  Future<void> setActive(String destinationId, bool isActive) async {
    await _requireCloudAccount();
    final rows = await _db.getAll(
      'SELECT * FROM payment_destinations WHERE id = ?',
      [destinationId],
    );
    if (rows.isEmpty) throw StateError('Payment destination not found');
    final destination = PaymentDestination.fromRow(rows.first);
    await update(
      destination.copyWith(
        isActive: isActive,
        isDefault: isActive ? destination.isDefault : false,
      ),
    );
  }

  @override
  Future<void> delete(String destinationId) async {
    await _requireCloudAccount();
    final ownerId = _currentUserId!;
    final rows = await _db.getAll(
      'SELECT id FROM payment_destinations WHERE id = ? AND owner_user_id = ?',
      [destinationId, ownerId],
    );
    if (rows.isEmpty) throw StateError('Payment destination not found');

    final mutations = <_PaymentPendingMutation>[];
    await _db.writeTransaction((tx) async {
      final shares = await tx.getAll(
        'SELECT id FROM payment_destination_group_shares '
        'WHERE destination_id = ?',
        [destinationId],
      );
      for (final share in shares) {
        final id = share['id'] as String;
        await _stageMutation(
          tx,
          mutations,
          table: 'payment_destination_group_shares',
          operation: 'delete',
          rowId: id,
        );
      }
      await _stageMutation(
        tx,
        mutations,
        table: 'payment_destinations',
        operation: 'delete',
        rowId: destinationId,
      );
      await tx.execute(
        'DELETE FROM payment_destination_group_shares WHERE destination_id = ?',
        [destinationId],
      );
      await tx.execute('DELETE FROM payment_destinations WHERE id = ?', [
        destinationId,
      ]);
    });

    await _flushMutations(mutations);
  }

  Future<void> _replaceSharedGroups(
    SqliteWriteContext tx,
    String destinationId,
    Set<String> nextGroupIds,
    List<_PaymentPendingMutation> mutations,
  ) async {
    final rows = await tx.getAll(
      'SELECT id, group_id FROM payment_destination_group_shares '
      'WHERE destination_id = ?',
      [destinationId],
    );
    final current = rows.map((row) => row['group_id'] as String).toSet();
    final rowIdsByGroup = <String, String>{
      for (final row in rows) row['group_id'] as String: row['id'] as String,
    };
    final now = DateTime.now().toUtc().toIso8601String();

    for (final groupId in current.difference(nextGroupIds)) {
      final id = rowIdsByGroup[groupId]!;
      await _stageMutation(
        tx,
        mutations,
        table: 'payment_destination_group_shares',
        operation: 'delete',
        rowId: id,
      );
      await tx.execute(
        'DELETE FROM payment_destination_group_shares WHERE id = ?',
        [id],
      );
    }

    for (final groupId in nextGroupIds.difference(current)) {
      final data = <String, dynamic>{
        'id': _uuid.v4(),
        'destination_id': destinationId,
        'group_id': groupId,
        'created_at': now,
        'updated_at': now,
      };
      await _stageMutation(
        tx,
        mutations,
        table: 'payment_destination_group_shares',
        operation: 'insert',
        rowId: data['id'] as String,
        data: data,
      );
      await tx.execute(
        '''INSERT INTO payment_destination_group_shares
           (id, destination_id, group_id, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?)''',
        [
          data['id'],
          data['destination_id'],
          data['group_id'],
          data['created_at'],
          data['updated_at'],
        ],
      );
    }
  }

  Future<void> _insertLocalDestination(
    SqliteWriteContext tx,
    Map<String, dynamic> data,
  ) async {
    await tx.execute(
      '''INSERT INTO payment_destinations (
        id, owner_user_id, destination_type, label, is_active, is_default,
        account_holder_name, bank_name, iban, account_number, routing_code,
        branch_code, wallet_provider, wallet_handle, wallet_phone,
        payment_url, instructions, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      _destinationValues(data),
    );
  }

  Future<void> _updateLocalDestination(
    SqliteWriteContext tx,
    Map<String, dynamic> data,
  ) async {
    await tx.execute(
      '''UPDATE payment_destinations SET
        owner_user_id = ?, destination_type = ?, label = ?, is_active = ?,
        is_default = ?, account_holder_name = ?, bank_name = ?, iban = ?,
        account_number = ?, routing_code = ?, branch_code = ?,
        wallet_provider = ?, wallet_handle = ?, wallet_phone = ?,
        payment_url = ?, instructions = ?, updated_at = ?
      WHERE id = ?''',
      [
        data['owner_user_id'],
        data['destination_type'],
        data['label'],
        data['is_active'] == true ? 1 : 0,
        data['is_default'] == true ? 1 : 0,
        data['account_holder_name'],
        data['bank_name'],
        data['iban'],
        data['account_number'],
        data['routing_code'],
        data['branch_code'],
        data['wallet_provider'],
        data['wallet_handle'],
        data['wallet_phone'],
        data['payment_url'],
        data['instructions'],
        data['updated_at'],
        data['id'],
      ],
    );
  }

  Future<void> _demoteOtherDefaults(
    SqliteWriteContext tx,
    Map<String, dynamic> data,
    List<_PaymentPendingMutation> mutations,
  ) async {
    if (data['is_default'] != true) return;
    final ownerId = data['owner_user_id'] as String;
    final now = data['updated_at'];
    final rows = await tx.getAll(
      'SELECT id FROM payment_destinations '
      'WHERE owner_user_id = ? AND id <> ? AND is_default = 1',
      [ownerId, data['id']],
    );
    for (final row in rows) {
      final id = row['id'] as String;
      final update = <String, dynamic>{'is_default': false, 'updated_at': now};
      await tx.execute(
        'UPDATE payment_destinations SET is_default = 0, updated_at = ? '
        'WHERE id = ?',
        [now, id],
      );
      await _stageMutation(
        tx,
        mutations,
        table: 'payment_destinations',
        operation: 'update',
        rowId: id,
        data: update,
      );
    }
  }

  Future<void> _stageMutation(
    SqliteWriteContext tx,
    List<_PaymentPendingMutation> mutations, {
    required String table,
    required String operation,
    required String rowId,
    Map<String, dynamic>? data,
  }) async {
    if (_isLocalOnly || _cloud == null) return;
    final pendingId = await _enqueue(
      tx,
      tableName: table,
      operation: operation,
      rowId: rowId,
      data: data,
    );
    mutations.add((
      pendingId: pendingId,
      table: table,
      operation: operation,
      rowId: rowId,
      data: data,
    ));
  }

  /// Try the queued mutations immediately, but leave them in the FIFO outbox
  /// when the cloud is unavailable. The local transaction has already
  /// committed, so a failed request can never discard the user's edit.
  Future<void> _flushMutations(List<_PaymentPendingMutation> mutations) async {
    if (!_isOnline || _cloud == null) return;
    for (final mutation in mutations) {
      try {
        switch (mutation.operation) {
          case 'insert':
            await _cloud.sync.upsert(mutation.table, mutation.data!);
          case 'update':
            await _cloud.sync.update(
              mutation.table,
              mutation.data!,
              mutation.rowId,
            );
          case 'delete':
            await _cloud.sync.delete(mutation.table, mutation.rowId);
          default:
            throw StateError(
              'Unknown payment destination operation: ${mutation.operation}',
            );
        }
        await _db.execute('DELETE FROM pending_writes WHERE id = ?', [
          mutation.pendingId,
        ]);
      } catch (_) {
        // SyncEngine will retry this mutation, and every later mutation, in
        // FIFO order. Do not log the error: provider errors must not expose
        // payment destination values through diagnostics.
        break;
      }
    }
  }

  void _validate(PaymentDestination destination) {
    if (destination.ownerUserId.isEmpty) {
      throw ArgumentError('Payment destination owner is required');
    }
    if (!destination.isValid) {
      throw ArgumentError(
        'Invalid payment destination (${destination.validationError})',
      );
    }
  }

  List<Object?> _destinationValues(Map<String, dynamic> data) => [
    data['id'],
    data['owner_user_id'],
    data['destination_type'],
    data['label'],
    data['is_active'] == true ? 1 : 0,
    data['is_default'] == true ? 1 : 0,
    data['account_holder_name'],
    data['bank_name'],
    data['iban'],
    data['account_number'],
    data['routing_code'],
    data['branch_code'],
    data['wallet_provider'],
    data['wallet_handle'],
    data['wallet_phone'],
    data['payment_url'],
    data['instructions'],
    data['created_at'],
    data['updated_at'],
  ];
}
