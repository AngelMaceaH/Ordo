import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

import '../../support/sample_app.dart';

Finder _key(String k) => find.byKey(Key(k));

void main() {
  setUpAll(loadSampleApp);

  Future<void> open(WidgetTester tester, FakeLife life, String route) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(life: life);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(route);
    await tester.pumpAndSettle();
  }

  testWidgets('an idea brings its first steps', (tester) async {
    final life = FakeLife(empty: true);
    await open(tester, life, AppRoutes.life);
    await tester.tap(_key('life.idea.Hacer un viaje'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('life.goal.name'), 'Ir a Copán');
    await tester.tap(_key('life.goal.save'));
    await tester.pumpAndSettle();
    expect(life.goals.single.name, 'Ir a Copán');
    expect(life.steps.map((s) => s.goalId).toSet(), {life.goals.single.id});
    expect(life.steps, hasLength(4));
    expect(find.text('0 de 4 pasos'), findsOneWidget);
  });

  testWidgets('a goal without a name is not saved', (tester) async {
    final life = FakeLife(empty: true);
    await open(tester, life, AppRoutes.life);
    await tester.tap(_key('shell.add'));
    await tester.pumpAndSettle();
    await tester.tap(_key('life.goal.save'));
    await tester.pumpAndSettle();
    expect(find.text('Ponle un nombre'), findsOneWidget);
    expect(life.goals, isEmpty);
  });

  testWidgets('a step with its date is added and marked', (tester) async {
    final life = FakeLife();
    await open(tester, life, AppRoutes.life);
    await tester.tap(_key('life.addStep.Estudiar diseño'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('life.step.name'), 'Comprar libretas');
    await tester.tap(find.text('En una semana'));
    await tester.pumpAndSettle();
    await tester.tap(_key('life.step.save'));
    await tester.pumpAndSettle();
    final added = life.steps.last;
    expect(added.position, 2);
    expect(added.dueOn, addDays(dayOf(DateTime.now()), 7));

    await tester.tap(_key('life.step.Comprar libretas'));
    await tester.pumpAndSettle();
    expect(life.steps.last.doneOn, dayOf(DateTime.now()));
    expect(_key('life.step.Comprar libretas'), findsNothing);
    await tester.tap(_key('life.showDone.Estudiar diseño'));
    await tester.pumpAndSettle();
    expect(_key('life.step.Comprar libretas'), findsOneWidget);
  });

  testWidgets('with its steps done the goal is celebrated and kept', (
    tester,
  ) async {
    final life = FakeLife();
    await open(tester, life, AppRoutes.life);
    expect(_key('life.achieve.Estudiar diseño'), findsNothing);
    await tester.tap(_key('life.achieve.Viaje a Roatán'));
    await tester.pumpAndSettle();
    expect(_key('life.achieved'), findsOneWidget);
    await tester.tap(_key('life.achieved.ok'));
    await tester.pumpAndSettle();
    expect(find.text('Viaje a Roatán'), findsNothing);
    await tester.tap(find.text('Logradas'));
    await tester.pumpAndSettle();
    expect(_key('life.done.Viaje a Roatán'), findsOneWidget);
    expect(_key('life.done.Sacar la licencia'), findsOneWidget);
  });

  testWidgets('deleting a goal asks and takes its steps', (tester) async {
    final life = FakeLife();
    await open(tester, life, AppRoutes.life);
    await tester.tap(_key('life.edit.Estudiar diseño'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key('life.goal.remove'));
    await tester.tap(_key('life.goal.remove'));
    await tester.pumpAndSettle();
    await tester.tap(_key('life.goal.remove.confirm'));
    await tester.pumpAndSettle();
    expect(life.goals.map((g) => g.id), isNot(contains('l1')));
    expect(life.steps.map((s) => s.goalId), isNot(contains('l1')));
  });

  testWidgets('Inicio shows the next step', (tester) async {
    await open(tester, FakeLife(), AppRoutes.home);
    await tester.ensureVisible(_key('home.day.step'));
    expect(find.text('Inscribirme'), findsOneWidget);
    await tester.tap(_key('home.day.step'));
    await tester.pumpAndSettle();
    expect(find.text('Metas de vida'), findsWidgets);
  });
}
