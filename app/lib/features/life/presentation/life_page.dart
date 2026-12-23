import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/confetti.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/presentation/burst.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/life/domain/life_goal.dart';
import 'package:ordo/features/life/presentation/goal_sheet.dart';
import 'package:ordo/features/life/presentation/life_providers.dart';
import 'package:ordo/features/life/presentation/life_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// The goals still to reach, each with its steps.
class LifePage extends ConsumerWidget {
  const LifePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShellPage(
    title: 'Metas de vida',
    subtitle: 'Lo grande, en pasos pequeños',
    action: PageAction(
      key: const Key('life.add'),
      label: 'Nueva meta',
      icon: Icons.add,
      onPhone: false,
      onPressed: () => unawaited(showGoalSheet(context)),
    ),
    children: [
      ref
          .watch(goalPlansProvider)
          .when(
            loading: SkeletonList.new,
            error: (_, _) => StateView.error(
              title: 'No se pudieron cargar tus metas',
              onRetry: () => retryGoals(ref),
            ),
            data: (all) {
              final plans = [
                for (final p in all)
                  if (p.goal.doneOn == null) p,
              ];
              return plans.isEmpty
                  ? const _Ideas()
                  : ResponsiveColumns(
                      minWidth: 380,
                      gap: OrdoSpace.md,
                      items: [
                        for (final p in plans)
                          _GoalCard(key: ValueKey(p.goal.id), plan: p),
                      ],
                    );
            },
          ),
    ],
  );
}

/// The goals achieved, the last one first.
class LifeDonePage extends ConsumerWidget {
  const LifeDonePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    return ShellPage(
      title: 'Logradas',
      children: [
        ref
            .watch(goalPlansProvider)
            .when(
              loading: SkeletonList.new,
              error: (_, _) => StateView.error(
                title: 'No se pudieron cargar tus metas',
                onRetry: () => retryGoals(ref),
              ),
              data: (all) {
                final done = [
                  for (final p in all)
                    if (p.goal.doneOn != null) p,
                ]..sort((a, b) => b.goal.doneOn!.compareTo(a.goal.doneOn!));
                if (done.isEmpty) {
                  return const StateView.empty(
                    icon: Icons.flag_outlined,
                    title: 'Aquí verás lo que vayas logrando',
                    detail:
                        'Cuando termines los pasos de una meta, márcala como '
                        'lograda.',
                  );
                }
                return GlassCard(
                  child: RowGroup(
                    children: [
                      for (final p in done)
                        ListRow(
                          key: Key('life.done.${p.goal.name}'),
                          leading: IconTile(
                            categoryIcon(p.goal.icon),
                            color: OrdoColors.income,
                          ),
                          title: p.goal.name,
                          subtitle:
                              'Lograda el ${shortDay(p.goal.doneOn!, today)}'
                              '${p.total == 0 ? '' : ' en ${p.total} '
                                        '${p.total == 1 ? 'paso' : 'pasos'}'}',
                          trailing: TextButton(
                            onPressed: () => unawaited(
                              ref
                                  .read(lifeRepositoryProvider)
                                  .saveGoal(p.goal.doneAt(null)),
                            ),
                            child: const Text('Retomar'),
                          ),
                          onTap: () => unawaited(
                            showGoalSheet(context, plan: p),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
      ],
    );
  }
}

/// Where to start without any goal.
class _Ideas extends StatelessWidget {
  const _Ideas();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StateView.empty(
        icon: Icons.flag_outlined,
        title: '¿Qué te gustaría lograr?',
        detail:
            'Escribe tu meta o empieza con una de estas ideas, que ya trae '
            'sus primeros pasos.',
        actionLabel: 'Escribir mi meta',
        onAction: () => unawaited(showGoalSheet(context)),
      ),
      const SizedBox(height: OrdoSpace.md),
      ResponsiveColumns(
        items: [
          for (final idea in goalIdeas)
            GlassCard(
              key: Key('life.idea.${idea.name}'),
              padding: const EdgeInsets.all(16),
              onTap: () => unawaited(showGoalSheet(context, idea: idea)),
              child: Row(
                children: [
                  IconTile(categoryIcon(idea.icon)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          idea.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          '${idea.steps.length} pasos para empezar',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: OrdoColors.textMuted),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

class _GoalCard extends ConsumerStatefulWidget {
  const _GoalCard({required this.plan, super.key});

  final GoalPlan plan;

  @override
  ConsumerState<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends ConsumerState<_GoalCard> {
  bool _showDone = false;

  void _mark(GoalStep step) {
    unawaited(HapticFeedback.lightImpact());
    unawaited(
      ref
          .read(lifeRepositoryProvider)
          .saveStep(
            step.doneAt(step.done ? null : dayOf(DateTime.now())),
          ),
    );
  }

  Future<void> _achieve() async {
    final goal = widget.plan.goal;
    final navigator = Navigator.of(context, rootNavigator: true);
    await ref
        .read(lifeRepositoryProvider)
        .saveGoal(goal.doneAt(dayOf(DateTime.now())));
    if (!navigator.mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    await showDialog<void>(
      context: navigator.context,
      builder: (_) => _Achieved(goal: goal, steps: widget.plan.total),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final goal = plan.goal;
    final theme = Theme.of(context).textTheme;
    final today = ref.watch(todayProvider);
    final target = goal.targetOn;
    final late = target != null && target.isBefore(today);
    final total = plan.total == 1 ? '1 paso' : '${plan.total} pasos';
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                label: '${plan.done.length} de ${plan.total} pasos hechos',
                excludeSemantics: true,
                child: ProgressRing(
                  value: plan.share,
                  size: 56,
                  stroke: 6,
                  color: OrdoColors.accent,
                  dotColor: OrdoColors.accent,
                  child: Icon(
                    categoryIcon(goal.icon),
                    size: 22,
                    color: OrdoColors.accent,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(goal.name, style: theme.titleMedium),
                    Text(
                      [
                        if (plan.total > 0) '${plan.done.length} de $total',
                        if (target != null)
                          late
                              ? 'era para el ${shortDay(target, today)}'
                              : 'para el ${shortDay(target, today)}',
                        if (plan.total == 0 && target == null)
                          'Escribe el primer paso',
                      ].join(', '),
                      style: theme.bodySmall?.copyWith(
                        color: late ? OrdoColors.warning : null,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('life.edit.${goal.name}'),
                tooltip: 'Editar meta',
                onPressed: () => unawaited(showGoalSheet(context, plan: plan)),
                icon: Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: OrdoColors.textMuted,
                ),
              ),
            ],
          ),
          if (goal.why.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(goal.why, style: theme.bodyMedium),
          ],
          const SizedBox(height: 8),
          AnimatedSize(
            duration: motion(context, 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in plan.left)
                  _StepRow(
                    key: ValueKey(s.id),
                    step: s,
                    today: today,
                    onMark: () => _mark(s),
                    onEdit: () =>
                        unawaited(showStepSheet(context, plan, step: s)),
                  ),
                if (_showDone)
                  for (final s in plan.done)
                    _StepRow(
                      key: ValueKey(s.id),
                      step: s,
                      today: today,
                      onMark: () => _mark(s),
                      onEdit: () =>
                          unawaited(showStepSheet(context, plan, step: s)),
                    ),
              ],
            ),
          ),
          if (plan.ready) ...[
            const SizedBox(height: 4),
            FilledButton.icon(
              key: Key('life.achieve.${goal.name}'),
              onPressed: () => unawaited(_achieve()),
              icon: const Icon(Icons.flag, size: 18),
              label: const Text('¡La logré!'),
            ),
            const SizedBox(height: 4),
          ],
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton.icon(
                key: Key('life.addStep.${goal.name}'),
                onPressed: () => unawaited(showStepSheet(context, plan)),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar paso'),
              ),
              if (plan.done.isNotEmpty)
                TextButton(
                  key: Key('life.showDone.${goal.name}'),
                  onPressed: () => setState(() => _showDone = !_showDone),
                  child: Text(
                    _showDone
                        ? 'Ocultar hechos'
                        : 'Ver ${plan.done.length} '
                              '${plan.done.length == 1 ? 'hecho' : 'hechos'}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A step: the circle marks it, the rest opens it.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.today,
    required this.onMark,
    required this.onEdit,
    super.key,
  });

  final GoalStep step;
  final DateTime today;
  final VoidCallback onMark;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final due = step.dueOn;
    final soon = due != null && !due.isAfter(today);
    return Row(
      children: [
        Semantics(
          checked: step.done,
          child: IconButton(
            key: Key('life.step.${step.name}'),
            tooltip: step.done ? 'Marcar como pendiente' : 'Marcar como hecho',
            onPressed: onMark,
            icon: Burst(
              on: step.done,
              child: Icon(
                step.done ? Icons.check_circle : Icons.circle_outlined,
                color: step.done ? OrdoColors.accent : OrdoColors.textMuted,
              ),
            ),
          ),
        ),
        Expanded(
          child: InkWell(
            key: Key('life.step.edit.${step.name}'),
            borderRadius: BorderRadius.circular(OrdoRadius.sm),
            onTap: onEdit,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.name,
                      style: theme.bodyMedium?.copyWith(
                        color: step.done ? OrdoColors.textMuted : null,
                        decoration: step.done
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (due != null && !step.done)
                      Text(
                        stepDay(due, today),
                        style: theme.bodySmall?.copyWith(
                          color: soon ? OrdoColors.warning : null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The party for a goal achieved.
class _Achieved extends StatefulWidget {
  const _Achieved({required this.goal, required this.steps});

  final LifeGoal goal;
  final int steps;

  @override
  State<_Achieved> createState() => _AchievedState();
}

class _AchievedState extends State<_Achieved>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value == 0 && !MediaQuery.disableAnimationsOf(context)) {
      unawaited(_c.forward());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      AlertDialog(
        key: const Key('life.achieved'),
        icon: Icon(
          categoryIcon(widget.goal.icon),
          size: 40,
          color: OrdoColors.accent,
        ),
        title: const Text('¡Lo lograste!', textAlign: TextAlign.center),
        content: Text(
          '${widget.goal.name}, ${widget.steps == 1 ? 'con un paso' : 'paso a '
                    'paso, ${widget.steps} en total'}.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            key: const Key('life.achieved.ok'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('¡Qué bien!'),
          ),
        ],
      ),
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              painter: ConfettiPainter(
                progress: _c.value,
                colors: [
                  OrdoColors.accent,
                  OrdoColors.mint,
                  OrdoColors.peach,
                  OrdoColors.lavender,
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
