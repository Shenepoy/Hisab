import 'parse_models.dart';

/// Date and time detection in numeric bank formats.
class DateExtractor {
  DateExtractor._();

  static final _dateFirstPattern = RegExp(
    r'\b(?:\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4})'
    r'(?:[ T]+\d{1,2}:\d{2}(?::\d{2})?)?\b',
  );
  static final _timeFirstPattern = RegExp(
    r'\b\d{1,2}:\d{2}(?::\d{2})?[ \t]+'
    r'(?:\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4})\b',
  );
  static final _numericDate = RegExp(r'(\d{1,4})[-/.](\d{1,2})[-/.](\d{1,4})');
  static final _time = RegExp(r'\b(\d{1,2}):(\d{2})(?::(\d{2}))?\b');

  static ParsedDate? firstDateMatch(String body) {
    for (final pattern in [_timeFirstPattern, _dateFirstPattern]) {
      final match = pattern.firstMatch(body);
      if (match == null) continue;
      final date = tryParseDate(match.group(0), null);
      if (date != null) {
        return ParsedDate(date, match.start, match.end);
      }
    }
    return null;
  }

  /// Parses ISO text or `Y-M-D`, `D/M/Y`, `M/D/Y`, and `YY-MM-DD` variants.
  /// [format] is reserved for template-declared formats and currently only
  /// documents intent; detection is heuristic.
  static DateTime? tryParseDate(String? raw, String? format) {
    if (raw == null || raw.isEmpty) return null;
    final iso = DateTime.tryParse(raw);
    if (iso != null) return iso;

    final dateMatch = _numericDate.firstMatch(raw);
    if (dateMatch == null) return null;

    final a = int.tryParse(dateMatch.group(1)!);
    final b = int.tryParse(dateMatch.group(2)!);
    final c = int.tryParse(dateMatch.group(3)!);
    if (a == null || b == null || c == null) return null;

    int year;
    int month;
    int day;
    if (a >= 1000) {
      year = a;
      month = b;
      day = c;
    } else if (a >= 20 && b <= 12 && c <= 31) {
      // Banking notifications commonly use YY-MM-DD for compact dates.
      year = 2000 + a;
      month = b;
      day = c;
    } else if (c >= 1000) {
      year = c;
      if (a > 12) {
        day = a;
        month = b;
      } else {
        month = a;
        day = b;
      }
    } else if (c >= 20) {
      year = 2000 + c;
      if (a > 12) {
        day = a;
        month = b;
      } else {
        month = a;
        day = b;
      }
    } else {
      final now = DateTime.now();
      year = now.year;
      if (a > 12 && b <= 12) {
        day = a;
        month = b;
      } else {
        month = a;
        day = b;
      }
    }

    var hour = 0;
    var minute = 0;
    var second = 0;
    final timeMatch = _time.firstMatch(raw);
    if (timeMatch != null) {
      hour = int.tryParse(timeMatch.group(1)!) ?? 0;
      minute = int.tryParse(timeMatch.group(2)!) ?? 0;
      second = int.tryParse(timeMatch.group(3) ?? '0') ?? 0;
    }

    if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    return DateTime(year, month, day, hour, minute, second);
  }
}
