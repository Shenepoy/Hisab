import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:safaeh/safaeh.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/billing/widgets/billing_plus_card.dart';
import '../database/sync_errors.dart';
import '../layout/responsive_sheet.dart';
import '../services/connectivity_service.dart';
import '../services/firebase_status_client.dart';
import '../services/status_page_client.dart';
import '../services/cloud_health_client.dart';
import 'sheet_helpers.dart';

const _supabaseStatusUrl = 'https://status.supabase.com';
const _firebaseStatusUrl = 'https://status.firebase.google.com';

/// Hours window for "recent" incidents in the modal.
const _recentIncidentsHours = 6;

/// Shows a bottom sheet with backend and Firebase status, links to status
/// pages, and recent incidents. Call from [SyncStatusChip] onTap.
///
/// The hosted-backend rows are hidden entirely in an offline build, which has
/// no backend whose status could be relevant.
void showServicesStatusSheet(BuildContext context, WidgetRef ref) {
  showResponsiveSheet<void>(
    context: context,
    title: 'services_status_title'.tr(),
    isScrollControlled: true,
    useSafeArea: true,
    centerInFullViewport: false,
    child: _ServicesStatusSheet(ref: ref),
  );
}

class _ServicesStatusSheet extends ConsumerStatefulWidget {
  const _ServicesStatusSheet({required this.ref});
  final WidgetRef ref;

  @override
  ConsumerState<_ServicesStatusSheet> createState() =>
      _ServicesStatusSheetState();
}

class _ServicesStatusSheetState extends ConsumerState<_ServicesStatusSheet> {
  Future<StatusPageResult>? _supabaseFuture;
  Future<FirebaseStatusResult>? _firebaseFuture;
  Future<CloudHealthResult>? _projectHealthFuture;

  @override
  void initState() {
    super.initState();
    if (cloudAvailable) {
      _supabaseFuture = fetchSupabaseStatus();
      _projectHealthFuture = fetchCloudHealth();
    }
    _firebaseFuture = fetchFirebaseStatus();
  }

  @override
  Widget build(BuildContext context) {
    final syncStatus = ref.watch(syncStatusForDisplayProvider);
    final syncErrorKind = ref.watch(syncErrorKindProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return buildSheetShell(
      context,
      title: 'services_status_title'.tr(),
      showTitleInBody: false,
      actions: const [],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          _SyncStatusLine(status: syncStatus),
          if (syncErrorKind == CloudErrorKind.quotaExceeded) ...[
            const SizedBox(height: 12),
            SafaehInlineBanner(
              message: 'services_status_quota_hint'.tr(),
              tone: SafaehBannerTone.warning,
              icon: Icons.workspace_premium_outlined,
              actions: [
                FilledButton.tonal(
                  onPressed: () => showBillingPlusSheet(context, ref),
                  child: Text('hisab_plus_upgrade'.tr()),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'services_status_services'.tr(),
            style: theme.textTheme.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (cloudAvailable) ...[
            FutureBuilder<StatusPageResult>(
              future: _supabaseFuture,
              builder: (context, snapshot) {
                return _ServiceRow(
                  name: 'service_supabase'.tr(),
                  result: snapshot.data,
                  statusPageUrl: _supabaseStatusUrl,
                );
              },
            ),
            const SizedBox(height: 12),
            FutureBuilder<CloudHealthResult>(
              future: _projectHealthFuture,
              builder: (context, snapshot) {
                return _ProjectHealthRow(result: snapshot.data);
              },
            ),
            const SizedBox(height: 12),
          ],
          FutureBuilder<FirebaseStatusResult>(
            future: _firebaseFuture,
            builder: (context, snapshot) {
              return _FirebaseServiceRow(
                name: 'service_firebase'.tr(),
                result: snapshot.data,
                statusPageUrl: _firebaseStatusUrl,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SyncStatusLine extends StatelessWidget {
  const _SyncStatusLine({required this.status});
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    if (status == SyncStatus.localOnly) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final (label, icon) = switch (status) {
      SyncStatus.connected => (
        'sync_connected'.tr(),
        Icons.cloud_done_outlined,
      ),
      SyncStatus.syncing => ('sync_syncing'.tr(), Icons.sync),
      SyncStatus.offline => ('sync_offline'.tr(), Icons.cloud_off_outlined),
      SyncStatus.syncFailed => ('sync_failed'.tr(), Icons.cloud_off_outlined),
      SyncStatus.localOnly => ('', Icons.storage),
    };
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Text(
          '${'services_status_app_sync'.tr()}: $label',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.name,
    required this.result,
    required this.statusPageUrl,
  });

  final String name;
  final StatusPageResult? result;
  final String statusPageUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    String statusText;
    Color statusColor;

    if (result == null) {
      statusText = 'services_status_loading'.tr();
      statusColor = cs.onSurfaceVariant;
    } else if (result is StatusPageFailure) {
      statusText = 'services_status_unable_to_load'.tr();
      statusColor = cs.error;
    } else {
      final summary = result! as StatusPageSummary;
      statusText = _statusDescription(summary.status.indicator);
      statusColor = _statusColor(summary.status.indicator, cs);
    }

    final recentIncidents = result is StatusPageSummary
        ? _recentIncidents((result as StatusPageSummary).incidents)
        : <StatusPageIncident>[];

    // Kuma-style: status dot on left, name + status, link on right
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _openUrl(context, statusPageUrl),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Status dot (Kuma-style indicator)
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.4),
                          blurRadius: 4,
                          spreadRadius: 0,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.open_in_new, size: 18, color: cs.primary),
                ],
              ),
              // Always show recent section (Kuma-style): list incidents or "None"
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'services_status_recent_incidents'.tr(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (recentIncidents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'services_status_no_incidents'.tr(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ...recentIncidents
                          .take(3)
                          .map(
                            (i) => Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '• ${i.name}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _statusDescription(String indicator) {
    return switch (indicator) {
      'none' => 'services_status_operational'.tr(),
      'minor' => 'services_status_degraded'.tr(),
      'major' || 'critical' => 'services_status_major_outage'.tr(),
      _ => 'services_status_operational'.tr(),
    };
  }

  static Color _statusColor(String indicator, ColorScheme cs) {
    return switch (indicator) {
      'none' => cs.primary,
      'minor' => cs.tertiary,
      'major' || 'critical' => cs.error,
      _ => cs.onSurfaceVariant,
    };
  }

  static List<StatusPageIncident> _recentIncidents(
    List<StatusPageIncident> incidents,
  ) {
    final cutoff = DateTime.now().subtract(
      const Duration(hours: _recentIncidentsHours),
    );
    return incidents
        .where((i) => i.updatedAt != null && i.updatedAt!.isAfter(cutoff))
        .toList();
  }

  static Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class _FirebaseServiceRow extends StatelessWidget {
  const _FirebaseServiceRow({
    required this.name,
    required this.result,
    required this.statusPageUrl,
  });

  final String name;
  final FirebaseStatusResult? result;
  final String statusPageUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    String statusText;
    Color statusColor;

    if (result == null) {
      statusText = 'services_status_loading'.tr();
      statusColor = cs.onSurfaceVariant;
    } else if (result is FirebaseStatusFailure) {
      statusText = 'services_status_unable_to_load'.tr();
      statusColor = cs.error;
    } else {
      final summary = result! as FirebaseStatusSummary;
      statusText = summary.operational
          ? 'services_status_operational'.tr()
          : 'services_status_degraded'.tr();
      statusColor = summary.operational ? cs.primary : cs.tertiary;
    }

    final recentIncidents = result is FirebaseStatusSummary
        ? (result as FirebaseStatusSummary).recentIncidents
        : <FirebaseIncident>[];

    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _openUrl(context, statusPageUrl),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.4),
                          blurRadius: 4,
                          spreadRadius: 0,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.open_in_new, size: 18, color: cs.primary),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'services_status_recent_incidents'.tr(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (recentIncidents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'services_status_no_incidents'.tr(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ...recentIncidents
                          .take(3)
                          .map(
                            (i) => Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '• ${i.name}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

/// Row for this app's cloud data availability (user-facing; no admin links).
class _ProjectHealthRow extends StatelessWidget {
  const _ProjectHealthRow({required this.result});

  final CloudHealthResult? result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    late final String statusText;
    late final Color statusColor;
    String? hint;

    if (result == null) {
      statusText = 'services_status_loading'.tr();
      statusColor = cs.onSurfaceVariant;
    } else if (result!.status == CloudHealthStatus.paused) {
      statusText = 'services_status_project_paused'.tr();
      statusColor = cs.error;
      hint = 'services_status_project_paused_hint'.tr();
    } else if (result!.status == CloudHealthStatus.active) {
      statusText = 'services_status_project_active'.tr();
      statusColor = cs.primary;
    } else {
      // Unreachable or not configured — same user-facing "unavailable".
      statusText = 'services_status_project_unreachable'.tr();
      statusColor = cs.error;
      hint = 'services_status_project_unreachable_hint'.tr();
    }

    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: statusColor.withValues(alpha: 0.4),
                        blurRadius: 4,
                        spreadRadius: 0,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'service_supabase_project'.tr(),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        statusText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (hint != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 24),
                child: Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
