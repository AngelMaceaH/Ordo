import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/burst.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/training_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/life/presentation/life_providers.dart';
import 'package:ordo/features/life/presentation/life_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// The day of the other modules on Inicio, each in its own color: the habits,
/// marked from here with a tap, the training, the next step of a goal and the
/// level. Nothing for who has no habits.
class DayCard extends ConsumerWidget {
  const DayCard({super.key});

  /// The rest are in Bienestar.
  static const int maxHabits = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(habitProgressProvider).value ?? const [];
    if (habits.isEmpty) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final theme = Theme.of(context).textTheme;
    final green = OrdoColors.palette.of(AppModule.fitness).indigoLight;
    final gold = OrdoColors.palette.of(AppModule.xp).indigoLight;
    final blue = OrdoColors.palette.of(AppModule.life).indigoLight;
    final step = ref.watch(stepSoonProvider);
    final share = dayShare(habits, today);
    final left = habits.where((h) => !h.doneOn(today)).length;
    final plan = ref.watch(trainingPlanProvider).value;
    final trained = ref.watch(trainingHabitProvider)?.doneOn(today) ?? false;
    final workout = trained ? null : plan?.workoutOn(today);
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    final level = stats.progress;
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.md),
      child: GlassCard(
        key: const Key('home.day'),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardHeader(
              'Tu día',
              trailing: TextButton(
                key: const Key('home.day.open'),
                onPressed: () => context.go(AppRoutes.fitness),
                child: const Text('Bienestar'),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                ExcludeSemantics(
                  child: ProgressRing(
                    value: share,
                    size: 52,
                    stroke: 6,
                    color: green,
                    dotColor: green,
                    child: AnimatedSwitcher(
                      duration: motion(context, 320),
                      child: left == 0
                          ? Icon(Icons.check, size: 22, color: green)
                          : Text(
                              '${habits.length - left}/${habits.length}',
                              style: sora(12, FontWeight.w700),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        left == 0
                            ? '¡Completaste tu día!'
                            : left == 1
                            ? 'Te falta un hábito'
                            : 'Te faltan $left hábitos',
                        key: const Key('home.day.left'),
                        style: theme.titleSmall,
                      ),
                      Text(
                        left == 0
                            ? 'Mañana seguimos.'
                            : 'Márcalos aquí con un toque.',
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final h in habits.take(maxHabits))
                  _HabitChip(progress: h, day: today, color: green),
              ],
            ),
            const SizedBox(height: 8),
            if (workout != null)
              _Line(
                key: const Key('home.day.training'),
                icon: Icons.directions_run,
                color: green,
                text: 'Hoy toca: ${workout.focus.label}',
                detail: '${workout.minutes} min',
                route: AppRoutes.fitnessTraining,
              ),
            if (step != null)
              _Line(
                key: const Key('home.day.step'),
                icon: Icons.flag_outlined,
                color: blue,
                text: step.name,
                detail: stepDay(step.dueOn!, today),
                route: AppRoutes.life,
              ),
            _Line(
              key: const Key('home.day.level'),
              icon: Icons.bolt,
              color: gold,
              text: 'Nivel ${level.level}',
              detail:
                  'Faltan ${level.xpForLevel - level.xpIntoLevel} XP para el '
                  '${level.level + 1}',
              route: AppRoutes.level,
            ),
          ],
        ),
      ),
    );
  }
}

/// Marks a habit, or adds to it when it is counted. Once a counted one is
/// done it opens its module instead, so that no tap adds by mistake.
class _HabitChip extends ConsumerWidget {
  const _HabitChip({
    required this.progress,
    required this.day,
    required this.color,
  });

  final HabitProgress progress;
  final DateTime day;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = progress.habit;
    final done = progress.doneOn(day);
    final amount = progress.amountOn(day);
    final radius = BorderRadius.circular(OrdoRadius.full);
    return Semantics(
      checked: done,
      child: Material(
        color: done ? color.withValues(alpha: 0.16) : OrdoColors.glass,
        borderRadius: radius,
        child: InkWell(
          key: Key('home.habit.${h.name}'),
          borderRadius: radius,
          onTap: () {
            if (h.counted && done) return context.go(AppRoutes.fitness);
            unawaited(HapticFeedback.lightImpact());
            unawaited(
              ref
                  .read(fitnessRepositoryProvider)
                  .setAmount(
                    h,
                    day,
                    h.counted
                        ? amount + h.step
                        : done
                        ? 0
                        : 1,
                  ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Burst(
                    on: done,
                    child: Icon(
                      done ? Icons.check_circle : categoryIcon(h.icon),
                      size: 18,
                      color: done ? color : OrdoColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      h.counted
                          ? '${h.name}  $amount/${h.dailyAmount}'
                          : h.name,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: OrdoColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.color,
    required this.text,
    required this.detail,
    required this.route,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String detail;
  final String route;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(OrdoRadius.sm),
    onTap: () => context.go(route),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(text, style: Theme.of(context).textTheme.titleSmall),
                Text(detail, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 20, color: OrdoColors.textMuted),
        ],
      ),
    ),
  );
}
