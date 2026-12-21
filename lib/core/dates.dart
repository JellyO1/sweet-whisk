/// Date helpers. Business dates are stored as local `YYYY-MM-DD` strings so
/// they never shift with time zones; timestamps are stored as UTC ISO strings.
DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

DateTime todayOnly(DateTime now) => dateOnly(now.toLocal());

String toIsoDate(DateTime value) {
  final d = dateOnly(value);
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

DateTime? tryParseIsoDate(String? value) {
  if (value == null) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) return null;
  final y = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  final parsed = DateTime(y, m, d);
  if (parsed.year != y || parsed.month != m || parsed.day != d) return null;
  return parsed;
}

DateTime isoDateToDateTime(String value) {
  final parsed = tryParseIsoDate(value);
  if (parsed == null) {
    throw FormatException('Invalid ISO date: $value');
  }
  return parsed;
}

DateTime? tryParseTimestamp(String? value) {
  if (value == null) return null;
  return DateTime.tryParse(value)?.toLocal();
}

DateTime? tryParseUtcTimestamp(String? value) {
  if (value == null) return null;
  return DateTime.tryParse(value)?.toUtc();
}

String toMonthKey(DateTime value) {
  final m = value.month.toString().padLeft(2, '0');
  return '${value.year.toString().padLeft(4, '0')}-$m';
}

DateTime monthStart(DateTime value) => DateTime(value.year, value.month, 1);

DateTime addMonths(DateTime month, int delta) =>
    DateTime(month.year, month.month + delta, 1);

DateTime? tryParseMonthKey(String? value) {
  if (value == null) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
  if (match == null) return null;
  final y = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  if (m < 1 || m > 12) return null;
  return DateTime(y, m, 1);
}

bool isSameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool isSameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

String utcNowIso(DateTime now) => now.toUtc().toIso8601String();
