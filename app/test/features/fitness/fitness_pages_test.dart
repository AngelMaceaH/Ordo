import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/habit_reminder.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';

final class _Reminder implements HabitReminder {
  _Reminder({this.allowed = true});

  final bool allowed;
  ReminderTime? at;
  final quiet = <DateTime?>[];

  @override
  Future<ReminderTime?> time() async => at;
  @override
  Future<bool> set(ReminderTime time) async {
    if (allowed) at = time;
    return allowed;
  }

  @override
  Future<void> turnOff() async => at = null;
  @override
  Future<void> setQuietThrough(DateTime? day) async => quiet.add(day);
}

void main() {
  setUpAll(loadSampleApp);
  final today = dayOf(DateTime.now());

  Future<void> open(
    WidgetTester tester,
    FakeFitness fitness, {
    String route = AppRoutes.fitness,
    HabitReminder? reminder,
  }) async {
    tester.view.physicalSize = const Size(375, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(fitness: fitness, reminder: reminder);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(route);
    await tester.pumpAndSettle();
  }

  testWidgets('one tap marks a habit and another unmarks it', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    expect(find.text('0 de 3 hechos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('habit.Ejercicio')));
    await tester.pumpAndSettle();
    expect(find.text('1 de 3 hechos'), findsOneWidget);
    expect(fitness.done('h0'), contains(today));
    await tester.tap(find.byKey(const Key('habit.Ejercicio')));
    await tester.pumpAndSettle();
    expect(fitness.done('h0'), isNot(contains(today)));
  });

  testWidgets('yesterday can still be marked', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    await tester.tap(find.text('Ayer'));
    await tester.pumpAndSettle();
    // Twenty minutes, five by five.
    for (var i = 0; i < 4; i++) {
      expect(fitness.done('h2'), isEmpty);
      await tester.tap(find.byKey(const Key('habit.Leer o estudiar')));
      await tester.pumpAndSettle();
    }
    expect(fitness.done('h2'), {addDays(today, -1)});
  });

  testWidgets('a new user starts with three habits in one tap', (tester) async {
    final fitness = FakeFitness(empty: true);
    await open(tester, fitness);
    await tester.tap(find.text('Empezar con estos'));
    await tester.pumpAndSettle();
    expect(fitness.habits.map((h) => h.weeklyTarget), [3, 7, 4]);
    expect(find.text('Tomar agua'), findsOneWidget);
  });

  testWidgets('the weight opens with the last one and saves today', (
    tester,
  ) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    await tester.tap(find.byKey(const Key('shell.add')));
    await tester.pumpAndSettle();
    expect(find.text('176.7'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('weight.field')), '3');
    await tester.tap(find.byKey(const Key('weight.save')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe tu peso en lb'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('weight.field')), '175,2');
    await tester.tap(find.byKey(const Key('weight.save')));
    await tester.pumpAndSettle();
    expect(fitness.weights.last.day, today);
    expect(find.text('175.2 lb'), findsOneWidget);
  });

  testWidgets('the eye hides the weight on both pages', (tester) async {
    await open(tester, FakeFitness());
    await tester.tap(find.byKey(const Key('fitness.hide')));
    await tester.pumpAndSettle();
    final weight = find.textContaining(RegExp(r'\d lb'));
    expect(weight, findsNothing);
    await tester.tap(find.text('Progreso'));
    await tester.pumpAndSettle();
    expect(weight, findsNothing);
    expect(find.text('Tu peso está oculto'), findsOneWidget);
  });

  testWidgets('the unit changes everywhere', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness, route: AppRoutes.fitnessProgress);
    await tester.tap(find.byKey(const Key('progress.weightSettings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kilos'));
    await tester.pumpAndSettle();
    expect(find.text('77.0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('weightSettings.save')));
    await tester.pumpAndSettle();
    expect(find.text('80.2 kg'), findsWidgets);
  });

  testWidgets('the reminder is offered, and rests when all is done', (
    tester,
  ) async {
    final reminder = _Reminder();
    final fitness = FakeFitness();
    await open(tester, fitness, reminder: reminder);
    expect(reminder.quiet.last, isNull);
    await tester.tap(find.byKey(const Key('reminder.on')));
    await tester.pumpAndSettle();
    expect(reminder.at, (hour: 20, minute: 0));
    expect(find.byKey(const Key('reminder.time')), findsOneWidget);
    for (final (h, taps) in [
      ('Ejercicio', 1),
      ('Tomar agua', 5),
      ('Leer o estudiar', 4),
    ]) {
      for (var i = 0; i < taps; i++) {
        await tester.tap(find.byKey(Key('habit.$h')));
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('¡Todo listo!'), findsOneWidget);
    expect(reminder.quiet.last, isNotNull);
  });

  testWidgets('without permission it says how to give it', (tester) async {
    await open(tester, FakeFitness(), reminder: _Reminder(allowed: false));
    await tester.tap(find.byKey(const Key('reminder.on')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Permite las notificaciones'), findsOneWidget);
    expect(find.byKey(const Key('reminder.time')), findsNothing);
  });

  testWidgets('an amount adds up and can be taken back', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    expect(find.text('3 de 8 vasos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('habit.Tomar agua')));
    await tester.pumpAndSettle();
    expect(find.text('4 de 8 vasos'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('habit.less.Tomar agua')));
      await tester.pumpAndSettle();
    }
    expect(find.text('0 de 8 vasos'), findsOneWidget);
    expect(fitness.logs['h1'], isNot(contains(today)));
  });

  testWidgets('a habit can get an amount', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    await tester.tap(find.byKey(const Key('habit.edit.Ejercicio')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por cantidad'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('habit.save')));
    await tester.pumpAndSettle();
    expect(find.text('Más de 1'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('habit.amount')), '45');
    await tester.tap(find.text('minutos'));
    await tester.tap(find.byKey(const Key('habit.save')));
    await tester.pumpAndSettle();
    expect(find.text('0 de 45 minutos'), findsOneWidget);
    // The days already done stay done.
    expect(fitness.done('h0'), isNotEmpty);
  });

  testWidgets('sleep and mood are saved with a tap each', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness);
    await tester.tap(find.byKey(const Key('mood.good')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fitness.sleep')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep.7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep.more')));
    await tester.pumpAndSettle();
    expect(find.text('Dormiste 7 h 15 min'), findsOneWidget);
    final saved = fitness.checkins.singleWhere((c) => c.day == today);
    expect((saved.mood, saved.sleepMinutes), (Mood.good, 435));
  });

  testWidgets('the night of yesterday can still be written', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness, route: AppRoutes.fitnessSleep);
    await tester.tap(find.text('Ayer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep.6')));
    await tester.pumpAndSettle();
    final yesterday = addDays(today, -1);
    expect(
      fitness.checkins.singleWhere((c) => c.day == yesterday).sleepMinutes,
      360,
    );
    expect(find.text('Te faltaron 1 h para lo recomendado'), findsOneWidget);
  });

  testWidgets('the glass fills by touching it', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness, route: AppRoutes.fitnessFood);
    int amount() => fitness.logs['h1']?[today]?.amount ?? 0;
    expect(amount(), 3);
    await tester.tap(find.byKey(const Key('food.water.glass')));
    await tester.pumpAndSettle();
    expect(amount(), 4);
    expect(find.text('1 de 2 L'), findsOneWidget);
    await tester.tap(find.byKey(const Key('water.add.2')));
    await tester.pumpAndSettle();
    expect(amount(), 6);
    await tester.tap(find.byKey(const Key('food.water.less')));
    await tester.pumpAndSettle();
    expect(amount(), 5);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('water.add.1')));
      await tester.pumpAndSettle();
    }
    expect(find.text('¡Meta cumplida!'), findsOneWidget);
  });

  testWidgets('an idea of food becomes a habit of its page', (tester) async {
    final fitness = FakeFitness();
    await open(tester, fitness, route: AppRoutes.fitnessFood);
    final idea = find.widgetWithText(ActionChip, 'Verdura en el almuerzo');
    await tester.ensureVisible(idea);
    await tester.pumpAndSettle();
    await tester.tap(idea);
    await tester.pumpAndSettle();
    expect(idea, findsNothing);
    expect(
      find.byKey(const Key('habit.Verdura en el almuerzo')),
      findsOneWidget,
    );
    expect(HabitArea.of(fitness.habits.last), HabitArea.food);
  });

  testWidgets('without water the page of food offers it', (tester) async {
    final fitness = FakeFitness(empty: true);
    await open(tester, fitness, route: AppRoutes.fitnessFood);
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('food.water')), findsOneWidget);
    expect(fitness.habits.single.dailyAmount, 8);
  });

  testWidgets('a new level is told in Hoy until Progreso is seen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'ordo.achievements': ['streak:9', 'days:1', 'exercise:9', 'sleep:9'],
    });
    final fitness = FakeFitness()..checkins.clear();
    fitness.logs.remove('h1');
    final container = sampleContainer(fitness: fitness);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    final router = container.read(routerProvider)..go(AppRoutes.fitness);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fitness.newAchievement')), findsNothing);
    // 27 days so far; the second level takes 30.
    final today = dayOf(DateTime.now());
    for (var d = 0; d < 3; d++) {
      await fitness.setAmount(fitness.habits[2], addDays(today, -d * 2), 20);
    }
    await tester.pumpAndSettle();
    expect(
      find.text('Nuevo logro: Constancia, nivel 2'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('fitness.newAchievement')));
    await tester.pumpAndSettle();
    expect(find.text('¡Nuevo nivel!'), findsOneWidget);
    router.go(AppRoutes.fitness);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fitness.newAchievement')), findsNothing);
  });

  testWidgets('the week that ended is shown once', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final container = sampleContainer(week: true);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('week.summary')), findsNothing);
    final router = container.read(routerProvider)..go(AppRoutes.fitness);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('week.summary')), findsOneWidget);
    expect(find.byKey(const Key('week.met')), findsOneWidget);
    await tester.tap(find.byKey(const Key('week.done')));
    await tester.pumpAndSettle();
    router.go(AppRoutes.fitnessProgress);
    await tester.pumpAndSettle();
    router.go(AppRoutes.fitness);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('week.summary')), findsNothing);
  });
}
