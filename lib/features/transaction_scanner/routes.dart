import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../core/navigation/app_page.dart';
import '../../core/navigation/decorative_route.dart';
import '../../core/navigation/nav_back_scope.dart';
import '../../core/navigation/route_paths.dart';
import '../../core/widgets/async_value_builder.dart';
import 'pages/draft_transaction_detail_page.dart';
import 'pages/draft_transactions_page.dart';
import 'pages/scanner_block_rules_page.dart';
import 'pages/scanner_bulk_import_page.dart';
import 'pages/scanner_history_page.dart';
import 'pages/scanner_hub_page.dart';
import 'pages/scanner_notification_rule_page.dart';
import 'pages/scanner_patterns_page.dart';
import 'pages/scanner_setup_page.dart';
import 'pages/sender_detail_page.dart';
import 'pages/sender_rules_page.dart';
import 'providers/scanner_providers.dart';

List<RouteBase> getTransactionScannerRoutes() {
  return [
    GoRoute(
      path: RoutePaths.scanner,
      pageBuilder: (context, state) =>
          appFadeSlidePage(key: state.pageKey, child: const ScannerHubPage()),
    ),
    GoRoute(
      path: RoutePaths.scannerSetup,
      pageBuilder: (context, state) =>
          appFadeSlidePage(key: state.pageKey, child: const ScannerSetupPage()),
    ),
    GoRoute(
      path: RoutePaths.scannerPending,
      pageBuilder: (context, state) => appFadeSlidePage(
        key: state.pageKey,
        child: DraftTransactionsPage(
          groupId: state.uri.queryParameters['groupId'],
        ),
      ),
      routes: [
        GoRoute(
          path: ':draftId',
          pageBuilder: (context, state) {
            final draftId = state.pathParameters['draftId'] ?? '';
            return appFadeSlidePage(
              key: state.pageKey,
              child: DraftTransactionByIdPage(
                draftId: draftId,
                groupId: state.uri.queryParameters['groupId'],
              ),
            );
          },
        ),
      ],
    ),
    GoRoute(
      path: RoutePaths.scannerHistory,
      pageBuilder: (context, state) => appFadeSlidePage(
        key: state.pageKey,
        child: ScannerHistoryPage(
          packageName: state.uri.queryParameters['package'],
        ),
      ),
      routes: [
        GoRoute(
          path: ':logId/rule',
          pageBuilder: (context, state) {
            final logId = state.pathParameters['logId'] ?? '';
            return appFadeSlidePage(
              key: state.pageKey,
              child: ScannerNotificationRuleByIdPage(
                logId: logId,
                packageName: state.uri.queryParameters['package'],
              ),
            );
          },
        ),
      ],
    ),
    GoRoute(
      path: RoutePaths.scannerSenders,
      pageBuilder: (context, state) =>
          appFadeSlidePage(key: state.pageKey, child: const SenderRulesPage()),
      routes: [
        GoRoute(
          path: ':package',
          pageBuilder: (context, state) {
            final package = state.pathParameters['package'] ?? '';
            return appFadeSlidePage(
              key: state.pageKey,
              child: SenderDetailPage(packageName: package),
            );
          },
        ),
      ],
    ),
    GoRoute(
      path: RoutePaths.scannerPatterns,
      pageBuilder: (context, state) => appFadeSlidePage(
        key: state.pageKey,
        child: const ScannerPatternsPage(),
      ),
      routes: [
        GoRoute(
          path: 'edit',
          pageBuilder: (context, state) => appFadeSlidePage(
            key: state.pageKey,
            child: ScannerPatternEditorByIdPage(
              patternId: state.uri.queryParameters['id'],
              senderPackage: state.uri.queryParameters['sender'],
              sampleText: state.uri.queryParameters['sample'],
            ),
          ),
        ),
      ],
    ),
    GoRoute(
      path: RoutePaths.scannerBlockRules,
      pageBuilder: (context, state) => appFadeSlidePage(
        key: state.pageKey,
        child: const ScannerBlockRulesPage(),
      ),
    ),
    GoRoute(
      path: RoutePaths.scannerBulkImport,
      pageBuilder: (context, state) => appFadeSlidePage(
        key: state.pageKey,
        child: const ScannerBulkImportPage(),
      ),
    ),
  ];
}

/// Renders a provider-backed lookup with loading and not-found states. The
/// provider caches the future, so rebuilds do not refetch.
class _ScannerByIdLoader<T> extends StatelessWidget {
  const _ScannerByIdLoader({required this.value, required this.builder});

  final AsyncValue<T?> value;
  final Widget Function(T value) builder;

  @override
  Widget build(BuildContext context) {
    return AsyncValueBuilder<T?>(
      value: value,
      empty: (_) => const _ScannerRouteNotFound(),
      error: (_, _, _) => const _ScannerRouteNotFound(),
      data: (_, data) => builder(data as T),
    );
  }
}

/// Loads a draft by its URL-safe ID instead of passing a live object through
/// an imperative Navigator route.
class DraftTransactionByIdPage extends ConsumerWidget {
  const DraftTransactionByIdPage({
    super.key,
    required this.draftId,
    this.groupId,
  });

  final String draftId;
  final String? groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ScannerByIdLoader(
      value: ref.watch(draftByIdProvider(draftId)),
      builder: (draft) =>
          DraftTransactionDetailPage(draft: draft, listGroupId: groupId),
    );
  }
}

/// Loads a notification history row by ID so history/rule screens survive
/// browser refreshes and Android process restoration.
class ScannerNotificationRuleByIdPage extends ConsumerWidget {
  const ScannerNotificationRuleByIdPage({
    super.key,
    required this.logId,
    this.packageName,
  });

  final String logId;
  final String? packageName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ScannerByIdLoader(
      value: ref.watch(logEntryByIdProvider(logId)),
      builder: (log) =>
          ScannerNotificationRulePage(log: log, historyPackage: packageName),
    );
  }
}

class ScannerPatternEditorByIdPage extends ConsumerWidget {
  const ScannerPatternEditorByIdPage({
    super.key,
    this.patternId,
    this.senderPackage,
    this.sampleText,
  });

  final String? patternId;
  final String? senderPackage;
  final String? sampleText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (patternId == null || patternId!.isEmpty) {
      return ScannerPatternEditorPage(
        initialSenderMatch: senderPackage,
        initialSampleText: sampleText,
      );
    }
    return _ScannerByIdLoader(
      value: ref.watch(patternByIdProvider(patternId!)),
      builder: (pattern) => ScannerPatternEditorPage(existing: pattern),
    );
  }
}

class _ScannerRouteNotFound extends StatelessWidget {
  const _ScannerRouteNotFound();

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final visible = router == null ? '' : goRouterVisiblePath(router);
    return NavBackScope(
      parentPath: RoutePaths.scanner,
      currentPath: visible.isEmpty ? RoutePaths.scanner : visible,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: const NavBackButton(parentPath: RoutePaths.scanner),
            title: const SizedBox.shrink(),
          ),
          body: Center(child: Text('scanner_item_not_found'.tr())),
        ),
      ),
    );
  }
}
