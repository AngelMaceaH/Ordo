import 'package:intl/intl.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/rewards/domain/reward.dart';

/// Most of each, so that all the facts fit in the backend's limit.
const int _most = 10;

const String _wellbeingXp =
    'Gana 5 XP por completar un hábito (hasta 3 al día), 10 XP por cumplir su '
    'meta semanal (hasta 3), 10 XP por anotar su peso cada semana y 5 XP por '
    'anotar su sueño o ánimo cada día';
const String _moneyXp =
    'Gana 10 XP por registrar un ingreso, 20 XP por depositar en ahorros y '
    '200 XP por depositar en aportaciones';

/// What the AI gets to know besides the money: habits, level, XP and rewards.
/// Never the weight, the sleep nor the mood. What is null did not load and goes
/// unsaid.
List<String> lifeFacts({
  List<HabitProgress>? habits,
  UserStats? stats,
  List<Reward>? rewards,
  TrainingPlan? plan,
}) => [
  if (habits != null && habits.isEmpty)
    'Aún no tiene hábitos; se crean en Bienestar',
  for (final h in (habits ?? const <HabitProgress>[]).take(_most))
    _habitFact(h),
  if (plan != null && habits != null && habits.isNotEmpty)
    _trainingFact(plan, habits.first.today),
  if (stats != null) ...[
    'Está en el nivel ${stats.progress.level}',
    'XP para canjear: ${_xp(stats.balance)}',
    'XP ganado desde que empezó: ${_xp(stats.totalXp)}',
  ],
  _wellbeingXp,
  _moneyXp,
  if (rewards != null && rewards.isEmpty)
    'Aún no tiene recompensas; se crean en Recompensas',
  for (final r in (rewards ?? const <Reward>[]).take(_most))
    _rewardFact(r, stats),
];

String _xp(int xp) => '${NumberFormat.decimalPattern('es_419').format(xp)} XP';

String _habitFact(HabitProgress h) {
  final done = h.doneOn(h.today);
  final unit = cleanName(h.habit.unit);
  final lastWeek = h.inWeek(addDays(mondayOf(h.today), -7));
  return 'Hábito ${cleanName(h.habit.name)}: '
      '${h.habit.counted
          ? 'hoy lleva ${h.amountOn(h.today)} de '
                '${h.habit.dailyAmount} $unit'
          : done
          ? 'hoy ya lo hizo'
          : 'hoy no lo ha marcado'}; '
      'esta semana ${h.thisWeek} de ${h.habit.weeklyTarget} días; '
      'la semana pasada $lastWeek; racha de ${h.streakWeeks} semanas';
}

String _trainingFact(TrainingPlan plan, DateTime today) {
  final next = plan.next(today);
  final workout = next == null ? null : plan.workoutOn(next);
  final days = plan.weekdays.toList()..sort();
  final when = days.map((d) => _weekdays[d - 1]).join(', ');
  final start =
      'Rutina de ejercicio: $when, ${plan.minutes} minutos, '
      '${plan.place.label.toLowerCase()}; ';
  if (next == null || workout == null) return '${start}ya terminó';
  final moves = workout.items.map((i) => i.exercise.name).join(', ');
  final day = next == today ? 'hoy toca' : 'lo próximo, el ${dayKey(next)}, es';
  return '$start$day ${workout.focus.label}: $moves';
}

const _weekdays = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String _rewardFact(Reward r, UserStats? stats) {
  final missing = stats == null ? null : r.cost - stats.balance;
  return 'Recompensa ${cleanName(r.name)}: ${_xp(r.cost)}'
      '${switch (missing) {
        null => '',
        <= 0 => ', le alcanza',
        final m => ', le faltan ${_xp(m)}',
      }}';
}
