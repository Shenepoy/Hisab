import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:powersync/powersync.dart';

import '../../../database/database_providers.dart';
import '../../../database/powersync_schema.dart' as ps;
import '../sql_guard.dart';
import 'tool_result.dart';

const _defaultRowLimit = 200;

PowerSyncDatabase _db(ProviderContainer container) =>
    container.read(powerSyncDatabaseProvider);

Set<String> _knownTables() =>
    ps.schema.tables.map((table) => table.name).toSet();

void registerDbTools(McpServer server, ProviderContainer container) {
  server.registerTool(
    'db_tables',
    description: 'List local PowerSync/SQLite table names.',
    inputSchema: JsonSchema.object(properties: <String, JsonSchema>{}),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      return mcpJsonOk({
        'tables': ps.schema.tables.map((table) => table.name).toList(),
      });
    },
  );

  server.registerTool(
    'db_schema',
    description: 'Show columns for a local table.',
    inputSchema: JsonSchema.object(
      properties: {'table': JsonSchema.string(description: 'Table name')},
      required: ['table'],
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final tableName = mcpStringArg(args, 'table')?.trim() ?? '';
      Table? table;
      for (final item in ps.schema.tables) {
        if (item.name == tableName) {
          table = item;
          break;
        }
      }
      if (table == null) {
        return mcpJsonError(
          'Unknown table',
          details: {'table': tableName, 'tables': _knownTables().toList()},
        );
      }
      return mcpJsonOk({
        'table': table.name,
        'columns': [
          {'name': 'id', 'type': 'text'},
          ...table.columns.map(
            (column) => {'name': column.name, 'type': column.type.name},
          ),
        ],
      });
    },
  );

  server.registerTool(
    'db_query',
    description:
        'Run SQL against the local Hisab database. Writes need allowWrite=true. '
        'allowWrite bypasses the FIFO outbox — those rows will not sync. '
        'Results are capped at 200 rows by default (max 500).',
    inputSchema: JsonSchema.object(
      properties: {
        'sql': JsonSchema.string(description: 'SQL statement'),
        'params': JsonSchema.array(
          items: JsonSchema.anyOf([
            JsonSchema.string(),
            JsonSchema.number(),
            JsonSchema.boolean(),
            JsonSchema.nullValue(),
          ]),
          description: 'Positional bind parameters',
        ),
        'allowWrite': JsonSchema.boolean(
          description: 'Required for INSERT/UPDATE/DELETE and other writes',
        ),
        'limit': JsonSchema.integer(description: 'Max rows to return (1-500)'),
      },
      required: ['sql'],
    ),
    annotations: const ToolAnnotations(
      destructiveHint: true,
      readOnlyHint: false,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final sql = mcpStringArg(args, 'sql')?.trim() ?? '';
      if (sql.isEmpty) return mcpJsonError('sql is required');
      final allowWrite = mcpBoolArg(args, 'allowWrite');
      if (sqlLooksLikeWrite(sql) && !allowWrite) {
        return mcpJsonError(
          'Refusing write SQL without allowWrite=true',
          details: {'sql': sql},
        );
      }
      final params = mcpParamsArg(args);
      final limit = mcpClampLimit(args, fallback: _defaultRowLimit);
      try {
        if (sqlLooksLikeWrite(sql)) {
          await _db(container).execute(sql, params);
          return mcpJsonOk({'ok': true, 'write': true});
        }
        final rows = await _db(container).getAll(sql, params);
        final mapped = mcpRows(rows, limit: limit);
        return mcpJsonOk({
          'rows': mapped,
          'count': mapped.length,
          'truncated': rows.length > mapped.length,
        });
      } catch (error) {
        return mcpJsonError('SQL failed', details: error.toString());
      }
    },
  );

  server.registerTool(
    'db_row',
    description: 'Fetch one local row by table and id.',
    inputSchema: JsonSchema.object(
      properties: {
        'table': JsonSchema.string(description: 'Table name'),
        'id': JsonSchema.string(description: 'Row id'),
      },
      required: ['table', 'id'],
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final table = mcpStringArg(args, 'table')?.trim() ?? '';
      final id = mcpStringArg(args, 'id')?.trim() ?? '';
      if (!_knownTables().contains(table)) {
        return mcpJsonError('Unknown table', details: {'table': table});
      }
      if (id.isEmpty) return mcpJsonError('id is required');
      try {
        final rows = await _db(container)
            .getAll('SELECT * FROM $table WHERE id = ? LIMIT 1', [id]);
        if (rows.isEmpty) {
          return mcpJsonOk({'table': table, 'id': id, 'row': null});
        }
        return mcpJsonOk({
          'table': table,
          'id': id,
          'row': Map<String, dynamic>.from(rows.first),
        });
      } catch (error) {
        return mcpJsonError('Lookup failed', details: error.toString());
      }
    },
  );

  server.registerTool(
    'outbox_list',
    description: 'List FIFO pending_writes rows, oldest first.',
    inputSchema: JsonSchema.object(
      properties: {
        'limit': JsonSchema.integer(
          description: 'Max rows (1-500, default 200)',
        ),
      },
    ),
    annotations: const ToolAnnotations(
      readOnlyHint: true,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final limit = mcpClampLimit(args);
      final rows = await _db(container).getAll(
        'SELECT * FROM pending_writes ORDER BY created_at ASC LIMIT ?',
        [limit],
      );
      final mapped = mcpRows(rows, limit: limit);
      return mcpJsonOk({
        'rows': mapped,
        'count': mapped.length,
        'truncated': rows.length > mapped.length,
      });
    },
  );

  server.registerTool(
    'outbox_clear',
    description: 'DESTRUCTIVE: Delete pending_writes rows by id. Empty rowIds is refused.',
    inputSchema: JsonSchema.object(
      properties: {
        'rowIds': JsonSchema.array(
          items: JsonSchema.string(),
          description: 'pending_writes.id values to delete',
        ),
      },
      required: ['rowIds'],
    ),
    annotations: const ToolAnnotations(
      destructiveHint: true,
      readOnlyHint: false,
      openWorldHint: false,
    ),
    callback: (args, extra) async {
      final ids = mcpStringListArg(args, 'rowIds')
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      if (ids.isEmpty) {
        return mcpJsonError('rowIds must contain at least one id');
      }
      final placeholders = List.filled(ids.length, '?').join(', ');
      await _db(
        container,
      ).execute('DELETE FROM pending_writes WHERE id IN ($placeholders)', ids);
      return mcpJsonOk({'deleted': ids.length, 'rowIds': ids});
    },
  );
}
