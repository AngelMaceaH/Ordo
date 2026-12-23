import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/life/data/local_life_repository.dart';
import 'package:ordo/features/life/domain/life_goal.dart';

void main() {
  late AppDatabase db;
  late LocalLifeRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LocalLifeRepository(DocStore(db, onLocalChange: () {}), 'u');
  });
  tearDown(() => db.close());

  final goal = LifeGoal(
    id: 'g',
    name: 'Estudiar',
    icon: 'school',
    why: 'Por mí',
    targetOn: DateTime(2027, 6),
    createdAt: DateTime(2026, 12, 23),
  );
  final step = GoalStep(
    id: 's',
    goalId: 'g',
    name: 'Inscribirme',
    position: 2,
    dueOn: DateTime(2027),
  );

  test('goals and steps come back as they were saved', () async {
    await repo.saveGoal(goal);
    await repo.saveStep(step.doneAt(DateTime(2027, 1, 2)));
    final g = (await repo.watchGoals().first).single;
    expect(
      (g.name, g.icon, g.why, g.targetOn, g.doneOn),
      ('Estudiar', 'school', 'Por mí', DateTime(2027, 6), null),
    );
    final s = (await repo.watchSteps().first).single;
    expect(
      (s.goalId, s.name, s.position, s.dueOn, s.doneOn),
      ('g', 'Inscribirme', 2, DateTime(2027), DateTime(2027, 1, 2)),
    );
  });

  test('deleting a goal deletes its steps too', () async {
    await repo.saveGoal(goal);
    await repo.saveStep(step);
    await repo.removeGoal(GoalPlan.of(goal, [step]));
    expect(await repo.watchGoals().first, isEmpty);
    expect(await repo.watchSteps().first, isEmpty);
    // Both deletions wait for the server.
    expect(await db.select(db.pendingDocs).get(), hasLength(2));
  });

  test('the goals are sent before their steps', () {
    const docs = SyncEngine.editableDocs;
    expect(
      docs.indexOf('life_goals'),
      lessThan(docs.indexOf('life_goal_steps')),
    );
  });
}
