import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_settings_framework/flutter_settings_framework.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:uuid/uuid.dart';

import '../../../../domain/domain.dart';
import '../../../auth/auth_providers.dart';
import '../../../database/database_providers.dart';
import '../../../database/sync_errors.dart';
import '../../../navigation/app_router.dart';
import '../../../navigation/decorative_route.dart';
import '../../../repository/repository_providers.dart';
import '../../../services/connectivity_service.dart';
import '../../../settings/providers/settings_framework_providers.dart';
import 'tool_result.dart';

const _providerNames = <String>{
  'effectiveLocalOnly',
  'localOnly',
  'receiptScanMode',
  'cloudAvailable',
  'syncStatus',
  'dataSyncService',
  'currentRoute',
  'isAuthenticated',
};

const _seedScenarios = <String>{'demo_group'};

void registerStateTools(McpServer server, ProviderContainer container) {
  server.registerTool(
    'settings_list',
    description: 'List registered settings and their current values.',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final settings = container.read(hisabSettingsProvidersProvider);
      if (settings == null) return mcpJsonError('Settings are not initialized');
      final entries = <Map<String, dynamic>>[];
      for (final setting in settings.registry.settings) {
        if (setting is ActionSetting) continue;
        entries.add({
          'key': setting.key,
          'type': setting.type.name,
          'section': setting.section,
          'value': _jsonSafe(settings.controller.getByKey(setting.key)),
        });
      }
      return mcpJsonOk({'settings': entries, 'count': entries.length});
    },
  );

  server.registerTool(
    'settings_get',
    description: 'Read one setting by key.',
    inputSchema: JsonSchema.object(
      properties: {'key': JsonSchema.string(description: 'Setting key')},
      required: ['key'],
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final key = mcpStringArg(args, 'key')?.trim() ?? '';
      final settings = container.read(hisabSettingsProvidersProvider);
      if (settings == null) return mcpJsonError('Settings are not initialized');
      final setting = _settingByKey(settings.registry, key);
      if (setting == null) return mcpJsonError('Unknown setting', details: key);
      return mcpJsonOk({
        'key': key,
        'type': setting.type.name,
        'value': _jsonSafe(settings.controller.getByKey(key)),
      });
    },
  );

  server.registerTool(
    'settings_set',
    description: 'Set a registered setting. Action settings are refused.',
    inputSchema: JsonSchema.object(
      properties: {
        'key': JsonSchema.string(description: 'Setting key'),
        'value': JsonSchema.anyOf([
          JsonSchema.string(),
          JsonSchema.number(),
          JsonSchema.boolean(),
          JsonSchema.array(items: JsonSchema.string()),
          JsonSchema.nullValue(),
        ]),
      },
      required: ['key', 'value'],
    ),
    annotations: const ToolAnnotations(
      destructiveHint: true,
      readOnlyHint: false,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final key = mcpStringArg(args, 'key')?.trim() ?? '';
      final settings = container.read(hisabSettingsProvidersProvider);
      if (settings == null) return mcpJsonError('Settings are not initialized');
      final setting = _settingByKey(settings.registry, key);
      if (setting == null) return mcpJsonError('Unknown setting', details: key);
      if (setting is ActionSetting) {
        return mcpJsonError('Cannot set an action setting', details: key);
      }
      final coerced = _coerceSettingValue(setting, args['value']);
      if (coerced is _CoerceError) {
        return mcpJsonError(coerced.message, details: key);
      }
      final ok = await settings.controller.setByKey(key, coerced);
      if (!ok) return mcpJsonError('Setting rejected', details: key);
      return mcpJsonOk({
        'key': key,
        'value': _jsonSafe(settings.controller.getByKey(key)),
      });
    },
  );

  server.registerTool(
    'providers_read',
    description:
        'Read a curated Riverpod value: effectiveLocalOnly, localOnly, '
        'receiptScanMode, cloudAvailable, syncStatus, dataSyncService, '
        'currentRoute, isAuthenticated.',
    inputSchema: JsonSchema.object(
      properties: {
        'name': JsonSchema.string(
          description: 'Allow-listed provider name',
          enumValues: _providerNames.toList()..sort(),
        ),
      },
      required: ['name'],
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final name = mcpStringArg(args, 'name')?.trim() ?? '';
      if (!_providerNames.contains(name)) {
        return mcpJsonError(
          'Unknown provider',
          details: {'name': name, 'allowed': _providerNames.toList()..sort()},
        );
      }
      try {
        return mcpJsonOk({
          'name': name,
          'value': _readProvider(container, name),
        });
      } catch (error) {
        return mcpJsonError('Provider read failed', details: error.toString());
      }
    },
  );

  server.registerTool(
    'seed_demo_data',
    description:
        'Insert demo rows through repositories so they enqueue on pending_writes. '
        'Scenario: demo_group (group + two people + one expense).',
    inputSchema: JsonSchema.object(
      properties: {
        'scenario': JsonSchema.string(
          description: 'Seed scenario',
          enumValues: _seedScenarios.toList(),
        ),
      },
    ),
    annotations: const ToolAnnotations(
      destructiveHint: true,
      readOnlyHint: false,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final scenario = mcpStringArg(args, 'scenario')?.trim() ?? 'demo_group';
      if (!_seedScenarios.contains(scenario)) {
        return mcpJsonError(
          'Unknown scenario',
          details: {'scenario': scenario, 'allowed': _seedScenarios.toList()},
        );
      }
      try {
        return mcpJsonOk(await _seedDemoGroup(container));
      } catch (error) {
        return mcpJsonError('Seed failed', details: error.toString());
      }
    },
  );
}

SettingDefinition? _settingByKey(SettingsRegistry registry, String key) {
  for (final setting in registry.settings) {
    if (setting.key == key) return setting;
  }
  return null;
}

Object? _readProvider(ProviderContainer container, String name) {
  switch (name) {
    case 'effectiveLocalOnly':
      return container.read(effectiveLocalOnlyProvider);
    case 'localOnly':
      return container.read(localOnlyProvider);
    case 'receiptScanMode':
      return container.read(receiptScanModeProvider);
    case 'cloudAvailable':
      return cloudAvailable;
    case 'syncStatus':
      return container.read(syncStatusProvider).name;
    case 'dataSyncService':
      final sync = container.read(dataSyncServiceProvider.notifier);
      return {
        'isPaused': sync.isPaused,
        'status': container.read(syncStatusProvider).name,
        'errorKind': container.read(syncErrorKindProvider)?.name,
      };
    case 'currentRoute':
      return goRouterVisiblePath(container.read(routerProvider));
    case 'isAuthenticated':
      return container.read(isAuthenticatedProvider);
    default:
      return null;
  }
}

Future<Map<String, dynamic>> _seedDemoGroup(ProviderContainer container) async {
  final groups = container.read(groupRepositoryProvider);
  final expenses = container.read(expenseRepositoryProvider);
  final participants = container.read(participantRepositoryProvider);
  final groupId = await groups.create(
    'MCP Demo',
    'USD',
    initialParticipants: const ['Alex', 'Sam'],
  );
  final people = await participants.getByGroupId(groupId);
  if (people.isEmpty) {
    throw StateError('Demo group created without participants');
  }
  final now = DateTime.now().toUtc();
  final expenseId = await expenses.create(
    Expense(
      id: const Uuid().v4(),
      groupId: groupId,
      payerParticipantId: people.first.id,
      amountCents: 1250,
      currencyCode: 'USD',
      title: 'MCP demo lunch',
      date: now,
      splitType: SplitType.equal,
      splitShares: const {},
      createdAt: now,
      updatedAt: now,
    ),
  );
  return {
    'scenario': 'demo_group',
    'groupId': groupId,
    'participantIds': people.map((person) => person.id).toList(),
    'expenseId': expenseId,
  };
}

Object _coerceSettingValue(SettingDefinition setting, Object? raw) {
  switch (setting.type) {
    case SettingType.bool:
      if (raw is bool) return raw;
      if (raw is String) {
        final lower = raw.toLowerCase();
        if (lower == 'true' || lower == '1') return true;
        if (lower == 'false' || lower == '0') return false;
      }
      return const _CoerceError('Expected a boolean');
    case SettingType.int:
    case SettingType.color:
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      if (raw is String) {
        final parsed = int.tryParse(raw);
        if (parsed != null) return parsed;
      }
      return const _CoerceError('Expected an integer');
    case SettingType.double:
      if (raw is num) return raw.toDouble();
      if (raw is String) {
        final parsed = double.tryParse(raw);
        if (parsed != null) return parsed;
      }
      return const _CoerceError('Expected a number');
    case SettingType.stringList:
      if (raw is List) {
        return raw.map((item) => item.toString()).toList();
      }
      if (raw is String) return <String>[raw];
      return const _CoerceError('Expected a string list');
    case SettingType.string:
      if (raw == null) return const _CoerceError('Expected a string');
      return raw.toString();
    case SettingType.action:
      return const _CoerceError('Cannot set an action setting');
  }
}

Object? _jsonSafe(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return value;
  }
  if (value is Iterable) return value.map(_jsonSafe).toList();
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), _jsonSafe(item)));
  }
  return value.toString();
}

class _CoerceError {
  const _CoerceError(this.message);
  final String message;
}
