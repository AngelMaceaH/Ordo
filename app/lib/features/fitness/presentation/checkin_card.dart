import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';

IconData moodIcon(Mood mood) => switch (mood) {
  Mood.veryBad => Icons.sentiment_very_dissatisfied,
  Mood.bad => Icons.sentiment_dissatisfied,
  Mood.fair => Icons.sentiment_neutral,
  Mood.good => Icons.sentiment_satisfied,
  Mood.veryGood => Icons.sentiment_very_satisfied,
};

/// Today's sleep and mood, each saved with a tap.
class CheckinCard extends ConsumerWidget {
  const CheckinCard({super.key});

  static const _hours = [5, 6, 7, 8, 9];

  /// What the small buttons add to the hours.
  static const _step = 15;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(checkinsProvider);
    if (loaded.hasError) {
      return StateView.error(
        title: 'No se pudo cargar tu sueño y ánimo',
        onRetry: () => ref.invalidate(checkinsProvider),
      );
    }
    final list = loaded.value;
    if (list == null) return const GlassCard(child: SkeletonList(rows: 2));
    final today = ref.watch(todayProvider);
    final checkin =
        list.where((c) => c.day == today).firstOrNull ?? Checkin(day: today);
    void save(Checkin c) {
      unawaited(HapticFeedback.lightImpact());
      unawaited(ref.read(fitnessRepositoryProvider).saveCheckin(c));
    }

    final sleep = checkin.sleepMinutes;
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      key: const Key('fitness.checkin'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Cómo te sientes hoy?', style: theme.titleSmall),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final m in Mood.values)
                Expanded(
                  child: _Choice(
                    key: Key('mood.${m.name}'),
                    label: m.label,
                    selected: checkin.mood == m,
                    onTap: () => save(checkin.copyWith(mood: m)),
                    child: Icon(moodIcon(m), size: 28),
                  ),
                ),
            ],
          ),
          const SizedBox(height: OrdoSpace.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  sleep == null
                      ? '¿Cuánto dormiste?'
                      : 'Dormiste ${sleepText(sleep)}',
                  key: const Key('checkin.sleep'),
                  style: theme.titleSmall,
                ),
              ),
              if (sleep != null) ...[
                IconButton(
                  key: const Key('sleep.less'),
                  tooltip: '$_step minutos menos',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: sleep < _step
                      ? null
                      : () =>
                            save(checkin.copyWith(sleepMinutes: sleep - _step)),
                ),
                IconButton(
                  key: const Key('sleep.more'),
                  tooltip: '$_step minutos más',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: sleep + _step > Checkin.maxSleep
                      ? null
                      : () =>
                            save(checkin.copyWith(sleepMinutes: sleep + _step)),
                ),
              ] else
                // As tall as with the buttons.
                const SizedBox(height: 48),
            ],
          ),
          Row(
            children: [
              for (final h in _hours)
                Expanded(
                  child: _Choice(
                    key: Key('sleep.$h'),
                    label: '$h horas',
                    selected: sleep != null && sleep ~/ 60 == h,
                    onTap: () => save(checkin.copyWith(sleepMinutes: h * 60)),
                    child: Text('$h h', style: sora(14, FontWeight.w600)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = selected ? OrdoColors.accent : OrdoColors.textMuted;
    final radius = BorderRadius.circular(OrdoRadius.md);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Material(
            color: selected
                ? OrdoColors.accent.withValues(alpha: 0.16)
                : OrdoColors.glass,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: SizedBox(
                height: 48,
                child: Center(
                  child: ExcludeSemantics(
                    child: IconTheme.merge(
                      data: IconThemeData(color: color),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: color),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
