import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final today = dayOf(DateTime.now());

  Future<void> open(
    WidgetTester tester,
    FakeFitness fitness, {
    String route = AppRoutes.fitnessTraining,
  }) async {
    tester.view.physicalSize = const Size(375, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(fitness: fitness);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(route);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('a routine is made with its calendar and habit', (tester) async {
    final fitness = FakeFitness()..plan = null;
    await open(tester, fitness);
    await tester.tap(find.text('Crear mi rutina'));
    await tester.pumpAndSettle();
    // Four days: Monday, Tuesday, Wednesday and Friday.
    await tap(tester, 'training.day.2');
    // 80150 g now, 77000 g wanted: 3150 / 500, seven weeks.
    expect(find.textContaining('28 días de ejercicio'), findsOneWidget);
    await tap(tester, 'training.save');
    final plan = fitness.plan!;
    expect(plan.weekdays, {1, 2, 3, 5});
    expect(daysBetween(plan.startsOn, plan.endsOn), 48);
    // The one there was, now with the days of the routine.
    expect(plan.habitId, 'h0');
    expect(fitness.habits.first.weeklyTarget, 4);
    expect(find.byKey(const Key('training.calendar')), findsOneWidget);
  });

  testWidgets('without habits it makes one', (tester) async {
    final fitness = FakeFitness(empty: true);
    await open(tester, fitness);
    await tester.tap(find.text('Crear mi rutina'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('training.weight')), findsOneWidget);
    await tap(tester, 'training.save');
    expect(fitness.habits.single.name, 'Ejercicio');
    expect(fitness.plan!.habitId, fitness.habits.single.id);
  });

  testWidgets('the last exercise finishes the day', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    final items = fitness.plan!.workoutOn(today)!.items;
    for (final i in items) {
      expect(fitness.done('h0'), isNot(contains(today)));
      await tap(tester, 'exercise.${i.exercise.id}');
    }
    expect(fitness.done('h0'), contains(today));
    await tap(tester, 'training.undo');
    expect(fitness.done('h0'), isNot(contains(today)));
  });

  testWidgets('an exercise is explained and changed', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    final plan = fitness.plan!;
    final item = plan.workoutOn(today)!.items.first;
    final other = plan
        .optionsFor(item.exercise.move)
        .firstWhere((e) => e.id != item.exercise.id);
    await tap(tester, 'exercise.info.${item.exercise.id}');
    expect(find.text(item.exercise.how), findsOneWidget);
    await tap(tester, 'exercise.swap.${other.id}');
    expect(find.byKey(Key('exercise.${other.id}')), findsOneWidget);
    expect(fitness.plan!.swaps, {item.suggested: other.id});
  });

  testWidgets('a day of the calendar shows its training', (tester) async {
    final fitness = FakeFitness();
    // Every day but tomorrow, so there is one of each around.
    final tomorrow = addDays(today, 1);
    fitness.plan = TrainingPlan(
      habitId: 'h0',
      goal: TrainingGoal.health,
      place: TrainingPlace.home,
      level: TrainingLevel.beginner,
      weekdays: {1, 2, 3, 4, 5, 6, 7}..remove(tomorrow.weekday),
      minutes: 30,
      startsOn: addDays(today, -21),
      endsOn: addDays(today, 60),
    );
    await open(tester, fitness);
    if (tomorrow.month != today.month) await tap(tester, 'training.next');
    await tap(tester, 'training.on.${dayKey(tomorrow)}');
    expect(find.byKey(const Key('training.rest')), findsOneWidget);
    // On to the next one, which cannot be done yet.
    await tester.tap(find.textContaining('Ver el '));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('training.workout')), findsOneWidget);
    expect(find.byKey(const Key('training.finish')), findsNothing);
  });

  testWidgets('a removed habit can be put back', (tester) async {
    final fitness = FakeFitness();
    fitness.habits.removeWhere((h) => h.id == 'h0');
    await open(tester, fitness);
    await tester.tap(find.text('Arreglar mi rutina'));
    await tester.pumpAndSettle();
    await tap(tester, 'training.save');
    expect(find.byKey(const Key('training.calendar')), findsOneWidget);
    expect(fitness.habits.last.name, 'Ejercicio');
  });

  testWidgets('today says what is next', (tester) async {
    await open(tester, FakeFitness(), route: AppRoutes.fitness);
    expect(find.textContaining('Hoy toca: '), findsOneWidget);
    await tap(tester, 'fitness.training');
    expect(find.byKey(const Key('training.calendar')), findsOneWidget);
  });
}
