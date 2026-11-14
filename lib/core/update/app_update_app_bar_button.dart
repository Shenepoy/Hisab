/// App-bar action shown only while an update is available or in progress.
library;

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_update_models.dart';
import 'app_update_providers.dart';
import 'app_update_sheet.dart';

class AppUpdateAppBarButton extends ConsumerWidget {
  const AppUpdateAppBarButton({super.key, this.visible = true});

  final bool visible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appUpdateControllerProvider);
    if (!visible || !state.showAppBarAction) {
      return const SizedBox.shrink();
    }
    final downloading =
        state.phase == AppUpdatePhase.downloading ||
        state.phase == AppUpdatePhase.verifying;
    return Semantics(
      label: downloading
          ? 'update_download_progress'.tr(
              namedArgs: {
                'percent': ((state.progress ?? 0) * 100).round().toString(),
              },
            )
          : 'update_available_action'.tr(),
      button: true,
      child: IconButton(
        tooltip: 'update_available_action'.tr(),
        onPressed: () => showAppUpdateSheet(context, ref),
        icon: downloading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  value: state.progress,
                ),
              )
            : const Icon(Icons.system_update_alt),
      ),
    );
  }
}
