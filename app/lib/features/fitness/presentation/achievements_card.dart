import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/domain/achievement.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/progress_page.dart';

/// Tells in Hoy that one went up, until Progreso is opened.
class NewAchievement extends ConsumerWidget {
  const NewAchievement({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fresh = ref.watch(newAchievementsProvider);
    if (fresh.isEmpty) return const SizedBox.shrink();
    final first = fresh.first;
    return Padding(
      padding: const EdgeInsets.only(top: OrdoSpace.sm),
      child: GlassCard(
        key: const Key('fitness.newAchievement'),
        onTap: () => context.go(AppRoutes.fitnessProgress),
        child: Row(
          children: [
            Icon(Icons.emoji_events_outlined, color: OrdoColors.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                fresh.length == 1
                    ? 'Nuevo logro: ${first.kind.label}, nivel ${first.level}'
                    : 'Tienes ${fresh.length} logros nuevos',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: OrdoColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// What keeping at it has earned, and what the next level takes.
class AchievementsCard extends ConsumerStatefulWidget {
  const AchievementsCard({super.key});

  @override
  ConsumerState<AchievementsCard> createState() => _AchievementsCardState();
}

class _AchievementsCardState extends ConsumerState<AchievementsCard> {
  /// Told as new until the page is left.
  final _fresh = <AchievementKind>{};

  void _see(List<Achievement> all) {
    final seen = ref.read(seenLevelsProvider);
    if (all.isEmpty || !seen.hasValue) return;
    final fresh = [for (final a in ref.read(newAchievementsProvider)) a.kind];
    if (seen.value != null && fresh.isEmpty) return;
    _fresh.addAll(fresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(seenLevelsProvider.notifier).see(all));
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(achievementsProvider);
    ref.watch(seenLevelsProvider);
    _see(all);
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
              items: [
                for (final a in all) _Row(a, fresh: _fresh.contains(a.kind)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.achievement, {required this.fresh});

  final Achievement achievement;
  final bool fresh;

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
                if (fresh)
                  Text(
                    '¡Nuevo nivel!',
                    style: theme.labelMedium?.copyWith(color: color),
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
