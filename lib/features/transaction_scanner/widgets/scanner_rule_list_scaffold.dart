import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/async_value_builder.dart';

/// Scaffold shared by the sender, filter, and template list pages: app bar
/// with optional subtitle, async list with loading/error/empty handling, and a
/// content-aligned add button.
class ScannerRuleListScaffold<T> extends StatelessWidget {
  const ScannerRuleListScaffold({
    super.key,
    required this.title,
    required this.parentPath,
    required this.currentPath,
    this.subtitle,
    required this.items,
    required this.itemBuilder,
    required this.emptyState,
    this.onAdd,
    this.actions,
    this.header,
  });

  final String title;
  final String parentPath;
  final String currentPath;
  final String? subtitle;
  final AsyncValue<List<T>> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget emptyState;
  final VoidCallback? onAdd;
  final List<Widget>? actions;

  /// Optional widget rendered above the list (filters, summaries).
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return NavBackScope(
      parentPath: parentPath,
      currentPath: currentPath,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) {
          return Scaffold(
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: contentAreaWidth,
              leading: NavBackButton(parentPath: parentPath),
              title: subtitle == null
                  ? Text(title)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title),
                        Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
              actions: actions,
            ),
            body: SafaehContentBand(
              railAware: true,
              child: AsyncValueBuilder<List<T>>(
                value: items,
                data: (context, list) {
                  if (list.isEmpty && header == null) return emptyState;
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: list.length + (header == null ? 0 : 1),
                    itemBuilder: (context, index) {
                      if (header != null) {
                        if (index == 0) return header!;
                        index -= 1;
                      }
                      return itemBuilder(context, list[index]);
                    },
                  );
                },
              ),
            ),
            floatingActionButtonLocation: SafaehContentAlignedFabLocation.of(
              context,
              contentAreaWidth: contentAreaWidth,
            ),
            floatingActionButton: onAdd == null
                ? null
                : AppFab(icon: Icons.add, onPressed: onAdd!),
          );
        },
      ),
    );
  }
}
