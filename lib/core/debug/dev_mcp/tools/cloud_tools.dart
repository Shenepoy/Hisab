import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../build_env.dart';
import '../../../database/database_providers.dart';
import '../../../database/sync_errors.dart';
import '../../../services/connectivity_service.dart';
import '../../../settings/providers/settings_framework_providers.dart';
import '../../../settings/settings_definitions.dart';
import '../../../telemetry/posthog_config.dart';
import '../../../telemetry/posthog_service.dart';
import 'tool_result.dart';

const _hostedTables = <String>{
  'groups',
  'group_members',
  'participants',
  'expenses',
  'payment_destinations',
  'payment_destination_group_shares',
  'expense_tags',
  'household_balance_reassignments',
  'group_invites',
  'invite_usages',
  'user_notifications',
};

void registerCloudTools(McpServer server, ProviderContainer container) {
  server.registerTool(
    'cloud_status',
    description:
        'Cloud backend, session, env, and local-only flags for this process.',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final backend = cloudBackend;
      final user = backend?.auth.currentUser;
      final session = backend?.auth.currentSession;
      return mcpJsonOk({
        'cloudAvailable': cloudAvailable,
        'hisabEnv': hisabEnv,
        'hisabDistribution': hisabDistribution.name,
        'isStagingBuild': isStagingBuild,
        'localOnly': container.read(localOnlyProvider),
        'effectiveLocalOnly': container.read(effectiveLocalOnlyProvider),
        'authenticated': backend?.auth.isAuthenticated ?? false,
        'userId': user?.id,
        'sessionExpiresAt': session?.expiresAt?.toIso8601String(),
        'supabaseUrl': const String.fromEnvironment('SUPABASE_URL'),
      });
    },
  );

  server.registerTool(
    'sync_now',
    description: 'Run DataSyncService.syncNow() (push outbox + fetch).',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    callback: (args, extra) async {
      try {
        await container.read(dataSyncServiceProvider.notifier).syncNow();
        return mcpJsonOk({
          'ok': true,
          'status': container.read(syncStatusProvider).name,
          'errorKind': container.read(syncErrorKindProvider)?.name,
        });
      } catch (error) {
        return mcpJsonError('Sync failed', details: error.toString());
      }
    },
  );

  server.registerTool(
    'cloud_select',
    description:
        'SELECT from a hosted table as the signed-in user (RLS applies).',
    inputSchema: JsonSchema.object(
      properties: {
        'table': JsonSchema.string(description: 'Hosted table name'),
        'filters': JsonSchema.object(
          description: 'Column equality filters',
          additionalProperties: true,
        ),
        'limit': JsonSchema.integer(
          description: 'Max rows (1-500, default 200)',
        ),
      },
      required: ['table'],
    ),
    annotations: const ToolAnnotations(readOnlyHint: true, openWorldHint: true),
    callback: (args, extra) async {
      if (!cloudAvailable) return mcpJsonError('No cloud backend registered');
      if (!(cloudBackend?.auth.isAuthenticated ?? false)) {
        return mcpJsonError('Not signed in');
      }
      final table = mcpStringArg(args, 'table')?.trim() ?? '';
      if (!_hostedTables.contains(table)) {
        return mcpJsonError(
          'Table is not allow-listed for cloud_select',
          details: {'table': table, 'allowed': _hostedTables.toList()..sort()},
        );
      }
      final filters = mcpMapArg(args, 'filters');
      final limit = mcpClampLimit(args);
      try {
        var query = Supabase.instance.client.from(table).select();
        for (final entry in filters.entries) {
          query = query.eq(entry.key, entry.value);
        }
        final rows = await query.limit(limit);
        return mcpJsonOk({'table': table, 'rows': rows, 'count': rows.length});
      } catch (error) {
        return mcpJsonError('cloud_select failed', details: error.toString());
      }
    },
  );

  server.registerTool(
    'edge_function_invoke',
    description: 'Invoke a Supabase edge function as the signed-in user.',
    inputSchema: JsonSchema.object(
      properties: {
        'name': JsonSchema.string(description: 'Function name'),
        'body': JsonSchema.object(
          description: 'JSON body',
          additionalProperties: true,
        ),
      },
      required: ['name'],
    ),
    callback: (args, extra) async {
      if (!cloudAvailable) return mcpJsonError('No cloud backend registered');
      if (!(cloudBackend?.auth.isAuthenticated ?? false)) {
        return mcpJsonError('Not signed in');
      }
      final name = mcpStringArg(args, 'name')?.trim() ?? '';
      if (name.isEmpty) return mcpJsonError('name is required');
      final body = mcpMapArg(args, 'body');
      try {
        final response = await Supabase.instance.client.functions.invoke(
          name,
          body: body.isEmpty ? null : body,
        );
        return mcpJsonOk({'status': response.status, 'data': response.data});
      } catch (error) {
        return mcpJsonError(
          'edge_function_invoke failed',
          details: error.toString(),
        );
      }
    },
  );

  server.registerTool(
    'posthog_status',
    description:
        'PostHog configuration and distinct id for this debug session.',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final settings = container.read(hisabSettingsProvidersProvider);
      final telemetryEnabled = settings?.controller.get(
        telemetryEnabledSettingDef,
      );
      String? distinctId;
      if (PosthogService.isReady) {
        try {
          distinctId = await Posthog().getDistinctId();
        } catch (_) {
          distinctId = null;
        }
      }
      return mcpJsonOk({
        'configured': isPosthogConfigured,
        'ready': PosthogService.isReady,
        'telemetryEnabled': telemetryEnabled,
        'distinctId': distinctId,
        'host': posthogHost,
        'hisabDistribution': hisabDistribution.name,
        'hisabEnv': hisabEnv,
      });
    },
  );
}
