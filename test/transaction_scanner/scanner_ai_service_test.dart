import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/transaction_intent.dart';
import 'package:hisab/features/transaction_scanner/services/scanner_ai_enrichment.dart';
import 'package:hisab/features/transaction_scanner/services/scanner_ai_service.dart';
import 'package:hisab/features/transaction_scanner/services/transaction_parser.dart';
import 'package:hisab_backend/hisab_backend.dart';

import '../support/fake_cloud.dart';

void main() {
  group('classifyNotification', () {
    test(
      'returns null when off or body is blank without touching providers',
      () async {
        expect(await classifyNotification(body: 'x', mode: 'off'), isNull);
        expect(await classifyNotification(body: '   ', mode: 'cloud'), isNull);
      },
    );

    test('cloud mode without a hosted extract returns null', () async {
      expect(
        await classifyNotification(body: 'Paid 10', mode: 'cloud'),
        isNull,
      );
    });

    test('cloud mode parses hosted JSON', () async {
      final fields = await classifyNotification(
        body: 'Paid 10',
        mode: 'cloud',
        hostedExtract: (body) async =>
            '{"merchant":"Shop","amount":10,"currency":"SAR"}',
      );
      expect(fields?.merchant, 'Shop');
      expect(fields?.amountCents, 1000);
      expect(fields?.currency, 'SAR');
    });
  });

  group('mergeAiIntoParse', () {
    const base = ParseResult(
      amountCents: 1000,
      currencyCode: 'SAR',
      confidence: 0.5,
      intent: ScannerTransactionIntent.expense,
    );

    test('fills gaps without overriding regex fields', () {
      final merged = mergeAiIntoParse(
        base,
        const ScannerAiFields(
          merchant: 'Shop',
          place: 'Riyadh',
          currency: 'USD',
          category: 'food',
        ),
      );
      expect(merged.merchantName, 'Shop');
      expect(merged.placeName, 'Riyadh');
      expect(merged.currencyCode, 'SAR');
      expect(merged.suggestedCategory, 'food');
      expect(merged.confidence, closeTo(0.6, 1e-9));
      expect(merged.amountCents, 1000);
    });

    test('AI intent re-signs the amount', () {
      final merged = mergeAiIntoParse(
        base,
        const ScannerAiFields(intent: ScannerTransactionIntent.refund),
      );
      expect(merged.intent, ScannerTransactionIntent.refund);
      expect(merged.amountCents, -1000);
    });

    test('keeps the regex result when neither side has an amount', () {
      const noAmount = ParseResult(skipReason: ParseSkipReason.noAmount);
      final merged = mergeAiIntoParse(noAmount, const ScannerAiFields());
      expect(identical(merged, noAmount), isTrue);
    });

    test('uses the AI amount when regex found none', () {
      const noAmount = ParseResult(skipReason: ParseSkipReason.noAmount);
      final merged = mergeAiIntoParse(
        noAmount,
        const ScannerAiFields(amountCents: 2500),
      );
      expect(merged.amountCents, 2500);
      expect(merged.skipReason, ParseSkipReason.none);
    });
  });

  group('SettingsScannerEnricher.shouldEnrich', () {
    ScannerAiConfig config({
      String mode = 'cloud',
      bool cloud = true,
      bool categorize = false,
    }) => ScannerAiConfig(
      mode: mode,
      cloudAllowed: cloud,
      onDeviceAllowed: false,
      categorize: categorize,
    );

    const complete = ParseResult(
      amountCents: 100,
      currencyCode: 'SAR',
      merchantName: 'M',
      placeName: 'P',
      confidence: 0.9,
    );
    const weak = ParseResult(amountCents: 100, confidence: 0.3);

    test('never enriches when AI is disabled', () {
      expect(
        SettingsScannerEnricher(() => config(mode: 'off')).shouldEnrich(weak),
        isFalse,
      );
      expect(
        SettingsScannerEnricher(() => config(cloud: false)).shouldEnrich(weak),
        isFalse,
      );
    });

    test('skips confident, complete results', () {
      expect(
        SettingsScannerEnricher(() => config()).shouldEnrich(complete),
        isFalse,
      );
    });

    test('enriches weak or incomplete results', () {
      final enricher = SettingsScannerEnricher(() => config());
      expect(enricher.shouldEnrich(weak), isTrue);
      expect(
        enricher.shouldEnrich(
          const ParseResult(
            amountCents: 100,
            currencyCode: 'SAR',
            confidence: 0.8,
          ),
        ),
        isTrue,
      );
    });

    test('categorisation forces a call for mid-confidence results', () {
      const mid = ParseResult(
        amountCents: 100,
        currencyCode: 'SAR',
        merchantName: 'M',
        placeName: 'P',
        confidence: 0.6,
      );
      expect(
        SettingsScannerEnricher(() => config()).shouldEnrich(mid),
        isFalse,
      );
      expect(
        SettingsScannerEnricher(() => config(categorize: true))
            .shouldEnrich(mid),
        isTrue,
      );
    });

    test(
      'enrich returns the input unchanged when the model yields nothing',
      () async {
        final enricher = SettingsScannerEnricher(
          () => config(mode: 'off'),
          timeout: const Duration(milliseconds: 10),
        );
        final out = await enricher.enrich('body', weak);
        expect(identical(out, weak), isTrue);
      },
    );

    test(
      'hosted Plus or quota errors notify once and keep the regex result',
      () async {
        var notified = 0;
        final ai = FakeCloudAi(
          error: const CloudException(
            'plus_required',
            kind: CloudErrorKind.plusRequired,
            statusCode: 402,
          ),
        );
        registerCloudBackend(FakeCloudBackend(ai: ai));
        addTearDown(clearCloudBackend);
        const incomplete = ParseResult(amountCents: 100, confidence: 0.3);
        final enricher = SettingsScannerEnricher(
          () => config(),
          onHostedLimit: () => notified++,
        );
        final out = await enricher.enrich('Paid 12.50 at Cafe', incomplete);
        expect(identical(out, incomplete), isTrue);
        expect(notified, 1);
        expect(ai.calls, ['extractNotification']);
      },
    );

    test('cloud enrich fills gaps from hosted JSON', () async {
      final ai = FakeCloudAi(
        notificationText: '{"merchant":"Cafe","place":"Jeddah","amount":12.5,"currency":"SAR"}',
      );
      registerCloudBackend(FakeCloudBackend(ai: ai));
      addTearDown(clearCloudBackend);
      const incomplete = ParseResult(amountCents: 100, confidence: 0.3);
      final enricher = SettingsScannerEnricher(() => config());
      final out = await enricher.enrich('Paid 12.50 at Cafe', incomplete);
      expect(out.merchantName, 'Cafe');
      expect(out.placeName, 'Jeddah');
      expect(ai.calls, ['extractNotification']);
    });
  });
}
