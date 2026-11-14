import 'dart:convert';

import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:powersync/powersync.dart';

import 'sync_backend.dart';

/// Tables allowed in [pending_writes] before calling [SyncBackend].
const Set<String> kPendingWritesAllowedTables = {
  'groups',
  'group_members',
  'participants',
  'expenses',
  'expense_tags',
  'household_balance_reassignments',
  'payment_destinations',
  'payment_destination_group_shares',
};

/// Testable sync operations: full fetch from the backend into the local DB,
/// and push of pending_writes back out. Used by [DataSyncService].
class SyncEngine {
  /// Push queued offline writes using [SyncBackend].
  Future<void> pushPendingWritesWithBackend(
    PowerSyncDatabase db,
    SyncBackend backend, {
    Future<void> Function(bool active)? setNotifySuppress,
  }) async {
    final rows = await db.getAll(
      'SELECT * FROM pending_writes ORDER BY created_at ASC',
    );
    if (rows.isEmpty) return;

    final hasSilent = rows.any((row) => _isSilent(row['silent']));
    if (hasSilent && setNotifySuppress != null) {
      await setNotifySuppress(true);
    }

    try {
      for (final row in rows) {
        final tableName = row['table_name'] as String;
        if (!kPendingWritesAllowedTables.contains(tableName)) {
          Log.warning(
            'SyncEngine: rejecting pending_writes for unknown table=$tableName',
          );
          await db.execute('DELETE FROM pending_writes WHERE id = ?', [
            row['id'],
          ]);
          continue;
        }

        final operation = row['operation'] as String;
        final rowId = row['row_id'] as String;
        final dataJson = row['data_json'] as String?;
        final data = dataJson != null
            ? jsonDecode(dataJson) as Map<String, dynamic>
            : null;

        switch (operation) {
          case 'insert':
            if (data != null) await backend.upsert(tableName, data);
            break;
          case 'update':
            if (data != null) await backend.update(tableName, data, rowId);
            break;
          case 'delete':
            await backend.delete(tableName, rowId);
            break;
          case 'set_household':
            if (data == null || tableName != 'participants') {
              throw StateError(
                'set_household pending write must target participants',
              );
            }
            await backend.setParticipantHousehold(
              data['group_id'] as String,
              rowId,
              data['parent_participant_id'] as String?,
              (data['unnamed_dependent_count'] as num?)?.toInt() ?? 0,
            );
            break;
          default:
            throw StateError('Unknown pending write operation: $operation');
        }

        await db.execute('DELETE FROM pending_writes WHERE id = ?', [
          row['id'],
        ]);
      }
    } finally {
      if (hasSilent && setNotifySuppress != null) {
        try {
          await setNotifySuppress(false);
        } catch (e, st) {
          Log.warning(
            'SyncEngine: failed to clear notify suppress',
            error: e,
            stackTrace: st,
          );
        }
      }
    }
  }

  static bool _isSilent(Object? value) {
    if (value == null) return false;
    if (value is int) return value != 0;
    if (value is bool) return value;
    return value.toString() == '1' || value.toString() == 'true';
  }

  /// Full fetch into the local DB, replacing the cached rows for every group
  /// the current user is a member of.
  Future<void> fetchAllWithBackend(
    PowerSyncDatabase db,
    SyncBackend backend,
  ) async {
    final pendingWrites = await db.getAll(
      'SELECT id FROM pending_writes LIMIT 1',
    );
    if (pendingWrites.isNotEmpty) {
      throw StateError(
        'fetchAllWithBackend called while pending_writes exist; push pending writes before fetch',
      );
    }

    final userId = backend.currentUserId;
    if (userId == null) return;

    final memberRows = await backend.getGroupIdsForUser(userId);
    final groupIds = memberRows
        .map<String>((r) => r['group_id'] as String)
        .toList();

    final notifications = await backend.getUserNotifications(userId);
    final paymentDestinations = await backend.getPaymentDestinations(
      userId,
      groupIds,
    );
    final paymentDestinationShares = await backend.getPaymentDestinationShares(
      groupIds,
    );

    if (groupIds.isEmpty) {
      await db.writeTransaction((tx) async {
        await tx.execute('DELETE FROM groups');
        await tx.execute('DELETE FROM group_members');
        await tx.execute('DELETE FROM participants');
        await tx.execute('DELETE FROM expenses');
        await tx.execute('DELETE FROM expense_tags');
        await tx.execute('DELETE FROM household_balance_reassignments');
        await tx.execute('DELETE FROM payment_destinations');
        await tx.execute('DELETE FROM payment_destination_group_shares');
        await tx.execute('DELETE FROM group_invites');
        await tx.execute('DELETE FROM invite_usages');
        await tx.execute('DELETE FROM user_notifications');
        for (final d in paymentDestinations) {
          await _insertPaymentDestination(tx, d);
        }
        for (final n in notifications) {
          await _insertUserNotification(tx, n);
        }
      });
      return;
    }

    final groups = await backend.getGroups(groupIds);
    final members = await backend.getMembers(groupIds);
    final participants = await backend.getParticipants(groupIds);
    final expenses = await backend.getExpenses(groupIds);
    final householdReassignments = await backend
        .getHouseholdBalanceReassignments(groupIds);
    final tags = await backend.getTags(groupIds);
    final invites = await backend.getInvites(groupIds);

    final inviteIds = invites.map<String>((r) => r['id'] as String).toList();
    final inviteUsages = await backend.getInviteUsages(inviteIds);

    await db.writeTransaction((tx) async {
      for (final gid in groupIds) {
        await tx.execute('DELETE FROM group_members WHERE group_id = ?', [gid]);
        await tx.execute('DELETE FROM participants WHERE group_id = ?', [gid]);
        await tx.execute('DELETE FROM expenses WHERE group_id = ?', [gid]);
        await tx.execute('DELETE FROM expense_tags WHERE group_id = ?', [gid]);
        await tx.execute(
          'DELETE FROM household_balance_reassignments WHERE group_id = ?',
          [gid],
        );
        await tx.execute('DELETE FROM group_invites WHERE group_id = ?', [gid]);
      }
      await tx.execute('DELETE FROM invite_usages');
      await tx.execute('DELETE FROM groups');
      await tx.execute('DELETE FROM user_notifications');
      await tx.execute('DELETE FROM payment_destinations');
      await tx.execute('DELETE FROM payment_destination_group_shares');

      for (final g in groups) {
        final isPersonal = (g['is_personal'] ?? false) == true;
        final budgetCents = (g['budget_amount_cents'] as num?)?.toInt();
        await tx.execute(
          '''INSERT INTO groups (id, name, currency_code, owner_id, settlement_method,
            treasurer_participant_id, settlement_freeze_at, settlement_snapshot_json,
            allow_member_add_expense, allow_member_add_participant, allow_member_change_settings,
            require_participant_assignment, allow_expense_as_other_participant, allow_member_settle_for_others, household_counting_enabled, icon, color, archived_at, is_personal, budget_amount_cents, default_expense_currency_code, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
          [
            g['id'],
            g['name'],
            g['currency_code'],
            g['owner_id'],
            g['settlement_method'],
            g['treasurer_participant_id'],
            g['settlement_freeze_at'],
            g['settlement_snapshot_json'],
            g['allow_member_add_expense'] == true ? 1 : 0,
            g['allow_member_add_participant'] == true ? 1 : 0,
            g['allow_member_change_settings'] == true ? 1 : 0,
            g['require_participant_assignment'] == true ? 1 : 0,
            (g['allow_expense_as_other_participant'] ?? true) == true ? 1 : 0,
            (g['allow_member_settle_for_others'] ?? false) == true ? 1 : 0,
            (g['household_counting_enabled'] ?? false) == true ? 1 : 0,
            g['icon'],
            g['color'],
            g['archived_at'],
            isPersonal ? 1 : 0,
            budgetCents,
            g['default_expense_currency_code'],
            g['created_at'],
            g['updated_at'],
          ],
        );
      }
      for (final m in members) {
        await tx.execute(
          'INSERT INTO group_members (id, group_id, user_id, role, participant_id, joined_at) VALUES (?, ?, ?, ?, ?, ?)',
          [
            m['id'],
            m['group_id'],
            m['user_id'],
            m['role'],
            m['participant_id'],
            m['joined_at'],
          ],
        );
      }
      for (final p in participants) {
        await tx.execute(
          'INSERT INTO participants (id, group_id, name, sort_order, user_id, avatar_id, left_at, parent_participant_id, unnamed_dependent_count, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            p['id'],
            p['group_id'],
            p['name'],
            p['sort_order'],
            p['user_id'],
            p['avatar_id'],
            p['left_at'],
            p['parent_participant_id'],
            p['unnamed_dependent_count'] ?? 0,
            p['created_at'],
            p['updated_at'],
          ],
        );
      }
      for (final e in expenses) {
        await tx.execute(
          '''INSERT INTO expenses (id, group_id, payer_participant_id, amount_cents,
            currency_code, exchange_rate, base_amount_cents, title, description, date,
            split_type, split_shares_json, household_split_snapshot_json, type,
            to_participant_id, payment_destination_id,
            payment_destination_snapshot_json, tag, line_items_json, image_path,
            image_paths, created_at, updated_at, latitude, longitude,
            location_address, location_source)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
          [
            e['id'],
            e['group_id'],
            e['payer_participant_id'],
            e['amount_cents'],
            e['currency_code'],
            e['exchange_rate'],
            e['base_amount_cents'],
            e['title'],
            e['description'],
            e['date'],
            e['split_type'],
            e['split_shares_json'] is String
                ? e['split_shares_json']
                : jsonEncode(e['split_shares_json']),
            e['household_split_snapshot_json'],
            e['type'],
            e['to_participant_id'],
            e['payment_destination_id'],
            e['payment_destination_snapshot_json'],
            e['tag'],
            e['line_items_json'] is String
                ? e['line_items_json']
                : (e['line_items_json'] != null
                      ? jsonEncode(e['line_items_json'])
                      : null),
            e['image_path'],
            e['image_paths'],
            e['created_at'],
            e['updated_at'],
            e['latitude'],
            e['longitude'],
            e['location_address'],
            e['location_source'],
          ],
        );
      }
      for (final r in householdReassignments) {
        await tx.execute(
          'INSERT INTO household_balance_reassignments (id, group_id, source_participant_id, target_participant_id, amount_cents, created_at) VALUES (?, ?, ?, ?, ?, ?)',
          [
            r['id'],
            r['group_id'],
            r['source_participant_id'],
            r['target_participant_id'],
            r['amount_cents'],
            r['created_at'],
          ],
        );
      }
      for (final d in paymentDestinations) {
        await _insertPaymentDestination(tx, d);
      }
      for (final s in paymentDestinationShares) {
        await _insertPaymentDestinationShare(tx, s);
      }
      for (final t in tags) {
        await tx.execute(
          'INSERT INTO expense_tags (id, group_id, label, icon_name, color, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            t['id'],
            t['group_id'],
            t['label'],
            t['icon_name'],
            t['color'],
            t['created_at'],
            t['updated_at'],
          ],
        );
      }
      for (final inv in invites) {
        await tx.execute(
          '''INSERT INTO group_invites (id, group_id, token, invitee_email, role,
            created_at, expires_at, created_by, label, max_uses, use_count, is_active, access_mode)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
          [
            inv['id'],
            inv['group_id'],
            inv['token'],
            inv['invitee_email'],
            inv['role'],
            inv['created_at'],
            inv['expires_at'],
            inv['created_by'],
            inv['label'],
            inv['max_uses'],
            inv['use_count'] ?? 0,
            inv['is_active'] == true ? 1 : 0,
            inv['access_mode'] as String? ?? 'standard',
          ],
        );
      }
      for (final usage in inviteUsages) {
        await tx.execute(
          'INSERT INTO invite_usages (id, invite_id, user_id, accepted_at) VALUES (?, ?, ?, ?)',
          [
            usage['id'] as String,
            usage['invite_id'],
            usage['user_id'],
            usage['accepted_at'],
          ],
        );
      }
      for (final n in notifications) {
        await _insertUserNotification(tx, n);
      }
    });
  }

  static Future<void> _insertUserNotification(
    dynamic tx,
    Map<String, dynamic> n,
  ) async {
    final payload = n['payload'];
    await tx.execute(
      '''INSERT INTO user_notifications (id, user_id, group_id, actor_user_id, action,
        title, body, expense_id, payload_json, read_at, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        n['id'],
        n['user_id'],
        n['group_id'],
        n['actor_user_id'],
        n['action'],
        n['title'],
        n['body'],
        n['expense_id'],
        payload == null
            ? null
            : (payload is String ? payload : jsonEncode(payload)),
        n['read_at'],
        n['created_at'],
      ],
    );
  }

  static Future<void> _insertPaymentDestination(
    dynamic tx,
    Map<String, dynamic> d,
  ) async {
    await tx.execute(
      '''INSERT INTO payment_destinations (
        id, owner_user_id, destination_type, label, is_active, is_default,
        account_holder_name, bank_name, iban, account_number, routing_code,
        branch_code, wallet_provider, wallet_handle, wallet_phone,
        payment_url, instructions, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        d['id'],
        d['owner_user_id'],
        d['destination_type'],
        d['label'],
        d['is_active'] == true ? 1 : 0,
        d['is_default'] == true ? 1 : 0,
        d['account_holder_name'],
        d['bank_name'],
        d['iban'],
        d['account_number'],
        d['routing_code'],
        d['branch_code'],
        d['wallet_provider'],
        d['wallet_handle'],
        d['wallet_phone'],
        d['payment_url'],
        d['instructions'],
        d['created_at'],
        d['updated_at'],
      ],
    );
  }

  static Future<void> _insertPaymentDestinationShare(
    dynamic tx,
    Map<String, dynamic> s,
  ) async {
    await tx.execute(
      '''INSERT INTO payment_destination_group_shares (
        id, destination_id, group_id, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?)''',
      [
        s['id'],
        s['destination_id'],
        s['group_id'],
        s['created_at'],
        s['updated_at'],
      ],
    );
  }
}
