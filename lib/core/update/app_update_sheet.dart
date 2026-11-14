/// Modal that shows version notes and drives download / install.
library;

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../layout/responsive_sheet.dart';
import '../widgets/toast.dart';
import 'app_update_controller.dart';
import 'app_update_models.dart';
import 'app_update_providers.dart';

Future<void> showAppUpdateSheet(BuildContext context, WidgetRef ref) {
  return showResponsiveSheet<void>(
    context: context,
    title: 'update_dialog_title'.tr(),
    child: const AppUpdateSheetBody(),
  );
}

class AppUpdateSheetBody extends ConsumerWidget {
  const AppUpdateSheetBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(appUpdateControllerProvider.notifier);
    final state = ref.watch(appUpdateControllerProvider);
    final offer = state.offer;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (offer != null) ...[
            Text(
              'update_version_available'.tr(
                namedArgs: {'version': offer.version},
              ),
              style: theme.textTheme.titleMedium,
            ),
            if (offer.releaseNotes != null &&
                offer.releaseNotes!.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'update_release_notes'.tr(),
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Text(offer.releaseNotes!.trim()),
                ),
              ),
            ],
          ] else if (state.phase == AppUpdatePhase.checking)
            Text('checking_for_updates'.tr())
          else if (state.phase == AppUpdatePhase.error)
            Text(
              (state.errorMessage ?? 'update_failed').tr(),
              style: TextStyle(color: theme.colorScheme.error),
            )
          else
            Text('no_update_available'.tr()),
          if (state.errorMessage != null &&
              offer != null &&
              (state.phase == AppUpdatePhase.awaitingPermission ||
                  state.phase == AppUpdatePhase.readyToInstall ||
                  state.phase == AppUpdatePhase.error)) ...[
            const SizedBox(height: 12),
            Text(
              state.errorMessage!.tr(),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
          if (state.phase == AppUpdatePhase.downloading ||
              state.phase == AppUpdatePhase.verifying) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: state.progress),
            const SizedBox(height: 8),
            Text(
              state.phase == AppUpdatePhase.verifying
                  ? 'update_verifying'.tr()
                  : 'update_download_progress'.tr(
                      namedArgs: {
                        'percent': ((state.progress ?? 0) * 100)
                            .round()
                            .toString(),
                      },
                    ),
            ),
          ],
          const SizedBox(height: 20),
          _actionButton(context, controller, state),
        ],
      ),
    );
  }

  Widget _actionButton(
    BuildContext context,
    AppUpdateController controller,
    AppUpdateState state,
  ) {
    final offer = state.offer;
    if (offer == null) {
      return const SizedBox.shrink();
    }
    switch (state.phase) {
      case AppUpdatePhase.available:
        return FilledButton(
          onPressed: () => _run(context, controller.startUpdate),
          child: Text('update_now'.tr()),
        );
      case AppUpdatePhase.readyToInstall:
        return FilledButton(
          onPressed: () => _run(context, controller.completeInstall),
          child: Text('update_install'.tr()),
        );
      case AppUpdatePhase.awaitingPermission:
        return FilledButton(
          onPressed: () => _run(context, controller.completeInstall),
          child: Text('update_grant_permission'.tr()),
        );
      case AppUpdatePhase.downloading:
      case AppUpdatePhase.verifying:
      case AppUpdatePhase.installing:
      case AppUpdatePhase.checking:
        return const FilledButton(onPressed: null, child: Text('…'));
      case AppUpdatePhase.error:
      case AppUpdatePhase.idle:
        return const SizedBox.shrink();
    }
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    await action();
    if (!context.mounted) return;
    final state = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(appUpdateControllerProvider);
    if (state.phase == AppUpdatePhase.error && state.errorMessage != null) {
      context.showToast(state.errorMessage!.tr());
    }
  }
}
