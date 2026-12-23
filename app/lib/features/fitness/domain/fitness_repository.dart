import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

/// Habits, weight, sleep and mood. Everything works offline and syncs later.
abstract interface class FitnessRepository {
  /// In the order they were created.
  Stream<List<Habit>> watchHabits();

  /// What was done each day, by habit id.
  Stream<Map<String, Map<DateTime, DayLog>>> watchLogs();

  /// From the oldest to the newest.
  Stream<List<WeightEntry>> watchWeights();
  Stream<FitnessSettings> watchSettings();

  /// From the oldest to the newest.
  Stream<List<Checkin>> watchCheckins();

  Stream<TrainingPlan?> watchPlan();

  Future<void> saveHabit(Habit habit);
  Future<void> removeHabit(Habit habit);

  /// Replaces what was done of [habit] that day. Nothing, with 0.
  Future<void> setAmount(Habit habit, DateTime day, int amount);

  /// Replaces the one that day had, if any.
  Future<void> saveCheckin(Checkin checkin);

  /// Replaces the weight that day had, if any.
  Future<void> saveWeight(WeightEntry entry);
  Future<void> removeWeight(WeightEntry entry);
  Future<void> savePlan(TrainingPlan plan);
  Future<void> removePlan(TrainingPlan plan);
  Future<void> saveSettings(FitnessSettings settings);
}
