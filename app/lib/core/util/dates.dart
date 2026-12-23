/// Midnight of the day of [d], in local time.
DateTime dayOf(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Calendar days from [a] to [b], whatever the clock changes in between.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// [d] as "YYYY-MM-DD", the wire form of a Postgres `date`.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// [days] calendar days after [d] (before, when negative).
DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// The Monday of the week of [d].
DateTime mondayOf(DateTime d) {
  final day = dayOf(d);
  return addDays(day, 1 - day.weekday);
}
