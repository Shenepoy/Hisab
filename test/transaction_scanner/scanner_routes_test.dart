import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/navigation/route_paths.dart';
import 'package:hisab/features/transaction_scanner/routes.dart';

void main() {
  test('registers scanner pages and their detail routes', () {
    final routes = getTransactionScannerRoutes().whereType<GoRoute>().toList();

    expect(
      routes.map((route) => route.path),
      containsAll(<String>[
        RoutePaths.scanner,
        RoutePaths.scannerSetup,
        RoutePaths.scannerPending,
        RoutePaths.scannerHistory,
        RoutePaths.scannerSenders,
        RoutePaths.scannerPatterns,
        RoutePaths.scannerBlockRules,
        RoutePaths.scannerBulkImport,
      ]),
    );
    expect(
      routes
          .singleWhere((route) => route.path == RoutePaths.scannerPending)
          .routes
          .whereType<GoRoute>()
          .single
          .path,
      ':draftId',
    );
    expect(
      routes
          .singleWhere((route) => route.path == RoutePaths.scannerHistory)
          .routes
          .whereType<GoRoute>()
          .single
          .path,
      ':logId/rule',
    );
    expect(
      routes
          .singleWhere((route) => route.path == RoutePaths.scannerPatterns)
          .routes
          .whereType<GoRoute>()
          .single
          .path,
      'edit',
    );
  });

  test('builds stable scanner URLs without passing live objects', () {
    expect(
      RoutePaths.scannerPendingForGroup('trip one'),
      '/scanner/pending?groupId=trip+one',
    );
    expect(
      RoutePaths.scannerDraftDetail('draft/one'),
      '/scanner/pending/draft%2Fone',
    );
    expect(
      RoutePaths.scannerDraftDetail('draft/one', groupId: 'trip one'),
      '/scanner/pending/draft%2Fone?groupId=trip+one',
    );
    expect(
      RoutePaths.scannerPendingParent(groupId: 'trip one'),
      '/scanner/pending?groupId=trip+one',
    );
    expect(
      RoutePaths.scannerHistoryForPackage('bank/app'),
      '/scanner/history?package=bank%2Fapp',
    );
    expect(
      RoutePaths.scannerHistoryRule('log/one'),
      '/scanner/history/log%2Fone/rule',
    );
    expect(
      RoutePaths.scannerHistoryRule('log/one', packageName: 'bank/app'),
      '/scanner/history/log%2Fone/rule?package=bank%2Fapp',
    );
    expect(
      RoutePaths.scannerHistoryParent(packageName: 'bank/app'),
      '/scanner/history?package=bank%2Fapp',
    );
    expect(
      RoutePaths.scannerPatternEditor(patternId: 'pattern/one'),
      '/scanner/patterns/edit?id=pattern%2Fone',
    );
  });
}
