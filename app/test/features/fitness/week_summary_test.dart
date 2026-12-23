import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/week_summary.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

void main() {
  final monday = DateTime(2026, 12, 14);
  final today = DateTime(2026, 12, 22);

  HabitProgress habit(
    String name,
    int target,
    List<int> days, {
    DateTime? createdAt,
  }) => HabitProgress(
    Habit(
      id: name,
      name: name,
      icon: 'run',
      weeklyTarget: target,
      createdAt: createdAt,
    ),
    {for (final d in days) DateTime(2026, 12, d)},
    today,
  );

  WeekSummary week(
    List<HabitProgress> habits, {
    List<Checkin> checkins = const [],
    List<WeightEntry> weights = const [],
  }) => WeekSummary.of(
    monday,
    habits: habits,
    checkins: checkins,
    weights: weights,
  );

  test('counts only that week, as it was on Sunday', () {
    final w = week([
      habit('Correr', 2, [7, 8, 14, 20, 21, 22]),
      habit('Leer', 4, [15]),
      habit('Nuevo', 1, [22], createdAt: DateTime(2026, 12, 21)),
    ]);
    expect(w.habits.map((h) => (h.habit.name, h.thisWeek)), [
      ('Correr', 2),
      ('Leer', 1),
    ]);
    expect(w.met, 1);
    expect(w.bestStreak!.streakWeeks, 2);
    expect(w.weakest!.habit.name, 'Leer');
    expect(w.stars, 3);
    expect(weekSuggestion(w), 'Esta semana prueba a llegar a 2 días de Leer.');
  });

  test('five stars only with every goal met', () {
    expect(
      week([
        habit('Correr', 1, [14]),
      ]).stars,
      5,
    );
    expect(
      week([
        habit('Correr', 7, [14, 15, 16, 17, 18, 19]),
      ]).stars,
      4,
    );
    expect(week([habit('Correr', 7, [])]).stars, 1);
    expect(week([]).stars, isNull);
    expect(
      week([
        habit('Correr', 7, [22]),
      ]).hasActivity,
      isFalse,
    );
  });

  test('sleep, mood and weight against the time before', () {
    final w = week(
      [],
      checkins: [
        Checkin(day: DateTime(2026, 12, 13), sleepMinutes: 420),
        Checkin(day: monday, sleepMinutes: 360, mood: Mood.bad),
        Checkin(
          day: DateTime(2026, 12, 20),
          sleepMinutes: 390,
          mood: Mood.good,
        ),
        Checkin(day: DateTime(2026, 12, 21), sleepMinutes: 600),
      ],
      weights: [
        WeightEntry(day: DateTime(2026, 12, 2), grams: 80000),
        WeightEntry(day: DateTime(2026, 12, 16), grams: 79400),
        WeightEntry(day: today, grams: 70000),
      ],
    );
    expect((w.sleep, w.sleepBefore, w.mood), (375, 420, Mood.fair));
    expect(w.weightChange, -600);
    expect(weekSuggestion(w), contains('6 h 15 min'));
  });

  test('sees the nights after a habit, once there are enough', () {
    final start = DateTime(2026, 11);
    List<Checkin> nights(int count) => [
      for (var i = 1; i <= count; i++)
        Checkin(day: addDays(start, i), sleepMinutes: i.isOdd ? 450 : 400),
    ];
    final h = HabitProgress(
      const Habit(id: 'h', name: 'Correr', icon: 'run', weeklyTarget: 3),
      {for (var i = 0; i < 20; i += 2) addDays(start, i)},
      today,
    );
    expect(sleepPattern([h], nights(12))?.minutes, 50);
    expect(sleepPattern([h], nights(6)), isNull);
    expect(sleepText(50), '50 min');
    expect(sleepText(480), '8 h');
  });
}
