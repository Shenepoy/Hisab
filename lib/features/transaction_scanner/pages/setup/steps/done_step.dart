import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import 'package:safaeh/safaeh.dart';

import 'setup_step_widgets.dart';

class DoneStep extends StatelessWidget {
  final VoidCallback onFinish;
  final bool finishing;
  final String? error;

  const DoneStep({
    super.key,
    required this.onFinish,
    required this.finishing,
    required this.error,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetupStepTitle(
          'scanner_setup_done_title'.tr(),
          icon: Icons.check_circle,
          iconColor: theme.colorScheme.success,
        ),
        const SizedBox(height: 12),
        Text('scanner_setup_done_ready'.tr(), style: theme.textTheme.bodyLarge),
        if (error != null) ...[
          const SizedBox(height: 16),
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                error!,
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
            ),
          ),
        ],
        const Spacer(),
        SetupContinueButton(
          onPressed: onFinish,
          busy: finishing,
          label: 'scanner_setup_finish'.tr(),
        ),
      ],
    );
  }
}
