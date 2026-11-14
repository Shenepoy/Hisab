import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hisab/core/auth/auth_providers.dart';
import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab_backend/hisab_backend.dart';

import '../../support/fake_cloud.dart';

void main() {
  tearDown(clearCloudBackend);

  test('without a backend the app stays local-only', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(effectiveLocalOnlyProvider), isTrue);
  });

  test('device guests stay online even when local_only is set', () {
    registerCloudBackend(FakeCloudBackend());
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(
          const CloudUser(id: 'g', isDeviceGuest: true),
        ),
        localOnlyProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(effectiveLocalOnlyProvider), isFalse);
  });

  test('signed-out local-only stays local-only', () {
    registerCloudBackend(FakeCloudBackend());
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        localOnlyProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(effectiveLocalOnlyProvider), isTrue);
  });
}
