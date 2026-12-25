import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import 'numeric_input.dart';

extension AppDates on BuildContext {
  /// Formats [date] in the app's language, with the same digits as amounts.
  ///
  /// ```dart
  /// context.formatDate(date, DateFormat.yMMMd)
  /// ```
  String formatDate(
    DateTime date,
    DateFormat Function([String? locale]) pattern,
  ) {
    // English is intl's built-in default and needs no locale data.
    final language = locale.languageCode;
    return toWesternDigits(
      pattern(language == 'en' ? null : language).format(date),
    );
  }
}
