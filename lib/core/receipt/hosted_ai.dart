import 'package:hisab_backend/hisab_backend.dart';

import 'receipt_scan_capability.dart';

/// Whether this session can send a receipt or notification to Hisab AI.
///
/// Cloud mode still needs the External AI privacy switch. This helper only
/// answers "is the hosted backend reachable for this signed-in user?"
bool hostedAiSessionReady({
  required bool localOnly,
  required bool signedIn,
  bool isGuest = false,
}) {
  return cloudAvailable && !localOnly && signedIn && !isGuest;
}

/// External AI switch plus a signed-in, online session.
bool hostedAiAvailable({
  required bool externalEnabled,
  required bool localOnly,
  required bool signedIn,
  required bool hasPlus,
  bool isGuest = false,
}) {
  return externalEnabled &&
      hasPlus &&
      hostedAiSessionReady(
        localOnly: localOnly,
        signedIn: signedIn,
        isGuest: isGuest,
      );
}

/// Runtime receipt mode after privacy and session gates.
///
/// Stored `cloud` without a hosted session falls back to local OCR so the
/// image never leaves the device. External AI off still means attach-only.
String hostedAwareReceiptScanMode({
  required String storedMode,
  required bool externalEnabled,
  required bool onDeviceEnabled,
  required bool localOnly,
  required bool signedIn,
  required bool hasPlus,
  bool isGuest = false,
}) {
  if (storedMode == ReceiptScanMode.cloud) {
    if (!hostedAiAvailable(
      externalEnabled: externalEnabled,
      localOnly: localOnly,
      signedIn: signedIn,
      hasPlus: hasPlus,
      isGuest: isGuest,
    )) {
      return externalEnabled
          ? ReceiptScanCapability.effectiveMode(ReceiptScanMode.local)
          : ReceiptScanMode.off;
    }
  }
  if (storedMode == ReceiptScanMode.nano && !onDeviceEnabled) {
    return ReceiptScanMode.off;
  }
  return ReceiptScanCapability.effectiveMode(storedMode);
}
