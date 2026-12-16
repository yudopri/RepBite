/// Local-calendar helpers. All dashboard "day" logic goes through here so
/// timezone/DST handling lives in exactly one place.
library;

/// Local midnight at the start of [date]'s calendar day.
DateTime startOfDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// Local midnight at the start of the NEXT calendar day (exclusive bound).
/// Using calendar construction (not `+ Duration(days: 1)`) keeps 23/25-hour
/// DST days correct.
DateTime startOfNextDay(DateTime date) {
  final start = startOfDay(date);
  return DateTime(start.year, start.month, start.day + 1);
}

bool isSameLocalDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `windowStart <= t < windowEnd` for a local calendar day.
bool isOnLocalDay(DateTime t, DateTime day) =>
    !t.isBefore(startOfDay(day)) && t.isBefore(startOfNextDay(day));

/// ISO-8601 weekday (Mon=1 … Sun=7) — matches `workout_days.weekday`.
int isoWeekday(DateTime date) => date.weekday;
