import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

/// A goal that is neither money nor health, such as studying or a trip.
@immutable
final class LifeGoal {
  const LifeGoal({
    required this.id,
    required this.name,
    required this.icon,
    this.why = '',
    this.targetOn,
    this.doneOn,
    this.createdAt,
  });

  factory LifeGoal.fromRow(Map<String, dynamic> r) => LifeGoal(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: r['icon'] as String,
    why: r['why'] as String? ?? '',
    targetOn: _date(r['target_on']),
    doneOn: _date(r['done_on']),
    createdAt: _date(r['created_at']),
  );

  static const int maxName = 60;
  static const int maxWhy = 200;

  final String id;
  final String name;
  final String icon;

  /// Why it matters to the user.
  final String why;
  final DateTime? targetOn;

  /// The day it was achieved.
  final DateTime? doneOn;
  final DateTime? createdAt;

  LifeGoal doneAt(DateTime? day) => LifeGoal(
    id: id,
    name: name,
    icon: icon,
    why: why,
    targetOn: targetOn,
    doneOn: day,
    createdAt: createdAt,
  );
}

/// A small step towards a goal.
@immutable
final class GoalStep {
  const GoalStep({
    required this.id,
    required this.goalId,
    required this.name,
    this.position = 0,
    this.dueOn,
    this.doneOn,
  });

  factory GoalStep.fromRow(Map<String, dynamic> r) => GoalStep(
    id: r['id'] as String,
    goalId: r['goal_id'] as String,
    name: r['name'] as String,
    position: (r['position'] as num?)?.toInt() ?? 0,
    dueOn: _date(r['due_on']),
    doneOn: _date(r['done_on']),
  );

  static const int maxName = 80;

  final String id;
  final String goalId;
  final String name;

  /// The order they were written in.
  final int position;
  final DateTime? dueOn;
  final DateTime? doneOn;

  bool get done => doneOn != null;

  GoalStep doneAt(DateTime? day) => GoalStep(
    id: id,
    goalId: goalId,
    name: name,
    position: position,
    dueOn: dueOn,
    doneOn: day,
  );
}

/// A goal with its steps.
@immutable
final class GoalPlan {
  const GoalPlan(this.goal, this.left, this.done);

  factory GoalPlan.of(LifeGoal goal, Iterable<GoalStep> steps) {
    final mine = [
      for (final s in steps)
        if (s.goalId == goal.id) s,
    ];
    return GoalPlan(
      goal,
      [
        for (final s in mine)
          if (!s.done) s,
      ]..sort(byDue),
      [
        for (final s in mine)
          if (s.done) s,
      ]..sort((a, b) => b.doneOn!.compareTo(a.doneOn!)),
    );
  }

  final LifeGoal goal;

  /// Steps to do: those with a date first, the soonest before.
  final List<GoalStep> left;

  /// Steps done, the last one first.
  final List<GoalStep> done;

  int get total => left.length + done.length;
  double get share => total == 0 ? 0 : done.length / total;

  /// Only the user says it is achieved, once nothing is left.
  bool get ready => goal.doneOn == null && total > 0 && left.isEmpty;

  int get nextPosition => [
    for (final s in [...left, ...done]) s.position + 1,
  ].fold(0, (a, b) => a > b ? a : b);

  static int byDue(GoalStep a, GoalStep b) {
    final (da, db) = (a.dueOn, b.dueOn);
    final due = switch ((da, db)) {
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
      (final da?, final db?) => da.compareTo(db),
    };
    return due != 0 ? due : a.position.compareTo(b.position);
  }
}

/// Days before its date when a step shows on Inicio.
const int stepSoonDays = 7;

/// The step of [plans] to look at next: the soonest with a date within
/// [stepSoonDays], also when it is late.
GoalStep? stepSoon(Iterable<GoalPlan> plans, DateTime today) {
  final soon = [
    for (final p in plans)
      if (p.goal.doneOn == null)
        for (final s in p.left)
          if (s.dueOn case final due?
              when daysBetween(today, due) <= stepSoonDays)
            s,
  ]..sort(GoalPlan.byDue);
  return soon.firstOrNull;
}

/// Something to start from, with its first steps.
typedef GoalIdea = ({String name, String icon, List<String> steps});

const List<GoalIdea> goalIdeas = [
  (
    name: 'Estudiar algo nuevo',
    icon: 'school',
    steps: [
      'Escribir qué quiero aprender y para qué',
      'Comparar tres opciones y sus costos',
      'Inscribirme',
      'Apartar mis horas de estudio de la semana',
    ],
  ),
  (
    name: 'Hacer un viaje',
    icon: 'travel',
    steps: [
      'Elegir el lugar y las fechas',
      'Calcular cuánto cuesta',
      'Revisar mis documentos',
      'Reservar el transporte y dónde dormir',
    ],
  ),
  (
    name: 'Aprender un idioma',
    icon: 'celebration',
    steps: [
      'Hacer una prueba para saber mi nivel',
      'Elegir un curso o una app',
      'Practicar 15 minutos al día por un mes',
      'Tener mi primera conversación',
    ],
  ),
  (
    name: 'Ordenar mi casa',
    icon: 'home',
    steps: [
      'Hacer una lista de los espacios',
      'Empezar por el más pequeño',
      'Donar o botar lo que no uso',
    ],
  ),
];

abstract interface class LifeRepository {
  Stream<List<LifeGoal>> watchGoals();
  Stream<List<GoalStep>> watchSteps();
  Future<void> saveGoal(LifeGoal goal);
  Future<void> saveStep(GoalStep step);
  Future<void> removeStep(GoalStep step);

  /// With its steps.
  Future<void> removeGoal(GoalPlan plan);
}
