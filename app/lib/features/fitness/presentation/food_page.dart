import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/burst.dart';
import 'package:ordo/features/fitness/presentation/day_bars.dart';
import 'package:ordo/features/fitness/presentation/dot_number.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/habit_card.dart';
import 'package:ordo/features/fitness/presentation/habit_sheet.dart';
import 'package:ordo/features/fitness/presentation/water_glass.dart';
import 'package:ordo/features/fitness/presentation/water_reminder_card.dart';

/// The water of the day and what the user wants to eat better. Without
/// calories.
class FoodPage extends ConsumerWidget {
  const FoodPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(habitProgressProvider);
    final habits = ref.watch(areaHabitsProvider(HabitArea.food));
    final water = habits.where((h) => isWater(h.habit)).firstOrNull;
    final body = progress.hasError
        ? StateView.error(
            title: 'No se pudo cargar tu comida',
            onRetry: () => ref.invalidate(habitsProvider),
          )
        : !progress.hasValue
        ? const SkeletonList()
        : LayoutBuilder(
            builder: (_, c) {
              final drink = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (water == null)
                    const _NoWater()
                  else ...[
                    _WaterCard(progress: water),
                    if (water.habit.counted) ...[
                      const SizedBox(height: OrdoSpace.sm),
                      AmountDays(progress: water, color: OrdoColors.sky),
                    ],
                    const SizedBox(height: OrdoSpace.sm),
                    const WaterReminderCard(),
                  ],
                ],
              );
              final eat = AreaHabits(
                title: 'Lo que quiero comer mejor',
                icon: 'restaurant',
                habits: [
                  for (final h in habits)
                    if (h != water) h,
                ],
                ideas: const [
                  'Verdura en el almuerzo',
                  'Proteína en cada comida',
                  'Comer una fruta',
                  'Cocinar en casa',
                  'Sin refrescos',
                ],
              );
              return c.maxWidth >= 820
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: drink),
                        const SizedBox(width: OrdoSpace.lg),
                        Expanded(child: eat),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        drink,
                        const SizedBox(height: OrdoSpace.lg),
                        eat,
                      ],
                    );
            },
          );
    return ShellPage(
      title: 'Comida',
      subtitle: 'Agua y buenos hábitos, sin contar calorías',
      children: [body],
    );
  }
}

class _NoWater extends ConsumerWidget {
  const _NoWater();

  @override
  Widget build(BuildContext context, WidgetRef ref) => GlassCard(
    child: StateView.empty(
      icon: Icons.water_drop_outlined,
      title: 'Cuenta tu agua',
      detail: 'Empieza con 8 vasos al día. Luego cambias la meta si quieres.',
      actionLabel: 'Empezar',
      onAction: () => unawaited(
        ref
            .read(fitnessRepositoryProvider)
            .saveHabit(
              Habit(
                id: uuidV4(),
                name: 'Tomar agua',
                icon: 'water',
                weeklyTarget: 7,
                dailyAmount: 8,
                unit: 'vasos',
                createdAt: DateTime.now(),
              ),
            ),
      ),
    ),
  );
}

/// Liters of a glass.
const double _glass = 0.25;

/// The glass, filled by touching it or with the buttons.
class _WaterCard extends ConsumerWidget {
  const _WaterCard({required this.progress});

  final HabitProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = progress.habit;
    final today = progress.today;
    final amount = progress.amountOn(today);
    final done = progress.doneOn(today);
    final glasses = h.counted && h.unit == 'vasos';
    final theme = Theme.of(context).textTheme;
    String liters(int glasses) => (glasses * _glass)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    return GlassCard(
      key: const Key('food.water'),
      tint: OrdoColors.sky,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            h.name,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (amount > 0)
                  IconButton(
                    key: const Key('food.water.less'),
                    tooltip: 'Quitar ${h.step} ${unitFor(h.unit, h.step)}',
                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                    onPressed: () => addWater(ref, progress, -h.step),
                  ),
                IconButton(
                  key: const Key('food.water.edit'),
                  tooltip: 'Cambiar la meta',
                  icon: const Icon(Icons.tune, size: 20),
                  onPressed: () => unawaited(showHabitSheet(context, habit: h)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Semantics(
                button: true,
                label: 'Agregar ${h.step} ${unitFor(h.unit, h.step)}',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: const Key('food.water.glass'),
                    borderRadius: BorderRadius.circular(OrdoRadius.md),
                    onTap: () => addWater(ref, progress, h.step),
                    child: Burst(
                      on: done,
                      child: WaterGlass(level: amount / h.dailyAmount),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DotNumber(amount, color: OrdoColors.sky),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'de ${h.dailyAmount} ${h.unit}'.trim(),
                      style: theme.titleSmall,
                    ),
                    Text(
                      done
                          ? '¡Meta cumplida!'
                          : glasses
                          ? '${liters(amount)} de ${liters(h.dailyAmount)} L'
                          : 'Toca el vaso para sumar',
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: OrdoSpace.sm),
          _Segments(amount: amount ~/ h.step, of: h.dailyAmount ~/ h.step),
          const SizedBox(height: OrdoSpace.sm),
          Wrap(
            spacing: 8,
            children: [
              WaterButton(progress: progress, amount: h.step),
              if (glasses)
                WaterButton(
                  progress: progress,
                  amount: 2,
                  label: 'Botella de 0.5 L',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

void addWater(WidgetRef ref, HabitProgress water, int amount) {
  unawaited(HapticFeedback.lightImpact());
  unawaited(
    ref
        .read(fitnessRepositoryProvider)
        .setAmount(
          water.habit,
          water.today,
          water.amountOn(water.today) + amount,
        ),
  );
}

class WaterButton extends ConsumerWidget {
  const WaterButton({
    required this.progress,
    required this.amount,
    this.label,
    super.key,
  });

  final HabitProgress progress;
  final int amount;
  final String? label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = unitFor(progress.habit.unit, amount);
    return ActionChip(
      key: Key('water.add.$amount'),
      avatar: Icon(Icons.add, size: 16, color: OrdoColors.sky),
      label: Text(label ?? '$amount ${unit.isEmpty ? 'vez' : unit}'),
      onPressed: () => addWater(ref, progress, amount),
    );
  }
}

/// One light for each step to the goal.
class _Segments extends StatelessWidget {
  const _Segments({required this.amount, required this.of});

  final int amount;
  final int of;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      children: [
        for (var i = 0; i < of; i++)
          Expanded(
            child: AnimatedContainer(
              duration: motion(context, 300 + 60 * i),
              height: 6,
              margin: EdgeInsets.only(right: i == of - 1 ? 0 : 5),
              decoration: BoxDecoration(
                color: i < amount ? OrdoColors.sky : OrdoColors.glassStrong,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    ),
  );
}
