import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/burst.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/habit_sheet.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// The whole card marks the habit, or adds to it when it has an amount.
class HabitCard extends ConsumerWidget {
  const HabitCard({required this.progress, required this.day, super.key});

  final HabitProgress progress;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = progress;
    final h = p.habit;
    final done = p.doneOn(day);
    final amount = p.amountOn(day);
    final weeks = p.streakWeeks;
    final monday = mondayOf(p.today);
    return Semantics(
      checked: done,
      child: GlassCard(
        key: Key('habit.${h.name}'),
        tint: done ? OrdoColors.accent : null,
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        onTap: () {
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
        child: Row(
          children: [
            Burst(
              on: done,
              child: ProgressRing(
                value: h.counted
                    ? amount / h.dailyAmount
                    : p.thisWeek / h.weeklyTarget,
                size: 54,
                stroke: 5,
                child: AnimatedSwitcher(
                  duration: motion(context, 320),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: a, child: child),
                  child: Icon(
                    done ? Icons.check : categoryIcon(h.icon),
                    key: ValueKey(done),
                    size: 22,
                    color: done ? OrdoColors.accent : OrdoColors.textMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(h.name, style: Theme.of(context).textTheme.titleSmall),
                  if (h.counted)
                    Text(
                      '$amount de ${h.dailyAmount} ${h.unit}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  Text(
                    [
                      '${p.thisWeek} de ${h.weeklyTarget} esta semana',
                      if (weeks > 0)
                        '$weeks ${weeks == 1 ? 'semana' : 'semanas'} de racha',
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  ExcludeSemantics(
                    // On the narrowest phones, next to both buttons.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          for (var i = 0; i < 7; i++)
                            _Dot(
                              on: p.doneOn(addDays(monday, i)),
                              current: addDays(monday, i) == day,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (h.counted && amount > 0)
              IconButton(
                key: Key('habit.less.${h.name}'),
                tooltip: 'Quitar ${h.step} ${h.unit}',
                icon: const Icon(Icons.remove_circle_outline, size: 20),
                onPressed: () => unawaited(
                  ref
                      .read(fitnessRepositoryProvider)
                      .setAmount(h, day, amount - h.step),
                ),
              ),
            IconButton(
              key: Key('habit.edit.${h.name}'),
              tooltip: 'Editar ${h.name}',
              icon: const Icon(Icons.more_vert, size: 20),
              onPressed: () => unawaited(showHabitSheet(context, habit: h)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A day of the week, from Monday.
class _Dot extends StatelessWidget {
  const _Dot({required this.on, required this.current});

  final bool on;
  final bool current;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: motion(context, 320),
    width: 12,
    height: 12,
    margin: const EdgeInsets.only(right: 6),
    decoration: BoxDecoration(
      color: on ? OrdoColors.accent : OrdoColors.glassStrong,
      shape: BoxShape.circle,
      border: current && !on
          ? Border.all(color: OrdoColors.accent, width: 1.5)
          : null,
    ),
  );
}

/// The habits of a page of the module, today, with some to add in one tap.
class AreaHabits extends ConsumerWidget {
  const AreaHabits({
    required this.title,
    required this.habits,
    required this.icon,
    this.ideas = const [],
    super.key,
  });

  final String title;
  final List<HabitProgress> habits;

  /// Of the new ones, so they belong to the page.
  final String icon;
  final List<String> ideas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final names = {
      for (final h in ref.watch(habitsProvider).value ?? const <Habit>[])
        h.name,
    };
    final left = [
      for (final i in ideas)
        if (!names.contains(i)) i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardHeader(
          title,
          trailing: TextButton.icon(
            key: const Key('area.add'),
            onPressed: () => unawaited(showHabitSheet(context, icon: icon)),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Agregar'),
          ),
        ),
        const SizedBox(height: 8),
        if (habits.isNotEmpty)
          ResponsiveColumns(
            minWidth: 420,
            gap: 12,
            items: [for (final h in habits) HabitCard(progress: h, day: today)],
          ),
        if (left.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Ideas para agregar con un toque',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in left)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(i),
                  onPressed: () => unawaited(
                    ref
                        .read(fitnessRepositoryProvider)
                        .saveHabit(
                          Habit(
                            id: uuidV4(),
                            name: i,
                            icon: icon,
                            weeklyTarget: 5,
                            createdAt: DateTime.now(),
                          ),
                        ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
