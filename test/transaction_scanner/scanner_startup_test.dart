import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/app.dart';
import 'package:hisab/core/database/database_providers.dart';
import 'package:hisab/core/database/powersync_schema.dart' as ps;
import 'package:hisab/core/navigation/app_router.dart';
import 'package:hisab/features/transaction_scanner/providers/scanner_providers.dart';
import 'package:hisab/features/transaction_scanner/repository/scanner_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:powersync/powersync.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.shenepoy.hisab/scanner');

  testWidgets('opening the app starts the scanner', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    EasyLocalization.logger.enableBuildModes = [];
    await EasyLocalization.ensureInitialized();
    final started = <String>[];
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const Text('home'))],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      EasyLocalization(
        path: 'assets/translations',
        supportedLocales: const [Locale('en')],
        fallbackLocale: const Locale('en'),
        child: ProviderScope(
          overrides: [
            routerProvider.overrideWithValue(router),
            scannerControllerProvider.overrideWith((ref) {
              started.add('scanner');
              return _NoopController();
            }),
          ],
          child: const App(),
        ),
      ),
    );
    // Translations are read from disk before the app is built.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(started, ['scanner']);
    debugDefaultTargetPlatformOverride = null;
  });

  test('captures wait for the app and are added once', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final root = await Directory.systemTemp.createTemp('scanner-startup');
    final db = PowerSyncDatabase(schema: ps.schema, path: '${root.path}/t.db');
    await db.initialize();
    final posted = DateTime.utc(2026, 12, 27).millisecondsSinceEpoch;
    final waiting = <int>{1, 2};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getPendingNotifications':
          return [
            for (final id in waiting)
              {
                'id': id,
                'sender_package': 'bank.app',
                'sender_title': 'Bank',
                'body': 'Purchase of $id${id}0.00 SAR at Cafe $id',
                'posted_at': posted + id * 3600000,
                'captured_at': posted + id * 3600000,
              },
          ];
        case 'markFlushed':
          waiting.removeAll((call.arguments as Map)['ids'] as List);
      }
      return null;
    });
    final container = ProviderContainer(
      overrides: [
        powerSyncDatabaseProvider.overrideWithValue(db),
        scannerEnabledProvider.overrideWithValue(true),
      ],
    );
    addTearDown(() async {
      container.dispose();
      messenger.setMockMethodCallHandler(channel, null);
      await db.close();
      await root.delete(recursive: true);
    });

    // Starting up and returning to the app can ask at the same moment.
    final controller = container.read(scannerControllerProvider);
    await Future.wait([controller.flushNow(), controller.flushNow()]);
    await controller.flushNow();

    expect(waiting, isEmpty);
    final drafts = await ScannerRepository(db).getRecentDrafts(limit: 10);
    expect(drafts.map((draft) => draft.amountCents).toList()..sort(), [
      11000,
      22000,
    ]);
  });
}

class _NoopController implements ScannerController {
  @override
  Future<void> flushNow() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
