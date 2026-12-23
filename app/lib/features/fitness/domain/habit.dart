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
    this.dailyAmount = 1,
    this.unit = '',
    this.createdAt,
  });

  factory Habit.fromRow(Map<String, dynamic> r) => Habit(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: r['icon'] as String,
    weeklyTarget: (r['weekly_target'] as num).toInt(),
    dailyAmount: (r['daily_amount'] as num?)?.toInt() ?? 1,
    unit: r['unit'] as String? ?? '',
    createdAt: DateTime.tryParse(r['created_at'] as String? ?? ''),
  );

  static const int maxName = 60;
  static const int maxUnit = 20;
  static const int maxAmount = 100000;

  final String id;
  final String name;
  final String icon;

  /// Days of the week it is meant to be done, 1 to 7.
  final int weeklyTarget;

  /// How much makes a day count (8 glasses); 1 when it is only marked.
  final int dailyAmount;

  /// "vasos"; empty when it is only marked.
  final String unit;
  final DateTime? createdAt;

  bool get counted => dailyAmount > 1;

  /// What a tap adds: the goal takes a dozen taps at most.
  int get step {
    if (dailyAmount <= 12) return 1;
    for (var size = 1; ; size *= 10) {
      for (final step in [size, size * 5]) {
        if (step > 1 && dailyAmount / step <= 12) return step;
      }
    }
  }
}

/// What was done of a habit in a day, and what it took then to count.
typedef DayLog = ({int amount, int goal});

/// One habit's days.
@immutable
final class HabitProgress {
  const HabitProgress(
    this.habit,
    this.days,
    this.today, {
    this.amounts = const {},
  });

  factory HabitProgress.fromLogs(
    Habit habit,
    Map<DateTime, DayLog> logs,
    DateTime today,
  ) => HabitProgress(
    habit,
    {
      for (final MapEntry(key: day, value: log) in logs.entries)
        if (log.amount >= log.goal) day,
    },
    today,
    amounts: {
      for (final MapEntry(key: day, value: log) in logs.entries)
        day: log.amount,
    },
  );

  final Habit habit;

  /// Midnight of each day that counts.
  final Set<DateTime> days;
  final DateTime today;

  /// What was done each day, also when it was not enough.
  final Map<DateTime, int> amounts;

  int amountOn(DateTime day) => amounts[dayOf(day)] ?? 0;

  bool doneOn(DateTime day) => days.contains(dayOf(day));

  /// The first day that counts; null without any.
  DateTime? get first =>
      days.isEmpty ? null : days.reduce((a, b) => a.isBefore(b) ? a : b);

  /// Whether it was being followed on [day]: since it was created, or since
  /// the first day marked when that is earlier.
  bool existedOn(DateTime day) {
    final created = habit.createdAt;
    final since = switch ((created == null ? null : dayOf(created), first)) {
      (final c?, final f?) => c.isBefore(f) ? c : f,
      (final c, final f) => c ?? f,
    };
    return since != null && !dayOf(day).isBefore(since);
  }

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

/// How many of the habits followed on [day] were done, and how many they
/// were.
({int done, int of}) doneOf(List<HabitProgress> habits, DateTime day) {
  final then = habits.where((h) => h.existedOn(day));
  return (done: then.where((h) => h.doneOn(day)).length, of: then.length);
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
const List<
  ({String name, String icon, int weeklyTarget, int dailyAmount, String unit})
>
starterHabits = [
  (
    name: 'Ejercicio',
    icon: 'fitness',
    weeklyTarget: 3,
    dailyAmount: 1,
    unit: '',
  ),
  (
    name: 'Tomar agua',
    icon: 'water',
    weeklyTarget: 7,
    dailyAmount: 8,
    unit: 'vasos',
  ),
  (
    name: 'Leer o estudiar',
    icon: 'book',
    weeklyTarget: 4,
    dailyAmount: 20,
    unit: 'minutos',
  ),
];

/// The page of the module a habit belongs to, told by its icon.
enum HabitArea {
  exercise({'fitness', 'run', 'bike', 'walk'}),
  sleep({'sleep', 'meditate'}),
  food({'water', 'fruit', 'restaurant', 'coffee'}),
  other({});

  const HabitArea(this.icons);

  final Set<String> icons;

  static HabitArea of(Habit habit) => values.firstWhere(
    (a) => a.icons.contains(habit.icon),
    orElse: () => other,
  );
}

/// The one counted with the glass.
bool isWater(Habit habit) => habit.icon == 'water';

/// "vaso" for one of "vasos".
String unitFor(String unit, int amount) => amount == 1 && unit.endsWith('s')
    ? unit.substring(0, unit.length - 1)
    : unit;
