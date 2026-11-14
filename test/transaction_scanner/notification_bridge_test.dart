import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/services/notification_bridge.dart';

void main() {
  test('maps optional native location fields without requiring them', () {
    final captured = CapturedNotification.fromMap({
      'id': 7,
      'sender_package': 'com.bank',
      'sender_title': 'Bank',
      'body': 'Paid 25 SAR',
      'posted_at': 1_767_350_400_000,
      'captured_at': 1_767_350_401_000,
      'latitude': 24.7,
      'longitude': 46.7,
      'location_address': 'Riyadh, Saudi Arabia',
    });

    expect(captured.nativeId, 7);
    expect(captured.latitude, 24.7);
    expect(captured.longitude, 46.7);
    expect(captured.locationAddress, 'Riyadh, Saudi Arabia');

    final withoutLocation = CapturedNotification.fromMap({
      'id': 8,
      'sender_package': 'com.bank',
      'sender_title': null,
      'body': 'Paid 10 SAR',
      'posted_at': 1_767_350_400_000,
      'captured_at': 1_767_350_401_000,
    });
    expect(withoutLocation.latitude, isNull);
    expect(withoutLocation.locationAddress, isNull);
  });
}
