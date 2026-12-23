import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/exercise.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

enum TrainingGoal {
  lose('Bajar de peso'),
  strength('Ganar fuerza'),
  health('Estar en forma');

  const TrainingGoal(this.label);
  final String label;
}

enum TrainingPlace {
  home('En casa'),
  dumbbells('Mancuernas'),
  gym('Gimnasio');

  const TrainingPlace(this.label);
  final String label;
}

enum TrainingLevel {
  beginner('Estoy empezando'),
  intermediate('Ya entreno');

  const TrainingLevel(this.label);
  final String label;
}

/// What a day of training is about.
enum TrainingFocus {
  fullA('Cuerpo completo A', [
    Move.squat,
    Move.push,
    Move.pull,
    Move.core,
    Move.hinge,
    Move.shoulders,
    Move.legs,
  ]),
  fullB('Cuerpo completo B', [
    Move.hinge,
    Move.shoulders,
    Move.pull,
    Move.core,
    Move.legs,
    Move.push,
    Move.squat,
  ]),
  lower('Piernas y abdomen', [
    Move.squat,
    Move.hinge,
    Move.core,
    Move.legs,
    Move.hinge,
    Move.core,
    Move.legs,
  ]),
  upper('Pecho, espalda y hombros', [
    Move.push,
    Move.pull,
    Move.shoulders,
    Move.core,
    Move.push,
    Move.pull,
    Move.core,
  ]),
  cardio('Cardio', [Move.cardio]),
  mobility('Movilidad y estiramiento', [
    Move.mobility,
    Move.mobility,
    Move.mobility,
    Move.mobility,
    Move.mobility,
    Move.mobility,
  ]);

  const TrainingFocus(this.label, this.moves);
  final String label;

  /// In order of importance: a short session takes the first ones.
  final List<Move> moves;
}

/// An exercise with how much of it to do.
@immutable
final class WorkoutItem {
  const WorkoutItem({
    required this.exercise,
    required this.suggested,
    required this.sets,
    this.reps,
    this.seconds,
  });

  final Exercise exercise;

  /// The id of the one the app recommended here, when it was changed.
  final String suggested;
  final int sets;

  /// One of the two.
  final int? reps;
  final int? seconds;

  /// "3 × 10 por lado"
  String get dose {
    final s = seconds;
    final amount = s == null
        ? '$reps repeticiones'
        : s >= 60
        ? '${s ~/ 60} min'
        : '$s segundos';
    return '${sets > 1 ? '$sets × ' : ''}$amount'
        '${exercise.eachSide ? ' por lado' : ''}';
  }
}

/// The training of a day.
@immutable
final class Workout {
  const Workout({
    required this.day,
    required this.focus,
    required this.week,
    required this.minutes,
    required this.items,
  });

  /// Minutes to warm up and to cool down.
  static const int warmUp = 5;
  static const int coolDown = 3;

  final DateTime day;
  final TrainingFocus focus;

  /// Of the plan, from 1.
  final int week;
  final int minutes;
  final List<WorkoutItem> items;

  /// Every fourth week asks for less, to recover.
  bool get light => week % 4 == 0;
}

/// The exercise routine of the user.
@immutable
final class TrainingPlan {
  const TrainingPlan({
    required this.habitId,
    required this.goal,
    required this.place,
    required this.level,
    required this.weekdays,
    required this.minutes,
    required this.startsOn,
    required this.endsOn,
    this.lowImpact = false,
    this.swaps = const {},
  });

  factory TrainingPlan.fromRow(Map<String, dynamic> r) {
    final days = (r['weekdays'] as num).toInt();
    return TrainingPlan(
      habitId: r['habit_id'] as String,
      goal: _named(TrainingGoal.values, r['goal'], TrainingGoal.health),
      place: _named(TrainingPlace.values, r['place'], TrainingPlace.home),
      level: _named(TrainingLevel.values, r['level'], TrainingLevel.beginner),
      weekdays: {
        for (var d = 1; d <= 7; d++)
          if (days & (1 << (d - 1)) != 0) d,
      },
      minutes: (r['minutes'] as num).toInt(),
      lowImpact: r['low_impact'] as bool? ?? false,
      startsOn: DateTime.parse(r['starts_on'] as String),
      endsOn: DateTime.parse(r['ends_on'] as String),
      swaps: {
        for (final e in (r['swaps'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      },
    );
  }

  static T _named<T extends Enum>(List<T> values, Object? name, T other) =>
      values.where((v) => v.name == name).firstOrNull ?? other;

  static const int maxDays = 6;

  /// The habit marked by training.
  final String habitId;
  final TrainingGoal goal;
  final TrainingPlace place;
  final TrainingLevel level;

  /// 1 (Monday) to 7.
  final Set<int> weekdays;
  final int minutes;

  /// Without jumps nor runs.
  final bool lowImpact;
  final DateTime startsOn;

  /// The last day, included.
  final DateTime endsOn;

  /// Exercises changed for others, by id.
  final Map<String, String> swaps;

  Map<String, Object?> toRow(String userId) => {
    'id': userId,
    'user_id': userId,
    'habit_id': habitId,
    'goal': goal.name,
    'place': place.name,
    'level': level.name,
    'weekdays': weekdays.fold<int>(0, (bits, d) => bits | 1 << (d - 1)),
    'minutes': minutes,
    'low_impact': lowImpact,
    'starts_on': dayKey(startsOn),
    'ends_on': dayKey(endsOn),
    'swaps': swaps,
  };

  /// Does [to] wherever the app recommends [suggested].
  TrainingPlan swap(String suggested, String to) => TrainingPlan(
    habitId: habitId,
    goal: goal,
    place: place,
    level: level,
    weekdays: weekdays,
    minutes: minutes,
    lowImpact: lowImpact,
    startsOn: startsOn,
    endsOn: endsOn,
    swaps: {
      for (final e in swaps.entries)
        if (e.key != suggested) e.key: e.value,
      if (to != suggested) suggested: to,
    },
  );

  bool trainsOn(DateTime day) =>
      weekdays.contains(day.weekday) &&
      !day.isBefore(startsOn) &&
      !day.isAfter(endsOn);

  /// Every day of training, in order.
  List<DateTime> get days => [
    for (var d = startsOn; !d.isAfter(endsOn); d = addDays(d, 1))
      if (weekdays.contains(d.weekday)) d,
  ];

  /// The first day of training from [day] on.
  DateTime? next(DateTime day) {
    var d = day.isBefore(startsOn) ? startsOn : day;
    for (; !d.isAfter(endsOn); d = addDays(d, 1)) {
      if (weekdays.contains(d.weekday)) return d;
    }
    return null;
  }

  /// The exercises of a kind that fit the place, the level and the knees.
  List<Exercise> optionsFor(Move move) => [
    for (final e in exercises)
      if (e.move == move &&
          e.places.contains(place) &&
          !(e.hard && level == TrainingLevel.beginner) &&
          !(e.impact && lowImpact))
        e,
  ];

  /// What each training day of a week is about.
  List<TrainingFocus> get _focuses => switch ((goal, weekdays.length)) {
    (_, 1) => const [TrainingFocus.fullA],
    (_, 2) => const [TrainingFocus.fullA, TrainingFocus.fullB],
    (TrainingGoal.strength, 3) => const [
      TrainingFocus.fullA,
      TrainingFocus.fullB,
      TrainingFocus.fullA,
    ],
    (_, 3) => const [
      TrainingFocus.fullA,
      TrainingFocus.cardio,
      TrainingFocus.fullB,
    ],
    (TrainingGoal.strength, 4) => const [
      TrainingFocus.lower,
      TrainingFocus.upper,
      TrainingFocus.lower,
      TrainingFocus.upper,
    ],
    (TrainingGoal.lose, 4) => const [
      TrainingFocus.fullA,
      TrainingFocus.cardio,
      TrainingFocus.fullB,
      TrainingFocus.cardio,
    ],
    (_, 4) => const [
      TrainingFocus.fullA,
      TrainingFocus.cardio,
      TrainingFocus.fullB,
      TrainingFocus.mobility,
    ],
    (TrainingGoal.strength, 5) => const [
      TrainingFocus.lower,
      TrainingFocus.upper,
      TrainingFocus.cardio,
      TrainingFocus.lower,
      TrainingFocus.upper,
    ],
    (_, 5) => const [
      TrainingFocus.fullA,
      TrainingFocus.cardio,
      TrainingFocus.fullB,
      TrainingFocus.cardio,
      TrainingFocus.mobility,
    ],
    (TrainingGoal.strength, _) => const [
      TrainingFocus.lower,
      TrainingFocus.upper,
      TrainingFocus.cardio,
      TrainingFocus.lower,
      TrainingFocus.upper,
      TrainingFocus.mobility,
    ],
    _ => const [
      TrainingFocus.fullA,
      TrainingFocus.cardio,
      TrainingFocus.fullB,
      TrainingFocus.cardio,
      TrainingFocus.mobility,
      TrainingFocus.cardio,
    ],
  };

  /// What to do on [day]; null when it is not a day of training.
  Workout? workoutOn(DateTime day) {
    if (!trainsOn(day)) return null;
    final sorted = weekdays.toList()..sort();
    final focus = _focuses[sorted.indexOf(day.weekday)];
    final week = daysBetween(mondayOf(startsOn), day) ~/ 7;
    // Three weeks asking a little more each, and an easier one.
    final step = const [0, 1, 2, -1][week % 4];
    final starting = level == TrainingLevel.beginner;
    final main = minutes - Workout.warmUp - Workout.coolDown;
    final used = <String>{};

    WorkoutItem? item(Move move, {required int sets, int? reps, int? seconds}) {
      final options = [
        for (final e in optionsFor(move))
          if (!used.contains(e.id)) e,
      ];
      if (options.isEmpty) return null;
      // Every four weeks, a different one.
      final suggested = options[(week ~/ 4) % options.length];
      final chosen =
          options.where((e) => e.id == swaps[suggested.id]).firstOrNull ??
          suggested;
      used.add(chosen.id);
      return WorkoutItem(
        exercise: chosen,
        suggested: suggested.id,
        sets: sets,
        reps: chosen.timed ? null : reps,
        seconds: chosen.timed ? seconds : null,
      );
    }

    final List<WorkoutItem?> items;
    switch (focus) {
      case TrainingFocus.cardio:
        final easier = step < 0 ? main * 4 ~/ 5 : main;
        items = [item(Move.cardio, sets: 1, seconds: easier * 60)];
      case TrainingFocus.mobility:
        items = [
          for (final m in focus.moves) item(m, sets: 2, seconds: 30),
        ];
      case TrainingFocus.fullA ||
          TrainingFocus.fullB ||
          TrainingFocus.lower ||
          TrainingFocus.upper:
        final sets = starting && minutes < 45 ? 2 : 3;
        final reps = (goal == TrainingGoal.strength ? 8 : 10) + step * 2;
        final seconds = (starting ? 20 : 30) + step * 5;
        // A set and its rest take under two minutes.
        const perSet = 1.75;
        final count = (main / (sets * perSet)).floor().clamp(
          3,
          focus.moves.length,
        );
        final left = main - (count * sets * perSet).ceil();
        items = [
          for (final m in focus.moves.take(count))
            item(m, sets: sets, reps: reps, seconds: seconds),
          if (left >= 8)
            item(Move.cardio, sets: 1, seconds: math.min(left, 15) * 60),
        ];
    }
    return Workout(
      day: day,
      focus: focus,
      week: week + 1,
      minutes: minutes,
      items: [...items.nonNulls],
    );
  }
}

/// How the days of a plan went.
typedef TrainingProgress = ({int done, int missed, int left});

TrainingProgress trainingProgress(TrainingPlan plan, HabitProgress habit) {
  var done = 0;
  var missed = 0;
  var left = 0;
  for (final d in plan.days) {
    if (habit.doneOn(d)) {
      done++;
    } else if (d.isBefore(habit.today)) {
      missed++;
    } else {
      left++;
    }
  }
  return (done: done, missed: missed, left: left);
}

/// Grams a week to count on: a pound or so, less for who weighs little.
int weeklyLoss(int grams) => math.min(500, (grams * 0.0075).round());

const int _defaultWeeks = 12;
const int _maxWeeks = 52;

/// How many weeks a plan takes. `reaches` is false when it is not the time to
/// reach a weight: there is none to lose or it is further than a year away.
({int weeks, bool reaches}) planLength(
  TrainingGoal goal, {
  int? grams,
  int? targetGrams,
}) {
  if (goal != TrainingGoal.lose ||
      grams == null ||
      targetGrams == null ||
      targetGrams >= grams) {
    return (weeks: _defaultWeeks, reaches: false);
  }
  final weeks = ((grams - targetGrams) / weeklyLoss(grams)).ceil();
  return (weeks: weeks.clamp(4, _maxWeeks), reaches: weeks <= _maxWeeks);
}
