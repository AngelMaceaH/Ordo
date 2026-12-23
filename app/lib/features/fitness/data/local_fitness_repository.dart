import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/fitness_repository.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

final class LocalFitnessRepository implements FitnessRepository {
  LocalFitnessRepository(this._docs, this._userId);

  final DocStore _docs;
  final String _userId;

  @override
  Stream<List<Habit>> watchHabits() => _docs
      .watch('habits', Habit.fromRow)
      .map(
        (habits) => habits
          ..sort((a, b) {
            final age = (a.createdAt ?? DateTime(9999)).compareTo(
              b.createdAt ?? DateTime(9999),
            );
            return age != 0 ? age : a.name.compareTo(b.name);
          }),
      );

  @override
  Stream<Map<String, Map<DateTime, DayLog>>> watchLogs() => _docs
      .watch(
        'habit_logs',
        (r) => (
          r['habit_id'] as String,
          DateTime.parse(r['day'] as String),
          (
            amount: (r['amount'] as num?)?.toInt() ?? 1,
            goal: (r['goal'] as num?)?.toInt() ?? 1,
          ),
        ),
      )
      .map((logs) {
        final result = <String, Map<DateTime, DayLog>>{};
        for (final (habit, day, log) in logs) {
          (result[habit] ??= {})[day] = log;
        }
        return result;
      });

  @override
  Stream<List<Checkin>> watchCheckins() => _docs
      .watch('daily_checkins', Checkin.fromRow)
      .map((c) => c..sort((a, b) => a.day.compareTo(b.day)));

  @override
  Stream<List<WeightEntry>> watchWeights() => _docs
      .watch('weight_logs', WeightEntry.fromRow)
      .map((w) => w..sort((a, b) => a.day.compareTo(b.day)));

  @override
  Stream<FitnessSettings> watchSettings() => _docs
      .watch('fitness_settings', FitnessSettings.fromRow)
      .map((rows) => rows.firstOrNull ?? const FitnessSettings());

  @override
  Stream<TrainingPlan?> watchPlan() => _docs
      .watch('training_plans', TrainingPlan.fromRow)
      .map((rows) => rows.firstOrNull);

  Map<String, Object?> _habitRow(Habit h) => {
    'id': h.id,
    'user_id': _userId,
    'name': h.name,
    'icon': h.icon,
    'weekly_target': h.weeklyTarget,
    'daily_amount': h.dailyAmount,
    'unit': h.unit,
    'created_at': (h.createdAt ?? DateTime.now()).toUtc().toIso8601String(),
  };

  /// The ids the server gives them too: one row per day on every device.
  Map<String, Object?> _weightRow(WeightEntry e) => {
    'id': '$_userId:${dayKey(e.day)}',
    'user_id': _userId,
    'day': dayKey(e.day),
    'grams': e.grams,
  };

  @override
  Future<void> saveHabit(Habit habit) => _docs.put('habits', _habitRow(habit));

  @override
  Future<void> removeHabit(Habit habit) =>
      _docs.remove('habits', _habitRow(habit));

  @override
  Future<void> setAmount(Habit habit, DateTime day, int amount) {
    final row = {
      'id': '${habit.id}:${dayKey(day)}',
      'user_id': _userId,
      'habit_id': habit.id,
      'day': dayKey(day),
      // The server takes no empty rows, removed or not.
      'amount': amount < 1 ? 1 : amount,
      'goal': habit.dailyAmount,
    };
    return amount < 1
        ? _docs.remove('habit_logs', row)
        : _docs.put('habit_logs', row);
  }

  @override
  Future<void> saveCheckin(Checkin checkin) => _docs.put('daily_checkins', {
    'id': '$_userId:${dayKey(checkin.day)}',
    'user_id': _userId,
    'day': dayKey(checkin.day),
    'sleep_minutes': checkin.sleepMinutes,
    'mood': checkin.mood?.level,
  });

  @override
  Future<void> saveWeight(WeightEntry entry) =>
      _docs.put('weight_logs', _weightRow(entry));

  @override
  Future<void> removeWeight(WeightEntry entry) =>
      _docs.remove('weight_logs', _weightRow(entry));

  @override
  Future<void> savePlan(TrainingPlan plan) =>
      _docs.put('training_plans', plan.toRow(_userId));

  @override
  Future<void> removePlan(TrainingPlan plan) =>
      _docs.remove('training_plans', plan.toRow(_userId));

  @override
  Future<void> saveSettings(FitnessSettings settings) =>
      _docs.put('fitness_settings', {
        'id': _userId,
        'user_id': _userId,
        'weight_unit': settings.unit.code,
        'target_grams': settings.targetGrams,
      });
}
