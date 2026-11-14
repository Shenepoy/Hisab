import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../utils/error_report_helper.dart';
import 'toast.dart';

/// Shared loading content for async/loading states.
// ignore: constant_identifier_names
const LoadingContent = SafaehLoadingBody();

/// Shared error content for async/error states.
class ErrorContentWidget extends StatelessWidget {
  const ErrorContentWidget({
    super.key,
    this.message,
    this.titleKey = 'generic_error',
    this.onRetry,
    this.onGoHome,
    this.details,
    this.stackTrace,
    this.summaryEnglish,
  });

  final String? message;
  final String titleKey;
  final VoidCallback? onRetry;
  final VoidCallback? onGoHome;
  final String? details;
  final StackTrace? stackTrace;
  final String? summaryEnglish;

  @override
  Widget build(BuildContext context) {
    final displayMessage = message ?? titleKey.tr();
    return SafaehErrorBody(
      title: titleKey.tr(),
      message: message,
      retryLabel: onRetry == null ? null : 'retry'.tr(),
      onRetry: onRetry,
      homeLabel: onGoHome == null ? null : 'go_home'.tr(),
      onGoHome: onGoHome,
      extraActions: [
        TextButton.icon(
          onPressed: () => shareErrorReport(
            context,
            message: displayMessage,
            details: details,
            stackTrace: stackTrace,
            summaryEnglish: summaryEnglish,
          ),
          icon: const Icon(Icons.share, size: 20),
          label: Text('share'.tr()),
        ),
        FilledButton.tonalIcon(
          onPressed: () => openErrorReportGitHubIssue(
            context,
            message: displayMessage,
            details: details,
            stackTrace: stackTrace,
            summaryEnglish: summaryEnglish,
            onCopied: () {
              if (context.mounted) {
                context.showSuccess('logs_copied_paste'.tr());
              }
            },
          ),
          icon: const Icon(Icons.bug_report_outlined, size: 20),
          label: Text('report_issue'.tr()),
        ),
      ],
    );
  }
}
