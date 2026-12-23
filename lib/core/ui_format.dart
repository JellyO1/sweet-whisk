import 'package:intl/intl.dart';

/// Date helpers layered on `intl`. Call `initializeDateFormatting()` during app
/// (and test) start-up before using these.
String formatShortDate(DateTime value, String locale) =>
    DateFormat.MMMd(locale).format(value);

String formatDueDate(DateTime value, DateTime today, String locale) {
  if (value.year == today.year) {
    return DateFormat.MMMd(locale).format(value);
  }
  return DateFormat.yMMMd(locale).format(value);
}

String formatMediumDate(DateTime value, String locale) =>
    DateFormat.yMMMd(locale).format(value);

String formatLongDate(DateTime value, String locale) =>
    DateFormat.yMMMMEEEEd(locale).format(value);

String formatMonthYear(DateTime value, String locale) =>
    DateFormat.yMMMM(locale).format(value);

/// Month names in Portuguese are lower-case; headings look better capitalised.
String capitalizeFirst(String value) {
  if (value.isEmpty) return value;
  return value[0].toUpperCase() + value.substring(1);
}

String formatDateTime(DateTime value, String locale) =>
    DateFormat.yMMMd(locale).add_Hm().format(value.toLocal());

String formatOneDecimal(num value, String locale) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 1,
    ).format(value);

String formatMegabytes(int bytes, String locale) =>
    '${formatOneDecimal(bytes / 1000000, locale)} MB';

String formatWeekdayNarrow(DateTime value, String locale) =>
    DateFormat('EEEEE', locale).format(value);

/// All seven weekday labels starting on Monday, as used by the in-app calendar.
List<String> mondayFirstWeekdayLabels(String locale) {
  // 1 January 2024 was a Monday.
  return List.generate(
    7,
    (i) => formatWeekdayNarrow(DateTime(2024, 1, 1 + i), locale),
  );
}
