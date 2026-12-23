import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

final habitsProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchHabits(),
);

final _marksProvider = StreamProvider<Map<String, Set<DateTime>>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchMarks(),
);

final weightsProvider = StreamProvider<List<WeightEntry>>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchWeights(),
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

/// Each habit with its marked days.
final habitProgressProvider = Provider<AsyncValue<List<HabitProgress>>>((ref) {
  final marks = ref.watch(_marksProvider);
  final today = ref.watch(todayProvider);
  if (marks.hasError) {
    return AsyncError(marks.error!, marks.stackTrace ?? StackTrace.empty);
  }
  final byHabit = marks.value;
  if (byHabit == null) return const AsyncLoading();
  return ref
      .watch(habitsProvider)
      .whenData(
        (habits) => [
          for (final h in habits)
            HabitProgress(h, byHabit[h.id] ?? const {}, today),
        ],
      );
});
