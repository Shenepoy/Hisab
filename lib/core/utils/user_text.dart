import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

export 'package:safaeh/safaeh.dart'
    show
        safaehIsolateBidi,
        safaehUnwrapBidiIsolates,
        safaehResolveUserTextDirection,
        safaehResolveUiStartTextAlign,
        safaehElideGraphemes;

/// Display-only bidi isolate. Prefer [safaehIsolateBidi] in new code.
String isolateBidi(String text) => safaehIsolateBidi(text);

/// Strip bidi isolates for equality / test helpers.
String unwrapBidiIsolates(String text) => safaehUnwrapBidiIsolates(text);

/// Base direction for standalone UGC.
TextDirection? resolveUserTextDirection(String text) =>
    safaehResolveUserTextDirection(text);

/// Align UGC to the ambient UI start edge.
TextAlign resolveUiStartTextAlign(TextDirection uiDirection) =>
    safaehResolveUiStartTextAlign(uiDirection);

/// Grapheme-safe hard elide.
String elideGraphemes(
  String text, {
  required int maxGraphemes,
  String ellipsis = '…',
  bool trimInput = true,
}) => safaehElideGraphemes(
  text,
  maxGraphemes: maxGraphemes,
  ellipsis: ellipsis,
  trimInput: trimInput,
);

/// Grapheme-safe clamp without ellipsis (display budgets / DB-adjacent caps).
String clampGraphemes(
  String text, {
  required int maxGraphemes,
  bool trimInput = true,
}) {
  assert(maxGraphemes >= 0);
  final source = trimInput ? text.trim() : text;
  if (source.isEmpty || maxGraphemes == 0) {
    return maxGraphemes == 0 ? '' : source;
  }
  final ch = Characters(source);
  if (ch.length <= maxGraphemes) return source;
  return ch.take(maxGraphemes).string;
}

/// Clamp by Unicode code points to align with Postgres `length()`.
String clampCodePoints(
  String text, {
  required int maxCodePoints,
  bool trimInput = true,
}) {
  assert(maxCodePoints >= 0);
  final source = trimInput ? text.trim() : text;
  if (source.isEmpty || maxCodePoints == 0) {
    return maxCodePoints == 0 ? '' : source;
  }
  final runes = source.runes;
  if (runes.length <= maxCodePoints) return source;
  return String.fromCharCodes(runes.take(maxCodePoints));
}
