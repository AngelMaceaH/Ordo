import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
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

/// How the user feels today, saved with a tap.
class MoodCard extends ConsumerWidget {
  const MoodCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(checkinsProvider);
    if (loaded.hasError) {
      return StateView.error(
        title: 'No se pudo cargar tu ánimo',
        onRetry: () => ref.invalidate(checkinsProvider),
      );
    }
    final list = loaded.value;
    if (list == null) return const GlassCard(child: SkeletonList(rows: 1));
    final today = ref.watch(todayProvider);
    final checkin =
        list.where((c) => c.day == today).firstOrNull ?? Checkin(day: today);
    final mood = checkin.mood;
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      key: const Key('fitness.mood'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('¿Cómo te sientes hoy?', style: theme.titleSmall),
              ),
              if (mood != null) Text(mood.label, style: theme.bodySmall),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final m in Mood.values)
                Expanded(
                  child: TapChoice(
                    key: Key('mood.${m.name}'),
                    label: m.label,
                    selected: mood == m,
                    onTap: () {
                      unawaited(HapticFeedback.lightImpact());
                      unawaited(
                        ref
                            .read(fitnessRepositoryProvider)
                            .saveCheckin(checkin.copyWith(mood: m)),
                      );
                    },
                    child: Icon(moodIcon(m), size: 28),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One of a row of options, picked with a tap.
class TapChoice extends StatelessWidget {
  const TapChoice({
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
                child: AnimatedScale(
                  scale: selected ? 1.18 : 1,
                  duration: motion(context, 320),
                  curve: Curves.easeOutBack,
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
      ),
    );
  }
}
