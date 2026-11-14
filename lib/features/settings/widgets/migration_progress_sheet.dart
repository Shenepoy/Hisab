import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/migration_service.dart';
import '../../../core/widgets/sheet_helpers.dart';

/// Progress UI while migrating local data to the cloud account.
class MigrationProgressSheet extends StatefulWidget {
  const MigrationProgressSheet({super.key, required this.migrationService});

  final MigrationService migrationService;

  @override
  State<MigrationProgressSheet> createState() => _MigrationProgressSheetState();
}

class _MigrationProgressSheetState extends State<MigrationProgressSheet> {
  int _completed = 0;
  int _total = 1;

  @override
  void initState() {
    super.initState();
    _runMigration();
  }

  Future<void> _runMigration() async {
    final result = await widget.migrationService.migrateLocalToOnline(
      onProgress: (completed, total) {
        if (mounted) {
          setState(() {
            _completed = completed;
            _total = total;
          });
        }
      },
    );
    if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _total > 0 ? _completed / _total : 0.0;
    return buildSheetShell(
      context,
      title: 'migration_title'.tr(),
      showTitleInBody: false,
      actions: const [],
      body: SheetContentPanel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('migration_uploading'.tr()),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 8),
            Text('$_completed / $_total'),
          ],
        ),
      ),
    );
  }
}
