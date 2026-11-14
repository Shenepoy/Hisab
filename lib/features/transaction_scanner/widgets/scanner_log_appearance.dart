import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../domain/scanner_notification_log.dart';

/// Visual group for a history row: color + symbol so outcomes stay distinct.
enum ScannerLogTone { caught, pending, blocked, dismissed, otp, muted, danger }

class ScannerLogAppearance {
  const ScannerLogAppearance({
    required this.icon,
    required this.tone,
    required this.filter,
  });

  final IconData icon;
  final ScannerLogTone tone;

  /// History chip this outcome belongs to (`added`, `pending`, `blocked`,
  /// `dismissed`, or the umbrella `ignored`).
  final String filter;
}

ScannerLogAppearance scannerLogAppearance(ScannerLogOutcome outcome) {
  switch (outcome) {
    case ScannerLogOutcome.added:
      return const ScannerLogAppearance(
        icon: Icons.check_circle,
        tone: ScannerLogTone.caught,
        filter: 'added',
      );
    case ScannerLogOutcome.pending:
      return const ScannerLogAppearance(
        icon: Icons.hourglass_top,
        tone: ScannerLogTone.pending,
        filter: 'pending',
      );
    case ScannerLogOutcome.dismissed:
      return const ScannerLogAppearance(
        icon: Icons.delete_outline,
        tone: ScannerLogTone.dismissed,
        filter: 'dismissed',
      );
    case ScannerLogOutcome.ignoredFilter:
      return const ScannerLogAppearance(
        icon: Icons.filter_alt_off,
        tone: ScannerLogTone.blocked,
        filter: 'blocked',
      );
    case ScannerLogOutcome.ignoredOtp:
      return const ScannerLogAppearance(
        icon: Icons.lock_outline,
        tone: ScannerLogTone.otp,
        filter: 'ignored',
      );
    case ScannerLogOutcome.ignoredNoAmount:
      return const ScannerLogAppearance(
        icon: Icons.payments_outlined,
        tone: ScannerLogTone.muted,
        filter: 'ignored',
      );
    case ScannerLogOutcome.ignoredDuplicate:
      return const ScannerLogAppearance(
        icon: Icons.copy_all,
        tone: ScannerLogTone.muted,
        filter: 'ignored',
      );
    case ScannerLogOutcome.ignoredError:
      return const ScannerLogAppearance(
        icon: Icons.error_outline,
        tone: ScannerLogTone.danger,
        filter: 'ignored',
      );
  }
}

Color scannerLogToneColor(ColorScheme cs, ScannerLogTone tone) {
  switch (tone) {
    case ScannerLogTone.caught:
      return cs.success;
    case ScannerLogTone.pending:
      return cs.primary;
    case ScannerLogTone.blocked:
      return cs.tertiary;
    case ScannerLogTone.dismissed:
      return cs.onSurfaceVariant;
    case ScannerLogTone.otp:
      return cs.warning;
    case ScannerLogTone.muted:
      return cs.onSurfaceVariant;
    case ScannerLogTone.danger:
      return cs.danger;
  }
}
