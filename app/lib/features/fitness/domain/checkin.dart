import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

enum Mood {
  veryBad('Muy mal'),
  bad('Mal'),
  fair('Regular'),
  good('Bien'),
  veryGood('Muy bien');

  const Mood(this.label);

  final String label;

  /// 1 to 5, as stored.
  int get level => index + 1;

  static Mood? of(int? level) =>
      level == null ? null : values[level.clamp(1, 5) - 1];
}

/// How the user slept the night before [day] and felt during it. Has at least
/// one of the two.
@immutable
final class Checkin {
  const Checkin({required this.day, this.sleepMinutes, this.mood});

  factory Checkin.fromRow(Map<String, dynamic> r) => Checkin(
    day: DateTime.parse(r['day'] as String),
    sleepMinutes: (r['sleep_minutes'] as num?)?.toInt(),
    mood: Mood.of((r['mood'] as num?)?.toInt()),
  );

  static const int maxSleep = 24 * 60;

  final DateTime day;
  final int? sleepMinutes;
  final Mood? mood;

  Checkin copyWith({int? sleepMinutes, Mood? mood}) => Checkin(
    day: day,
    sleepMinutes: (sleepMinutes ?? this.sleepMinutes)?.clamp(0, maxSleep),
    mood: mood ?? this.mood,
  );
}

/// "7 h 30 min"
String sleepText(int minutes) {
  final (h, m) = (minutes ~/ 60, minutes % 60);
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// What health agencies ask of adults: seven hours or more.
const int enoughSleep = 7 * 60;

String sleepVerdict(int minutes) => minutes >= enoughSleep
    ? 'Dormiste lo recomendado'
    : 'Te faltaron ${sleepText(enoughSleep - minutes)} para lo recomendado';

/// The average night of [checkins]; null without any.
int? averageSleep(Iterable<Checkin> checkins) {
  final nights = [for (final c in checkins) ?c.sleepMinutes];
  if (nights.isEmpty) return null;
  return (nights.reduce((a, b) => a + b) / nights.length).round();
}

/// The average mood of [checkins]; null without any.
Mood? averageMood(Iterable<Checkin> checkins) {
  final levels = [for (final c in checkins) ?c.mood?.level];
  if (levels.isEmpty) return null;
  return Mood.of((levels.reduce((a, b) => a + b) / levels.length).round());
}

/// The user sleeps `minutes` more (less, when negative) after the days with
/// `habit` than after the others.
typedef SleepPattern = ({Habit habit, int minutes});

/// The habit whose days are followed by the most different nights. Null until
/// there are enough nights of both kinds, or when they are about the same.
SleepPattern? sleepPattern(
  List<HabitProgress> habits,
  List<Checkin> checkins, {
  int nights = 5,
  int least = 20,
}) {
  SleepPattern? found;
  for (final h in habits) {
    final since = h.days.isEmpty
        ? null
        : h.days.reduce((a, b) => a.isBefore(b) ? a : b);
    if (since == null) continue;
    final after = <Checkin>[];
    final others = <Checkin>[];
    for (final c in checkins) {
      final before = addDays(c.day, -1);
      // Before its first mark, the habit was not being followed.
      if (c.sleepMinutes == null || before.isBefore(since)) continue;
      (h.doneOn(before) ? after : others).add(c);
    }
    if (after.length < nights || others.length < nights) continue;
    final minutes = averageSleep(after)! - averageSleep(others)!;
    if (minutes.abs() < least) continue;
    if (found == null || minutes.abs() > found.minutes.abs()) {
      found = (habit: h.habit, minutes: minutes);
    }
  }
  return found;
}
