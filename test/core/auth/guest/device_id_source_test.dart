import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/auth/guest/device_id_source.dart';
import 'package:hisab/core/auth/guest/device_id_source_io.dart';
import 'package:hisab/core/auth/guest/device_id_source_web.dart';
import 'package:hisab/core/auth/guest/guest_recovery_store.dart';

void main() {
  test('web adapter always reports web', () {
    expect(WebDeviceIdSource().platform, 'web');
  });

  test('io adapter reports android, ios, or the desktop fallback', () {
    expect(IoDeviceIdSource().platform, anyOf('android', 'ios', 'web'));
  });

  test('factory returns an io or web source', () {
    expect(createDeviceIdSource().platform, anyOf('android', 'ios', 'web'));
  });

  test('recovery tokens are shape-checked', () {
    expect(isGuestRecoveryToken(null), isFalse);
    expect(isGuestRecoveryToken('short'), isFalse);
    expect(isGuestRecoveryToken('goodRecoveryToken01'), isTrue);
    expect(
      extractGuestRecoveryFromUri(
        Uri.parse(
          'com.shenepoy.hisab://invite?token=abc&guest=goodRecoveryToken01',
        ),
      ),
      'goodRecoveryToken01',
    );
  });
}
