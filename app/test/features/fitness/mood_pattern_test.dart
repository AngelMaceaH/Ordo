import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/mood_pattern.dart';

void main() {
  final today = DateTime(2026, 12, 22);
  HabitProgress habit(Set<DateTime> days, {DateTime? created}) => HabitProgress(
    Habit(
      id: 'h',
      name: 'Correr',
      icon: 'run',
      weeklyTarget: 3,
      createdAt: created,
    ),
    days,
    today,
  );

  test('tells what goes with the better days', () {
    final days = [for (var i = 0; i < 20; i++) addDays(today, -i)];
    final run = habit({for (var i = 0; i < 20; i += 2) days[i], days.last});
    final checkins = [
      for (final (i, d) in days.indexed)
        Checkin(
          day: d,
          sleepMinutes: i < 10 ? 480 : 360,
          mood: i.isEven ? Mood.veryGood : Mood.fair,
        ),
    ];
    final found = moodPatterns([run], checkins).single;
    expect(found.habit?.name, 'Correr');
    expect(found.withIt, greaterThan(4.5));
    expect(found.without, 3);
    // Too few days to tell.
    expect(moodPatterns([run], checkins.take(10)), isEmpty);
  });

  test('enough sleep is one too, and what looks worse is not told', () {
    final checkins = [
      for (var i = 0; i < 20; i++)
        Checkin(
          day: addDays(today, -i),
          sleepMinutes: i.isEven ? 480 : 300,
          mood: i.isEven ? Mood.good : Mood.bad,
        ),
    ];
    final odd = habit({for (var i = 1; i < 20; i += 2) addDays(today, -i)});
    expect(moodPatterns([odd], checkins).single.habit, isNull);
  });

  test('a habit counts since it was created, or first marked', () {
    final day = addDays(today, -5);
    expect(habit({}).existedOn(today), isFalse);
    expect(habit({day}).existedOn(day), isTrue);
    expect(habit({day}).existedOn(addDays(day, -1)), isFalse);
    final later = habit({day}, created: today);
    expect(later.existedOn(day), isTrue);
    expect(doneOf([later, habit({}, created: today)], day), (done: 1, of: 1));
    expect(
      doneOf([later, habit({}, created: today)], today),
      (done: 0, of: 2),
    );
  });
}
