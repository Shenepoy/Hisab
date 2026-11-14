import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_notification_log.dart';
import 'package:hisab/features/transaction_scanner/widgets/scanner_log_appearance.dart';

void main() {
  test('each outcome has its own icon, tone, and history chip', () {
    expect(
      scannerLogAppearance(ScannerLogOutcome.added).icon,
      Icons.check_circle,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.added).tone,
      ScannerLogTone.caught,
    );
    expect(scannerLogAppearance(ScannerLogOutcome.added).filter, 'added');

    expect(
      scannerLogAppearance(ScannerLogOutcome.pending).icon,
      Icons.hourglass_top,
    );
    expect(scannerLogAppearance(ScannerLogOutcome.pending).filter, 'pending');

    expect(
      scannerLogAppearance(ScannerLogOutcome.dismissed).icon,
      Icons.delete_outline,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.dismissed).filter,
      'dismissed',
    );

    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredFilter).icon,
      Icons.filter_alt_off,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredFilter).tone,
      ScannerLogTone.blocked,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredFilter).filter,
      'blocked',
    );

    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredOtp).icon,
      Icons.lock_outline,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredOtp).filter,
      'ignored',
    );

    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredNoAmount).icon,
      Icons.payments_outlined,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredDuplicate).icon,
      Icons.copy_all,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredError).icon,
      Icons.error_outline,
    );
    expect(
      scannerLogAppearance(ScannerLogOutcome.ignoredError).tone,
      ScannerLogTone.danger,
    );
  });

  test('catchable ignored rows stay in history after block or dismiss', () {
    expect(ScannerLogOutcome.ignoredFilter.isIgnored, isTrue);
    expect(ScannerLogOutcome.dismissed.isIgnored, isTrue);
    expect(ScannerLogOutcome.ignoredOtp.isIgnored, isTrue);
    expect(ScannerLogOutcome.added.isIgnored, isFalse);
    expect(ScannerLogOutcome.pending.isIgnored, isFalse);
  });
}
