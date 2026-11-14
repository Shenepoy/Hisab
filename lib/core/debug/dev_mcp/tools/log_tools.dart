import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:mcp_dart/mcp_dart.dart';

import '../../dev_print_logs.dart';
import 'tool_result.dart';

void registerLogTools(McpServer server) {
  server.registerTool(
    'logs_tail',
    description: 'Tail hisab.log (and crash log). Optional level/grep filters after read.',
    inputSchema: JsonSchema.object(
      properties: {
        'lines': JsonSchema.integer(
          description: 'Max lines (1-2000, default 200)',
        ),
        'level': JsonSchema.string(
          description: 'Substring match on the line (e.g. INFO, WARNING)',
        ),
        'grep': JsonSchema.string(description: 'Case-insensitive substring'),
      },
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final lines = _clamp(mcpIntArg(args, 'lines', fallback: 200), 1, 2000);
      final level = mcpStringArg(args, 'level')?.trim();
      final grep = mcpStringArg(args, 'grep')?.trim();
      try {
        final content = await LoggingService.getLogContent(maxLines: lines);
        final filtered = _filterLines(content.split('\n'), level, grep);
        return mcpJsonOk({'lines': filtered, 'count': filtered.length});
      } catch (error) {
        return mcpJsonError('Could not read logs', details: error.toString());
      }
    },
  );

  server.registerTool(
    'logs_print_tail',
    description: 'Tail debugPrint lines captured in this debug session.',
    inputSchema: JsonSchema.object(
      properties: {
        'lines': JsonSchema.integer(
          description: 'Max lines (1-2000, default 200)',
        ),
        'grep': JsonSchema.string(description: 'Case-insensitive substring'),
      },
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final lines = _clamp(mcpIntArg(args, 'lines', fallback: 200), 1, 2000);
      final grep = mcpStringArg(args, 'grep')?.trim();
      final raw = devPrintLogBuffer.tail(lines: lines);
      final filtered = _filterLines(raw, null, grep);
      return mcpJsonOk({
        'lines': filtered,
        'count': filtered.length,
        'buffered': devPrintLogBuffer.count,
      });
    },
  );

  server.registerTool(
    'logs_clear',
    description:
        'DESTRUCTIVE: Clear on-disk logs and the in-memory debugPrint buffer.',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    annotations: const ToolAnnotations(
      destructiveHint: true,
      readOnlyHint: false,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final cleared = await LoggingService.clearLogs();
      devPrintLogBuffer.clear();
      return mcpJsonOk({'clearedFiles': cleared, 'printBufferCleared': true});
    },
  );
}

int _clamp(int value, int min, int max) {
  if (value < min) return min;
  if (value > max) return max;
  return value;
}

List<String> _filterLines(List<String> lines, String? level, String? grep) {
  final levelNeedle = level?.toLowerCase();
  final grepNeedle = grep?.toLowerCase();
  return lines
      .where((line) {
        if (line.trim().isEmpty) return false;
        final lower = line.toLowerCase();
        if (levelNeedle != null &&
            levelNeedle.isNotEmpty &&
            !lower.contains(levelNeedle)) {
          return false;
        }
        if (grepNeedle != null &&
            grepNeedle.isNotEmpty &&
            !lower.contains(grepNeedle)) {
          return false;
        }
        return true;
      })
      .toList(growable: false);
}
