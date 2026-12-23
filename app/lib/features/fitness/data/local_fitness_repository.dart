import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/fitness_repository.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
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
  Stream<Map<String, Set<DateTime>>> watchMarks() => _docs
      .watch(
        'habit_logs',
        (r) => (r['habit_id'] as String, DateTime.parse(r['day'] as String)),
      )
      .map((logs) {
        final result = <String, Set<DateTime>>{};
        for (final (habit, day) in logs) {
          (result[habit] ??= {}).add(day);
        }
        return result;
      });

  @override
  Stream<List<WeightEntry>> watchWeights() => _docs
      .watch('weight_logs', WeightEntry.fromRow)
      .map((w) => w..sort((a, b) => a.day.compareTo(b.day)));

  @override
  Stream<FitnessSettings> watchSettings() => _docs
      .watch('fitness_settings', FitnessSettings.fromRow)
      .map((rows) => rows.firstOrNull ?? const FitnessSettings());

  Map<String, Object?> _habitRow(Habit h) => {
    'id': h.id,
    'user_id': _userId,
    'name': h.name,
    'icon': h.icon,
    'weekly_target': h.weeklyTarget,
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
  Future<void> mark(String habitId, DateTime day, {required bool done}) {
    final row = {
      'id': '$habitId:${dayKey(day)}',
      'user_id': _userId,
      'habit_id': habitId,
      'day': dayKey(day),
    };
    return done
        ? _docs.put('habit_logs', row)
        : _docs.remove('habit_logs', row);
  }

  @override
  Future<void> saveWeight(WeightEntry entry) =>
      _docs.put('weight_logs', _weightRow(entry));

  @override
  Future<void> removeWeight(WeightEntry entry) =>
      _docs.remove('weight_logs', _weightRow(entry));

  @override
  Future<void> saveSettings(FitnessSettings settings) =>
      _docs.put('fitness_settings', {
        'id': _userId,
        'user_id': _userId,
        'weight_unit': settings.unit.code,
        'target_grams': settings.targetGrams,
      });
}
