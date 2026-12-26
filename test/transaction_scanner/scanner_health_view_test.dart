import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/widgets/scanner_health_view.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel('com.shenepoy.hisab/scanner');
  final calls = <String>[];
  late bool access;
  late bool batteryLimited;

  /// Whether the scanner runs, given how often it was asked to restart.
  late bool Function(int restarts) running;

  setUp(() {
    calls.clear();
    access = true;
    batteryLimited = false;
    running = (_) => true;
  });

  Future<void> open(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      final restarts = calls.where((c) => c == 'ensureRunning').length;
      return switch (call.method) {
        'isListenerEnabled' => access,
        'scannerHealth' => {
          'running': running(restarts),
          'batteryLimited': batteryLimited,
        },
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ScannerHealthView(
              active: const Text('active'),
              onReviewAccess: () async => calls.add('review'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle(const Duration(seconds: 1));
  }

  testWidgets('a running scanner needs nothing', (tester) async {
    await open(tester);
    expect(find.text('active'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(calls, isNot(contains('ensureRunning')));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a stopped scanner is restarted without asking', (tester) async {
    running = (restarts) => restarts > 0;
    await open(tester);
    expect(find.text('active'), findsOneWidget);
    expect(calls.where((c) => c == 'ensureRunning'), hasLength(1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('says so when Android keeps it stopped, and can retry', (
    tester,
  ) async {
    running = (restarts) => restarts > 1;
    await open(tester);
    expect(find.text('active'), findsNothing);
    expect(find.text('scanner_stopped_title'), findsOneWidget);
    await tester.tap(find.text('scanner_restart'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('active'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('points to the battery setting while it is limited', (
    tester,
  ) async {
    batteryLimited = true;
    await open(tester);
    expect(find.text('active'), findsOneWidget);
    await tester.tap(find.text('scanner_battery_open'));
    await tester.pump();
    expect(calls, contains('openBatterySettings'));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('asks for access before anything else', (tester) async {
    access = false;
    running = (_) => false;
    await open(tester);
    expect(find.text('scanner_permission_missing_title'), findsOneWidget);
    expect(calls, isNot(contains('ensureRunning')));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(calls, contains('review'));
    debugDefaultTargetPlatformOverride = null;
  });
}
