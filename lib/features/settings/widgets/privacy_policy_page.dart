import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/decorative_route.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/theme/theme_config.dart';

class PrivacyPolicyPage extends StatefulWidget {
  const PrivacyPolicyPage({super.key});

  @override
  State<PrivacyPolicyPage> createState() => _PrivacyPolicyPageState();
}

class _PrivacyPolicyPageState extends State<PrivacyPolicyPage> {
  String _parentPath(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return RoutePaths.settings;
    return RoutePaths.privacyPolicyParentPath(
      router.routerDelegate.currentConfiguration.uri,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final parentPath = _parentPath(context);

    final router = GoRouter.maybeOf(context);
    return NavBackScope(
      parentPath: parentPath,
      currentPath: router == null
          ? RoutePaths.privacyPolicy
          : goRouterVisiblePath(router),
      child: LayoutBuilder(
        builder: (context, layoutConstraints) {
          return Scaffold(
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
              title: Text('privacy_policy'.tr()),
              leading: NavBackButton(parentPath: parentPath),
            ),
            body: SafaehContentBand(
              railAware: true,
              child: ListView(
                padding: const EdgeInsets.all(ThemeConfig.spacingM),
                children: [
                  Text(
                    'privacy_policy_last_updated'.tr(),
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: ThemeConfig.spacingL),
                  _buildSection(
                    context,
                    title: 'privacy_policy_intro_title'.tr(),
                    body: 'privacy_policy_intro_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_permissions_title'.tr(),
                    body: 'privacy_policy_permissions_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_data_collection_title'.tr(),
                    body: 'privacy_policy_data_collection_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_data_storage_title'.tr(),
                    body: 'privacy_policy_data_storage_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_data_usage_title'.tr(),
                    body: 'privacy_policy_data_usage_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_third_party_title'.tr(),
                    body: 'privacy_policy_third_party_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_data_sharing_title'.tr(),
                    body: 'privacy_policy_data_sharing_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_data_security_title'.tr(),
                    body: 'privacy_policy_data_security_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_user_rights_title'.tr(),
                    body: 'privacy_policy_user_rights_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_data_retention_title'.tr(),
                    body: 'privacy_policy_data_retention_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_children_title'.tr(),
                    body: 'privacy_policy_children_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_changes_title'.tr(),
                    body: 'privacy_policy_changes_body'.tr(),
                  ),
                  _buildSection(
                    context,
                    title: 'privacy_policy_contact_title'.tr(),
                    body: 'privacy_policy_contact_body'.tr(),
                  ),
                  const SizedBox(height: ThemeConfig.spacingXL),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: ThemeConfig.spacingL),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: ThemeConfig.spacingS),
          Text(
            body,
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
