import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/achievements_card.dart';
import 'package:ordo/features/fitness/presentation/constancy_card.dart';
import 'package:ordo/features/fitness/presentation/day_bars.dart';
import 'package:ordo/features/fitness/presentation/fitness_page.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/mood_patterns_card.dart';
import 'package:ordo/features/fitness/presentation/sleep_chart.dart';
import 'package:ordo/features/fitness/presentation/week_summary_dialog.dart';
import 'package:ordo/features/fitness/presentation/weight_chart.dart';
import 'package:ordo/features/fitness/presentation/weight_sheet.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// The color of each page of the module, in its cards and charts.
Color areaColor(HabitArea area) => switch (area) {
  HabitArea.sleep => OrdoColors.lavender,
  HabitArea.food => OrdoColors.sky,
  HabitArea.exercise || HabitArea.other => OrdoColors.accent,
};

/// How everything goes over time: exercise, sleep, food and the rest.
class ProgressPage extends ConsumerWidget {
  const ProgressPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(habitProgressProvider);
    final habits = progress.value ?? const <HabitProgress>[];
    final best = habits.fold(0, (m, h) => math.max(m, h.streakWeeks));
    return ShellPage(
      title: 'Progreso',
      action: PageAction(
        key: const Key('progress.week'),
        label: 'Ver mi semana',
        icon: Icons.auto_awesome_outlined,
        onPressed: () => unawaited(
          showWeekSummary(context, mondayOf(ref.read(todayProvider))),
        ),
      ),
      children: [
        if (habits.isNotEmpty) ...[
          KpiGrid(
            maxPerRow: 3,
            tiles: [
              StatTile(
                label: 'Metas de esta semana',
                value:
                    '${habits.where((h) => h.weekDone).length} de '
                    '${habits.length}',
                caption: 'cumplidas',
              ),
              StatTile(
                label: 'Racha actual',
                value: '$best ${best == 1 ? 'semana' : 'semanas'}',
                caption: 'seguidas',
              ),
              StatTile(
                label: 'Días marcados',
                value: '${habits.fold(0, (sum, h) => sum + h.days.length)}',
                caption: 'en total',
              ),
            ],
          ),
          const SizedBox(height: OrdoSpace.md),
        ],
        if (progress.hasError)
          StateView.error(
            title: 'No se pudieron cargar tus hábitos',
            onRetry: () => ref.invalidate(habitsProvider),
          )
        else if (progress.hasValue && habits.isEmpty)
          StateView.empty(
            icon: Icons.fitness_center,
            title: 'Aún no tienes hábitos',
            detail: 'Aquí verás cómo te va cada semana.',
            actionLabel: 'Ir a Hoy',
            onAction: () => context.go(AppRoutes.fitness),
          ),
        const AchievementsCard(),
        const ConstancyCard(),
        const MoodPatternsCard(),
        const _Section(
          'Ejercicio y peso',
          area: HabitArea.exercise,
          route: AppRoutes.fitnessTraining,
          first: _Weight(),
        ),
        const _Section(
          'Sueño',
          area: HabitArea.sleep,
          route: AppRoutes.fitnessSleep,
          first: SleepCard(),
        ),
        const _Section(
          'Comida',
          area: HabitArea.food,
          route: AppRoutes.fitnessFood,
        ),
        const _Section('Otros hábitos', area: HabitArea.other),
      ],
    );
  }
}

/// What there is to see of one page of the module; nothing without any.
class _Section extends ConsumerWidget {
  const _Section(this.title, {required this.area, this.route, this.first});

  final String title;
  final HabitArea area;

  /// Its page.
  final String? route;
  final Widget? first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(areaHabitsProvider(area));
    final water = habits
        .where((h) => isWater(h.habit) && h.habit.counted)
        .firstOrNull;
    if (first == null && habits.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            title,
            trailing: route == null
                ? null
                : TextButton(
                    key: Key('progress.open.${area.name}'),
                    onPressed: () => context.go(route!),
                    child: const Text('Abrir'),
                  ),
          ),
          const SizedBox(height: 12),
          ?first,
          if (water != null)
            AmountDays(progress: water, color: areaColor(area)),
          if ((first != null || water != null) && habits.isNotEmpty)
            const SizedBox(height: 12),
          if (habits.isNotEmpty)
            ResponsiveColumns(
              gap: 12,
              items: [
                for (final h in habits) HabitWeeks(progress: h, area: area),
              ],
            ),
        ],
      ),
    );
  }
}

/// Twelve weeks of a habit, the last one running.
class HabitWeeks extends StatelessWidget {
  const HabitWeeks({required this.progress, this.area, super.key});

  /// Gives it its color.
  final HabitArea? area;

  final HabitProgress progress;

  static const int _weeks = 12;
  static const double _height = 56;

  @override
  Widget build(BuildContext context) {
    final h = progress.habit;
    final color = areaColor(area ?? HabitArea.of(h));
    final monday = mondayOf(progress.today);
    final counts = [
      for (var i = _weeks - 1; i >= 0; i--)
        progress.inWeek(addDays(monday, -7 * i)),
    ];
    final met = counts.where((c) => c >= h.weeklyTarget).length;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(categoryIcon(h.icon), size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  h.name,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            label: 'Días por semana, las últimas $_weeks: ${counts.join(', ')}',
            child: SizedBox(
              height: _height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, c) in counts.indexed) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: GrowBar(
                        height: _height * c / 7,
                        color: c == 0
                            ? OrdoColors.glassStrong
                            : c >= h.weeklyTarget
                            ? color
                            : color.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$met de las últimas $_weeks semanas con la meta de '
            '${h.weeklyTarget} ${h.weeklyTarget == 1 ? 'día' : 'días'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

enum _Range {
  quarter('3 meses', 91),
  year('1 año', 365),
  all('Todo', null);

  const _Range(this.label, this.days);

  final String label;
  final int? days;
}

class _Weight extends ConsumerStatefulWidget {
  const _Weight();

  @override
  ConsumerState<_Weight> createState() => _WeightState();
}

class _WeightState extends ConsumerState<_Weight> {
  _Range _range = _Range.quarter;

  /// Rows of the list beside the chart.
  static const int _recent = 6;

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(weightsProvider);
    final settings =
        ref.watch(fitnessSettingsProvider).value ?? const FitnessSettings();
    final hidden = ref.watch(hideAmountsProvider);
    final today = ref.watch(todayProvider);
    if (loaded.hasError) {
      return StateView.error(
        title: 'No se pudo cargar tu peso',
        onRetry: () => ref.invalidate(weightsProvider),
      );
    }
    final all = loaded.value;
    if (all == null) return const GlassCard(child: SkeletonList(rows: 3));
    final days = _range.days;
    final shown = days == null
        ? all
        : [
            for (final e in all)
              if (daysBetween(e.day, today) <= days) e,
          ];
    final header = CardHeader(
      'Peso',
      trailing: TextButton(
        key: const Key('progress.weightSettings'),
        onPressed: () => unawaited(showWeightSettings(context)),
        child: const Text('Unidad y meta'),
      ),
    );
    if (all.isEmpty) {
      return GlassCard(
        child: Column(
          children: [
            header,
            StateView.empty(
              icon: Icons.monitor_weight_outlined,
              title: 'Registra tu primer peso',
              detail: 'Con uno por semana basta para ver la tendencia.',
              actionLabel: 'Registrar peso',
              onAction: () => unawaited(showWeightSheet(context)),
            ),
          ],
        ),
      );
    }
    final chart = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedTabs<_Range>(
            options: [for (final r in _Range.values) (r, r.label)],
            selected: _range,
            onSelected: (r) => setState(() => _range = r),
          ),
        ),
        const SizedBox(height: OrdoSpace.sm),
        if (hidden)
          const StateView.empty(
            icon: Icons.visibility_off_outlined,
            title: 'Tu peso está oculto',
            detail: 'Muéstralo con el ojo de la página Hoy.',
          )
        else if (shown.isEmpty)
          const StateView.empty(
            icon: Icons.show_chart,
            title: 'Sin registros en este tiempo',
          )
        else
          WeightChart(
            entries: shown,
            unit: settings.unit,
            target: settings.targetGrams,
          ),
      ],
    );
    final list = RowGroup(
      children: [
        for (final e in all.reversed.take(_recent))
          ListRow(
            key: Key('weight.${dayKey(e.day)}'),
            title: weightText(e.grams, settings.unit, hidden: hidden),
            subtitle: DateFormat("d 'de' MMMM 'de' y", 'es').format(e.day),
            trailing: Icon(
              Icons.edit_outlined,
              size: 18,
              color: OrdoColors.textMuted,
            ),
            onTap: () => unawaited(showWeightSheet(context, entry: e)),
          ),
      ],
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (_, c) => c.maxWidth >= 820
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: chart),
                      const SizedBox(width: OrdoSpace.lg),
                      Expanded(child: list),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      chart,
                      const SizedBox(height: OrdoSpace.sm),
                      list,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
