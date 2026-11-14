/// Detects SQL that can mutate the local database.
///
/// Used by `db_query` so writes require an explicit `allowWrite: true`.
bool sqlLooksLikeWrite(String sql) {
  final normalized = _stripSqlCommentsAndStrings(sql).trim().toLowerCase();
  if (normalized.isEmpty) return false;

  final first = _firstKeyword(normalized);
  if (first == 'pragma') {
    return !_isReadOnlyPragma(normalized);
  }
  if (_writeKeywords.contains(first)) return true;

  return RegExp(
    r'\b(insert|update|delete|replace|drop|alter|create|attach|detach|vacuum|reindex)\b',
  ).hasMatch(normalized);
}

const _writeKeywords = <String>{
  'insert',
  'update',
  'delete',
  'replace',
  'drop',
  'alter',
  'create',
  'attach',
  'detach',
  'vacuum',
  'reindex',
  'analyze',
};

const _readOnlyPragmas = <String>{
  'table_info',
  'table_xinfo',
  'table_list',
  'index_list',
  'index_info',
  'index_xinfo',
  'database_list',
  'foreign_key_list',
  'compile_options',
  'function_list',
  'module_list',
  'pragma_list',
  'collation_list',
  'data_version',
  'schema_version',
  'user_version',
  'freelist_count',
  'page_count',
  'page_size',
  'encoding',
  'integrity_check',
  'quick_check',
  'foreign_key_check',
};

String _firstKeyword(String sql) {
  final match = RegExp(r'[a-z_]+').firstMatch(sql);
  return match?.group(0) ?? '';
}

bool _isReadOnlyPragma(String sql) {
  final match = RegExp(r'pragma\s+(?:[a-z_]+\.)?([a-z_]+)').firstMatch(sql);
  final name = match?.group(1);
  return name != null && _readOnlyPragmas.contains(name);
}

/// Removes `--` / `/* */` comments and quoted string literals so write
/// keywords inside them do not trip the guard.
String _stripSqlCommentsAndStrings(String sql) {
  final out = StringBuffer();
  var i = 0;
  while (i < sql.length) {
    final ch = sql[i];
    if (ch == '-' && i + 1 < sql.length && sql[i + 1] == '-') {
      i = sql.indexOf('\n', i);
      if (i < 0) break;
      continue;
    }
    if (ch == '/' && i + 1 < sql.length && sql[i + 1] == '*') {
      i = sql.indexOf('*/', i + 2);
      if (i < 0) break;
      i += 2;
      continue;
    }
    if (ch == "'" || ch == '"') {
      i++;
      while (i < sql.length) {
        if (sql[i] == ch) {
          if (i + 1 < sql.length && sql[i + 1] == ch) {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      out.write(' ');
      continue;
    }
    out.write(ch);
    i++;
  }
  return out.toString();
}
