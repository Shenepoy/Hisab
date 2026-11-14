import 'dart:convert';

import 'package:mcp_dart/mcp_dart.dart';

CallToolResult mcpJsonOk(Object data) {
  return CallToolResult.fromContent([
    TextContent(text: const JsonEncoder.withIndent('  ').convert(data)),
  ]);
}

CallToolResult mcpJsonError(String message, {Object? details}) {
  return CallToolResult(
    isError: true,
    content: [
      TextContent(
        text: const JsonEncoder.withIndent('  ')
            .convert({'error': message, 'details': ?details}),
      ),
    ],
  );
}

int mcpIntArg(Map<String, dynamic> args, String key, {int fallback = 0}) {
  final value = args[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int mcpClampLimit(Map<String, dynamic> args, {int fallback = 200}) {
  final limit = mcpIntArg(args, 'limit', fallback: fallback);
  if (limit < 1) return 1;
  if (limit > 500) return 500;
  return limit;
}

String? mcpStringArg(Map<String, dynamic> args, String key) {
  final value = args[key];
  if (value == null) return null;
  return value.toString();
}

bool mcpBoolArg(
  Map<String, dynamic> args,
  String key, {
  bool fallback = false,
}) {
  final value = args[key];
  if (value is bool) return value;
  if (value is String) {
    final lower = value.toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

List<Object?> mcpParamsArg(Map<String, dynamic> args) {
  final value = args['params'];
  if (value is! List) return const [];
  return value.map<Object?>((item) => item).toList(growable: false);
}

Map<String, dynamic> mcpMapArg(Map<String, dynamic> args, String key) {
  final value = args[key];
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<String> mcpStringListArg(Map<String, dynamic> args, String key) {
  final value = args[key];
  if (value is! List) return const [];
  return value.map((item) => item.toString()).toList(growable: false);
}

List<Map<String, dynamic>> mcpRows(Iterable<Object?> rows, {int? limit}) {
  final mapped = rows
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList(growable: false);
  if (limit == null || mapped.length <= limit) return mapped;
  return mapped.sublist(0, limit);
}
