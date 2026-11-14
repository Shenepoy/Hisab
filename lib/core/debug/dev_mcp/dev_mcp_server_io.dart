import 'package:flutter/foundation.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mcp_dart/mcp_dart.dart';

import '../integration_test_mode.dart';
import '../is_flutter_test.dart';
import 'dev_mcp_config.dart';
import 'dev_mcp_status.dart';
import 'tools/app_tools.dart';
import 'tools/cloud_tools.dart';
import 'tools/db_tools.dart';
import 'tools/log_tools.dart';
import 'tools/state_tools.dart';

Future<void> startDevMcp(ProviderContainer container, {String? dbPath}) async {
  if (!shouldStartDevMcp(
    debugMode: kDebugMode,
    isWeb: kIsWeb,
    flutterTest: isFlutterTest,
    integrationTest: isIntegrationTestMode,
  )) {
    return;
  }

  try {
    final host = '127.0.0.1';
    final port = hisabMcpPort;
    final server = StreamableMcpServer(
      serverFactory: (_) => _buildServer(container, dbPath: dbPath),
      host: host,
      port: port,
      path: hisabMcpPath,
      enableJsonResponse: true,
      enableDnsRebindingProtection: true,
      allowedHosts: {
        'localhost',
        '127.0.0.1',
        'localhost:$port',
        '127.0.0.1:$port',
      },
      allowedOrigins: {'http://localhost:$port', 'http://127.0.0.1:$port'},
    );
    await server.start();
    final url = 'http://$host:${server.boundPort}$hisabMcpPath';
    final status = DevMcpStatus(
      running: true,
      port: server.boundPort,
      url: url,
    );
    devMcpStatusListenable.value = status;
    Log.info('Dev MCP listening on $url — ${status.adbForwardCommand}');
  } catch (error, stackTrace) {
    devMcpStatusListenable.value = DevMcpStatus(
      running: false,
      port: hisabMcpPort,
      error: error.toString(),
    );
    Log.warning(
      'Dev MCP failed to start',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

McpServer _buildServer(ProviderContainer container, {String? dbPath}) {
  final server = McpServer(
    const Implementation(name: 'hisab-app', version: '1.0.0'),
    options: const McpServerOptions(protocol: McpProtocol.stable),
  );
  registerDbTools(server, container);
  registerStateTools(server, container);
  registerLogTools(server);
  registerCloudTools(server, container);
  registerAppTools(server, container, dbPath: dbPath);
  return server;
}
