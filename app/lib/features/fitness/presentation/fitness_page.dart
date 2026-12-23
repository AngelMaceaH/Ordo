import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/confetti.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/achievements_card.dart';
import 'package:ordo/features/fitness/presentation/checkin_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/food_page.dart';
import 'package:ordo/features/fitness/presentation/habit_card.dart';
import 'package:ordo/features/fitness/presentation/habit_sheet.dart';
import 'package:ordo/features/fitness/presentation/night_sky.dart';
import 'package:ordo/features/fitness/presentation/reminder_providers.dart';
import 'package:ordo/features/fitness/presentation/training_providers.dart';
import 'package:ordo/features/fitness/presentation/training_sheet.dart';
import 'package:ordo/features/fitness/presentation/water_glass.dart';
import 'package:ordo/features/fitness/presentation/week_summary_dialog.dart';
import 'package:ordo/features/fitness/presentation/weight_sheet.dart';

/// [grams] in the user's unit, or dots while the amounts are hidden.
String weightText(int grams, WeightUnit unit, {required bool hidden}) =>
    hidden ? '•••• ${unit.code}' : unit.format(grams);

/// The day at a glance: how much of it is done, a card for each page of the
/// module, the habits and how the user feels.
class FitnessPage extends ConsumerWidget {
  const FitnessPage({super.key});

  static List<Widget> _areas({double picture = 92}) => [
    _ExerciseCard(picture),
    _SleepTile(picture),
    _FoodCard(picture),
  ];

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
            builder: (_, c) => c.maxWidth >= 1240
                ? _SameHeight(
                    children: [
                      const _DayCard(tall: true),
                      ..._areas(picture: 150),
                    ],
                  )
                : c.maxWidth >= 720
                ? Column(
                    children: [
                      const _DayCard(),
                      const SizedBox(height: OrdoSpace.sm),
                      _SameHeight(children: _areas()),
                    ],
                  )
                : Column(
                    children: [
                      const _DayCard(),
                      for (final a in _areas()) ...[
                        const SizedBox(height: 12),
                        a,
                      ],
                    ],
                  ),
          ),
          const NewAchievement(),
          const SizedBox(height: OrdoSpace.lg),
          LayoutBuilder(
            builder: (_, c) {
              final side = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const MoodCard(),
                  const SizedBox(height: OrdoSpace.sm),
                  const _WeightCard(),
                  if (reminder) ...[
                    const SizedBox(height: OrdoSpace.sm),
                    const ReminderCard(),
                  ],
                ],
              );
              return c.maxWidth >= 820
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(flex: 2, child: _Habits()),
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

class _SameHeight extends StatelessWidget {
  const _SameHeight({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: OrdoSpace.sm,
      children: [for (final c in children) Expanded(child: c)],
    ),
  );
}

/// How much of the day is done, and of each day of the week.
class _DayCard extends ConsumerStatefulWidget {
  const _DayCard({this.tall = false});

  /// The ring over the words instead of beside them.
  final bool tall;

  @override
  ConsumerState<_DayCard> createState() => _DayCardState();
}

class _DayCardState extends ConsumerState<_DayCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _confetti = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
    value: 1,
  );

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  static String _hello(int hour) => hour < 12
      ? 'Buenos días'
      : hour < 19
      ? 'Buenas tardes'
      : 'Buenas noches';

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    ref.listen(dayDoneProvider, (before, now) {
      // Only when the last one is marked, not on opening the page.
      if (before == false && now && !MediaQuery.disableAnimationsOf(context)) {
        unawaited(_confetti.forward(from: 0));
      }
    });
    final habits = ref.watch(habitProgressProvider).value ?? const [];
    final hour = ref.watch(
      clockProvider.select((c) => (c.value ?? DateTime.now()).hour),
    );
    final share = dayShare(habits, today);
    final left = habits.where((h) => !h.doneOn(today)).length;
    final theme = Theme.of(context).textTheme;
    final monday = mondayOf(today);
    final center = widget.tall;
    final ring = ProgressRing(
      value: share,
      size: center ? 148 : 104,
      stroke: center ? 14 : 11,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: share * 100),
        duration: motion(context, 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(
          '${v.round()} %',
          key: const Key('day.share'),
          style: sora(center ? 28 : 20, FontWeight.w700, ls: -0.6),
        ),
      ),
    );
    final words = Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(_hello(hour), style: theme.titleLarge),
        const SizedBox(height: 4),
        Text(
          habits.isEmpty
              ? 'Empieza con un hábito pequeño.'
              : left == 0
              ? '¡Completaste tu día!'
              : left == 1
              ? 'Te falta uno para completar el día.'
              : 'Te faltan $left para completar el día.',
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: theme.bodyMedium?.copyWith(color: OrdoColors.textMuted),
        ),
      ],
    );
    final week = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          _WeekDay(
            letter: weekdayLetters[i],
            share: dayShare(habits, addDays(monday, i)),
            today: addDays(monday, i) == today,
          ),
      ],
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(OrdoRadius.lg),
      child: Stack(
        children: [
          Positioned.fill(
            child: GlassCard(
              tint: OrdoColors.accent,
              child: const SizedBox.shrink(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (center) ...[
                  Center(child: ring),
                  const SizedBox(height: OrdoSpace.sm),
                  words,
                ] else
                  Row(
                    children: [
                      ring,
                      const SizedBox(width: 20),
                      Expanded(child: words),
                    ],
                  ),
                const SizedBox(height: OrdoSpace.sm),
                ExcludeSemantics(child: week),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confetti,
                builder: (_, _) => CustomPaint(
                  painter: ConfettiPainter(
                    progress: _confetti.value,
                    colors: [
                      OrdoColors.accent,
                      OrdoColors.mint,
                      OrdoColors.sky,
                      OrdoColors.peach,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekDay extends StatelessWidget {
  const _WeekDay({
    required this.letter,
    required this.share,
    required this.today,
  });

  final String letter;
  final double share;
  final bool today;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: share),
    duration: motion(context, 700),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => SizedBox.square(
      dimension: 32,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: v,
            strokeWidth: 3,
            color: OrdoColors.accent,
            backgroundColor: OrdoColors.glassStrong,
          ),
          Center(
            child: Text(
              letter,
              style: sora(
                11,
                today ? FontWeight.w800 : FontWeight.w500,
              ).copyWith(color: today ? OrdoColors.text : OrdoColors.textMuted),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The door to a page of the module: rises a little under the mouse.
class _AreaCard extends StatefulWidget {
  const _AreaCard({
    required this.route,
    required this.icon,
    required this.title,
    required this.color,
    required this.picture,
    required this.value,
    required this.detail,
    this.action,
    super.key,
  });

  final String route;
  final IconData icon;
  final String title;
  final Color color;
  final Widget picture;
  final String value;
  final String detail;
  final Widget? action;

  @override
  State<_AreaCard> createState() => _AreaCardState();
}

class _AreaCardState extends State<_AreaCard> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: AnimatedScale(
        scale: _over ? 1.015 : 1,
        duration: motion(context, 180),
        curve: Curves.easeOut,
        child: GlassCard(
          tint: widget.color,
          onTap: () => context.go(widget.route),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(widget.icon, size: 18, color: widget.color),
                  const SizedBox(width: 8),
                  Expanded(child: Text(widget.title, style: theme.titleSmall)),
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: OrdoColors.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  widget.picture,
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.value, style: theme.titleMedium),
                        const SizedBox(height: 2),
                        Text(widget.detail, style: theme.bodySmall),
                        if (widget.action != null) ...[
                          const SizedBox(height: 8),
                          widget.action!,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExerciseCard extends ConsumerWidget {
  const _ExerciseCard(this.size);

  /// Of the picture.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final plan = ref.watch(trainingPlanProvider).value;
    final habit = ref.watch(trainingHabitProvider);
    final workout = plan?.workoutOn(today);
    final done = habit?.doneOn(today) ?? false;
    final (value, detail) = plan == null || today.isAfter(plan.endsOn)
        ? ('Crea tu rutina', 'Ejercicios y calendario a tu medida')
        : done
        ? ('Hecho', 'Llevas ${habit!.thisWeek} esta semana')
        : workout == null
        ? ('Hoy descansas', 'Mira qué toca después')
        : (
            'Hoy toca: ${workout.focus.label}',
            '${workout.minutes} min · ${workout.items.length} '
                '${workout.items.length == 1 ? 'ejercicio' : 'ejercicios'}',
          );
    return _AreaCard(
      key: const Key('fitness.training'),
      route: AppRoutes.fitnessTraining,
      icon: Icons.directions_run,
      title: 'Ejercicio',
      color: OrdoColors.accent,
      picture: ProgressRing(
        value: habit == null ? 0 : habit.thisWeek / habit.habit.weeklyTarget,
        size: size,
        stroke: size / 10,
        child: Icon(
          done ? Icons.check : Icons.directions_run,
          size: size * 0.35,
          color: OrdoColors.accent,
        ),
      ),
      value: value,
      detail: detail,
    );
  }
}

class _SleepTile extends ConsumerWidget {
  const _SleepTile(this.size);

  /// Of the picture.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final sleep = ref
        .watch(checkinsProvider)
        .value
        ?.where((c) => c.day == today)
        .firstOrNull
        ?.sleepMinutes;
    return _AreaCard(
      key: const Key('fitness.sleep'),
      route: AppRoutes.fitnessSleep,
      icon: Icons.bedtime_outlined,
      title: 'Sueño',
      color: OrdoColors.lavender,
      picture: ClipRRect(
        borderRadius: BorderRadius.circular(OrdoRadius.md),
        child: SizedBox.square(
          dimension: size,
          child: NightSky(sleepMinutes: sleep, moon: size * 0.55),
        ),
      ),
      value: sleep == null ? '¿Cuánto dormiste?' : sleepText(sleep),
      detail: sleep == null ? 'Anótalo con un toque' : sleepVerdict(sleep),
    );
  }
}

class _FoodCard extends ConsumerWidget {
  const _FoodCard(this.size);

  /// Of the picture.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final habits = ref.watch(areaHabitsProvider(HabitArea.food));
    final water = habits.where((h) => isWater(h.habit)).firstOrNull;
    final food = [
      for (final h in habits)
        if (!isWater(h.habit)) h,
    ];
    final amount = water?.amountOn(today) ?? 0;
    final eaten = food.where((h) => h.doneOn(today)).length;
    return _AreaCard(
      key: const Key('fitness.food'),
      route: AppRoutes.fitnessFood,
      icon: Icons.restaurant,
      title: 'Comida',
      color: OrdoColors.sky,
      picture: SizedBox(
        width: size,
        child: Center(
          child: WaterGlass(
            level: water == null ? 0 : amount / water.habit.dailyAmount,
            width: size * 0.72,
            height: size,
          ),
        ),
      ),
      value: water == null
          ? 'Cuenta tu agua'
          : water.habit.counted
          ? '$amount/${water.habit.dailyAmount} ${water.habit.unit}'
          : water.doneOn(today)
          ? 'Agua lista'
          : 'Falta el agua',
      detail: food.isEmpty
          ? 'Agrega qué quieres comer mejor'
          : '$eaten de ${food.length} de comida',
      action: water == null
          ? null
          : Align(
              alignment: Alignment.centerLeft,
              child: WaterButton(progress: water, amount: water.habit.step),
            ),
    );
  }
}

class _Habits extends ConsumerStatefulWidget {
  const _Habits();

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
            const SizedBox(width: 12),
            SizedBox(
              width: 160,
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
          items: [for (final h in habits) HabitCard(progress: h, day: day)],
        ),
      ],
    );
  }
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
