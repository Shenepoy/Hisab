import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/guest/guest_account_coordinator.dart';
import '../../../core/auth/sign_in_sheet.dart';
import '../widgets/guest_join_identity_sheet.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/navigation/invite_auth_helpers.dart';
import '../../../core/navigation/invite_nav_redirect.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/utils/error_report_helper.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/toast.dart';
import '../../../core/repository/repository_providers.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../domain/domain.dart';
import '../providers/group_invite_provider.dart';
import '../providers/invite_preview_provider.dart';
import '../providers/groups_provider.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

/// Shown when a post-frame [GoRouter.go] did not leave the page (web/router edge cases).
Widget _inviteStalledNavigationBody(
  BuildContext context, {
  required VoidCallback onPrimary,
  required String primaryLabelKey,
  required VoidCallback onGoHome,
}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'invite_navigation_stalled_hint'.tr(),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: onPrimary, child: Text(primaryLabelKey.tr())),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onGoHome,
            icon: const Icon(Icons.home_outlined, size: 20),
            label: Text('go_home'.tr()),
          ),
        ],
      ),
    ),
  );
}

class InviteAcceptPage extends ConsumerStatefulWidget {
  final String token;

  const InviteAcceptPage({super.key, required this.token});

  @override
  ConsumerState<InviteAcceptPage> createState() => _InviteAcceptPageState();
}

class _InviteAcceptPageState extends ConsumerState<InviteAcceptPage> {
  bool _accepting = false;
  String? _error;
  bool _didAttemptWebPreviewRedirect = false;
  bool _didAttemptPreviewRedirectForNotOnboarded = false;
  bool _didAttemptAutoJoin = false;
  bool _didScheduleAutoJoin = false;
  bool _didScheduleUnauthResume = false;
  bool _didPrepareInviteEntry = false;

  bool _shouldAutoRedirectToPreview(InviteAccessMode? mode) =>
      mode == InviteAccessMode.readonlyOnly;

  /// Set when accept fails because user is already a member; enables "Open Group" action.
  String? _alreadyMemberGroupId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prepareInviteEntry();
      if (!mounted || widget.token.isEmpty) return;
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: RoutePaths.home,
        currentPath: RoutePaths.inviteAccept(widget.token),
      );
    });
  }

  void _prepareInviteEntry() {
    if (!mounted || _didPrepareInviteEntry) return;
    if (widget.token.isEmpty) {
      _didPrepareInviteEntry = true;
      return;
    }
    // Settings may not be ready on the first frame — retry next frame.
    if (ref.read(hisabSettingsProvidersProvider) == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _prepareInviteEntry(),
      );
      return;
    }
    _didPrepareInviteEntry = true;
    // Invite openers want online features; persist token for OAuth/reload.
    prepareInviteOnlineMode(ref);
    persistPendingInviteToken(ref, widget.token);
    final auth = cloudBackend?.auth;
    if (auth != null && !ref.read(isAuthenticatedProvider)) {
      unawaited(() async {
        final restored = await GuestAccountCoordinator(auth: auth)
            .continueFromWebIfPossible();
        if (!restored || !mounted) return;
        await _maybeAutoJoinFromAuth(context);
      }());
    }
  }

  _InviteAcceptErrorKind _classifyInviteAcceptError(Object error) {
    if (error is CloudException && error.isAuthError) {
      return _InviteAcceptErrorKind.unauthenticated;
    }
    final dynamic d = error;
    int? statusCode;
    String? code;
    String? message;
    String? details;
    String? hint;
    try {
      if (d.status is int) statusCode = d.status as int;
      if (d.statusCode is int) statusCode = d.statusCode as int;
      if (d.code is String) code = d.code as String;
      if (d.message is String) message = d.message as String;
      if (d.details is String) details = d.details as String;
      if (d.hint is String) hint = d.hint as String;
    } catch (e) {
      Log.debug('Invite error field probe failed', error: e);
    }

    if (statusCode == 401 || statusCode == 403) {
      return _InviteAcceptErrorKind.unauthenticated;
    }
    final combined = <String>[
      error.toString(),
      ...[message, details, hint].whereType<String>(),
    ].join(' | ').toLowerCase();
    final normalizedCode = code?.toUpperCase();

    if (normalizedCode == 'UNAUTHENTICATED' ||
        combined.contains('unauthenticated') ||
        combined.contains('not authenticated')) {
      return _InviteAcceptErrorKind.unauthenticated;
    }
    if (normalizedCode == 'ALREADY_MEMBER' ||
        combined.contains('already a member of this group')) {
      return _InviteAcceptErrorKind.alreadyMember;
    }
    if (normalizedCode == 'INVITE_INVALID_OR_EXPIRED' ||
        normalizedCode == 'INVITE_INACTIVE' ||
        normalizedCode == 'INVITE_MAX_USES' ||
        combined.contains('invalid or expired invite') ||
        combined.contains('invite is not active') ||
        combined.contains('invite has reached max uses')) {
      return _InviteAcceptErrorKind.invalidOrExpired;
    }
    return _InviteAcceptErrorKind.unknown;
  }

  String _errorMessageForDisplay(Object error) {
    final dynamic d = error;
    try {
      if (d.message is String && (d.message as String).trim().isNotEmpty) {
        return d.message as String;
      }
    } catch (e) {
      Log.debug('Invite error message probe failed', error: e);
    }
    return error.toString();
  }

  @override
  Widget build(BuildContext context) {
    return NavBackScope(
      parentPath: RoutePaths.home,
      currentPath: widget.token.isEmpty
          ? '/invite'
          : RoutePaths.inviteAccept(widget.token),
      onBack: () => _dismissInvite(context),
      child: _buildInviteBody(context),
    );
  }

  Widget _buildInviteBody(BuildContext context) {
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    final hasNetwork = ref.watch(connectivityProvider);
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final onboardingCompleted = ref.watch(onboardingCompletedProvider);
    final inviteAsync = ref.watch(inviteByTokenProvider(widget.token));

    // Not onboarded and not authenticated: resolve via anon preview, then sign-in.
    if (!onboardingCompleted &&
        !isAuthenticated &&
        cloudAvailable &&
        !localOnly) {
      if (widget.token.isEmpty) {
        return LayoutBuilder(
          builder: (context, layoutConstraints) {
            return Scaffold(
              appBar: SafaehContentAlignedAppBar.forContentArea(
                context,
                contentAreaWidth: layoutConstraints.maxWidth,
                title: Text('invite'.tr()),
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => _dismissInvite(context),
                ),
              ),
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.link_off,
                      size: 64,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'invite_expired'.tr(),
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => _dismissInvite(context),
                      child: Text('go_home'.tr()),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }
      final previewAsync = ref.watch(invitePreviewDataProvider(widget.token));
      return LayoutBuilder(
        builder: (context, layoutConstraints) {
          return Scaffold(
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
              title: Text('invite'.tr()),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => _dismissInvite(context),
              ),
            ),
            body: previewAsync.when(
              data: (preview) {
                if (preview != null) {
                  final shouldAutoPreview = _shouldAutoRedirectToPreview(
                    preview.invite.accessMode,
                  );
                  if (shouldAutoPreview &&
                      !_didAttemptPreviewRedirectForNotOnboarded) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      if (_didAttemptPreviewRedirectForNotOnboarded) return;
                      setState(
                        () => _didAttemptPreviewRedirectForNotOnboarded = true,
                      );
                      if (mounted) {
                        context.go(RoutePaths.invitePreview(widget.token));
                      }
                    });
                  }
                  if (shouldAutoPreview &&
                      _didAttemptPreviewRedirectForNotOnboarded) {
                    return _inviteStalledNavigationBody(
                      context,
                      onPrimary: () =>
                          context.go(RoutePaths.invitePreview(widget.token)),
                      primaryLabelKey: 'invite_preview_open_group',
                      onGoHome: () => _dismissInvite(context),
                    );
                  }
                  if (preview.invite.accessMode ==
                          InviteAccessMode.readonlyJoin ||
                      preview.invite.accessMode == InviteAccessMode.standard) {
                    return SafaehContentBand(
                      railAware: true,
                      child: _buildInviteContent(
                        context,
                        preview.invite,
                        preview.group,
                      ),
                    );
                  }
                  return const Center(child: CircularProgressIndicator());
                }
                // Preview unavailable — stay on invite and offer sign-in (no onboarding).
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'invite_web_heading'.tr(),
                          style: Theme.of(context).textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'invite_web_message'.tr(),
                          style: Theme.of(context).textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),
                        FilledButton.icon(
                          onPressed: () => _openSignInForInvite(context),
                          icon: const Icon(Icons.login),
                          label: Text('invite_web_sign_in'.tr()),
                        ),
                        if (cloudAvailable) ...[
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => _joinAsGuest(context),
                            child: Text('invite_join_without_account'.tr()),
                          ),
                        ],
                        const SizedBox(height: 16),
                        TextButton.icon(
                          onPressed: () => _dismissInvite(context),
                          icon: const Icon(Icons.home_outlined, size: 20),
                          label: Text('go_home'.tr()),
                        ),
                      ],
                    ),
                  ),
                );
              },
              loading: () => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 24),
                    TextButton.icon(
                      onPressed: () => _dismissInvite(context),
                      icon: const Icon(Icons.home_outlined, size: 20),
                      label: Text('go_home'.tr()),
                    ),
                  ],
                ),
              ),
              error: (e, st) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ErrorContentWidget(
                        message: e.toString(),
                        details: e.toString(),
                        stackTrace: st,
                        onRetry: () => ref.invalidate(
                          invitePreviewDataProvider(widget.token),
                        ),
                        onGoHome: () => _dismissInvite(context),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _openSignInForInvite(context),
                        icon: const Icon(Icons.login),
                        label: Text('invite_web_sign_in'.tr()),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      );
    }

    // Local-only: invite openers with Supabase available are being flipped online
    // in initState — show a short loading state instead of the offline dead-end.
    if (localOnly) {
      if (cloudAvailable && widget.token.isNotEmpty) {
        return LayoutBuilder(
          builder: (context, layoutConstraints) {
            return Scaffold(
              appBar: SafaehContentAlignedAppBar.forContentArea(
                context,
                contentAreaWidth: layoutConstraints.maxWidth,
                title: Text('invite'.tr()),
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => _dismissInvite(context),
                ),
              ),
              body: const Center(child: CircularProgressIndicator()),
            );
          },
        );
      }
      return LayoutBuilder(
        builder: (context, layoutConstraints) {
          return Scaffold(
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
              title: Text('invite'.tr()),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => _dismissInvite(context),
              ),
            ),
            body: (!cloudAvailable || !hasNetwork)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'invite_requires_online'.tr(),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  )
                : inviteAsync.when(
                    data: (data) {
                      if (data == null) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.link_off,
                                size: 64,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'invite_expired'.tr(),
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        );
                      }
                      if (data.invite.accessMode == InviteAccessMode.standard) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'invite_requires_online'.tr(),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                        );
                      }
                      final shouldAutoPreview = _shouldAutoRedirectToPreview(
                        data.invite.accessMode,
                      );
                      if (shouldAutoPreview && !_didAttemptWebPreviewRedirect) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          if (_didAttemptWebPreviewRedirect) return;
                          setState(() => _didAttemptWebPreviewRedirect = true);
                          if (mounted) {
                            context.go(RoutePaths.invitePreview(widget.token));
                          }
                        });
                        return const Center(child: CircularProgressIndicator());
                      }
                      return SafaehContentBand(
                        railAware: true,
                        child: _buildInviteContent(
                          context,
                          data.invite,
                          data.group,
                        ),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, st) {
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
                            inviteByTokenProvider(widget.token),
                          ),
                          onGoHome: () => _dismissInvite(context),
                        ),
                      );
                    },
                  ),
          );
        },
      );
    }

    // Shared signed-out landing for standard invites (web + native).
    if (!isAuthenticated) {
      return LayoutBuilder(
        builder: (context, layoutConstraints) {
          return Scaffold(
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
              title: Text('invite'.tr()),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => _dismissInvite(context),
              ),
            ),
            body: inviteAsync.when(
              data: (data) {
                if (data == null) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.link_off,
                          size: 64,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'invite_expired'.tr(),
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 24),
                        TextButton.icon(
                          onPressed: () => _dismissInvite(context),
                          icon: const Icon(Icons.home_outlined, size: 20),
                          label: Text('go_home'.tr()),
                        ),
                      ],
                    ),
                  );
                }
                if (data.invite.accessMode == InviteAccessMode.standard) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'invite_web_heading'.tr(),
                            style: Theme.of(context).textTheme.headlineSmall,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'invite_web_message'.tr(),
                            style: Theme.of(context).textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 32),
                          FilledButton.icon(
                            onPressed: () => _openSignInForInvite(context),
                            icon: const Icon(Icons.login),
                            label: Text('invite_web_sign_in'.tr()),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final shouldAutoPreview = _shouldAutoRedirectToPreview(
                  data.invite.accessMode,
                );
                final router = GoRouter.maybeOf(context);
                if (router != null &&
                    shouldAutoPreview &&
                    !_didAttemptWebPreviewRedirect) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    if (_didAttemptWebPreviewRedirect) return;
                    setState(() => _didAttemptWebPreviewRedirect = true);
                    if (mounted) {
                      context.go(RoutePaths.invitePreview(widget.token));
                    }
                  });
                  return const Center(child: CircularProgressIndicator());
                }
                return SafaehContentBand(
                  railAware: true,
                  child: _buildInviteContent(context, data.invite, data.group),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) {
                if (!isAuthenticated) {
                  return _InvitePreviewFallbackOnError(
                    token: widget.token,
                    inviteError: e,
                    inviteStack: st,
                    onRetry: () =>
                        ref.invalidate(inviteByTokenProvider(widget.token)),
                    onGoHome: () => _dismissInvite(context),
                  );
                }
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
                    onRetry: () =>
                        ref.invalidate(inviteByTokenProvider(widget.token)),
                    onGoHome: () => _dismissInvite(context),
                  ),
                );
              },
            ),
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, layoutConstraints) {
        return Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: layoutConstraints.maxWidth,
            title: Text('invite'.tr()),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => _dismissInvite(context),
            ),
          ),
          body: SafaehContentBand(
            railAware: true,
            child: inviteAsync.when(
              data: (data) {
                if (data == null) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.link_off,
                          size: 64,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'invite_expired'.tr(),
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 24),
                        TextButton.icon(
                          onPressed: () => _dismissInvite(context),
                          icon: const Icon(Icons.home_outlined, size: 20),
                          label: Text('go_home'.tr()),
                        ),
                      ],
                    ),
                  );
                }
                return _buildInviteContent(context, data.invite, data.group);
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) {
                if (!isAuthenticated) {
                  return _InvitePreviewFallbackOnError(
                    token: widget.token,
                    inviteError: e,
                    inviteStack: st,
                    onRetry: () =>
                        ref.invalidate(inviteByTokenProvider(widget.token)),
                    onGoHome: () => _dismissInvite(context),
                  );
                }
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
                    onRetry: () =>
                        ref.invalidate(inviteByTokenProvider(widget.token)),
                    onGoHome: () => _dismissInvite(context),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildInviteContent(
    BuildContext context,
    GroupInvite invite,
    Group group,
  ) {
    final theme = Theme.of(context);
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final localOnly = ref.watch(effectiveLocalOnlyProvider);
    final isReadonlyJoin = invite.accessMode == InviteAccessMode.readonlyJoin;
    final isReadonlyOnly = invite.accessMode == InviteAccessMode.readonlyOnly;
    final showReadonlyBanner = isReadonlyJoin || isReadonlyOnly;
    final canAcceptInvite = !isReadonlyOnly;
    final showJoinCta = isReadonlyJoin && !isAuthenticated;
    final showJoinForceOnlineCta =
        isReadonlyJoin && isAuthenticated && localOnly;

    // Resume view+join after login/register without an extra Accept tap.
    final settings = ref.read(hisabSettingsProvidersProvider);
    final autoJoinFlag =
        settings != null &&
        ref.read(settings.provider(pendingInviteAutoJoinSettingDef));
    if (shouldAutoJoinInvite(
      autoJoinFlag: autoJoinFlag,
      isAuthenticated: isAuthenticated,
      localOnly: localOnly,
      canAcceptInvite: canAcceptInvite,
      alreadyAttempted:
          _didAttemptAutoJoin || _accepting || _didScheduleAutoJoin,
    )) {
      // Defer provider writes (_consumeAutoJoinFlag) until after build.
      _didScheduleAutoJoin = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _maybeAutoJoin(context, invite, group);
      });
    } else {
      final resume = unauthenticatedAutoJoinResume(
        autoJoinFlag: autoJoinFlag,
        isAuthenticated: isAuthenticated,
        localOnly: localOnly,
        canAcceptInvite: canAcceptInvite,
        alreadyAttempted: _didAttemptAutoJoin || _didScheduleUnauthResume,
      );
      if (resume != InviteUnauthResumeAction.none) {
        _didScheduleUnauthResume = true;
        // Mark attempted only when we actually open sign-in.
        // If auth lands before the frame callback, fall through to auto-join.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _didAttemptAutoJoin || _accepting) return;
          final settingsNow = ref.read(hisabSettingsProvidersProvider);
          final autoJoinNow =
              settingsNow != null &&
              ref.read(settingsNow.provider(pendingInviteAutoJoinSettingDef));
          final action = unauthenticatedAutoJoinResume(
            autoJoinFlag: autoJoinNow,
            isAuthenticated: ref.read(isAuthenticatedProvider),
            localOnly: ref.read(effectiveLocalOnlyProvider),
            canAcceptInvite: canAcceptInvite,
            alreadyAttempted: false,
          );
          switch (action) {
            case InviteUnauthResumeAction.signIn:
              _didAttemptAutoJoin = true;
              unawaited(_signInThenAcceptIfPossible(context));
            case InviteUnauthResumeAction.none:
              // Auth may have completed between build and frame.
              _maybeAutoJoin(context, invite, group);
          }
        });
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'invite_to_group_prefix'.tr(),
                        style: theme.textTheme.titleLarge,
                      ),
                      SafaehUserText(
                        group.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: _alreadyMemberGroupId != null
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (showReadonlyBanner) ...[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  isReadonlyOnly
                      ? 'invite_preview_readonly_only_message'.tr()
                      : 'invite_preview_readonly_join_message'.tr(),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          ],
          const SizedBox(height: 32),
          if (_alreadyMemberGroupId != null)
            FilledButton(
              onPressed: () {
                markInviteOnboardingDone(ref);
                _clearPendingInviteState();
                context.go(RoutePaths.groupDetail(_alreadyMemberGroupId!));
              },
              child: Text('open_group'.tr()),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showReadonlyBanner) ...[
                  OutlinedButton(
                    onPressed: () =>
                        context.push(RoutePaths.invitePreview(widget.token)),
                    child: Text('invite_preview_open_group'.tr()),
                  ),
                  const SizedBox(height: 12),
                ],
                if (showJoinForceOnlineCta)
                  FilledButton(
                    onPressed: _accepting
                        ? null
                        : () => _joinForceOnlineThenAccept(context, group),
                    child: _accepting
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text('invite_preview_join_cta'.tr()),
                  )
                else if (showJoinCta) ...[
                  FilledButton(
                    onPressed: () => _joinViaSignIn(context),
                    child: Text('invite_preview_join_cta'.tr()),
                  ),
                  if (cloudAvailable) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _joinAsGuest(context, group: group),
                      child: Text('invite_join_without_account'.tr()),
                    ),
                  ],
                ] else if (canAcceptInvite)
                  FilledButton(
                    onPressed: _accepting
                        ? null
                        : () => _accept(context, group),
                    child: _accepting
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text('accept_invite'.tr()),
                  )
                else
                  OutlinedButton(
                    onPressed: null,
                    child: Text('accept_invite'.tr()),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  void _clearAutoJoinFlag() {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) return;
    ref
        .read(settings.provider(pendingInviteAutoJoinSettingDef).notifier)
        .set(false);
  }

  /// Clear token + auto-join + invite last-route before leaving /invite/*.
  void _clearPendingInviteState() {
    clearInviteFlowState(ref);
  }

  void _dismissInvite(BuildContext context) {
    _clearPendingInviteState();
    context.go(RoutePaths.home);
  }

  bool _consumeAutoJoinFlag() {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) return false;
    final enabled = ref.read(
      settings.provider(pendingInviteAutoJoinSettingDef),
    );
    if (enabled) {
      ref
          .read(settings.provider(pendingInviteAutoJoinSettingDef).notifier)
          .set(false);
    }
    return enabled;
  }

  /// View+join: after login/register, accept once and open the group.
  /// Must not write providers during [build]; call from a post-frame callback.
  void _maybeAutoJoin(BuildContext context, GroupInvite invite, Group group) {
    if (_didAttemptAutoJoin || _accepting) {
      // Leave schedule flag alone — another path owns the attempt.
      return;
    }
    if (invite.accessMode == InviteAccessMode.readonlyOnly) {
      _didScheduleAutoJoin = false;
      return;
    }
    if (!ref.read(isAuthenticatedProvider)) {
      // Allow rebuild to reschedule once auth arrives (magic-link warm resume).
      _didScheduleAutoJoin = false;
      return;
    }
    if (ref.read(effectiveLocalOnlyProvider)) {
      prepareInviteOnlineMode(ref);
      if (ref.read(effectiveLocalOnlyProvider)) {
        _didScheduleAutoJoin = false;
        return;
      }
    }
    if (!_consumeAutoJoinFlag()) {
      _didScheduleAutoJoin = false;
      return;
    }
    _didAttemptAutoJoin = true;
    unawaited(_accept(context, group));
  }

  Future<void> _joinAsGuest(BuildContext context, {Group? group}) async {
    final auth = cloudBackend?.auth;
    if (auth == null || !cloudAvailable) return;
    final identity = await showGuestJoinIdentitySheet(
      context,
      token: widget.token,
    );
    if (identity == null || !context.mounted) return;
    try {
      await GuestAccountCoordinator(
        auth: auth,
      ).joinAsGuest(name: identity.name, participantId: identity.participantId);
      markInviteOnboardingDone(ref);
      prepareInviteOnlineMode(ref);
      final target =
          group ??
          (await ref.read(inviteByTokenProvider(widget.token).future))?.group;
      if (target == null || !context.mounted) return;
      await _accept(context, target, guestIdentity: identity);
    } catch (error, stackTrace) {
      Log.warning(
        'Guest invite join failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  void _joinViaSignIn(BuildContext context) {
    prepareInviteJoinPending(ref, widget.token);
    unawaited(_signInThenAcceptIfPossible(context));
  }

  Future<void> _joinForceOnlineThenAccept(
    BuildContext context,
    Group group,
  ) async {
    prepareInviteOnlineMode(ref);
    prepareInviteJoinPending(ref, widget.token);
    await _accept(context, group);
  }

  Future<void> _signInThenAcceptIfPossible(BuildContext context) async {
    prepareInviteJoinPending(ref, widget.token);
    final result = await showSignInSheet(context, ref);
    switch (result) {
      case SignInResult.success:
        // Let auto-join own acceptance (single-flight via _accepting).
        markInviteOnboardingDone(ref);
        prepareInviteJoinPending(ref, widget.token);
        _didAttemptAutoJoin = false;
        _didScheduleAutoJoin = false;
        await ref.read(dataSyncServiceProvider.notifier).syncNow();
        if (context.mounted) await _maybeAutoJoinFromAuth(context);
        break;
      case SignInResult.pendingRedirect:
      case SignInResult.pendingEmailLink:
        // Keep auto-join; allow resume after email/OAuth returns.
        prepareInviteJoinPending(ref, widget.token);
        _didAttemptAutoJoin = false;
        _didScheduleAutoJoin = false;
        _didScheduleUnauthResume = false;
        break;
      case SignInResult.cancelled:
        _clearAutoJoinFlag();
        _didAttemptAutoJoin = false;
        _didScheduleAutoJoin = false;
        _didScheduleUnauthResume = false;
        if (context.mounted) context.showToast('sign_in_required'.tr());
        break;
    }
  }

  Future<void> _openSignInForInvite(BuildContext context) async {
    prepareInviteJoinPending(ref, widget.token);
    final result = await showSignInSheet(context, ref);
    switch (result) {
      case SignInResult.success:
        markInviteOnboardingDone(ref);
        prepareInviteJoinPending(ref, widget.token);
        _didAttemptAutoJoin = false;
        _didScheduleAutoJoin = false;
        await ref.read(dataSyncServiceProvider.notifier).syncNow();
        if (context.mounted) await _maybeAutoJoinFromAuth(context);
        break;
      case SignInResult.pendingRedirect:
      case SignInResult.pendingEmailLink:
        prepareInviteJoinPending(ref, widget.token);
        _didAttemptAutoJoin = false;
        _didScheduleAutoJoin = false;
        _didScheduleUnauthResume = false;
        break;
      case SignInResult.cancelled:
        _clearAutoJoinFlag();
        _didAttemptAutoJoin = false;
        _didScheduleAutoJoin = false;
        _didScheduleUnauthResume = false;
        if (context.mounted) context.showToast('sign_in_required'.tr());
        break;
    }
  }

  Future<void> _maybeAutoJoinFromAuth(BuildContext context) async {
    try {
      final data = await ref.read(inviteByTokenProvider(widget.token).future);
      if (!mounted || !context.mounted || data == null) return;
      _maybeAutoJoin(context, data.invite, data.group);
    } catch (e, st) {
      Log.warning(
        'Invite auto-join after auth failed to load invite',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _accept(
    BuildContext context,
    Group group, {
    GuestJoinIdentity? guestIdentity,
  }) async {
    if (_accepting) return;
    _accepting = true;
    _didAttemptAutoJoin = true;

    if (!ref.read(isAuthenticatedProvider)) {
      prepareInviteJoinPending(ref, widget.token);
      final result = await showSignInSheet(context, ref);
      switch (result) {
        case SignInResult.success:
          markInviteOnboardingDone(ref);
          await ref.read(dataSyncServiceProvider.notifier).syncNow();
          break;
        case SignInResult.pendingRedirect:
        case SignInResult.pendingEmailLink:
          prepareInviteJoinPending(ref, widget.token);
          // Allow auto-join / retry after email/OAuth returns.
          _accepting = false;
          _didAttemptAutoJoin = false;
          _didScheduleAutoJoin = false;
          _didScheduleUnauthResume = false;
          return;
        case SignInResult.cancelled:
          _clearAutoJoinFlag();
          _accepting = false;
          _didAttemptAutoJoin = false;
          _didScheduleAutoJoin = false;
          _didScheduleUnauthResume = false;
          if (context.mounted) context.showToast('sign_in_required'.tr());
          return;
      }
    }

    // Online is required to accept; flip if still local-only.
    prepareInviteOnlineMode(ref);
    if (ref.read(effectiveLocalOnlyProvider)) {
      if (mounted) {
        setState(() {
          _accepting = false;
          _error = 'invite_requires_online'.tr();
        });
      } else {
        _accepting = false;
      }
      return;
    }

    if (mounted) {
      setState(() {
        _error = null;
        _alreadyMemberGroupId = null;
      });
    } else {
      _error = null;
      _alreadyMemberGroupId = null;
    }

    try {
      final profile = ref.read(authServiceProvider).getUserProfile();
      final name = profile?.name?.trim();
      final displayName = (name != null && name.isNotEmpty)
          ? name
          : (ref.read(currentUserProvider)?.email ?? 'group_member'.tr());
      final repo = ref.read(groupInviteRepositoryProvider);
      final groupId = await repo.accept(
        widget.token,
        participantId: guestIdentity?.participantId,
        newParticipantName: guestIdentity == null
            ? displayName
            : guestIdentity.name,
      );
      final resolvedName = guestIdentity?.displayName?.trim();
      if (resolvedName != null && resolvedName.isNotEmpty) {
        await ref.read(authServiceProvider).updateProfile(name: resolvedName);
      }
      TelemetryService.sendEvent('invite_accepted', {
        'groupId': groupId,
      }, enabled: ref.read(telemetryEnabledProvider));
      Log.info('Invite accepted: token=${widget.token} groupId=$groupId');
      Log.info('Syncing after invite accept (groupId=$groupId)');
      await ref.read(dataSyncServiceProvider.notifier).syncNow();
      // Ensure group is in local DB so GroupDetailPage does not redirect to home.
      const maxAttempts = 3;
      const retryDelay = Duration(milliseconds: 450);
      Group? groupInDb;
      for (var i = 0; i < maxAttempts; i++) {
        groupInDb = await ref.read(groupRepositoryProvider).getById(groupId);
        if (groupInDb != null) break;
        if (i < maxAttempts - 1) await Future.delayed(retryDelay);
      }
      if (groupInDb == null) {
        Log.info(
          'Group $groupId not in DB after $maxAttempts attempts, syncing once more',
        );
        await ref.read(dataSyncServiceProvider.notifier).syncNow();
      }
      Log.info('Sync after invite complete, navigating to group $groupId');
      // Must mark onboarded before leaving invite, or router bounces to onboarding.
      markInviteOnboardingDone(ref);
      // Must clear before go() — leftover pending token redirects /groups → /invite.
      _clearPendingInviteState();
      if (context.mounted) {
        context.go(RoutePaths.groupDetail(groupId));
      }
    } catch (e, st) {
      Log.warning('Invite accept or sync failed', error: e, stackTrace: st);
      final errorKind = _classifyInviteAcceptError(e);
      final errorText = _errorMessageForDisplay(e);
      if (mounted) {
        if (errorKind == _InviteAcceptErrorKind.invalidOrExpired) {
          // The invite may have been consumed/revoked after initial preview.
          ref.invalidate(inviteByTokenProvider(widget.token));
        }
        setState(() {
          if (errorKind == _InviteAcceptErrorKind.alreadyMember) {
            _error = 'invite_already_member'.tr();
            _alreadyMemberGroupId = group.id;
            // Join is done — drop pending so Open Group / leave can't bounce.
            _clearPendingInviteState();
          } else if (errorKind == _InviteAcceptErrorKind.invalidOrExpired) {
            _error = 'invite_expired'.tr();
            _clearPendingInviteState();
          } else {
            _error = errorKind == _InviteAcceptErrorKind.unauthenticated
                ? 'sign_in_required'.tr()
                : errorText;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _accepting = false);
      }
    }
  }
}

/// When inviteByToken failed (e.g. 401) and user is not authenticated, try
/// preview (anon-callable); if preview has data (readonly invite), redirect to
/// group preview so returning users with readonly links still land on preview.
class _InvitePreviewFallbackOnError extends ConsumerStatefulWidget {
  const _InvitePreviewFallbackOnError({
    required this.token,
    required this.inviteError,
    required this.inviteStack,
    required this.onRetry,
    required this.onGoHome,
  });

  final String token;
  final Object inviteError;
  final StackTrace? inviteStack;
  final VoidCallback onRetry;
  final VoidCallback onGoHome;

  @override
  ConsumerState<_InvitePreviewFallbackOnError> createState() =>
      _InvitePreviewFallbackOnErrorState();
}

class _InvitePreviewFallbackOnErrorState
    extends ConsumerState<_InvitePreviewFallbackOnError> {
  bool _didRedirect = false;

  @override
  Widget build(BuildContext context) {
    if (widget.token.isEmpty) {
      return Center(
        child: ErrorContentWidget(
          message: widget.inviteError.toString(),
          details: widget.inviteError.toString(),
          stackTrace: widget.inviteStack,
          onRetry: widget.onRetry,
          onGoHome: widget.onGoHome,
        ),
      );
    }
    final previewAsync = ref.watch(invitePreviewDataProvider(widget.token));
    return previewAsync.when(
      data: (preview) {
        if (preview != null) {
          if (preview.invite.accessMode == InviteAccessMode.readonlyJoin) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'invite_preview_readonly_join_message'.tr(),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () =>
                          context.go(RoutePaths.invitePreview(widget.token)),
                      child: Text('invite_preview_open_group'.tr()),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        // Stay on invite accept with auto-join; parent opens sign-in.
                        prepareInviteJoinPending(ref, widget.token);
                        context.go(RoutePaths.inviteAccept(widget.token));
                      },
                      child: Text('invite_preview_join_cta'.tr()),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!_didRedirect) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (_didRedirect) return;
              setState(() => _didRedirect = true);
              if (mounted) {
                context.go(RoutePaths.invitePreview(widget.token));
              }
            });
          }
          if (_didRedirect) {
            return _inviteStalledNavigationBody(
              context,
              onPrimary: () =>
                  context.go(RoutePaths.invitePreview(widget.token)),
              primaryLabelKey: 'invite_preview_open_group',
              onGoHome: widget.onGoHome,
            );
          }
          return const Center(child: CircularProgressIndicator());
        }
        return Center(
          child: ErrorContentWidget(
            message: widget.inviteError.toString(),
            details: widget.inviteError.toString(),
            stackTrace: widget.inviteStack,
            onRetry: widget.onRetry,
            onGoHome: widget.onGoHome,
          ),
        );
      },
      loading: () => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: widget.onGoHome,
              icon: const Icon(Icons.home_outlined, size: 20),
              label: Text('go_home'.tr()),
            ),
          ],
        ),
      ),
      error: (_, _) => Center(
        child: ErrorContentWidget(
          message: widget.inviteError.toString(),
          details: widget.inviteError.toString(),
          stackTrace: widget.inviteStack,
          onRetry: widget.onRetry,
          onGoHome: widget.onGoHome,
        ),
      ),
    );
  }
}

enum _InviteAcceptErrorKind {
  alreadyMember,
  invalidOrExpired,
  unauthenticated,
  unknown,
}
