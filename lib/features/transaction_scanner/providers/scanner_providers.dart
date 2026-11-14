import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/receipt/hosted_ai.dart';
import '../../../core/receipt/on_device_ai_quota.dart';
import '../../../core/repository/repository_providers.dart';
import '../../billing/providers/billing_providers.dart';
import '../../groups/providers/groups_provider.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';
import 'package:hisab/domain/domain.dart';

import '../domain/draft_transaction.dart';
import '../domain/scanner_category_rule.dart';
import '../domain/scanner_filter_rule.dart';
import '../domain/scanner_notification_log.dart';
import '../domain/scanner_pattern.dart';
import '../domain/sender_rule.dart';
import '../domain/transaction_intent.dart';
import '../repository/scanner_repository.dart';
import '../services/draft_confirmation_service.dart';
import '../services/notification_bridge.dart';
import '../services/paste_import_service.dart';
import '../services/scanner_ai_enrichment.dart';
import '../services/scanner_confidence.dart';
import '../services/scanner_flush_service.dart';
import '../services/sender_filters.dart';
import '../services/transaction_parser.dart';

export '../services/draft_confirmation_service.dart' show DraftConfirmOverrides;

part 'scanner_providers.g.dart';

/// Whether the scanner feature is available on this platform.
bool get scannerAvailable =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Feature-local SQLite adapter. Lives here so core/repository does not import
/// the scanner module.
@riverpod
ScannerRepository scannerRepository(Ref ref) {
  return ScannerRepository(ref.watch(powerSyncDatabaseProvider));
}

/// Confidence threshold for automatically adding newly captured drafts.
/// Null means the normal manual-review flow remains enabled.
@riverpod
double? scannerAutoConfirmThreshold(Ref ref) {
  final settings = ref.watch(hisabSettingsProvidersProvider);
  if (settings == null) return null;
  final value = ref.watch(
    settings.provider(scannerAutoConfirmThresholdSettingDef),
  );
  return scannerAutoConfirmThresholdFromStorage(value);
}

/// Configured scanner group, else first personal group, else first group.
@riverpod
String scannerFallbackGroupId(Ref ref) {
  final settings = ref.watch(hisabSettingsProvidersProvider);
  var fallback = '';
  if (settings != null) {
    fallback = ref.watch(settings.provider(scannerDefaultGroupIdSettingDef));
  }
  if (fallback.isEmpty) {
    final groups = ref.watch(groupsProvider).asData?.value ?? const <Group>[];
    fallback =
        groups.where((g) => g.isPersonal).firstOrNull?.id ??
        groups.firstOrNull?.id ??
        '';
  }
  return fallback;
}

// ── Drafts ──

/// Live count of pending drafts (badges). Updates on every local write.
@riverpod
Stream<int> pendingDraftCount(Ref ref) {
  return ref.watch(scannerRepositoryProvider).watchPendingCount();
}

/// Live pending counts keyed by destination group id. Drafts without a
/// destination are attributed to the fallback group.
@riverpod
Stream<Map<String, int>> pendingDraftCountByGroup(Ref ref) {
  final fallback = ref.watch(scannerFallbackGroupIdProvider);
  return ref.watch(scannerRepositoryProvider).watchPendingCountByGroup().map((
    counts,
  ) {
    final out = Map<String, int>.from(counts);
    if (fallback.isNotEmpty && out.containsKey('')) {
      out[fallback] = (out[fallback] ?? 0) + (out[''] ?? 0);
      out.remove('');
    }
    return out;
  });
}

/// Page size for pending draft lists.
const scannerPendingPageSize = 100;

/// Most recent pending drafts, newest first.
@riverpod
Stream<List<DraftTransaction>> pendingDrafts(Ref ref) {
  return ref
      .watch(scannerRepositoryProvider)
      .watchPendingDrafts(limit: scannerPendingPageSize);
}

/// Pending drafts routed to a particular group, filtered in SQL.
///
/// Older drafts may not have a destination because they were captured before
/// the scanner destination setting was introduced. Those drafts follow the
/// same fallback destination as the home-page badge: the configured scanner
/// group, then the first personal group, then the first group.
@riverpod
Stream<List<DraftTransaction>> pendingDraftsForGroup(Ref ref, String groupId) {
  final fallback = ref.watch(scannerFallbackGroupIdProvider);
  return ref
      .watch(scannerRepositoryProvider)
      .watchPendingDraftsForGroup(
        groupId,
        includeUnrouted: fallback == groupId,
        limit: scannerPendingPageSize,
      );
}

@riverpod
Stream<DraftTransaction?> draftById(Ref ref, String id) {
  return ref.watch(scannerRepositoryProvider).watchDraftById(id);
}

// ── Senders, filters, templates ──

/// All sender rules.
@riverpod
Stream<List<SenderRule>> senderRules(Ref ref) {
  return ref.watch(scannerRepositoryProvider).watchSenderRules();
}

@riverpod
Stream<SenderRule?> senderRule(Ref ref, String packageName) {
  return ref
      .watch(scannerRepositoryProvider)
      .watchSenderRuleByPackage(packageName);
}

/// All local filter rules (block and allow words).
@riverpod
Stream<List<ScannerFilterRule>> scannerFilterRules(Ref ref) {
  return ref.watch(scannerRepositoryProvider).watchFilterRules();
}

@riverpod
Stream<List<ScannerFilterRule>> senderFilterRules(Ref ref, String packageName) {
  return ref
      .watch(scannerRepositoryProvider)
      .watchFilterRules(packageName: packageName);
}

/// All scanner templates.
@riverpod
Stream<List<ScannerPattern>> scannerPatterns(Ref ref) {
  return ref.watch(scannerRepositoryProvider).watchPatterns();
}

/// Templates that apply to one sender: its own plus global ones.
@riverpod
Stream<List<ScannerPattern>> senderPatterns(Ref ref, String packageName) {
  return ref
      .watch(scannerRepositoryProvider)
      .watchPatterns(senderPackage: packageName);
}

@riverpod
Stream<ScannerPattern?> patternById(Ref ref, String id) {
  return ref.watch(scannerRepositoryProvider).watchPatternById(id);
}

@riverpod
Stream<List<ScannerCategoryRule>> scannerCategoryRules(Ref ref) {
  return ref.watch(scannerRepositoryProvider).watchCategoryRules();
}

// ── History ──

@riverpod
Stream<({int added, int ignored, int pending})> scannerLogSummary(Ref ref) {
  return ref.watch(scannerRepositoryProvider).watchLogSummary();
}

/// Page size for the history list. Callers grow [ScannerLogQuery.limit] in
/// multiples of this to load more.
const scannerLogPageSize = 50;

class ScannerLogQuery {
  const ScannerLogQuery({
    this.packageName,
    required this.filter,
    required this.limit,
  });

  final String? packageName;
  final String filter;
  final int limit;

  @override
  bool operator ==(Object other) {
    return other is ScannerLogQuery &&
        other.packageName == packageName &&
        other.filter == filter &&
        other.limit == limit;
  }

  @override
  int get hashCode => Object.hash(packageName, filter, limit);
}

@riverpod
Stream<List<ScannerNotificationLog>> scannerNotificationLog(
  Ref ref,
  ScannerLogQuery query,
) {
  final repo = ref.watch(scannerRepositoryProvider);
  switch (query.filter) {
    case 'added':
      return repo.watchNotificationLog(
        packageName: query.packageName,
        outcome: ScannerLogOutcome.added,
        limit: query.limit,
      );
    case 'pending':
      return repo.watchNotificationLog(
        packageName: query.packageName,
        outcome: ScannerLogOutcome.pending,
        limit: query.limit,
      );
    case 'blocked':
      return repo.watchNotificationLog(
        packageName: query.packageName,
        outcome: ScannerLogOutcome.ignoredFilter,
        limit: query.limit,
      );
    case 'dismissed':
      return repo.watchNotificationLog(
        packageName: query.packageName,
        outcome: ScannerLogOutcome.dismissed,
        limit: query.limit,
      );
    case 'ignored':
      return repo.watchIgnoredLogs(
        packageName: query.packageName,
        limit: query.limit,
      );
    default:
      return repo.watchNotificationLog(
        packageName: query.packageName,
        limit: query.limit,
      );
  }
}

@riverpod
Stream<ScannerNotificationLog?> logEntryById(Ref ref, String id) {
  return ref.watch(scannerRepositoryProvider).watchNotificationLogById(id);
}

// ── Services ──

@riverpod
DraftConfirmationService draftConfirmationService(Ref ref) {
  return DraftConfirmationService(
    scannerRepo: ref.watch(scannerRepositoryProvider),
    groupRepo: ref.watch(groupRepositoryProvider),
    participantRepo: ref.watch(participantRepositoryProvider),
    groupMemberRepo: ref.watch(groupMemberRepositoryProvider),
    expenseRepo: ref.watch(expenseRepositoryProvider),
    currentUserId: () => ref.read(authServiceProvider).currentUser?.id,
    defaultGroupId: () => _settingString(ref, scannerDefaultGroupIdSettingDef),
    defaultIntent: () => ScannerTransactionIntent.fromStorage(
      _settingString(ref, scannerDefaultIntentSettingDef),
    ),
  );
}

/// Controller that bridges notification capture -> parsing -> draft creation.
@riverpod
ScannerController scannerController(Ref ref) {
  final controller = ScannerController(ref);
  ref.onDispose(controller.dispose);
  return controller;
}

String _settingString(Ref ref, dynamic def) {
  final settings = ref.read(hisabSettingsProvidersProvider);
  return (settings?.controller.get(def) ?? '').toString();
}

ScannerAiConfig _readAiConfig(Ref ref) {
  final settings = ref.read(hisabSettingsProvidersProvider);
  if (settings == null) return ScannerAiConfig.off;
  final c = settings.controller;
  return ScannerAiConfig(
    mode: c.get(scannerAiModeSettingDef) as String? ?? 'off',
    cloudAllowed: hostedAiAvailable(
      externalEnabled: c.get(aiExternalEnabledSettingDef) == true,
      localOnly: ref.read(effectiveLocalOnlyProvider),
      signedIn: ref.read(currentUserProvider) != null,
      hasPlus: ref.read(billingSnapshotProvider).value?.isPlus ?? false,
      isGuest: ref.read(currentUserProvider)?.isDeviceGuest ?? false,
    ),
    onDeviceAllowed: c.get(aiOnDeviceEnabledSettingDef) == true,
    categorize: c.get(scannerCategorizeEnabledSettingDef) == true,
  );
}

/// Thin lifecycle coordinator. Owns the native subscription, one-shot local
/// migrations, and wiring between the flush, confirmation, and import
/// services. All business logic lives in those services.
class ScannerController {
  final Ref _ref;
  StreamSubscription<void>? _eventSub;
  bool _listening = false;
  bool _housekeepingRan = false;
  late final ScannerFlushService _flush;
  late final PasteImportService _pasteImport;

  ScannerController(this._ref) {
    _flush = ScannerFlushService(
      repo: _ref.read(scannerRepositoryProvider),
      source: const NativeNotificationSource(),
      loadGroups: () => _ref.read(groupRepositoryProvider).getAll(),
      readSettings: _readFlushSettings,
      confirmDraft: (id) => confirmDraft(id),
      enricher: SettingsScannerEnricher(
        () => _readAiConfig(_ref),
        allowNanoCall: _allowNanoCall,
        onHostedLimit: () {
          unawaited(_noteAiLimitReached());
        },
      ),
    );
    _pasteImport = PasteImportService(
      repo: _ref.read(scannerRepositoryProvider),
      loadGroups: () => _ref.read(groupRepositoryProvider).getAll(),
      defaultGroupId: () =>
          _settingString(_ref, scannerDefaultGroupIdSettingDef),
      fallbackCurrency: _fallbackCurrency,
      autoConfirmThreshold: () =>
          _ref.read(scannerAutoConfirmThresholdProvider),
      confirmDraft: (id) => confirmDraft(id),
      senderTitle: () => 'scanner_pasted_sender_title'.tr(),
    );
    _init();
  }

  Future<bool> _allowNanoCall() async {
    try {
      final snapshot = await _ref.read(billingSnapshotProvider.future);
      final allowed = await onDeviceAiQuota.tryConsume(
        isPlus: snapshot.isPlus,
        billingConfigured: snapshot.configured,
      );
      if (!allowed) await _noteAiLimitReached();
      return allowed;
    } catch (_) {
      return true;
    }
  }

  Future<void> _noteAiLimitReached() async {
    if (await onDeviceAiQuota.shouldShowLimitNotice()) {
      _ref.read(onDeviceAiLimitReachedProvider.notifier).set(true);
    }
  }

  void _init() {
    if (!scannerAvailable) return;

    unawaited(_housekeepingAndListen());

    _ref.listen<bool>(scannerEnabledProvider, (prev, next) {
      if (next && !_listening) _startListening();
    });
    _ref.listen<bool>(scannerLocationEnabledProvider, (prev, next) {
      unawaited(NotificationBridge.setLocationEnabled(next));
    });
  }

  Future<void> _housekeepingAndListen() async {
    if (!_housekeepingRan) {
      _housekeepingRan = true;
      final repo = _ref.read(scannerRepositoryProvider);
      try {
        await repo.migrateLegacyDestinationColumn();
        await repo.deleteBuiltInPatterns();
        unawaited(repo.deleteOldDismissed());
        unawaited(NotificationBridge.pruneFlushed());
      } catch (e, st) {
        Log.warning('Scanner housekeeping failed', error: e, stackTrace: st);
      }
    }
    await syncSendersToNative();

    if (!_ref.read(scannerEnabledProvider)) return;
    _startListening();
  }

  void _startListening() {
    if (_listening) return;
    _listening = true;

    _eventSub = NotificationBridge.onNewNotification.listen((_) {
      unawaited(_flush.flush());
    });

    unawaited(_flush.flush());
  }

  /// Drains the native queue now. Used by app resume and manual refresh.
  Future<void> flushNow() {
    if (!scannerAvailable || !_ref.read(scannerEnabledProvider)) {
      return Future.value();
    }
    return _flush.flush();
  }

  ScannerFlushSettings _readFlushSettings() {
    final settings = _ref.read(hisabSettingsProvidersProvider);
    return ScannerFlushSettings(
      categorize:
          settings?.controller.get(scannerCategorizeEnabledSettingDef) == true,
      defaultGroupId: _settingString(_ref, scannerDefaultGroupIdSettingDef),
      defaultIntent: ScannerTransactionIntent.fromStorage(
        _settingString(_ref, scannerDefaultIntentSettingDef),
      ),
      autoConfirmThreshold: _ref.read(scannerAutoConfirmThresholdProvider),
      fallbackCurrency: _fallbackCurrency(),
    );
  }

  String _fallbackCurrency() {
    final value = _settingString(_ref, displayCurrencySettingDef).trim();
    return value.isEmpty ? 'SAR' : value.toUpperCase();
  }

  /// Confirm a draft and create a real expense in the chosen group.
  ///
  /// Returns `false` when the expense could not be created.
  Future<bool> confirmDraft(
    String draftId, {
    String? targetGroupId,
    String? overrideMerchant,
    int? overrideAmountCents,
    String? overrideCurrencyCode,
    int? overrideConvertedAmountCents,
    String? overrideConvertedCurrencyCode,
    String? overridePlace,
    String? overrideCategory,
    ScannerTransactionIntent? overrideIntent,
  }) async {
    final ok = await _ref
        .read(draftConfirmationServiceProvider)
        .confirm(
          draftId,
          overrides: DraftConfirmOverrides(
            targetGroupId: targetGroupId,
            merchant: overrideMerchant,
            amountCents: overrideAmountCents,
            currencyCode: overrideCurrencyCode,
            convertedAmountCents: overrideConvertedAmountCents,
            convertedCurrencyCode: overrideConvertedCurrencyCode,
            place: overridePlace,
            category: overrideCategory,
            intent: overrideIntent,
          ),
        );
    return ok;
  }

  Future<void> dismissDraft(String draftId) async {
    await _ref.read(draftConfirmationServiceProvider).dismiss(draftId);
  }

  Future<void> promoteLogToDraft(ScannerNotificationLog log) async {
    await _ref.read(draftConfirmationServiceProvider).promoteLog(log);
  }

  /// Keeps the history row and marks it blocked (after a blacklist rule).
  Future<void> markLogBlocked(ScannerNotificationLog log) async {
    if (log.draftId != null) {
      await dismissDraft(log.draftId!);
    }
    await _ref
        .read(scannerRepositoryProvider)
        .updateLog(
          log.copyWith(
            outcome: ScannerLogOutcome.ignoredFilter,
            reason: log.reason ?? 'blocked_word',
          ),
        );
  }

  /// Keeps the history row and marks it dismissed ("don't catch").
  Future<void> markLogDismissed(ScannerNotificationLog log) async {
    if (log.draftId != null) {
      await dismissDraft(log.draftId!);
      return;
    }
    await _ref
        .read(scannerRepositoryProvider)
        .updateLog(
          log.copyWith(
            outcome: ScannerLogOutcome.dismissed,
            reason: 'user_dismissed',
          ),
        );
  }

  Future<int> importPastedNotifications(
    List<ParsedNotification> messages,
  ) async {
    return _pasteImport.import(messages);
  }

  /// Pushes the package whitelist and location flag to the native listener.
  /// Allow/block words stay on the Dart side so every watched notification
  /// is queued and appears in history.
  Future<void> syncSendersToNative() async {
    if (!scannerAvailable) return;
    final repo = _ref.read(scannerRepositoryProvider);
    final rules = await repo.getEnabledSenderRules();
    final filters = await repo.getEnabledFilterRules();
    // Always require a whitelist. An empty list captures nothing — including
    // before setup, when leftover native prefs would otherwise ingest every app.
    await NotificationBridge.setRequireSenders(true);
    await NotificationBridge.setSenders(
      rules.map((r) => r.packageName).toList(),
    );
    await NotificationBridge.setBlockWords(nativeBlockWordsByPackage(filters));
    await NotificationBridge.setAllowWords(nativeAllowWordsByPackage(filters));
    await NotificationBridge.setLocationEnabled(
      _ref.read(scannerLocationEnabledProvider),
    );
  }

  void dispose() {
    _eventSub?.cancel();
  }
}
