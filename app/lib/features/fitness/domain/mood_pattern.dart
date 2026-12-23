import 'package:meta/meta.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

/// The user felt better the days with [habit], or after a night of
/// [enoughSleep] when it is null. Averages go from 1 to 5.
@immutable
final class MoodPattern {
  const MoodPattern(this.habit, {required this.withIt, required this.without});

  final Habit? habit;
  final double withIt;
  final double without;

  double get difference => withIt - without;
}

/// What goes with the better days, the clearest first. Each side needs [days]
/// days, and only what is at least [least] better counts: it says what goes
/// together, not why, so it stays quiet about what looks worse.
List<MoodPattern> moodPatterns(
  List<HabitProgress> habits,
  Iterable<Checkin> checkins, {
  int days = 7,
  double least = 0.4,
}) {
  final felt = [
    for (final c in checkins)
      if (c.mood != null) c,
  ];
  MoodPattern? compare(
    Habit? habit,
    Iterable<Checkin> among,
    bool Function(Checkin) test,
  ) {
    final yes = [
      for (final c in among)
        if (test(c)) c.mood!.level,
    ];
    final no = [
      for (final c in among)
        if (!test(c)) c.mood!.level,
    ];
    if (yes.length < days || no.length < days) return null;
    double mean(List<int> levels) =>
        levels.reduce((a, b) => a + b) / levels.length;
    final found = MoodPattern(habit, withIt: mean(yes), without: mean(no));
    return found.difference >= least ? found : null;
  }

  final all = [
    ?compare(
      null,
      felt.where((c) => c.sleepMinutes != null),
      (c) => c.sleepMinutes! >= enoughSleep,
    ),
    for (final h in habits)
      if (h.days.isNotEmpty)
        // Before its first mark, the habit was not being followed.
        // Today it may still be done.
        ?compare(
          h.habit,
          felt.where((c) => !c.day.isBefore(h.first!) && c.day != h.today),
          (c) => h.doneOn(c.day),
        ),
  ]..sort((a, b) => b.difference.compareTo(a.difference));
  return all;
}
