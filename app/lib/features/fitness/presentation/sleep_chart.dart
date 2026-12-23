import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/checkin_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';

/// What the nights and a habit have in common, said as seen and not as cause.
String patternText(SleepPattern p) =>
    'Después de los días con ${p.habit.name} duermes en promedio '
    '${sleepText(p.minutes.abs())} ${p.minutes > 0 ? 'más' : 'menos'}.';

/// Two weeks of sleep, with the mood of each day under it.
class SleepCard extends ConsumerWidget {
  const SleepCard({super.key});

  static const int _days = 14;
  static const double _height = 110;

  /// The top of the bars, in minutes.
  static const int _most = 10 * 60;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(checkinsProvider);
    final today = ref.watch(todayProvider);
    final theme = Theme.of(context).textTheme;
    if (loaded.hasError) {
      return StateView.error(
        title: 'No se pudo cargar tu sueño y ánimo',
        onRetry: () => ref.invalidate(checkinsProvider),
      );
    }
    final all = loaded.value;
    if (all == null) return const GlassCard(child: SkeletonList(rows: 2));
    final from = addDays(today, 1 - _days);
    final byDay = {
      for (final c in all)
        if (!c.day.isBefore(from)) c.day: c,
    };
    if (byDay.isEmpty) {
      return const GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardHeader('Sueño y ánimo'),
            StateView.empty(
              icon: Icons.bedtime_outlined,
              title: 'Aún no hay noches anotadas',
              detail: 'Anótalas en Hoy, con un toque.',
            ),
          ],
        ),
      );
    }
    final sleep = averageSleep(byDay.values);
    final mood = averageMood(byDay.values);
    final pattern = sleepPattern(
      ref.watch(habitProgressProvider).value ?? const <HabitProgress>[],
      all,
    );
    final summary = [
      if (sleep != null) '${sleepText(sleep)} por noche',
      if (mood != null) 'ánimo: ${mood.label.toLowerCase()}',
    ].join(' · ');
    final day = DateFormat('d', 'es');
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader('Sueño y ánimo'),
          const SizedBox(height: 4),
          Text(
            'Promedio de $_days días: $summary',
            style: theme.bodySmall,
          ),
          const SizedBox(height: OrdoSpace.sm),
          ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < _days; i++)
                  Expanded(
                    child: _Day(
                      checkin: byDay[addDays(from, i)],
                      label: day.format(addDays(from, i)),
                    ),
                  ),
              ],
            ),
          ),
          if (pattern != null) ...[
            const SizedBox(height: OrdoSpace.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  size: 18,
                  color: OrdoColors.accent,
                ),
                const SizedBox(width: OrdoSpace.xs),
                Expanded(
                  child: Text(patternText(pattern), style: theme.bodyMedium),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.checkin, required this.label});

  final Checkin? checkin;
  final String label;

  @override
  Widget build(BuildContext context) {
    final sleep = checkin?.sleepMinutes;
    final mood = checkin?.mood;
    final share = (sleep ?? 0) / SleepCard._most;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: [
          if (sleep != null) sleepText(sleep),
          if (mood != null) mood.label,
          if (checkin == null) 'Sin anotar',
        ].join(' · '),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: math.max(4, SleepCard._height * math.min(1, share)),
              constraints: const BoxConstraints(maxWidth: 28),
              decoration: BoxDecoration(
                color: sleep == null
                    ? OrdoColors.glassStrong
                    : OrdoColors.accent,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 18,
              child: mood == null
                  ? null
                  : FittedBox(
                      child: Icon(
                        moodIcon(mood),
                        size: 18,
                        color: OrdoColors.textMuted,
                      ),
                    ),
            ),
            FittedBox(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}
