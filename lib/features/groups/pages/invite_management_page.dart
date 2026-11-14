import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

import 'package:hisab_backend/hisab_backend.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/layout/responsive_sheet.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/repository/repository_providers.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/utils/error_report_helper.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../../../domain/domain.dart';
import '../providers/group_invite_provider.dart';
import '../providers/group_member_provider.dart';
import '../providers/groups_provider.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';

import '../utils/invite_share_helper.dart';
import '../widgets/create_invite_sheet.dart';

class InviteManagementPage extends ConsumerStatefulWidget {
  final String groupId;
  const InviteManagementPage({super.key, required this.groupId});

  @override
  ConsumerState<InviteManagementPage> createState() =>
      _InviteManagementPageState();
}

class _InviteManagementPageState extends ConsumerState<InviteManagementPage> {
  InviteStatus? _filter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: RoutePaths.groupSettings(widget.groupId),
        currentPath: RoutePaths.groupInvites(widget.groupId),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invitesAsync = ref.watch(invitesByGroupProvider(widget.groupId));
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    final myRoleAsync = localOnly
        ? const AsyncValue<GroupRole?>.data(null)
        : ref.watch(myRoleInGroupProvider(widget.groupId));
    final settingsPath = RoutePaths.groupSettings(widget.groupId);
    final canPop = routerCanPop(context);

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) popOrGo(context, settingsPath);
      },
      child: LayoutBuilder(
        builder: (context, layoutConstraints) {
          return Scaffold(
            floatingActionButtonLocation: SafaehContentAlignedFabLocation.of(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
            ),
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
              title: Text('invite_links'.tr()),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => popOrGo(context, settingsPath),
              ),
            ),
            floatingActionButton: AppFab(
              icon: Icons.add,
              tooltip: 'create_invite'.tr(),
              onPressed: () =>
                  showCreateInviteSheet(context, ref, widget.groupId),
            ),
            body: AsyncValueBuilder(
              value: myRoleAsync,
              data: (context, myRole) {
                final canManageInvites =
                    localOnly ||
                    myRole == GroupRole.owner ||
                    myRole == GroupRole.admin;
                if (!canManageInvites) {
                  return Center(
                    child: ErrorContentWidget(
                      titleKey: 'generic_error',
                      message: 'invite_manage_restricted'.tr(),
                      details: 'invite_manage_restricted'.tr(),
                    ),
                  );
                }
                return SafaehContentBand(
                  railAware: true,
                  child: AsyncValueBuilder(
                    value: invitesAsync,
                    data: (context, invites) {
                      // Sort: active first, then by created_at desc
                      invites.sort((a, b) {
                        final aActive = a.status == InviteStatus.active ? 0 : 1;
                        final bActive = b.status == InviteStatus.active ? 0 : 1;
                        if (aActive != bActive)
                          return aActive.compareTo(bActive);
                        return b.createdAt.compareTo(a.createdAt);
                      });

                      final filtered = _filter == null
                          ? invites
                          : invites.where((i) => i.status == _filter).toList();

                      return Column(
                        children: [
                          // Filter chips
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: ThemeConfig.spacingM,
                              vertical: ThemeConfig.spacingS,
                            ),
                            child: Row(
                              children: [
                                _FilterChip(
                                  label: 'invite_filter_all'.tr(),
                                  count: invites.length,
                                  selected: _filter == null,
                                  onSelected: () =>
                                      setState(() => _filter = null),
                                ),
                                const SizedBox(width: 8),
                                _FilterChip(
                                  label: 'invite_filter_active'.tr(),
                                  count: invites
                                      .where(
                                        (i) => i.status == InviteStatus.active,
                                      )
                                      .length,
                                  selected: _filter == InviteStatus.active,
                                  onSelected: () => setState(
                                    () => _filter = InviteStatus.active,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _FilterChip(
                                  label: 'invite_filter_expired'.tr(),
                                  count: invites
                                      .where(
                                        (i) => i.status == InviteStatus.expired,
                                      )
                                      .length,
                                  selected: _filter == InviteStatus.expired,
                                  onSelected: () => setState(
                                    () => _filter = InviteStatus.expired,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _FilterChip(
                                  label: 'invite_filter_revoked'.tr(),
                                  count: invites
                                      .where(
                                        (i) => i.status == InviteStatus.revoked,
                                      )
                                      .length,
                                  selected: _filter == InviteStatus.revoked,
                                  onSelected: () => setState(
                                    () => _filter = InviteStatus.revoked,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          // List
                          Expanded(
                            child: filtered.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.link_off,
                                          size: 48,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant
                                              .withAlpha(120),
                                        ),
                                        const SizedBox(
                                          height: ThemeConfig.spacingM,
                                        ),
                                        Text(
                                          'invite_empty'.tr(),
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.only(
                                      top: ThemeConfig.spacingS,
                                      bottom: 80,
                                    ),
                                    itemCount: filtered.length,
                                    itemBuilder: (context, i) => _InviteCard(
                                      invite: filtered[i],
                                      groupId: widget.groupId,
                                    ),
                                  ),
                          ),
                        ],
                      );
                    },
                    error: (context, e, st) {
                      sendErrorTelemetryIfOnline(
                        ref,
                        message: e.toString(),
                        details: e.toString(),
                      );
                      return Center(
                        child: ErrorContentWidget(
                          message: e.toString(),
                          details: e.toString(),
                          stackTrace: st,
                          onRetry: () => ref.invalidate(
                            invitesByGroupProvider(widget.groupId),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
              error: (context, e, st) => Center(
                child: ErrorContentWidget(
                  message: e.toString(),
                  details: e.toString(),
                  stackTrace: st,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── Filter Chip ─────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onSelected;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text('$label ($count)'),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
    );
  }
}

// ─── Invite Card ─────────────────────────────────────────────────────────────

class _InviteCard extends ConsumerStatefulWidget {
  final GroupInvite invite;
  final String groupId;

  const _InviteCard({required this.invite, required this.groupId});

  @override
  ConsumerState<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends ConsumerState<_InviteCard> {
  bool _expanded = false;
  bool _actionLoading = false;

  String _inviteUrl(String token) => cloudBackend?.invites.linkFor(token) ?? '';

  Widget _statusChip(BuildContext context) {
    final theme = Theme.of(context);
    final invite = widget.invite;
    Color bg;
    Color fg;
    String text;

    switch (invite.status) {
      case InviteStatus.active:
        bg = theme.colorScheme.primary.withAlpha(30);
        fg = theme.colorScheme.primary;
        text = 'invite_status_active'.tr();
        break;
      case InviteStatus.expired:
        bg = theme.colorScheme.onSurfaceVariant.withAlpha(20);
        fg = theme.colorScheme.onSurfaceVariant;
        text = 'invite_status_expired'.tr();
        break;
      case InviteStatus.maxedOut:
        bg = theme.colorScheme.tertiary.withAlpha(30);
        fg = theme.colorScheme.tertiary;
        text = 'invite_status_maxed'.tr();
        break;
      case InviteStatus.revoked:
        bg = theme.colorScheme.error.withAlpha(30);
        fg = theme.colorScheme.error;
        text = 'invite_status_revoked'.tr();
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: theme.textTheme.labelSmall?.copyWith(color: fg)),
    );
  }

  String _expiryText() {
    final invite = widget.invite;
    if (invite.expiresAt == null) return 'invite_never_expires'.tr();
    if (invite.isExpired) {
      return 'invite_expired_on'.tr(
        args: [DateFormat.yMMMd().format(invite.expiresAt!)],
      );
    }
    final diff = invite.expiresAt!.difference(DateTime.now());
    if (diff.inDays > 0) {
      return 'invite_expires_in_days'.tr(args: ['${diff.inDays}']);
    }
    if (diff.inHours > 0) {
      return 'invite_expires_in_hours'.tr(args: ['${diff.inHours}']);
    }
    return 'invite_expires_in_minutes'.tr(args: ['${diff.inMinutes}']);
  }

  String _usageText() {
    final invite = widget.invite;
    if (invite.maxUses != null) {
      return '${invite.useCount} / ${invite.maxUses}';
    }
    return '${invite.useCount} (${'invite_unlimited'.tr()})';
  }

  Future<void> _toggleActive() async {
    setState(() => _actionLoading = true);
    try {
      final repo = ref.read(groupInviteRepositoryProvider);
      await repo.toggleActive(widget.invite.id, !widget.invite.isActive);
    } catch (e, st) {
      Log.warning('Toggle invite failed', error: e, stackTrace: st);
      if (mounted) {
        context.showError('generic_error'.tr());
      }
    }
    if (mounted) setState(() => _actionLoading = false);
  }

  Future<void> _revoke() async {
    final confirmed = await showConfirmSheet(
      context,
      title: 'invite_revoke_title'.tr(),
      content: 'invite_revoke_confirm'.tr(),
      confirmLabel: 'invite_revoke'.tr(),
      isDestructive: true,
      centerInFullViewport: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _actionLoading = true);
    try {
      await ref.read(groupInviteRepositoryProvider).revoke(widget.invite.id);
    } catch (e, st) {
      Log.warning('Revoke invite failed', error: e, stackTrace: st);
      if (mounted) {
        context.showError('generic_error'.tr());
      }
    }
    if (mounted) setState(() => _actionLoading = false);
  }

  void _showQrCode() {
    final url = _inviteUrl(widget.invite.token);
    showResponsiveSheet<void>(
      context: context,
      title: 'show_qr_code'.tr(),
      centerInFullViewport: true,
      maxHeight: MediaQuery.of(context).size.height * 0.75,
      isScrollControlled: true,
      useSafeArea: true,
      child: _InviteQrSheetContent(url: url),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invite = widget.invite;
    final displayLabel = invite.label?.isNotEmpty == true
        ? invite.label!
        : 'invite_untitled'.tr();

    final colorScheme = theme.colorScheme;
    final radius = BorderRadius.circular(ThemeConfig.radiusL);
    final panel = SafaehAccentSurfaces.flatPanel(
      colorScheme,
      radius: ThemeConfig.radiusL,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ThemeConfig.spacingM,
        vertical: ThemeConfig.spacingXS,
      ),
      child: Material(
        color: panel.color,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: panel.border?.top ?? BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.all(ThemeConfig.spacingM),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: invite.label?.isNotEmpty == true
                                    ? SafaehUserText(
                                        invite.label!,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    : Text(
                                        displayLabel,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                              ),
                              const SizedBox(width: 8),
                              _statusChip(context),
                              if (invite.role == 'admin') ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'group_admin'.tr(),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          // Info row
                          DefaultTextStyle(
                            style: theme.textTheme.bodySmall!.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.people_outline, size: 14),
                                const SizedBox(width: 4),
                                Text(_usageText()),
                                const SizedBox(width: 12),
                                const Icon(Icons.schedule, size: 14),
                                const SizedBox(width: 4),
                                Flexible(child: Text(_expiryText())),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),

                // Expanded section
                if (_expanded) ...[
                  const SizedBox(height: ThemeConfig.spacingS),
                  const Divider(height: 1),
                  const SizedBox(height: ThemeConfig.spacingS),

                  // Created info
                  Text(
                    'invite_created_on'.tr(
                      args: [
                        DateFormat.yMMMd().add_jm().format(invite.createdAt),
                      ],
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: ThemeConfig.spacingS),

                  // Actions
                  if (_actionLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(8.0),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (invite.isUsable) ...[
                          _ActionChip(
                            icon: Icons.copy,
                            label: 'copy_link'.tr(),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _inviteUrl(invite.token)),
                              );
                              context.showSuccess('invite_link_copied'.tr());
                            },
                          ),
                          _ActionChip(
                            icon: Icons.qr_code,
                            label: 'show_qr_code'.tr(),
                            onPressed: _showQrCode,
                          ),
                        ],
                        if (invite.isActive)
                          _ActionChip(
                            icon: Icons.pause,
                            label: 'invite_pause'.tr(),
                            onPressed: _toggleActive,
                          )
                        else if (invite.status == InviteStatus.revoked)
                          _ActionChip(
                            icon: Icons.play_arrow,
                            label: 'invite_resume'.tr(),
                            onPressed: _toggleActive,
                          ),
                        if (invite.isActive)
                          _ActionChip(
                            icon: Icons.block,
                            label: 'invite_revoke'.tr(),
                            onPressed: _revoke,
                            isDestructive: true,
                          ),
                      ],
                    ),

                  // Usage history
                  if (invite.useCount > 0) ...[
                    const SizedBox(height: ThemeConfig.spacingS),
                    const Divider(height: 1),
                    const SizedBox(height: ThemeConfig.spacingS),
                    Text(
                      'invite_usage_history'.tr(),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: ThemeConfig.spacingXS),
                    _UsageHistoryList(
                      inviteId: invite.id,
                      groupId: widget.groupId,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Action Chip ─────────────────────────────────────────────────────────────

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool isDestructive;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isDestructive
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return ActionChip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
      onPressed: onPressed,
      side: BorderSide(
        color: isDestructive
            ? theme.colorScheme.error.withAlpha(80)
            : theme.colorScheme.outlineVariant,
      ),
    );
  }
}

// ─── Usage History List ──────────────────────────────────────────────────────

class _UsageHistoryList extends ConsumerWidget {
  final String inviteId;
  final String groupId;
  const _UsageHistoryList({required this.inviteId, required this.groupId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final usagesAsync = ref.watch(inviteUsagesProvider(inviteId));
    final participantsAsync = ref.watch(participantsByGroupProvider(groupId));

    return usagesAsync.when(
      data: (usages) {
        if (usages.isEmpty) {
          return Text(
            'invite_no_usages'.tr(),
            style: theme.textTheme.bodySmall,
          );
        }
        final participants = switch (participantsAsync) {
          AsyncData(value: final list) => list,
          _ => <Participant>[],
        };
        final userIdToName = <String, String>{
          for (final p in participants)
            if (p.userId != null && p.name.isNotEmpty && p.userId!.isNotEmpty)
              p.userId!: p.name,
        };
        return Column(
          children: usages.map((usage) {
            final dateStr = DateFormat.yMMMd().add_jm().format(
              usage.acceptedAt,
            );
            final realName = userIdToName[usage.userId];
            final displayLabel =
                realName ??
                (usage.userId.length > 8
                    ? '${usage.userId.substring(0, 8)}...'
                    : usage.userId);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(
                    Icons.person_outline,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: realName != null
                        ? SafaehUserText(
                            realName,
                            style: theme.textTheme.bodySmall,
                          )
                        : Text(displayLabel, style: theme.textTheme.bodySmall),
                  ),
                  Text(
                    dateStr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(8.0),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => Text('$e', style: theme.textTheme.bodySmall),
    );
  }
}

/// Bottom sheet content showing invite QR + Copy + Share (admin invite panel).
class _InviteQrSheetContent extends StatefulWidget {
  final String url;

  const _InviteQrSheetContent({required this.url});

  @override
  State<_InviteQrSheetContent> createState() => _InviteQrSheetContentState();
}

class _InviteQrSheetContentState extends State<_InviteQrSheetContent> {
  final GlobalKey _qrKey = GlobalKey();
  static const String _qrCenterLogoAsset = 'assets/Hisab.png';

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: _qrKey,
              child: Builder(
                builder: (context) {
                  final colorScheme = Theme.of(context).colorScheme;
                  const qrSize = 200.0;
                  final logoSize = (qrSize * 0.22).clamp(32.0, 56.0);
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: SizedBox(
                      width: qrSize,
                      height: qrSize,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          PrettyQrView.data(
                            data: widget.url,
                            errorCorrectLevel: QrErrorCorrectLevel.H,
                            decoration: PrettyQrDecoration(
                              shape: PrettyQrSmoothSymbol(
                                color: colorScheme.onSurface,
                              ),
                              background: colorScheme.surface,
                              quietZone: PrettyQrQuietZone.zero,
                            ),
                          ),
                          IgnorePointer(
                            child: Container(
                              width: logoSize,
                              height: logoSize,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: colorScheme.surface,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Image.asset(
                                _qrCenterLogoAsset,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.url,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.url));
                    context.showSuccess('invite_link_copied'.tr());
                  },
                  icon: const Icon(Icons.copy),
                  label: Text('copy_link'.tr()),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _share(context, widget.url),
                  icon: const Icon(Icons.share),
                  label: Text('share'.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _share(BuildContext context, String url) async {
    final boundary =
        _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    await shareInviteLinkWithFallback(
      context,
      url: url,
      shareMessage: 'share_invite_message'.tr(),
      boundary: boundary,
    );
  }
}
