import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dev_mcp_server_stub.dart'
    if (dart.library.io) 'dev_mcp_server_io.dart'
    as impl;

/// In-app debug MCP. No-ops on web, tests, and release builds.
class DevMcpServer {
  DevMcpServer._();

  static final DevMcpServer instance = DevMcpServer._();

  Future<void> start(ProviderContainer container, {String? dbPath}) {
    return impl.startDevMcp(container, dbPath: dbPath);
  }
}
