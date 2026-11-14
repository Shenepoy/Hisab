import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/auth/last_used_auth.dart';
import 'package:hisab_backend/hisab_backend.dart';

void main() {
  test('needsEmail ignores guests and blank addresses', () {
    expect(const CloudUser(id: 'u', provider: 'x').needsEmail, isTrue);
    expect(
      const CloudUser(id: 'u', email: '  ', provider: 'x').needsEmail,
      isTrue,
    );
    expect(
      const CloudUser(id: 'u', email: 'a@b.co', provider: 'x').needsEmail,
      isFalse,
    );
    expect(const CloudUser(id: 'g', isDeviceGuest: true).needsEmail, isFalse);
  });

  test('parses provider names including x as twitter', () {
    expect(LastUsedAuthMethodX.tryParse('google'), LastUsedAuthMethod.google);
    expect(LastUsedAuthMethodX.tryParse('x'), LastUsedAuthMethod.twitter);
    expect(LastUsedAuthMethodX.tryParse('unknown'), isNull);
    expect(
      LastUsedAuthMethodX.fromOAuth(CloudOAuthProvider.apple),
      LastUsedAuthMethod.apple,
    );
  });

  test('skips guests when snapshotting a session', () async {
    final store = LastUsedAuthStore.memory();
    await store.rememberFromUserIfEmpty(
      const CloudUser(id: 'g', isDeviceGuest: true, provider: 'google'),
    );
    expect(await store.read(), isNull);

    await store.rememberFromUserIfEmpty(
      const CloudUser(id: 'u', provider: 'github'),
    );
    expect(await store.read(), LastUsedAuthMethod.github);

    await store.rememberFromUserIfEmpty(
      const CloudUser(id: 'u2', provider: 'apple'),
    );
    expect(await store.read(), LastUsedAuthMethod.github);
  });
}
