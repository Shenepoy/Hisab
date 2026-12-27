import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/pages/scanner_hub_page.dart';
import 'package:hisab/features/transaction_scanner/providers/scanner_providers.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => EasyLocalization.logger.enableBuildModes = []);

  Future<void> open(WidgetTester tester, List<SenderRule> rules) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('com.shenepoy.hisab/scanner');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'isListenerEnabled' => true,
        'scannerHealth' => {'running': true, 'batteryLimited': false},
        _ => null,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scannerEnabledProvider.overrideWithValue(true),
          senderRulesProvider.overrideWith((ref) async => rules),
          pendingDraftCountProvider.overrideWith((ref) async => 0),
          scannerLogSummaryProvider.overrideWith(
            (ref) async => (added: 0, ignored: 0, pending: 0),
          ),
        ],
        child: const MaterialApp(home: ScannerHubPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  SenderRule app({required bool enabled}) => SenderRule(
    id: 'bank',
    packageName: 'bank.app',
    enabled: enabled,
    createdAt: DateTime.utc(2026, 12),
  );

  testWidgets('a scanner with no apps is not shown as active', (tester) async {
    await open(tester, []);
    expect(find.text('scanner_active_title'), findsNothing);
    expect(find.text('scanner_no_enabled_senders'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a scanner with every app off is not shown as active', (
    tester,
  ) async {
    await open(tester, [app(enabled: false)]);
    expect(find.text('scanner_active_title'), findsNothing);
    expect(find.text('scanner_no_enabled_senders'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a scanner watching an app is active', (tester) async {
    await open(tester, [app(enabled: true)]);
    expect(find.text('scanner_active_title'), findsOneWidget);
    expect(find.text('scanner_no_enabled_senders'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
