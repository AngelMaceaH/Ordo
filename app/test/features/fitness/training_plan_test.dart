import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/advisor/domain/life_facts.dart';
import 'package:ordo/features/fitness/domain/exercise.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';

void main() {
  // A Tuesday.
  final start = DateTime(2026, 12, 22);

  TrainingPlan plan({
    TrainingGoal goal = TrainingGoal.lose,
    TrainingPlace place = TrainingPlace.home,
    TrainingLevel level = TrainingLevel.beginner,
    Set<int> weekdays = const {1, 3, 5},
    int minutes = 30,
    bool lowImpact = false,
    int weeks = 12,
  }) => TrainingPlan(
    habitId: 'h',
    goal: goal,
    place: place,
    level: level,
    weekdays: weekdays,
    minutes: minutes,
    lowImpact: lowImpact,
    startsOn: start,
    endsOn: addDays(start, weeks * 7 - 1),
  );

  test('every id is used once', () {
    expect({for (final e in exercises) e.id}, hasLength(exercises.length));
  });

  test('any routine has something different and right to do each day', () {
    for (final goal in TrainingGoal.values) {
      for (final place in TrainingPlace.values) {
        for (final level in TrainingLevel.values) {
          for (var n = 1; n <= TrainingPlan.maxDays; n++) {
            for (final minutes in [20, 30, 45, 60]) {
              final p = plan(
                goal: goal,
                place: place,
                level: level,
                weekdays: {for (var d = 1; d <= n; d++) d},
                minutes: minutes,
                lowImpact: true,
              );
              for (final day in p.days) {
                final w = p.workoutOn(day)!;
                final why = '$goal $place $level $n days $minutes min';
                final ids = {for (final i in w.items) i.exercise.id};
                expect(ids, hasLength(w.items.length), reason: why);
                expect(
                  w.items.length,
                  greaterThanOrEqualTo(w.focus == TrainingFocus.cardio ? 1 : 3),
                  reason: '$why ${w.focus}',
                );
                for (final i in w.items) {
                  final e = i.exercise;
                  expect(e.places, contains(place), reason: why);
                  expect(e.impact, isFalse, reason: why);
                  if (level == TrainingLevel.beginner) {
                    expect(e.hard, isFalse, reason: why);
                  }
                  expect((i.reps ?? i.seconds)! > 0, isTrue, reason: why);
                }
              }
            }
          }
        }
      }
    }
  });

  test('there is always another to change it for', () {
    for (final place in TrainingPlace.values) {
      for (final move in Move.values) {
        expect(
          plan(place: place, lowImpact: true).optionsFor(move).length,
          greaterThan(1),
          reason: '$place $move',
        );
      }
    }
  });

  test('the calendar has only its days, up to the goal', () {
    final p = plan(weeks: 4);
    expect(p.days.first, DateTime(2026, 12, 23));
    expect(p.days, hasLength(12));
    expect(p.trainsOn(DateTime(2026, 12, 21)), isFalse, reason: 'before');
    expect(p.trainsOn(DateTime(2026, 12, 24)), isFalse, reason: 'rest');
    expect(p.trainsOn(DateTime(2027, 1, 20)), isFalse, reason: 'after');
    expect(p.next(DateTime(2026, 12, 24)), DateTime(2026, 12, 25));
    expect(p.next(DateTime(2027, 1, 19)), isNull);
  });

  test('asks for more three weeks and for less the fourth', () {
    final p = plan();
    int reps(int week) =>
        p.workoutOn(addDays(DateTime(2026, 12, 25), week * 7))!.items[0].reps!;
    expect([for (var w = 0; w < 4; w++) reps(w)], [10, 12, 14, 8]);
    final fourth = p.workoutOn(addDays(DateTime(2026, 12, 25), 21))!;
    expect((fourth.week, fourth.light), (4, true));
  });

  test('an exercise can be changed and changed back', () {
    final p = plan();
    // Wednesday is cardio.
    final day = DateTime(2026, 12, 23);
    final first = p.workoutOn(day)!.items.single;
    expect(first.exercise.id, 'walk');
    final changed = p.swap(first.suggested, 'dance');
    final item = changed.workoutOn(day)!.items.single;
    expect((item.exercise.id, item.suggested), ('dance', 'walk'));
    final back = changed.swap(item.suggested, 'walk');
    expect(back.swaps, isEmpty);
    // One that no longer fits is ignored.
    expect(
      p.swap('walk', 'elliptical').workoutOn(day)!.items.single.exercise.id,
      'walk',
    );
  });

  test('goes to the server and back', () {
    final p = plan(weekdays: {2, 7}).swap('walk', 'dance');
    final row = p.toRow('u');
    expect(row['weekdays'], 66);
    expect(TrainingPlan.fromRow({...row}).toRow('u'), row);
  });

  test('done, missed and left', () {
    final p = plan(weeks: 4);
    final habit = HabitProgress(
      const Habit(id: 'h', name: 'x', icon: 'run', weeklyTarget: 3),
      {DateTime(2026, 12, 23), DateTime(2026, 12, 24)},
      DateTime(2026, 12, 28),
    );
    // The 24th was not a day of the plan and the 28th can still be done.
    expect(trainingProgress(p, habit), (done: 1, missed: 1, left: 10));
  });

  test('the time to reach a weight, at a safe pace', () {
    expect(weeklyLoss(80000), 500);
    expect(weeklyLoss(50000), 375);
    ({int weeks, bool reaches}) length(int? grams, int? target) =>
        planLength(TrainingGoal.lose, grams: grams, targetGrams: target);
    expect(length(80000, 72000), (weeks: 16, reaches: true));
    expect(length(80000, 79900), (weeks: 4, reaches: true));
    expect(length(130000, 80000), (weeks: 52, reaches: false));
    expect(length(70000, 72000), (weeks: 12, reaches: false));
    expect(length(null, 72000), (weeks: 12, reaches: false));
  });

  test('the chat knows the exercises but not what they are for', () {
    final habit = HabitProgress(
      const Habit(id: 'h', name: 'x', icon: 'run', weeklyTarget: 3),
      const {},
      DateTime(2026, 12, 23),
    );
    final fact = lifeFacts(
      habits: [habit],
      plan: plan(),
    ).singleWhere((f) => f.startsWith('Rutina'));
    expect(
      fact,
      'Rutina de ejercicio: lun, mié, vie, 30 minutos, en casa; '
      'hoy toca Cardio: Caminata rápida',
    );
    expect(fact.toLowerCase(), isNot(contains('peso')));
  });
}
