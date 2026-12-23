import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/life/domain/life_goal.dart';
import 'package:ordo/features/life/presentation/life_text.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';

const _icons = [
  'school',
  'travel',
  'home',
  'directions_car',
  'loan',
  'devices',
  'celebration',
  'redeem',
  'pets',
  'medical',
  'movie',
  'tag',
];

/// Creates a goal, from an [idea] or from nothing, or edits the one of [plan].
Future<void> showGoalSheet(
  BuildContext context, {
  GoalPlan? plan,
  GoalIdea? idea,
}) => showOrdoSheet<void>(
  context,
  builder: (_) => _GoalSheet(plan: plan, idea: idea),
);

/// Adds a step to the goal of [plan], or edits [step].
Future<void> showStepSheet(
  BuildContext context,
  GoalPlan plan, {
  GoalStep? step,
}) => showOrdoSheet<void>(
  context,
  builder: (_) => _StepSheet(plan: plan, step: step),
);

class _GoalSheet extends ConsumerStatefulWidget {
  const _GoalSheet({this.plan, this.idea});

  final GoalPlan? plan;
  final GoalIdea? idea;

  @override
  ConsumerState<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<_GoalSheet> {
  late final LifeGoal? _goal = widget.plan?.goal;
  late final _name = TextEditingController(
    text: _goal?.name ?? widget.idea?.name,
  );
  late final _why = TextEditingController(text: _goal?.why);
  late String _icon = _goal?.icon ?? widget.idea?.icon ?? _icons.first;
  late DateTime? _target = _goal?.targetOn;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _why.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    setState(() => _error = name.isEmpty ? 'Ponle un nombre' : null);
    if (_error != null || _saving) return;
    _saving = true;
    final repo = ref.read(lifeRepositoryProvider);
    final id = _goal?.id ?? uuidV4();
    await repo.saveGoal(
      LifeGoal(
        id: id,
        name: name,
        icon: _icon,
        why: _why.text.trim(),
        targetOn: _target,
        doneOn: _goal?.doneOn,
        createdAt: _goal?.createdAt ?? DateTime.now(),
      ),
    );
    if (_goal == null) {
      for (final (i, step) in (widget.idea?.steps ?? const []).indexed) {
        await repo.saveStep(
          GoalStep(id: uuidV4(), goalId: id, name: step, position: i),
        );
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(GoalPlan plan) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Borrar "${plan.goal.name}"?'),
        content: Text(
          plan.total == 0
              ? 'Ya no la verás en tus metas.'
              : 'También se borran sus pasos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('life.goal.remove.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await ref.read(lifeRepositoryProvider).removeGoal(plan);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final steps = widget.idea?.steps ?? const [];
    final theme = Theme.of(context).textTheme;
    return SheetBody(
      action: FilledButton(
        key: const Key('life.goal.save'),
        onPressed: _save,
        child: const Text('Guardar'),
      ),
      children: [
        Text(
          plan == null ? 'Nueva meta de vida' : 'Editar meta',
          style: theme.titleLarge,
        ),
        const SizedBox(height: OrdoSpace.sm),
        TextField(
          key: const Key('life.goal.name'),
          controller: _name,
          autofocus: plan == null && widget.idea == null,
          maxLength: LifeGoal.maxName,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            counterText: '',
            labelText: 'Qué quieres lograr',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('life.goal.why'),
          controller: _why,
          maxLength: LifeGoal.maxWhy,
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            counterText: '',
            labelText: 'Por qué te importa (opcional)',
          ),
        ),
        const SizedBox(height: 8),
        _DateField(
          key: const Key('life.goal.date'),
          empty: 'Para cuándo (opcional)',
          value: _target,
          onChanged: (d) => setState(() => _target = d),
        ),
        const SizedBox(height: 8),
        IconPicker(
          icons: _icons.contains(_icon) ? _icons : [_icon, ..._icons],
          value: _icon,
          onChanged: (i) => setState(() => _icon = i),
        ),
        if (steps.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Empieza con estos pasos', style: theme.titleSmall),
          const SizedBox(height: 4),
          for (final s in steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('•  $s', style: theme.bodySmall),
            ),
          const SizedBox(height: 4),
          Text(
            'Luego puedes cambiarlos y ponerles fecha.',
            style: theme.bodySmall,
          ),
        ],
        if (plan != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('life.goal.remove'),
              onPressed: () => _remove(plan),
              child: const Text('Borrar meta'),
            ),
          ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }
}

class _StepSheet extends ConsumerStatefulWidget {
  const _StepSheet({required this.plan, this.step});

  final GoalPlan plan;
  final GoalStep? step;

  @override
  ConsumerState<_StepSheet> createState() => _StepSheetState();
}

class _StepSheetState extends ConsumerState<_StepSheet> {
  late final _name = TextEditingController(text: widget.step?.name);
  late DateTime? _due = widget.step?.dueOn;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    setState(() => _error = name.isEmpty ? 'Escribe el paso' : null);
    if (_error != null || _saving) return;
    _saving = true;
    final step = widget.step;
    await ref
        .read(lifeRepositoryProvider)
        .saveStep(
          GoalStep(
            id: step?.id ?? uuidV4(),
            goalId: widget.plan.goal.id,
            name: name,
            position: step?.position ?? widget.plan.nextPosition,
            dueOn: _due,
            doneOn: step?.doneOn,
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final theme = Theme.of(context).textTheme;
    final today = ref.watch(todayProvider);
    return SheetBody(
      action: FilledButton(
        key: const Key('life.step.save'),
        onPressed: _save,
        child: const Text('Guardar'),
      ),
      children: [
        Text(
          step == null ? 'Nuevo paso' : 'Editar paso',
          style: theme.titleLarge,
        ),
        Text(widget.plan.goal.name, style: theme.bodySmall),
        const SizedBox(height: OrdoSpace.sm),
        TextField(
          key: const Key('life.step.name'),
          controller: _name,
          autofocus: step == null,
          maxLength: GoalStep.maxName,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            counterText: '',
            labelText: 'Algo pequeño que puedas terminar',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, days) in const [
              ('Hoy', 0),
              ('Mañana', 1),
              ('En una semana', 7),
              ('En un mes', 30),
            ])
              ActionChip(
                label: Text(label),
                onPressed: () => setState(() => _due = addDays(today, days)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        _DateField(
          key: const Key('life.step.date'),
          empty: 'Elegir otra fecha (opcional)',
          value: _due,
          onChanged: (d) => setState(() => _due = d),
        ),
        if (step != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('life.step.remove'),
              onPressed: () async {
                await ref.read(lifeRepositoryProvider).removeStep(step);
                if (context.mounted) Navigator.of(context).pop();
              },
              child: const Text('Borrar paso'),
            ),
          ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }
}

/// A day to pick, and to take away.
class _DateField extends ConsumerWidget {
  const _DateField({
    required this.empty,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String empty;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final value = this.value;
    return Row(
      children: [
        Flexible(
          child: TextButton.icon(
            onPressed: () async {
              // One already past can stay.
              final first = value != null && value.isBefore(today)
                  ? value
                  : today;
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? today,
                firstDate: first,
                lastDate: DateTime(today.year + 30),
              );
              if (picked != null) onChanged(picked);
            },
            icon: const Icon(Icons.event, size: 18),
            label: Text(
              value == null ? empty : 'Para el ${shortDay(value, today)}',
            ),
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: 'Quitar la fecha',
            onPressed: () => onChanged(null),
            icon: const Icon(Icons.close, size: 18),
          ),
      ],
    );
  }
}
