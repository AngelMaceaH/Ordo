import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/training_calendar.dart';
import 'package:ordo/features/fitness/presentation/training_providers.dart';
import 'package:ordo/features/fitness/presentation/training_sheet.dart';

/// The exercise routine: the calendar of the plan and what to do each day.
class TrainingPage extends ConsumerStatefulWidget {
  const TrainingPage({super.key});

  @override
  ConsumerState<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends ConsumerState<TrainingPage> {
  /// Null is today.
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(trainingPlanProvider);
    final habits = ref.watch(habitProgressProvider);
    final plan = loaded.value;
    return ShellPage(
      title: 'Rutina',
      subtitle: plan == null
          ? null
          : '${plan.goal.label} · ${plan.minutes} min · ${plan.place.label}',
      action: plan == null
          ? null
          : PageAction(
              key: const Key('training.edit'),
              label: 'Cambiar',
              icon: Icons.tune,
              onPressed: () =>
                  unawaited(showTrainingSheet(context, plan: plan)),
            ),
      children: [_body(context, loaded, habits)],
    );
  }

  Widget _body(
    BuildContext context,
    AsyncValue<TrainingPlan?> loaded,
    AsyncValue<List<HabitProgress>> habits,
  ) {
    if (loaded.hasError || habits.hasError) {
      return StateView.error(
        title: 'No se pudo cargar tu rutina',
        onRetry: () => ref
          ..invalidate(trainingPlanProvider)
          ..invalidate(habitsProvider),
      );
    }
    if (!loaded.hasValue || !habits.hasValue) {
      return const SkeletonList();
    }
    final plan = loaded.value;
    if (plan == null) {
      return StateView.empty(
        icon: Icons.event_available_outlined,
        title: 'Aún no tienes una rutina',
        detail:
            'Dime qué quieres lograr, qué días puedes y con qué cuentas. Te '
            'recomiendo los ejercicios y armo tu calendario hasta la meta.',
        actionLabel: 'Crear mi rutina',
        onAction: () => unawaited(showTrainingSheet(context)),
      );
    }
    final habit = ref.watch(trainingHabitProvider);
    if (habit == null) {
      return StateView.empty(
        icon: Icons.link_off,
        title: 'Borraste el hábito de tu rutina',
        detail:
            'Los días hechos se marcan en un hábito. Guarda la rutina de '
            'nuevo para crearlo.',
        actionLabel: 'Arreglar mi rutina',
        onAction: () => unawaited(showTrainingSheet(context, plan: plan)),
      );
    }
    final today = ref.watch(todayProvider);
    final day = _selected ?? today;
    final calendar = TrainingCalendar(
      plan: plan,
      habit: habit,
      selected: day,
      onSelected: (d) => setState(() => _selected = d),
    );
    final workout = _WorkoutCard(
      plan: plan,
      habit: habit,
      day: day,
      onDay: (d) => setState(() => _selected = d),
    );
    final p = trainingProgress(plan, habit);
    final date = DateFormat('d MMM y', 'es');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KpiGrid(
          maxPerRow: 3,
          tiles: [
            StatTile(
              label: 'Días hechos',
              value: '${p.done} de ${p.done + p.missed + p.left}',
              caption: p.missed == 0
                  ? 'desde que empezaste'
                  : '${p.missed} sin hacer',
            ),
            StatTile(
              label: 'Te faltan',
              value: '${p.left} ${p.left == 1 ? 'día' : 'días'}',
              caption: 'de ejercicio',
            ),
            StatTile(
              label: plan.goal == TrainingGoal.lose
                  ? 'Fecha de la meta'
                  : 'Último día',
              value: date.format(plan.endsOn),
              caption: plan.goal == TrainingGoal.lose
                  ? 'estimada'
                  : 'de esta rutina',
            ),
          ],
        ),
        const SizedBox(height: OrdoSpace.md),
        LayoutBuilder(
          builder: (_, c) => c.maxWidth >= 820
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: calendar),
                    const SizedBox(width: OrdoSpace.lg),
                    Expanded(child: workout),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    calendar,
                    const SizedBox(height: OrdoSpace.md),
                    workout,
                  ],
                ),
        ),
      ],
    );
  }
}

/// What to do on [day], each exercise checked as it is done.
class _WorkoutCard extends ConsumerWidget {
  const _WorkoutCard({
    required this.plan,
    required this.habit,
    required this.day,
    required this.onDay,
  });

  final TrainingPlan plan;
  final HabitProgress habit;
  final DateTime day;
  final ValueChanged<DateTime> onDay;

  static const _betweenSets =
      'Descansa un minuto entre series. Termina cada una sintiendo que podrías '
      'hacer dos repeticiones más. ';

  Future<void> _mark(WidgetRef ref, {required bool done}) {
    unawaited(HapticFeedback.lightImpact());
    return ref
        .read(fitnessRepositoryProvider)
        .setAmount(habit.habit, day, done ? habit.habit.dailyAmount : 0);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    final today = habit.today;
    final done = habit.doneOn(day);
    final title = day == today
        ? 'Hoy'
        : toBeginningOfSentenceCase(
            DateFormat("EEEE d 'de' MMMM", 'es').format(day),
          );
    final w = plan.workoutOn(day);
    if (w == null) {
      final next = plan.next(day.isBefore(today) ? today : day);
      return GlassCard(
        key: const Key('training.rest'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardHeader(title),
            StateView.empty(
              icon: done ? Icons.check : Icons.self_improvement,
              title: done
                  ? 'Hiciste ejercicio'
                  : day.isAfter(plan.endsOn)
                  ? 'Tu calendario ya terminó'
                  : 'Día de descanso',
              detail: next == null
                  ? 'Crea el siguiente con "Cambiar".'
                  : 'Descansar también es parte de la rutina.',
              actionLabel: next == null
                  ? null
                  : 'Ver el ${DateFormat("EEEE d", 'es').format(next)}',
              onAction: next == null ? null : () => onDay(next),
            ),
          ],
        ),
      );
    }
    final sets =
        w.focus != TrainingFocus.cardio && w.focus != TrainingFocus.mobility;
    final checks = day == today ? ref.watch(doneExercisesProvider) : null;
    return GlassCard(
      key: const Key('training.workout'),
      tint: done ? OrdoColors.accent : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.bodySmall),
          const SizedBox(height: 2),
          CardHeader(w.focus.label),
          const SizedBox(height: 4),
          Text(
            'Semana ${w.week} · ${w.minutes} min'
            '${w.light ? ' · Semana suave, para recuperarte' : ''}',
            style: theme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Calienta ${Workout.warmUp} min caminando y moviendo brazos y '
            'cadera.',
            style: theme.bodyMedium,
          ),
          const SizedBox(height: 4),
          for (final (i, item) in w.items.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _ItemRow(
              item: item,
              checked: checks?.contains(item.exercise.id),
              onTap: checks == null
                  ? null
                  : () {
                      final id = item.exercise.id;
                      final all =
                          !checks.contains(id) &&
                          w.items.every(
                            (o) =>
                                o.exercise.id == id ||
                                checks.contains(o.exercise.id),
                          );
                      unawaited(
                        ref.read(doneExercisesProvider.notifier).toggle(id),
                      );
                      // The last one finishes the day.
                      if (all && !done) unawaited(_mark(ref, done: true));
                    },
              onInfo: () => unawaited(
                showOrdoSheet<void>(
                  context,
                  builder: (_) => _ExerciseSheet(plan: plan, item: item),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${sets ? _betweenSets : ''}'
            'Al final, estira ${Workout.coolDown} min.',
            style: theme.bodySmall,
          ),
          if (!day.isAfter(today)) ...[
            const SizedBox(height: OrdoSpace.sm),
            if (done)
              OutlinedButton.icon(
                key: const Key('training.undo'),
                onPressed: () => unawaited(_mark(ref, done: false)),
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Hecho. Tocar para deshacer'),
              )
            else
              FilledButton.icon(
                key: const Key('training.finish'),
                onPressed: () => unawaited(_mark(ref, done: true)),
                icon: const Icon(Icons.check, size: 18),
                label: Text(day == today ? 'Terminé por hoy' : 'Sí lo hice'),
              ),
          ],
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.checked,
    required this.onTap,
    required this.onInfo,
  });

  final WorkoutItem item;

  /// Null on the days that are not today: nothing to check.
  final bool? checked;
  final VoidCallback? onTap;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final e = item.exercise;
    return Semantics(
      checked: checked,
      child: ListRow(
        key: Key('exercise.${e.id}'),
        title: e.name,
        subtitle: item.dose,
        onTap: onTap ?? onInfo,
        leading: checked == null
            ? null
            : Icon(
                checked! ? Icons.check_circle : Icons.circle_outlined,
                color: checked! ? OrdoColors.accent : OrdoColors.textMuted,
              ),
        trailing: IconButton(
          key: Key('exercise.info.${e.id}'),
          tooltip: 'Cómo se hace ${e.name}',
          icon: const Icon(Icons.info_outline, size: 20),
          onPressed: onInfo,
        ),
      ),
    );
  }
}

/// How an exercise is done, and the others that work the same.
class _ExerciseSheet extends ConsumerWidget {
  const _ExerciseSheet({required this.plan, required this.item});

  final TrainingPlan plan;
  final WorkoutItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    final e = item.exercise;
    final others = [
      for (final o in plan.optionsFor(e.move))
        if (o.id != e.id) o,
    ];
    return SheetBody(
      action: FilledButton(
        key: const Key('exercise.close'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Listo'),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 40),
          child: Text(e.name, style: theme.titleLarge),
        ),
        const SizedBox(height: 4),
        Text(item.dose, style: theme.titleSmall),
        const SizedBox(height: 12),
        Text(e.how, style: theme.bodyMedium),
        if (others.isNotEmpty) ...[
          const SizedBox(height: OrdoSpace.md),
          Text('Cambiar por', style: theme.titleSmall),
          for (final o in others)
            ListRow(
              key: Key('exercise.swap.${o.id}'),
              title: o.name,
              subtitle: o.how,
              trailing: const Icon(Icons.swap_horiz, size: 20),
              onTap: () {
                unawaited(
                  ref
                      .read(fitnessRepositoryProvider)
                      .savePlan(plan.swap(item.suggested, o.id)),
                );
                Navigator.of(context).pop();
              },
            ),
        ],
      ],
    );
  }
}

/// Today's training on the page of the day, a tap away. Nothing without a
/// plan.
class TrainingTodayCard extends ConsumerWidget {
  const TrainingTodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(trainingPlanProvider).value;
    final today = ref.watch(todayProvider);
    if (plan == null || today.isAfter(plan.endsOn)) {
      return const SizedBox.shrink();
    }
    final w = plan.workoutOn(today);
    final done = ref.watch(trainingHabitProvider)?.doneOn(today) ?? false;
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.sm),
      child: GlassCard(
        key: const Key('fitness.training'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        onTap: () => context.go(AppRoutes.fitnessTraining),
        child: ListRow(
          leading: IconTile(
            done
                ? Icons.check
                : w == null
                ? Icons.self_improvement
                : Icons.event_available_outlined,
          ),
          title: w == null ? 'Hoy descansas' : 'Hoy toca: ${w.focus.label}',
          subtitle: done
              ? 'Hecho'
              : w == null
              ? 'Ver tu calendario de ejercicio'
              : '${w.minutes} min · ${w.items.length} '
                    '${w.items.length == 1 ? 'ejercicio' : 'ejercicios'}',
          trailing: const Icon(Icons.chevron_right, size: 20),
        ),
      ),
    );
  }
}
