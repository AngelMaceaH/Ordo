import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

void main() {
  // A Wednesday.
  final today = DateTime(2026, 12, 23);
  HabitProgress habit(int target, List<DateTime> days) => HabitProgress(
    Habit(id: 'h', name: 'Correr', icon: 'run', weeklyTarget: target),
    days.toSet(),
    today,
  );

  test('counts the days of the week from Monday to Sunday', () {
    final h = habit(3, [
      DateTime(2026, 12, 20), // Sunday
      DateTime(2026, 12, 21),
      today,
    ]);
    expect(h.thisWeek, 2);
    expect(h.weekDone, isFalse);
    expect(h.doneOn(DateTime(2026, 12, 23, 18)), isTrue);
  });

  test('a streak is of weeks: a missed day does not end it', () {
    final h = habit(2, [
      DateTime(2026, 12, 7),
      DateTime(2026, 12, 13),
      DateTime(2026, 12, 15),
      DateTime(2026, 12, 18),
    ]);
    expect(h.streakWeeks, 2, reason: 'this week is still running');
    expect(habit(2, [...h.days, DateTime(2026, 12, 21), today]).streakWeeks, 3);
    expect(habit(3, h.days.toList()).streakWeeks, 0);
  });

  test('a streak goes over the new year', () {
    final h = HabitProgress(
      const Habit(id: 'h', name: 'x', icon: 'run', weeklyTarget: 1),
      {DateTime(2026, 12, 28), DateTime(2027, 1, 4)},
      DateTime(2027, 1, 5),
    );
    expect(h.streakWeeks, 2);
  });

  test('a counted habit needs its whole amount', () {
    const water = Habit(
      id: 'h',
      name: 'Agua',
      icon: 'water',
      weeklyTarget: 7,
      dailyAmount: 8,
      unit: 'vasos',
    );
    final yesterday = DateTime(2026, 12, 22);
    final h = HabitProgress.fromLogs(water, {
      today: (amount: 7, goal: 8),
      // Done when it only had to be marked: it stays done.
      yesterday: (amount: 1, goal: 1),
    }, today);
    expect(h.doneOn(today), isFalse);
    expect(h.amountOn(today), 7);
    expect(h.doneOn(yesterday), isTrue);
    expect(h.thisWeek, 1);
  });

  test('a goal takes a dozen taps at most', () {
    for (final (amount, step) in [
      (1, 1),
      (8, 1),
      (12, 1),
      (20, 5),
      (60, 5),
      (100, 10),
      (10000, 1000),
      (100000, 10000),
    ]) {
      final h = Habit(
        id: 'h',
        name: 'x',
        icon: 'run',
        weeklyTarget: 1,
        dailyAmount: amount,
      );
      expect(h.step, step, reason: '$amount');
    }
  });

  group('the reminder is quiet', () {
    test('never while something is missing today', () {
      expect(quietThrough([habit(3, [])], today), isNull);
    });

    test('today when all is marked', () {
      expect(
        quietThrough([
          habit(3, [today]),
        ], today),
        today,
      );
    });

    test('until Sunday when the week is done, or without habits', () {
      final sunday = DateTime(2026, 12, 27);
      expect(
        quietThrough([
          habit(1, [DateTime(2026, 12, 21)]),
        ], today),
        sunday,
      );
      expect(quietThrough([], today), sunday);
    });
  });
}
