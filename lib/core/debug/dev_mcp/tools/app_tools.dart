import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../build_env.dart';
import '../../../navigation/app_router.dart';
import '../../../navigation/decorative_route.dart';
import '../../../settings/providers/settings_framework_providers.dart';
import 'tool_result.dart';

void registerAppTools(
  McpServer server,
  ProviderContainer container, {
  String? dbPath,
}) {
  server.registerTool(
    'app_info',
    description: 'Package, build defines, and local database path.',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final info = await PackageInfo.fromPlatform();
      return mcpJsonOk({
        'appName': info.appName,
        'packageName': info.packageName,
        'version': info.version,
        'buildNumber': info.buildNumber,
        'hisabEnv': hisabEnv,
        'hisabDistribution': hisabDistribution.name,
        'isStagingBuild': isStagingBuild,
        'cloudAvailable': cloudAvailable,
        'effectiveLocalOnly': container.read(effectiveLocalOnlyProvider),
        'dbPath': dbPath,
      });
    },
  );

  server.registerTool(
    'navigate',
    description: 'GoRouter.go to an in-app path (must start with /).',
    inputSchema: JsonSchema.object(
      properties: {
        'route': JsonSchema.string(description: 'Absolute GoRouter path'),
      },
      required: ['route'],
    ),
    callback: (args, extra) async {
      final route = mcpStringArg(args, 'route')?.trim() ?? '';
      if (!route.startsWith('/')) {
        return mcpJsonError('route must start with /', details: route);
      }
      try {
        container.read(routerProvider).go(route);
        return mcpJsonOk({
          'ok': true,
          'route': route,
          'visible': goRouterVisiblePath(container.read(routerProvider)),
        });
      } catch (error) {
        return mcpJsonError('Navigate failed', details: error.toString());
      }
    },
  );
}
