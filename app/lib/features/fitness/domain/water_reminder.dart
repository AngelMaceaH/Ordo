import 'package:meta/meta.dart';

/// From when to when, in minutes after midnight, and how many minutes apart.
/// The limits are the ones of `WaterTimes` in Kotlin, which refuses the rest.
@immutable
final class WaterTimes {
  const WaterTimes({required this.from, required this.to, required this.every});

  /// The eight glasses of the day, one each time.
  static const WaterTimes usual = WaterTimes(
    from: 8 * 60,
    to: 20 * 60,
    every: 90,
  );

  static const int day = 24 * 60;

  final int from;
  final int to;
  final int every;

  bool get isValid =>
      from >= 0 && from < to && to < day && every >= 15 && every <= day;

  /// The most of them in a day.
  int get most => (to - from) ~/ every + 1;

  @override
  bool operator ==(Object other) =>
      other is WaterTimes &&
      other.from == from &&
      other.to == to &&
      other.every == every;

  @override
  int get hashCode => Object.hash(from, to, every);
}

/// The water of a day so far. `step` is what one tap adds.
typedef WaterToday = ({
  DateTime day,
  int amount,
  int goal,
  int step,
  String unit,
});

/// When the next reminder comes. `last` is the last glass or the last
/// reminder, whichever came later. The same rule as `WaterPlan` in Kotlin.
DateTime nextWater(
  WaterTimes times, {
  required DateTime last,
  required DateTime now,
  required bool done,
}) {
  DateTime at(int days, int minutes) =>
      DateTime(now.year, now.month, now.day + days, 0, minutes);
  final tomorrow = at(1, times.from);
  if (done) return tomorrow;
  final next = [
    last.add(Duration(minutes: times.every)),
    at(0, times.from),
    now,
  ].reduce((a, b) => b.isAfter(a) ? b : a);
  return next.isAfter(at(0, times.to)) ? tomorrow : next;
}

/// The reminders to drink water of this device: each one has its own.
abstract interface class WaterReminder {
  /// Null when it is off.
  Future<WaterTimes?> times();

  /// Turns it on. False when the user does not let Ordo notify.
  Future<bool> set(WaterTimes times);
  Future<void> turnOff();

  /// How the water of today goes; null when it is not counted.
  Future<void> tell(WaterToday? water);

  /// Times a reminder was answered with "Ya tomé" and nobody wrote it down
  /// yet, by day.
  Future<Map<DateTime, int>> answered();

  /// [taps] are written down.
  Future<void> forget(Map<DateTime, int> taps);
}
