import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/receipt/on_device_ai_quota.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Free users receive three on-device AI calls per local day', () async {
    final quota = OnDeviceAiQuota(now: () => DateTime(2026, 9, 18, 12));

    expect(
      await quota.tryConsume(isPlus: false, billingConfigured: true),
      isTrue,
    );
    expect(
      await quota.tryConsume(isPlus: false, billingConfigured: true),
      isTrue,
    );
    expect(
      await quota.tryConsume(isPlus: false, billingConfigured: true),
      isTrue,
    );
    expect(
      await quota.tryConsume(isPlus: false, billingConfigured: true),
      isFalse,
    );
    expect(await quota.callsToday(), 3);
  });

  test(
    'Plus and unconfigured billing do not consume the local counter',
    () async {
      final quota = OnDeviceAiQuota(now: () => DateTime(2026, 9, 18, 12));

      for (var i = 0; i < 5; i++) {
        expect(
          await quota.tryConsume(isPlus: true, billingConfigured: true),
          isTrue,
        );
        expect(
          await quota.tryConsume(isPlus: false, billingConfigured: false),
          isTrue,
        );
      }
      expect(await quota.callsToday(), 0);
    },
  );

  test('counter and notice reset on the next local day', () async {
    var now = DateTime(2026, 9, 18, 23);
    final quota = OnDeviceAiQuota(now: () => now);

    for (var i = 0; i < 3; i++) {
      await quota.tryConsume(isPlus: false, billingConfigured: true);
    }
    expect(await quota.shouldShowLimitNotice(), isTrue);
    expect(await quota.shouldShowLimitNotice(), isFalse);

    now = DateTime(2026, 9, 19, 0, 1);
    expect(
      await quota.tryConsume(isPlus: false, billingConfigured: true),
      isTrue,
    );
    expect(await quota.callsToday(), 1);
    expect(await quota.shouldShowLimitNotice(), isTrue);
  });
}
