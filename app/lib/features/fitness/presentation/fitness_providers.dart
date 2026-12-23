import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/achievement.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/domain/week_summary.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:shared_preferences/shared_preferences.dart';

final habitsProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchHabits(),
);

final _logsProvider = StreamProvider<Map<String, Map<DateTime, DayLog>>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchLogs(),
);

final weightsProvider = StreamProvider<List<WeightEntry>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchWeights(),
);

final checkinsProvider = StreamProvider<List<Checkin>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchCheckins(),
);

final trainingPlanProvider = StreamProvider<TrainingPlan?>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchPlan(),
);

final fitnessSettingsProvider = StreamProvider<FitnessSettings>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchSettings(),
);

/// Today at midnight; changes only with the day.
final todayProvider = Provider<DateTime>(
  (ref) => ref.watch(
    clockProvider.select((c) => dayOf(c.value ?? DateTime.now())),
  ),
);

/// Each habit with its days.
final habitProgressProvider = Provider<AsyncValue<List<HabitProgress>>>((ref) {
  final logs = ref.watch(_logsProvider);
  final today = ref.watch(todayProvider);
  if (logs.hasError) {
    return AsyncError(logs.error!, logs.stackTrace ?? StackTrace.empty);
  }
  final byHabit = logs.value;
  if (byHabit == null) return const AsyncLoading();
  return ref
      .watch(habitsProvider)
      .whenData(
        (habits) => [
          for (final h in habits)
            HabitProgress.fromLogs(h, byHabit[h.id] ?? const {}, today),
        ],
      );
});

/// The summary of the week starting on a Monday. Null while loading.
// The type is long and says nothing new.
// ignore: specify_nonobvious_property_types
final weekSummaryProvider = Provider.family<WeekSummary?, DateTime>((
  ref,
  monday,
) {
  final habits = ref.watch(habitProgressProvider).value;
  final checkins = ref.watch(checkinsProvider).value;
  final weights = ref.watch(weightsProvider).value;
  if (habits == null || checkins == null || weights == null) return null;
  return WeekSummary.of(
    monday,
    habits: habits,
    checkins: checkins,
    weights: weights,
  );
});

/// Empty while loading and until something is written down.
final achievementsProvider = Provider<List<Achievement>>((ref) {
  final habits = ref.watch(habitProgressProvider).value;
  final checkins = ref.watch(checkinsProvider).value;
  final plan = ref.watch(trainingPlanProvider);
  // Which habit is the routine changes a count: a level would look new.
  if (habits == null || checkins == null || plan.isLoading) return const [];
  final all = achievementsOf(
    habits,
    checkins,
    routineId: plan.value?.habitId,
  );
  return all.any((a) => a.count > 0) ? all : const [];
});

const _levelsKey = 'ordo.achievements';

/// The level of each achievement the user already saw in Progreso, by name.
/// Null inside until the first visit. On this device.
final seenLevelsProvider = AsyncNotifierProvider<SeenLevels, Map<String, int>?>(
  SeenLevels.new,
);

class SeenLevels extends AsyncNotifier<Map<String, int>?> {
  @override
  Future<Map<String, int>?> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_levelsKey);
      if (saved == null) return null;
      return {
        for (final s in saved)
          if (s.split(':') case [final name, final level])
            name: int.tryParse(level) ?? 0,
      };
    } on Exception {
      return null;
    }
  }

  Future<void> see(List<Achievement> all) async {
    final levels = {for (final a in all) a.kind.name: a.level};
    state = AsyncData(levels);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_levelsKey, [
        for (final e in levels.entries) '${e.key}:${e.value}',
      ]);
    } on Exception {
      // New again the next time, at worst.
    }
  }
}

/// The achievements that went up since the last visit to Progreso. None before
/// the first one: everything would be new.
final newAchievementsProvider = Provider<List<Achievement>>((ref) {
  final seen = ref.watch(seenLevelsProvider).value;
  if (seen == null) return const [];
  return [
    for (final a in ref.watch(achievementsProvider))
      if (a.level > (seen[a.kind.name] ?? 0)) a,
  ];
});

const _seenKey = 'ordo.weekSeen';

/// The Monday of the last summary shown, as "YYYY-MM-DD". On this device.
final seenWeekProvider = AsyncNotifierProvider<SeenWeek, String?>(SeenWeek.new);

class SeenWeek extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_seenKey);
    } on Exception {
      return null;
    }
  }

  Future<void> see(DateTime monday) async {
    state = AsyncData(dayKey(monday));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_seenKey, dayKey(monday));
    } on Exception {
      // Shown again the next time, at worst.
    }
  }
}

/// The week that ended and whose summary was not shown yet.
final pendingWeekProvider = Provider<DateTime?>((ref) {
  final seen = ref.watch(seenWeekProvider);
  if (!seen.hasValue) return null;
  final monday = addDays(mondayOf(ref.watch(todayProvider)), -7);
  if (seen.value == dayKey(monday)) return null;
  final summary = ref.watch(weekSummaryProvider(monday));
  return summary != null && summary.hasActivity ? monday : null;
});

/// The habits of a page of the module. The one the routine marks is always of
/// exercise.
// The type is long and says nothing new.
// ignore: specify_nonobvious_property_types
final areaHabitsProvider = Provider.family<List<HabitProgress>, HabitArea>((
  ref,
  area,
) {
  final routine = ref.watch(trainingPlanProvider).value?.habitId;
  return [
    for (final h
        in ref.watch(habitProgressProvider).value ?? const <HabitProgress>[])
      if ((h.habit.id == routine
              ? HabitArea.exercise
              : HabitArea.of(h.habit)) ==
          area)
        h,
  ];
});

/// How much of [day] is done, 0 to 1. A habit half done counts half.
double dayShare(List<HabitProgress> habits, DateTime day) => habits.isEmpty
    ? 0
    : habits.fold<double>(
            0,
            (sum, h) =>
                sum +
                (h.doneOn(day)
                    ? 1
                    : (h.amountOn(day) / h.habit.dailyAmount).clamp(0, 1)),
          ) /
          habits.length;

/// Whether every habit is done today.
final dayDoneProvider = Provider<bool>((ref) {
  final habits = ref.watch(habitProgressProvider).value ?? const [];
  final today = ref.watch(todayProvider);
  return habits.isNotEmpty && habits.every((h) => h.doneOn(today));
});
