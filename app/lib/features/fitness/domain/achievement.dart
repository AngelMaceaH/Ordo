import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

/// What the module celebrates: keeping at it, never what the scale says.
enum AchievementKind {
  streak('Racha', 'semana seguida', 'semanas seguidas', [2, 4, 8, 12, 26, 52]),
  days('Constancia', 'día marcado', 'días marcados', [
    7, 30, 100, 250, 500, 1000, //
  ]),
  exercise('En movimiento', 'día activo', 'días activos', [
    5, 20, 50, 100, 200, 365, //
  ]),
  sleep('Buen descanso', 'noche de 7 h o más', 'noches de 7 h o más', [
    5, 20, 50, 100, 200, 365, //
  ]),
  water('Hidratación', 'día con tu meta', 'días con tu meta', [
    7, 30, 60, 120, 240, 365, //
  ]),
  mood('Conocerte', 'día anotado', 'días anotados', [
    7, 30, 60, 120, 240, 365, //
  ]);

  const AchievementKind(this.label, this._one, this._many, this.steps);

  final String label;
  final String _one;
  final String _many;

  /// What each level takes.
  final List<int> steps;

  String unit(int count) => count == 1 ? _one : _many;
}

/// How far one of them is. It is worked out of what is written down, so there
/// is nothing to store and it counts what came before it existed.
@immutable
final class Achievement {
  const Achievement(this.kind, this.count);

  final AchievementKind kind;
  final int count;

  /// Steps reached.
  int get level => kind.steps.where((s) => count >= s).length;

  /// What the next one takes; null with all of them.
  int? get next => kind.steps.where((s) => count < s).firstOrNull;

  /// Of the way to [next] from zero, so that it never goes back.
  double get share => next == null ? 1 : count / next!;
}

/// All of them, in the order of [AchievementKind]. [routineId] is the habit
/// the training marks, whatever its icon.
List<Achievement> achievementsOf(
  List<HabitProgress> habits,
  Iterable<Checkin> checkins, {
  String? routineId,
}) {
  Set<DateTime> daysOf(bool Function(Habit) test) => {
    for (final h in habits)
      if (test(h.habit)) ...h.days,
  };
  return [
    for (final kind in AchievementKind.values)
      Achievement(kind, switch (kind) {
        AchievementKind.streak => habits.fold(0, (best, h) {
          final weeks = longestStreak(h);
          return weeks > best ? weeks : best;
        }),
        AchievementKind.days => daysOf((_) => true).length,
        AchievementKind.exercise => daysOf(
          (h) => h.id == routineId || HabitArea.of(h) == HabitArea.exercise,
        ).length,
        AchievementKind.water => daysOf(isWater).length,
        AchievementKind.sleep =>
          checkins.where((c) => (c.sleepMinutes ?? 0) >= enoughSleep).length,
        AchievementKind.mood => checkins.where((c) => c.mood != null).length,
      }),
  ];
}

/// The most weeks in a row [h] ever met its target.
int longestStreak(HabitProgress h) {
  final met = {
    for (final monday in {for (final d in h.days) mondayOf(d)})
      if (h.inWeek(monday) >= h.habit.weeklyTarget) monday,
  };
  var best = 0;
  for (final monday in met) {
    // Counted from where each one starts.
    if (met.contains(addDays(monday, -7))) continue;
    var weeks = 1;
    while (met.contains(addDays(monday, 7 * weeks))) {
      weeks++;
    }
    if (weeks > best) best = weeks;
  }
  return best;
}
