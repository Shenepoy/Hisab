import 'package:flutter/foundation.dart';

import 'dev_mcp_config.dart';

/// Live status shown in the debug menu and logged at startup.
class DevMcpStatus {
  const DevMcpStatus({required this.running, this.port, this.error, this.url});

  final bool running;
  final int? port;
  final String? error;
  final String? url;

  String get adbForwardCommand {
    final forwardedPort = port ?? hisabMcpPort;
    return 'adb forward tcp:$forwardedPort tcp:$forwardedPort';
  }
}

final devMcpStatusListenable = ValueNotifier<DevMcpStatus>(
  const DevMcpStatus(running: false),
);
