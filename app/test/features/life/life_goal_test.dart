import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/life/domain/life_goal.dart';

final _today = DateTime(2026, 12, 23);

GoalStep _step(
  String name, {
  int position = 0,
  DateTime? due,
  DateTime? done,
  String goal = 'g',
}) => GoalStep(
  id: name,
  goalId: goal,
  name: name,
  position: position,
  dueOn: due,
  doneOn: done,
);

LifeGoal _goal({String id = 'g', DateTime? done}) =>
    LifeGoal(id: id, name: 'Estudiar', icon: 'school', doneOn: done);

void main() {
  test('the soonest step goes first, then the order they were written', () {
    final plan = GoalPlan.of(_goal(), [
      _step('b', position: 1),
      _step('a'),
      _step('later', position: 2, due: DateTime(2027, 2)),
      _step('soon', position: 3, due: DateTime(2027)),
      _step('done', position: 4, done: _today),
      _step('of another', goal: 'x'),
    ]);
    expect(plan.left.map((s) => s.name), ['soon', 'later', 'a', 'b']);
    expect(plan.done.single.name, 'done');
    expect(plan.share, 1 / 5);
    expect(plan.nextPosition, 5);
  });

  test('a goal is ready with every step done, never without steps', () {
    expect(GoalPlan.of(_goal(), const []).ready, isFalse);
    expect(GoalPlan.of(_goal(), [_step('a')]).ready, isFalse);
    expect(GoalPlan.of(_goal(), [_step('a', done: _today)]).ready, isTrue);
    expect(
      GoalPlan.of(_goal(done: _today), [_step('a', done: _today)]).ready,
      isFalse,
    );
  });

  test('Inicio gets the soonest step of the week, also a late one', () {
    GoalStep? soon(List<GoalStep> steps, {DateTime? done}) =>
        stepSoon([GoalPlan.of(_goal(done: done), steps)], _today);
    final late = _step('late', due: DateTime(2026, 12, 20));
    final week = _step('week', due: DateTime(2026, 12, 30));
    expect(soon([week, late])!.name, 'late');
    expect(soon([week])!.name, 'week');
    expect(soon([_step('far', due: DateTime(2026, 12, 31))]), isNull);
    expect(soon([_step('no date')]), isNull);
    expect(soon([late], done: _today), isNull);
  });

  test('every idea fits what the server takes', () {
    for (final idea in goalIdeas) {
      expect(idea.name.length, lessThanOrEqualTo(LifeGoal.maxName));
      for (final s in idea.steps) {
        expect(s.length, lessThanOrEqualTo(GoalStep.maxName));
      }
    }
  });
}
