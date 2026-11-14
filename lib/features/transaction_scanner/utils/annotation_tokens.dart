/// One tappable run inside a notification body.
class AnnotationToken {
  final int start;
  final int end;

  const AnnotationToken({required this.start, required this.end});
}

enum _Script { arabic, latin, digit, other }

/// Split a notification into tappable runs.
///
/// Whitespace still starts a new token. Inside a word, Arabic, Latin, and
/// digits split so mixed forms such as `بـStarbucks` or `لدىHUNGERSTATION`
/// can be labeled separately. Punctuation stays with the surrounding letters
/// so `ر.س` and `42.50` remain one token.
List<AnnotationToken> tokenizeAnnotationBody(String body) {
  final tokens = <AnnotationToken>[];
  for (final match in RegExp(r'\S+').allMatches(body)) {
    tokens.addAll(_splitMixedToken(body, match.start, match.end));
  }
  return tokens;
}

/// Move [start] and/or [end] by one Unicode character. Invalid moves are ignored.
({int start, int end}) nudgeAnnotationRange(
  String body, {
  required int start,
  required int end,
  int startDelta = 0,
  int endDelta = 0,
}) {
  final nextStart = _nudgeOffset(body, start, startDelta);
  final nextEnd = _nudgeOffset(body, end, endDelta);
  if (nextStart < 0 || nextEnd > body.length || nextStart >= nextEnd) {
    return (start: start, end: end);
  }
  return (start: nextStart, end: nextEnd);
}

/// Strip an Arabic attached particle such as `بـ` / `لـ` before a merchant.
String stripArabicAttachedParticle(String raw) {
  final mixed = RegExp(r'^[\u0628\u0644\u0648\u0643\u0641]\u0640?(?=[A-Za-z])');
  final joinedArabic = RegExp(
    r'^[\u0628\u0644\u0648\u0643\u0641]\u0640(?=[\u0600-\u06FF])',
  );
  var next = raw.replaceFirst(mixed, '');
  if (next == raw) {
    next = raw.replaceFirst(joinedArabic, '');
  }
  final trimmed = next.trim();
  return trimmed.isEmpty ? raw : trimmed;
}

List<AnnotationToken> _splitMixedToken(String body, int start, int end) {
  if (start >= end) return const [];
  final pieces = <AnnotationToken>[];
  var pieceStart = start;
  _Script? runScript;
  var i = start;
  while (i < end) {
    final unit = body.codeUnitAt(i);
    final charLen = _utf16Length(unit, i, end);
    final codePoint = charLen == 2 ? _decodeSurrogate(body, i) : unit;
    final script = _scriptOf(codePoint);
    if (script != _Script.other) {
      if (runScript == null) {
        runScript = script;
      } else if (script != runScript) {
        pieces.add(AnnotationToken(start: pieceStart, end: i));
        pieceStart = i;
        runScript = script;
      }
    }
    i += charLen;
  }
  pieces.add(AnnotationToken(start: pieceStart, end: end));
  return pieces;
}

int _nudgeOffset(String body, int offset, int delta) {
  if (delta == 0) return offset;
  if (delta < 0) {
    if (offset <= 0) return offset;
    final unit = body.codeUnitAt(offset - 1);
    final isLowSurrogate = unit >= 0xDC00 && unit <= 0xDFFF;
    return offset - (isLowSurrogate && offset >= 2 ? 2 : 1);
  }
  if (offset >= body.length) return offset;
  return offset + _utf16Length(body.codeUnitAt(offset), offset, body.length);
}

_Script _scriptOf(int codePoint) {
  if (_isDigit(codePoint)) return _Script.digit;
  if (_isArabicLetter(codePoint)) return _Script.arabic;
  if (_isLatinLetter(codePoint)) return _Script.latin;
  return _Script.other;
}

bool _isDigit(int codePoint) {
  return (codePoint >= 0x30 && codePoint <= 0x39) ||
      (codePoint >= 0x0660 && codePoint <= 0x0669) ||
      (codePoint >= 0x06F0 && codePoint <= 0x06F9);
}

bool _isArabicLetter(int codePoint) {
  if (codePoint >= 0x0660 && codePoint <= 0x0669) return false;
  if (codePoint >= 0x06F0 && codePoint <= 0x06F9) return false;
  return (codePoint >= 0x0600 && codePoint <= 0x06FF) ||
      (codePoint >= 0x0750 && codePoint <= 0x077F) ||
      (codePoint >= 0x08A0 && codePoint <= 0x08FF) ||
      (codePoint >= 0xFB50 && codePoint <= 0xFDFF) ||
      (codePoint >= 0xFE70 && codePoint <= 0xFEFF);
}

bool _isLatinLetter(int codePoint) {
  return (codePoint >= 0x41 && codePoint <= 0x5A) ||
      (codePoint >= 0x61 && codePoint <= 0x7A) ||
      (codePoint >= 0x00C0 && codePoint <= 0x024F);
}

int _utf16Length(int unit, int index, int end) {
  final highSurrogate = unit >= 0xD800 && unit <= 0xDBFF;
  return highSurrogate && index + 1 < end ? 2 : 1;
}

int _decodeSurrogate(String body, int index) {
  return 0x10000 +
      ((body.codeUnitAt(index) - 0xD800) << 10) +
      (body.codeUnitAt(index + 1) - 0xDC00);
}
