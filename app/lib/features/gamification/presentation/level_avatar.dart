import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';

String _days(int n) => '$n ${n == 1 ? 'día' : 'días'}';

/// The user's initial inside a ring that fills towards the next level, like
/// the logo. As a [button] it opens the profile and settings.
class LevelAvatar extends ConsumerWidget {
  const LevelAvatar({this.size = 44, this.button = true, super.key});

  final double size;
  final bool button;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(profileProvider).value?.displayName ?? '';
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    final ring = ProgressRing(
      value: stats.progress.fraction,
      size: size,
      stroke: 3,
      child: Text(
        name.isEmpty ? '·' : name.characters.first.toUpperCase(),
        style: sora(size * 0.34, FontWeight.w600),
      ),
    );
    if (!button) return ExcludeSemantics(child: ring);
    return IconButton(
      key: const Key('profile.open'),
      tooltip: 'Tu perfil y configuración, nivel ${stats.progress.level}',
      padding: EdgeInsets.zero,
      onPressed: () => context.go(AppRoutes.settings),
      icon: ring,
    );
  }
}

/// "Nivel 2 · 3 días seguidos"
class LevelLine extends ConsumerWidget {
  const LevelLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    final streak = stats.currentStreak;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        [
          'Nivel ${stats.progress.level}',
          if (streak > 0) '${_days(streak)} de racha',
        ].join(' · '),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// Level, XP to the next one and streaks, at the top of the profile.
class LevelCard extends ConsumerWidget {
  const LevelCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    final p = stats.progress;
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      child: Row(
        children: [
          ProgressRing(
            value: p.fraction,
            size: 84,
            stroke: 7,
            child: Text('${p.level}', style: sora(28, FontWeight.w600)),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nivel ${p.level}', style: theme.titleMedium),
                Text(
                  '${p.xpIntoLevel} de ${p.xpForLevel} XP para el nivel '
                  '${p.level + 1}',
                  style: theme.bodySmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Racha: ${_days(stats.currentStreak)} · '
                  'récord: ${_days(stats.longestStreak)}',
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
