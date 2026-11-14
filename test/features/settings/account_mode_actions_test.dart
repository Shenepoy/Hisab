import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/settings/account_mode_actions.dart';

void main() {
  test('guest claim never runs MigrationService', () {
    expect(
      AccountModeActions.shouldMigrateLocalDataAfterSignIn(wasGuest: true),
      isFalse,
    );
    expect(
      AccountModeActions.shouldMigrateLocalDataAfterSignIn(wasGuest: false),
      isTrue,
    );
    expect(
      AccountModeActions.shouldMigrateLocalDataAfterSignIn(
        wasGuest: false,
        hadGuestRecovery: true,
      ),
      isFalse,
    );
  });
}
