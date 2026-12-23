import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/achievement.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

void main() {
  final today = DateTime(2026, 12, 22);
  final monday = DateTime(2026, 9, 7);

  HabitProgress habit(String icon, Iterable<DateTime> days, {int target = 2}) =>
      HabitProgress(
        Habit(id: icon, name: icon, icon: icon, weeklyTarget: target),
        days.toSet(),
        today,
      );

  test('the longest streak is kept after it ends', () {
    final h = habit('book', [
      for (final week in [0, 1, 2, 4, 5]) ...[
        addDays(monday, week * 7),
        addDays(monday, week * 7 + 3),
      ],
      // Not enough for its week.
      addDays(monday, 21),
    ]);
    expect(h.streakWeeks, 0);
    expect(longestStreak(h), 3);
    expect(longestStreak(habit('book', [])), 0);
  });

  test('each one counts its own, and a day only once', () {
    final both = [monday, addDays(monday, 1)];
    final all = {
      for (final a in achievementsOf(
        [
          habit('run', both),
          habit('water', both),
          habit('book', [addDays(monday, 2)]),
        ],
        [
          Checkin(day: monday, sleepMinutes: enoughSleep, mood: Mood.bad),
          Checkin(day: addDays(monday, 1), sleepMinutes: 300),
        ],
        routineId: 'book',
      ))
        a.kind: a.count,
    };
    expect(all, {
      AchievementKind.streak: 1,
      AchievementKind.days: 3,
      AchievementKind.exercise: 3,
      AchievementKind.sleep: 1,
      AchievementKind.water: 2,
      AchievementKind.mood: 1,
    });
  });

  test('levels go up at each step', () {
    Achievement at(int n) => Achievement(AchievementKind.days, n);
    expect((at(0).level, at(0).next), (0, 7));
    expect((at(7).level, at(7).next), (1, 30));
    expect(at(15).share, 0.5);
    expect((at(1000).level, at(1000).next, at(1000).share), (6, null, 1.0));
  });
}
