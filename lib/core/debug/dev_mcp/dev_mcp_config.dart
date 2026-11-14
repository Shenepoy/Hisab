/// Compile-time switches for the in-app debug MCP server.
library;

const String hisabMcpFlag = String.fromEnvironment(
  'HISAB_MCP',
  defaultValue: '',
);

const int hisabMcpPort = int.fromEnvironment(
  'HISAB_MCP_PORT',
  defaultValue: 7447,
);

const String hisabMcpPath = '/mcp';

/// `HISAB_MCP=off` disables the server even in debug builds.
bool get isHisabMcpEnabled => hisabMcpFlag.toLowerCase() != 'off';

/// Whether the in-app MCP should bind. Release/web/test builds never start it.
bool shouldStartDevMcp({
  required bool debugMode,
  required bool isWeb,
  required bool flutterTest,
  required bool integrationTest,
}) {
  return debugMode &&
      !isWeb &&
      !flutterTest &&
      !integrationTest &&
      isHisabMcpEnabled;
}
