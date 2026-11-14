import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../providers/scanner_providers.dart';
import '../widgets/scanner_empty_state.dart';
import '../widgets/scanner_log_tile.dart';

class ScannerHistoryPage extends ConsumerStatefulWidget {
  final String? packageName;

  const ScannerHistoryPage({super.key, this.packageName});

  @override
  ConsumerState<ScannerHistoryPage> createState() => _ScannerHistoryPageState();
}

class _ScannerHistoryPageState extends ConsumerState<ScannerHistoryPage> {
  String _filter = 'all';
  int _limit = scannerLogPageSize;

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(
      scannerNotificationLogProvider(
        ScannerLogQuery(
          packageName: widget.packageName,
          filter: _filter,
          limit: _limit,
        ),
      ),
    );

    final parentPath = widget.packageName == null
        ? RoutePaths.scanner
        : RoutePaths.scannerSenderDetail(widget.packageName!);
    final currentPath = widget.packageName == null
        ? RoutePaths.scannerHistory
        : RoutePaths.scannerHistoryForPackage(widget.packageName!);
    return NavBackScope(
      parentPath: parentPath,
      currentPath: currentPath,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: NavBackButton(parentPath: parentPath),
            title: Text('scanner_history_title'.tr()),
            actions: [
              if (widget.packageName != null)
                IconButton(
                  onPressed: () => context.push(
                    RoutePaths.scannerSenderDetail(widget.packageName!),
                  ),
                  icon: const Icon(Icons.app_shortcut),
                  tooltip: 'scanner_open_sender'.tr(),
                ),
              IconButton(
                onPressed: () => context.push(RoutePaths.scannerBlockRules),
                icon: const Icon(Icons.filter_alt_off_outlined),
                tooltip: 'scanner_block_rules_title'.tr(),
              ),
            ],
          ),
          body: SafaehContentBand(
            railAware: true,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final f in [
                        'all',
                        'added',
                        'pending',
                        'blocked',
                        'dismissed',
                        'ignored',
                      ])
                        FilterChip(
                          label: Text('scanner_history_$f'.tr()),
                          selected: _filter == f,
                          onSelected: (_) => setState(() {
                            _filter = f;
                            _limit = scannerLogPageSize;
                          }),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: AsyncValueBuilder(
                    value: logsAsync,
                    data: (context, logs) {
                      if (logs.isEmpty) {
                        return ScannerEmptyState(
                          icon: Icons.history,
                          title: 'scanner_history_empty'.tr(),
                        );
                      }
                      final hasMore = logs.length >= _limit;
                      return ListView.builder(
                        itemCount: logs.length + (hasMore ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (i == logs.length) {
                            return Padding(
                              padding: const EdgeInsets.all(16),
                              child: OutlinedButton(
                                onPressed: () => setState(
                                  () => _limit += scannerLogPageSize,
                                ),
                                child: Text('scanner_load_more'.tr()),
                              ),
                            );
                          }
                          return ScannerLogTile(
                            log: logs[i],
                            showSender: widget.packageName == null,
                            historyPackage: widget.packageName,
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
