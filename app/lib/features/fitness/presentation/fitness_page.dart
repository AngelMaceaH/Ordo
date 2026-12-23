import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/checkin_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/habit_sheet.dart';
import 'package:ordo/features/fitness/presentation/progress_page.dart';
import 'package:ordo/features/fitness/presentation/reminder_providers.dart';
import 'package:ordo/features/fitness/presentation/training_page.dart';
import 'package:ordo/features/fitness/presentation/week_summary_dialog.dart';
import 'package:ordo/features/fitness/presentation/weight_sheet.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// [grams] in the user's unit, or dots while the amounts are hidden.
String weightText(int grams, WeightUnit unit, {required bool hidden}) =>
    hidden ? '•••• ${unit.code}' : unit.format(grams);

/// The day's habits, marked with one tap each, and the weight.
class FitnessPage extends ConsumerWidget {
  const FitnessPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminder = ref.watch(habitReminderProvider) != null;
    final today = ref.watch(todayProvider);
    return WeekSummaryWatcher(
      child: ShellPage(
        title: 'Hoy',
        subtitle: toBeginningOfSentenceCase(
          DateFormat("EEEE d 'de' MMMM", 'es').format(today),
        ),
        action: PageAction(
          key: const Key('fitness.addHabit'),
          label: 'Nuevo hábito',
          icon: Icons.add,
          onPressed: () => unawaited(showHabitSheet(context)),
        ),
        children: [
          LayoutBuilder(
            builder: (_, c) {
              final wide = c.maxWidth >= 820;
              final side = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TrainingTodayCard(),
                  const CheckinCard(),
                  const SizedBox(height: OrdoSpace.sm),
                  const _WeightCard(),
                  if (reminder) ...[
                    const SizedBox(height: OrdoSpace.sm),
                    const ReminderCard(),
                  ],
                ],
              );
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(
                          flex: 2,
                          child: _Habits(withWeeks: true),
                        ),
                        const SizedBox(width: OrdoSpace.lg),
                        Expanded(child: side),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Habits(),
                        const SizedBox(height: OrdoSpace.md),
                        side,
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }
}

class _Habits extends ConsumerStatefulWidget {
  const _Habits({this.withWeeks = false});

  /// Fills a big screen with the last weeks, a page away on a phone.
  final bool withWeeks;

  @override
  ConsumerState<_Habits> createState() => _HabitsState();
}

class _HabitsState extends ConsumerState<_Habits> {
  /// Marking what was forgotten yesterday.
  bool _yesterday = false;

  Future<void> _start() async {
    final repo = ref.read(fitnessRepositoryProvider);
    final now = DateTime.now();
    for (final (i, h) in starterHabits.indexed) {
      await repo.saveHabit(
        Habit(
          id: uuidV4(),
          name: h.name,
          icon: h.icon,
          weeklyTarget: h.weeklyTarget,
          dailyAmount: h.dailyAmount,
          unit: h.unit,
          // In this order.
          createdAt: now.add(Duration(milliseconds: i)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(habitProgressProvider);
    if (progress.hasError) {
      return StateView.error(
        title: 'No se pudieron cargar tus hábitos',
        onRetry: () => ref.invalidate(habitsProvider),
      );
    }
    final habits = progress.value;
    if (habits == null) return const SkeletonList(rows: 3);
    if (habits.isEmpty) {
      return StateView.empty(
        icon: Icons.fitness_center,
        title: 'Empieza con tres hábitos',
        detail:
            'Ejercicio 3 días por semana, 8 vasos de agua al día y 20 minutos '
            'de leer o estudiar 4 días. Luego los cambias como quieras.',
        actionLabel: 'Empezar con estos',
        onAction: () => unawaited(_start()),
      );
    }
    final today = ref.watch(todayProvider);
    final day = _yesterday ? addDays(today, -1) : today;
    final done = habits.where((h) => h.doneOn(day)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                done == habits.length
                    ? '¡Todo listo!'
                    : '$done de ${habits.length} hechos',
                key: const Key('fitness.done'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            SizedBox(
              width: 170,
              child: SegmentedTabs<bool>(
                options: const [(true, 'Ayer'), (false, 'Hoy')],
                selected: _yesterday,
                onSelected: (y) => setState(() => _yesterday = y),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ResponsiveColumns(
          minWidth: 420,
          gap: 12,
          items: [for (final h in habits) _HabitCard(progress: h, day: day)],
        ),
        if (widget.withWeeks) ...[
          const SizedBox(height: OrdoSpace.lg),
          const CardHeader('Tus últimas semanas'),
          const SizedBox(height: 12),
          ResponsiveColumns(
            minWidth: 420,
            gap: 12,
            items: [for (final h in habits) HabitWeeks(progress: h)],
          ),
        ],
      ],
    );
  }
}

/// The whole card marks the habit, or adds to it when it has an amount.
class _HabitCard extends ConsumerWidget {
  const _HabitCard({required this.progress, required this.day});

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
            ProgressRing(
              value: h.counted
                  ? amount / h.dailyAmount
                  : p.thisWeek / h.weeklyTarget,
              size: 54,
              stroke: 5,
              child: AnimatedSwitcher(
                duration: motion(context, 200),
                child: Icon(
                  done ? Icons.check : categoryIcon(h.icon),
                  key: ValueKey(done),
                  size: 22,
                  color: done ? OrdoColors.accent : OrdoColors.textMuted,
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
  Widget build(BuildContext context) => Container(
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

class _WeightCard extends ConsumerWidget {
  const _WeightCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weights = ref.watch(weightsProvider);
    if (weights.hasError) {
      return StateView.error(
        title: 'No se pudo cargar tu peso',
        onRetry: () => ref.invalidate(weightsProvider),
      );
    }
    final list = weights.value;
    if (list == null) return const GlassCard(child: SkeletonList(rows: 1));
    final unit =
        (ref.watch(fitnessSettingsProvider).value ?? const FitnessSettings())
            .unit;
    final hidden = ref.watch(hideAmountsProvider);
    final today = ref.watch(todayProvider);
    final last = list.lastOrNull;
    final before = list.length < 2 ? null : list[list.length - 2];
    final due = last == null || last.day.isBefore(mondayOf(today));
    final small = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      key: const Key('fitness.weight'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            'Peso',
            trailing: IconButton(
              key: const Key('fitness.hide'),
              tooltip: hidden ? 'Mostrar peso' : 'Ocultar peso',
              icon: Icon(
                hidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              onPressed: () => ref.read(hideAmountsProvider.notifier).toggle(),
            ),
          ),
          if (last != null) ...[
            Text(
              weightText(last.grams, unit, hidden: hidden),
              style: sora(32, FontWeight.w600, ls: -0.8),
            ),
            Text(
              [
                toBeginningOfSentenceCase(shortDay(last.day, today)),
                if (before != null && !hidden)
                  _change(before, last, unit, today),
              ].join(' · '),
              style: small,
            ),
            const SizedBox(height: 12),
          ],
          if (due) ...[
            Text(
              'Aún no lo registras esta semana. Hacerlo te da 10 XP.',
              style: small,
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            key: const Key('fitness.addWeight'),
            onPressed: () => unawaited(showWeightSheet(context)),
            icon: const Icon(Icons.monitor_weight_outlined, size: 18),
            label: const Text('Registrar peso'),
          ),
        ],
      ),
    );
  }

  /// "+1.2 lb desde 15 dic"; neither better nor worse, so without a color.
  static String _change(
    WeightEntry before,
    WeightEntry last,
    WeightUnit unit,
    DateTime today,
  ) {
    final grams = last.grams - before.grams;
    return '${grams < 0 ? '−' : '+'}${unit.format(grams.abs())} desde '
        '${shortDay(before.day, today)}';
  }
}
