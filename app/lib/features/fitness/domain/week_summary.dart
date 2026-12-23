import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

/// How a week went, from Monday to Sunday.
@immutable
final class WeekSummary {
  const WeekSummary({
    required this.monday,
    required this.habits,
    required this.sleep,
    required this.sleepBefore,
    required this.mood,
    required this.weightChange,
  });

  factory WeekSummary.of(
    DateTime monday, {
    required List<HabitProgress> habits,
    required List<Checkin> checkins,
    required List<WeightEntry> weights,
  }) {
    final next = addDays(monday, 7);
    bool within(DateTime day, DateTime from) =>
        !day.isBefore(from) && day.isBefore(addDays(from, 7));
    final week = checkins.where((c) => within(c.day, monday));
    final last = weights.where((w) => within(w.day, monday)).lastOrNull;
    final before = weights.where((w) => w.day.isBefore(monday)).lastOrNull;
    return WeekSummary(
      monday: monday,
      habits: [
        for (final h in habits)
          // A habit created later says nothing about this week.
          if (h.inWeek(monday) > 0 ||
              !(h.habit.createdAt != null &&
                  !dayOf(h.habit.createdAt!).isBefore(next)))
            // As it was on Sunday.
            HabitProgress(h.habit, h.days, addDays(monday, 6)),
      ],
      sleep: averageSleep(week),
      sleepBefore: averageSleep(
        checkins.where((c) => within(c.day, addDays(monday, -7))),
      ),
      mood: averageMood(week),
      weightChange: last == null || before == null
          ? null
          : last.grams - before.grams,
    );
  }

  final DateTime monday;

  /// Up to its Sunday.
  final List<HabitProgress> habits;

  /// Average minutes a night, this week and the one before.
  final int? sleep;
  final int? sleepBefore;
  final Mood? mood;

  /// Grams since the last weight before the week.
  final int? weightChange;

  /// Whether something was written down at all.
  bool get hasActivity =>
      habits.any((h) => h.thisWeek > 0) ||
      sleep != null ||
      mood != null ||
      weightChange != null;

  int get met => habits.where((h) => h.weekDone).length;

  /// 1 to 5 by how much of every goal was done; null without habits.
  int? get stars {
    if (habits.isEmpty) return null;
    final share =
        habits.fold<double>(
          0,
          (sum, h) => sum + math.min(1, h.thisWeek / h.habit.weeklyTarget),
        ) /
        habits.length;
    if (met == habits.length) return 5;
    return (1 + (share * 4).floor()).clamp(1, 4);
  }

  /// The longest streak kept that week.
  HabitProgress? get bestStreak {
    HabitProgress? best;
    for (final h in habits.where((h) => h.weekDone)) {
      if (best == null || h.streakWeeks > best.streakWeeks) best = h;
    }
    return best;
  }

  /// The habit furthest from its goal; null when all were met.
  HabitProgress? get weakest {
    HabitProgress? found;
    double share(HabitProgress h) => h.thisWeek / h.habit.weeklyTarget;
    for (final h in habits.where((h) => !h.weekDone)) {
      if (found == null || share(h) < share(found)) found = h;
    }
    return found;
  }
}

/// Less than this a night deserves a word.
const int _shortNight = 6 * 60 + 30;

/// One small thing to try next.
String weekSuggestion(WeekSummary week) {
  if (week.weakest case final h?) {
    final days = h.thisWeek + 1;
    return 'Esta semana prueba a llegar a $days '
        '${days == 1 ? 'día' : 'días'} de ${h.habit.name}.';
  }
  if (week.sleep case final s? when s < _shortNight) {
    return 'Dormiste ${sleepText(s)} por noche. Prueba a acostarte 30 minutos '
        'antes.';
  }
  return week.habits.isEmpty
      ? 'Agrega un hábito para ver aquí cómo te va.'
      : 'Vas muy bien. Mantén el mismo ritmo esta semana.';
}
