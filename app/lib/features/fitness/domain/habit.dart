import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';

/// Something to do some days of each week.
@immutable
final class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.icon,
    required this.weeklyTarget,
    this.createdAt,
  });

  factory Habit.fromRow(Map<String, dynamic> r) => Habit(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: r['icon'] as String,
    weeklyTarget: (r['weekly_target'] as num).toInt(),
    createdAt: DateTime.tryParse(r['created_at'] as String? ?? ''),
  );

  static const int maxName = 60;

  final String id;
  final String name;
  final String icon;

  /// Days of the week it is meant to be done, 1 to 7.
  final int weeklyTarget;
  final DateTime? createdAt;
}

/// One habit's marked days.
@immutable
final class HabitProgress {
  const HabitProgress(this.habit, this.days, this.today);

  final Habit habit;

  /// Midnight of each marked day.
  final Set<DateTime> days;
  final DateTime today;

  bool doneOn(DateTime day) => days.contains(dayOf(day));

  /// Marked days of the week starting on [monday].
  int inWeek(DateTime monday) => [
    for (var i = 0; i < 7; i++)
      if (days.contains(addDays(monday, i))) i,
  ].length;

  int get thisWeek => inWeek(mondayOf(today));

  bool get weekDone => thisWeek >= habit.weeklyTarget;

  /// Weeks in a row that met the target. The running one counts once it is
  /// met and breaks nothing before that, so a bad day never ends a streak.
  int get streakWeeks {
    var monday = mondayOf(today);
    var count = weekDone ? 1 : 0;
    while (true) {
      monday = addDays(monday, -7);
      if (inWeek(monday) < habit.weeklyTarget) return count;
      count++;
    }
  }
}

/// Last day with nothing left to mark, so no reminder until it is over: today
/// when all is marked, Sunday when every week is done. Null when something
/// is missing today.
DateTime? quietThrough(List<HabitProgress> habits, DateTime today) {
  if (habits.every((h) => h.weekDone)) return addDays(mondayOf(today), 6);
  return habits.every((h) => h.weekDone || h.doneOn(today))
      ? dayOf(today)
      : null;
}

/// What a new user can start with in one tap.
const List<({String name, String icon, int weeklyTarget})> starterHabits = [
  (name: 'Ejercicio', icon: 'fitness', weeklyTarget: 3),
  (name: 'Tomar agua', icon: 'water', weeklyTarget: 7),
  (name: 'Leer o estudiar', icon: 'book', weeklyTarget: 4),
];
