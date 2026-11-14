import 'dart:async';

import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:powersync/powersync.dart' hide SyncStatus;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../auth/auth_providers.dart';
import '../debug/debug_billing.dart';
import '../services/connectivity_service.dart';
import '../settings/providers/settings_framework_providers.dart';
import 'sync_engine.dart';
import 'sync_errors.dart';

part 'database_providers.g.dart';

/// The PowerSync database instance. Always available (local SQLite).
/// Initialized in main.dart and overridden in ProviderScope.
@Riverpod(keepAlive: true)
PowerSyncDatabase powerSyncDatabase(Ref ref) {
  throw UnimplementedError(
    'Override powerSyncDatabaseProvider in ProviderScope',
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DataSyncService — replaces the old PowerSync Cloud SyncManager.
//
// Responsibilities:
//   1. Full fetch from Supabase → populate local SQLite cache
//   2. Push pending_writes queue when connectivity returns
//   3. Periodic refresh (~5 min) to pick up remote changes
//   4. Does nothing in Local-Only mode
// ─────────────────────────────────────────────────────────────────────────────

@Riverpod(keepAlive: true)
class DataSyncService extends _$DataSyncService {
  Timer? _refreshTimer;
  Timer? _debounceTimer;
  bool _isSyncing = false;
  int _pauseCount = 0;

  /// Coalesce auth/connectivity rebuilds so we don't stack full fetches.
  static const _syncDebounce = Duration(milliseconds: 800);

  bool get isPaused => _pauseCount > 0;

  /// Pause auto/manual sync (e.g. during backup import). Nestable.
  void pause() {
    _pauseCount++;
    _refreshTimer?.cancel();
    _debounceTimer?.cancel();
    Log.debug('DataSyncService: paused (count=$_pauseCount)');
  }

  /// Resume after [pause]. Restarts timers when fully unpaused and active.
  void resume() {
    if (_pauseCount > 0) _pauseCount--;
    Log.debug('DataSyncService: resume (count=$_pauseCount)');
    if (_pauseCount == 0) {
      ref.invalidateSelf();
    }
  }

  @override
  void build() {
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    if (localOnly || !cloudAvailable) {
      _refreshTimer?.cancel();
      _debounceTimer?.cancel();
      Log.debug('DataSyncService: inactive (localOnly=$localOnly)');
      return;
    }

    final isAuth = ref.watch(isAuthenticatedProvider);
    final hasNetwork = ref.watch(connectivityProvider);

    if (!isAuth) {
      _refreshTimer?.cancel();
      _debounceTimer?.cancel();
      Log.debug('DataSyncService: inactive (not authenticated)');
      return;
    }

    if (_pauseCount > 0) {
      _refreshTimer?.cancel();
      _debounceTimer?.cancel();
      Log.debug('DataSyncService: inactive (paused)');
      return;
    }

    if (hasNetwork) {
      // Defer + debounce: connectivity flaps must not hammer Supabase.
      _debounceTimer?.cancel();
      _debounceTimer = Timer(_syncDebounce, () {
        if (!_isSyncing && _pauseCount == 0) {
          unawaited(_syncNow());
        }
      });

      // Periodic refresh every 5 minutes
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(
        const Duration(minutes: 5),
        (_) => _syncNow(),
      );
    } else {
      _refreshTimer?.cancel();
      _debounceTimer?.cancel();
      Log.debug('DataSyncService: offline, waiting for connectivity');
    }

    ref.onDispose(() {
      _refreshTimer?.cancel();
      _debounceTimer?.cancel();
    });
  }

  /// Trigger an immediate sync (push pending + full fetch).
  Future<void> syncNow() => _syncNow();

  static const int _maxSyncAttempts = 3;
  static const Duration _initialRetryDelay = Duration(seconds: 1);

  Future<void> _syncNow() async {
    if (_isSyncing || _pauseCount > 0) return;
    _isSyncing = true;

    final syncStatusNotifier = ref.read(syncStatusProvider.notifier);
    syncStatusNotifier.setSyncing();

    try {
      final db = ref.read(powerSyncDatabaseProvider);
      final backend = cloudBackend;
      if (backend == null) {
        ref.read(syncErrorKindProvider.notifier).set(null);
        syncStatusNotifier.setSynced();
        return;
      }
      final debugQuotaBlock = ref.read(debugQuotaBlockProvider);
      final engine = SyncEngine();

      Object? lastError;
      StackTrace? lastStack;
      for (var attempt = 1; attempt <= _maxSyncAttempts; attempt++) {
        try {
          if (debugQuotaBlock != DebugQuotaBlock.none) {
            throw CloudException(
              'quota_exceeded:${debugQuotaBlock.name}',
              kind: CloudErrorKind.quotaExceeded,
              code: 'debug_quota_exceeded',
            );
          }
          final pendingRows = await db.getAll(
            'SELECT * FROM pending_writes ORDER BY created_at ASC',
          );
          if (pendingRows.isNotEmpty) {
            Log.info(
              'DataSyncService: pushing ${pendingRows.length} pending writes',
            );
          }
          await engine.pushPendingWritesWithBackend(
            db,
            backend.sync,
            setNotifySuppress: backend.notifications.setNotifySuppress,
          );
          await engine.fetchAllWithBackend(db, backend.sync);
          Log.info('DataSyncService: sync complete');
          ref.read(syncErrorKindProvider.notifier).set(null);
          syncStatusNotifier.setSynced();
          return;
        } catch (e, st) {
          lastError = e;
          lastStack = st;
          if (isSyncAuthError(e)) {
            Log.error(
              'DataSyncService: sync failed (auth)',
              error: e,
              stackTrace: st,
            );
            ref
                .read(syncErrorKindProvider.notifier)
                .set(lastError is CloudException ? lastError.kind : null);
            syncStatusNotifier.setSyncFailed();
            return;
          }
          if (attempt < _maxSyncAttempts && isSyncTransientError(e)) {
            final delay = _initialRetryDelay * attempt;
            Log.warning(
              'DataSyncService: sync attempt $attempt failed, retrying in ${delay.inSeconds}s',
              error: e,
            );
            await Future<void>.delayed(delay);
          } else {
            break;
          }
        }
      }
      Log.error(
        'DataSyncService: sync failed after $_maxSyncAttempts attempts',
        error: lastError,
        stackTrace: lastStack,
      );
      ref
          .read(syncErrorKindProvider.notifier)
          .set(lastError is CloudException ? lastError.kind : null);
      syncStatusNotifier.setSyncFailed();
    } finally {
      _isSyncing = false;
      // If we didn't already set synced/syncFailed (e.g. early return), set synced so UI isn't stuck on "syncing".
      final current = ref.read(syncStatusProvider);
      if (current == SyncStatus.syncing) {
        ref.read(syncStatusProvider.notifier).setSynced();
      }
    }
  }
}
