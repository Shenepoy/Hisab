import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/receipt/hosted_ai.dart';
import 'package:hisab/core/receipt/receipt_ai_backend.dart';
import 'package:hisab_backend/hisab_backend.dart';

import '../../support/fake_cloud.dart';

void main() {
  tearDown(clearCloudBackend);

  group('hostedAiSessionReady', () {
    test('requires a registered backend, online mode, and a session', () {
      expect(hostedAiSessionReady(localOnly: false, signedIn: true), isFalse);
      registerCloudBackend(FakeCloudBackend());
      expect(hostedAiSessionReady(localOnly: true, signedIn: true), isFalse);
      expect(hostedAiSessionReady(localOnly: false, signedIn: false), isFalse);
      expect(hostedAiSessionReady(localOnly: false, signedIn: true), isTrue);
      expect(
        hostedAiSessionReady(localOnly: false, signedIn: true, isGuest: true),
        isFalse,
      );
    });
  });

  group('hostedAiAvailable', () {
    test('also requires the External AI switch', () {
      registerCloudBackend(FakeCloudBackend());
      expect(
        hostedAiAvailable(
          externalEnabled: false,
          localOnly: false,
          signedIn: true,
          hasPlus: true,
        ),
        isFalse,
      );
      expect(
        hostedAiAvailable(
          externalEnabled: true,
          localOnly: false,
          signedIn: true,
          hasPlus: true,
        ),
        isTrue,
      );
      expect(
        hostedAiAvailable(
          externalEnabled: true,
          localOnly: false,
          signedIn: true,
          hasPlus: false,
        ),
        isFalse,
      );
    });
  });

  group('hostedAwareReceiptScanMode', () {
    test('keeps cloud when hosted AI is available', () {
      registerCloudBackend(FakeCloudBackend());
      expect(
        hostedAwareReceiptScanMode(
          storedMode: 'cloud',
          externalEnabled: true,
          onDeviceEnabled: false,
          localOnly: false,
          signedIn: true,
          hasPlus: true,
        ),
        'cloud',
      );
    });

    test('does not send cloud work when local-only or signed out', () {
      registerCloudBackend(FakeCloudBackend());
      expect(
        hostedAwareReceiptScanMode(
          storedMode: 'cloud',
          externalEnabled: true,
          onDeviceEnabled: false,
          localOnly: true,
          signedIn: true,
          hasPlus: true,
        ),
        'local',
      );
      expect(
        hostedAwareReceiptScanMode(
          storedMode: 'cloud',
          externalEnabled: true,
          onDeviceEnabled: false,
          localOnly: false,
          signedIn: false,
          hasPlus: true,
        ),
        'local',
      );
    });

    test('external AI off keeps attach-only', () {
      registerCloudBackend(FakeCloudBackend());
      expect(
        hostedAwareReceiptScanMode(
          storedMode: 'cloud',
          externalEnabled: false,
          onDeviceEnabled: false,
          localOnly: false,
          signedIn: true,
          hasPlus: true,
        ),
        'off',
      );
    });
  });

  group('HisabCloudReceiptAiBackend', () {
    test('forwards the image to CloudAi', () async {
      final ai = FakeCloudAi(receiptText: '{"total": 4}');
      final backend = HisabCloudReceiptAiBackend(ai);
      final raw = await backend.extractRawJson(
        Uint8List.fromList([1, 2, 3]),
        ocrText: 'OCR',
      );
      expect(raw, '{"total": 4}');
      expect(ai.calls, ['extractReceipt']);
    });

    test('hostedReceiptAiBackend is null without a registered backend', () {
      expect(hostedReceiptAiBackend(), isNull);
    });

    test('hostedReceiptAiBackend uses the registered CloudAi', () async {
      final ai = FakeCloudAi(receiptText: '{"vendor":"A"}');
      registerCloudBackend(FakeCloudBackend(ai: ai));
      final backend = hostedReceiptAiBackend();
      expect(backend, isNotNull);
      expect(await backend!.extractRawJson(Uint8List(0)), '{"vendor":"A"}');
    });
  });
}
