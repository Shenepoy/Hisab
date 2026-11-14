import 'package:flutter_riverpod/legacy.dart' show StateProvider;

import '../theme/safaeh_theme.dart';

/// Billing states that can be previewed from the debug menu.
///
/// These values live only in memory and are never persisted or sent to the
/// backend. They exist to exercise the Plus/payment UI on a local debug build
/// when a real store purchase is not available.
enum DebugBillingEntitlementOverride {
  actual,
  free,
  active,
  grace,
  pastDue,
  expired,
  unavailable,
}

/// Selects whether the debug menu reads real billing or an in-memory checkout.
///
/// The local fake is intentionally independent of RevenueCat, Paddle, app
/// stores, Supabase, and the cloud backend. It is only a UI/test harness for
/// offline FOSS and local debug builds.
enum DebugBillingMode { actual, localFake }

/// Hosted write that the sync engine should pretend is over quota.
///
/// The local SQLite row and FIFO outbox entry are still retained, matching the
/// real hosted quota behavior.
enum DebugQuotaBlock { none, groups, people, expenses, receipts }

final debugBillingEntitlementOverrideProvider =
    StateProvider<DebugBillingEntitlementOverride>(
      (ref) => DebugBillingEntitlementOverride.actual,
    );

final debugBillingModeProvider = StateProvider<DebugBillingMode>(
  (ref) => DebugBillingMode.actual,
);

/// Whether the local fake has completed at least one simulated purchase.
///
/// This stays in memory only so restore testing can be exercised after a
/// simulated purchase without making the fake look like a real subscription.
final debugFakePurchaseRecordedProvider = StateProvider<bool>((ref) => false);

final debugQuotaBlockProvider = StateProvider<DebugQuotaBlock>(
  (ref) => DebugQuotaBlock.none,
);

/// Optional in-memory override for previewing modal surface treatments.
///
/// A null value uses [hisabSheetAppearance]. This is intentionally not
/// persisted so the debug menu cannot alter a user's normal app appearance.
final debugSheetSurfaceProvider = StateProvider<SheetSurfacePreset?>(
  (ref) => null,
);
