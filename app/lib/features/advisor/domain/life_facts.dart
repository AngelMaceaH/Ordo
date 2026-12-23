import 'package:intl/intl.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/rewards/domain/reward.dart';

/// Most of each, so that all the facts fit in the backend's limit.
const int _most = 10;

const String _wellbeingXp =
    'Gana 5 XP por marcar un hábito (hasta 3 al día), 10 XP por cumplir la '
    'meta semanal de un hábito (hasta 3) y 10 XP por registrar su peso cada '
    'semana';
const String _moneyXp =
    'Gana 10 XP por registrar un ingreso, 20 XP por depositar en ahorros y '
    '200 XP por depositar en aportaciones';

/// What the AI gets to know besides the money: habits, level, XP and rewards.
/// Never the weight. What is null did not load and goes unsaid.
List<String> lifeFacts({
  List<HabitProgress>? habits,
  UserStats? stats,
  List<Reward>? rewards,
}) => [
  if (habits != null && habits.isEmpty)
    'Aún no tiene hábitos; se crean en Bienestar',
  for (final h in (habits ?? const <HabitProgress>[]).take(_most))
    _habitFact(h),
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
  final lastWeek = h.inWeek(addDays(mondayOf(h.today), -7));
  return 'Hábito ${cleanName(h.habit.name)}: '
      '${h.doneOn(h.today) ? 'hoy ya lo hizo' : 'hoy no lo ha marcado'}; '
      'esta semana ${h.thisWeek} de ${h.habit.weeklyTarget} días; '
      'la semana pasada $lastWeek; racha de ${h.streakWeeks} semanas';
}

String _rewardFact(Reward r, UserStats? stats) {
  final missing = stats == null ? null : r.cost - stats.balance;
  return 'Recompensa ${cleanName(r.name)}: ${_xp(r.cost)}'
      '${switch (missing) {
        null => '',
        <= 0 => ', le alcanza',
        final m => ', le faltan ${_xp(m)}',
      }}';
}
