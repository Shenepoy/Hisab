import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/telemetry/posthog_config.dart';
import 'package:hisab/core/telemetry/posthog_sanitize.dart';

void main() {
  test('PostHog stays off unless a project token is compiled in', () {
    expect(posthogApiKey, isEmpty);
    expect(isPosthogConfigured, isFalse);
    expect(posthogHost, 'https://eu.i.posthog.com');
  });

  test('sanitizePosthogProperties drops amounts, names, and receipt paths', () {
    expect(
      sanitizePosthogProperties({
        'groupId': 'group-1',
        'amountCents': 1250,
        'title': 'Coffee',
        'email': 'a@b.co',
        'imagePath': '/tmp/receipt.jpg',
        'login_type': 'google',
      }),
      {'groupId': 'group-1', 'login_type': 'google'},
    );
  });

  test('sanitizePosthogProperties returns null when nothing remains', () {
    expect(sanitizePosthogProperties({'amountCents': 10}), isNull);
    expect(sanitizePosthogProperties(null), isNull);
  });
}
