import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/life/domain/life_goal.dart';

final class LocalLifeRepository implements LifeRepository {
  LocalLifeRepository(this._docs, this._userId);

  static const _goals = 'life_goals';
  static const _steps = 'life_goal_steps';

  final DocStore _docs;
  final String _userId;

  @override
  Stream<List<LifeGoal>> watchGoals() => _docs.watch(_goals, LifeGoal.fromRow);

  @override
  Stream<List<GoalStep>> watchSteps() => _docs.watch(_steps, GoalStep.fromRow);

  @override
  Future<void> saveGoal(LifeGoal goal) => _docs.put(_goals, _goalRow(goal));

  @override
  Future<void> saveStep(GoalStep step) => _docs.put(_steps, _stepRow(step));

  @override
  Future<void> removeStep(GoalStep step) =>
      _docs.remove(_steps, _stepRow(step));

  @override
  Future<void> removeGoal(GoalPlan plan) async {
    for (final s in [...plan.left, ...plan.done]) {
      await removeStep(s);
    }
    await _docs.remove(_goals, _goalRow(plan.goal));
  }

  Map<String, Object?> _goalRow(LifeGoal g) => {
    'id': g.id,
    'user_id': _userId,
    'name': g.name,
    'icon': g.icon,
    'why': g.why,
    'target_on': _key(g.targetOn),
    'done_on': _key(g.doneOn),
    'created_at': (g.createdAt ?? DateTime.now()).toUtc().toIso8601String(),
  };

  Map<String, Object?> _stepRow(GoalStep s) => {
    'id': s.id,
    'user_id': _userId,
    'goal_id': s.goalId,
    'name': s.name,
    'position': s.position,
    'due_on': _key(s.dueOn),
    'done_on': _key(s.doneOn),
  };

  static String? _key(DateTime? day) => day == null ? null : dayKey(day);
}
