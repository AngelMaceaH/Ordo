/// Computes the current daily streak from the local calendar dates on which
/// the user was active.
///
/// The streak stays alive if the last activity was today or yesterday, so a
/// user does not lose it before having the chance to act today.
abstract final class Streak {
  static int current(
    Iterable<DateTime> activityDates, {
    required DateTime today,
  }) {
    final days = activityDates.map(_dateOnly).toSet();
    var cursor = _dateOnly(today);
    if (!days.contains(cursor)) {
      cursor = _previousDay(cursor);
      if (!days.contains(cursor)) return 0;
    }
    var count = 0;
    while (days.contains(cursor)) {
      count++;
      cursor = _previousDay(cursor);
    }
    return count;
  }

  // UTC-based calendar math avoids DST shifts when stepping back a day.
  static DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static DateTime _previousDay(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day - 1);
}
