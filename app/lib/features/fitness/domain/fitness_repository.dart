import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

/// Habits and weight. Everything works offline and syncs later.
abstract interface class FitnessRepository {
  /// In the order they were created.
  Stream<List<Habit>> watchHabits();

  /// Marked days by habit id.
  Stream<Map<String, Set<DateTime>>> watchMarks();

  /// From the oldest to the newest.
  Stream<List<WeightEntry>> watchWeights();
  Stream<FitnessSettings> watchSettings();

  Future<void> saveHabit(Habit habit);
  Future<void> removeHabit(Habit habit);
  Future<void> mark(String habitId, DateTime day, {required bool done});

  /// Replaces the weight that day had, if any.
  Future<void> saveWeight(WeightEntry entry);
  Future<void> removeWeight(WeightEntry entry);
  Future<void> saveSettings(FitnessSettings settings);
}
