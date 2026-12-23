import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Creates a habit, or edits [habit].
Future<void> showHabitSheet(BuildContext context, {Habit? habit}) =>
    showOrdoSheet<void>(context, builder: (_) => _HabitSheet(habit: habit));

class _HabitSheet extends ConsumerStatefulWidget {
  const _HabitSheet({this.habit});

  final Habit? habit;

  @override
  ConsumerState<_HabitSheet> createState() => _HabitSheetState();
}

class _HabitSheetState extends ConsumerState<_HabitSheet> {
  late final _name = TextEditingController(text: widget.habit?.name);
  late String _icon = widget.habit?.icon ?? habitIcons.first;
  late int _target = widget.habit?.weeklyTarget ?? 3;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Ponle un nombre');
      return;
    }
    await ref
        .read(fitnessRepositoryProvider)
        .saveHabit(
          Habit(
            id: widget.habit?.id ?? uuidV4(),
            name: name,
            icon: _icon,
            weeklyTarget: _target,
            createdAt: widget.habit?.createdAt ?? DateTime.now(),
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(Habit habit) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Borrar "${habit.name}"?'),
        content: const Text(
          'Ya no verás sus días marcados. El XP que ganaste se queda.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('habit.remove.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await ref.read(fitnessRepositoryProvider).removeHabit(habit);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    final theme = Theme.of(context).textTheme;
    return SheetBody(
      action: FilledButton(
        key: const Key('habit.save'),
        onPressed: _save,
        child: const Text('Guardar'),
      ),
      children: [
        Text(
          habit == null ? 'Nuevo hábito' : 'Editar hábito',
          style: theme.titleLarge,
        ),
        const SizedBox(height: OrdoSpace.sm),
        TextField(
          key: const Key('habit.name'),
          controller: _name,
          autofocus: habit == null,
          maxLength: Habit.maxName,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            counterText: '',
            labelText: 'Nombre (ej. Caminar)',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                _target == 7
                    ? 'Todos los días'
                    : '$_target ${_target == 1 ? 'día' : 'días'} por semana',
                style: theme.titleSmall,
              ),
            ),
            IconButton(
              key: const Key('habit.less'),
              tooltip: 'Menos días',
              onPressed: _target > 1 ? () => setState(() => _target--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            IconButton(
              key: const Key('habit.more'),
              tooltip: 'Más días',
              onPressed: _target < 7 ? () => setState(() => _target++) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 12),
        IconPicker(
          icons: habitIcons,
          value: _icon,
          onChanged: (i) => setState(() => _icon = i),
        ),
        if (habit != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('habit.remove'),
              onPressed: () => _remove(habit),
              child: const Text('Borrar hábito'),
            ),
          ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }
}
