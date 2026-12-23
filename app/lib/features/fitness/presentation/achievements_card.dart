import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/features/fitness/domain/achievement.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/progress_page.dart';

/// What keeping at it has earned, and what the next level takes.
class AchievementsCard extends ConsumerWidget {
  const AchievementsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(achievementsProvider);
    if (all.isEmpty) return const SizedBox.shrink();
    final reached = all.fold(0, (sum, a) => sum + a.level);
    final total = all.fold(0, (sum, a) => sum + a.kind.steps.length);
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.lg),
      child: GlassCard(
        key: const Key('progress.achievements'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardHeader(
              'Logros',
              trailing: Text(
                '$reached de $total',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: OrdoSpace.sm),
            ResponsiveColumns(
              items: [for (final a in all) _Row(a)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.achievement);

  final Achievement achievement;

  static (IconData, Color) _look(AchievementKind kind) => switch (kind) {
    AchievementKind.streak => (
      Icons.local_fire_department_outlined,
      OrdoColors.peach,
    ),
    AchievementKind.days => (Icons.event_available, OrdoColors.accent),
    AchievementKind.exercise => (
      Icons.directions_run,
      areaColor(HabitArea.exercise),
    ),
    AchievementKind.sleep => (
      Icons.bedtime_outlined,
      areaColor(HabitArea.sleep),
    ),
    AchievementKind.water => (
      Icons.water_drop_outlined,
      areaColor(HabitArea.food),
    ),
    AchievementKind.mood => (Icons.mood, OrdoColors.warning),
  };

  @override
  Widget build(BuildContext context) {
    final a = achievement;
    final theme = Theme.of(context).textTheme;
    final (icon, color) = _look(a.kind);
    final next = a.next;
    return MergeSemantics(
      child: Row(
        children: [
          ExcludeSemantics(
            child: ProgressRing(
              value: a.share,
              size: 52,
              stroke: 5,
              color: color,
              dotColor: color,
              child: Icon(
                icon,
                size: 22,
                color: a.level == 0 ? OrdoColors.textMuted : color,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.level == 0
                      ? a.kind.label
                      : '${a.kind.label} · nivel ${a.level}',
                  style: theme.titleSmall,
                ),
                Text(
                  next == null
                      ? '${a.count} ${a.kind.unit(a.count)}. ¡Todos los '
                            'niveles!'
                      : '${a.count} de $next ${a.kind.unit(next)}',
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
